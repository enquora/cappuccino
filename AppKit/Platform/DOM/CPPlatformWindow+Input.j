/*
 *  CPPlatformWindow+Input.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-30.
 *  Copyright David Richardson 2026.
 *  Based on original work by
 *  Francisco Tolmasky.
 *  Copyright 2008, 280 North, Inc.
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 *
 * This library is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU
 * Lesser General Public License for more details.
 *
 * You should have received a copy of the GNU Lesser General Public
 * License along with this library; if not, write to the Free Software
 * Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA
 */

@import <Foundation/CPObject.j>
@import <Foundation/CPRunLoop.j>

@import "CPCompatibility.j"
@import "CPEvent.j"
@import "CPPlatform.j"
@import "CPPlatformWindow+DOMKeys.j"
@import "CPPlatformWindow.j"
@import "_CPInputManager.j"
@import "_CPKeyboard.j"
@import "_CPPlatformKeyTranslation.j"
@import "_CPTextInputAdapter.j"

@class CPDragServer
@class _CPToolTip

@global CPApp
@global _CPRunModalLoop

var TextInputAdapter = nil,

    KeyCodesToPrevent = {},
    CharacterKeysToPrevent = {},

    /*
        Maximum distance, in points, between the clicks of a double click. Touches
        are less precise than mouse clicks.
    */
    ClickDistance = 5.0,
    TouchClickDistance = 25.0,

    /*
        Maximum interval, in seconds, between the touches of a double click.
        +[CPEvent doubleClickInterval] applies only to the mouse.
    */
    TouchClickInterval = 0.80,

    /*
        Touch event type -> mouse event type
    */
    MouseEventTypes = {
        "touchstart": CPDOMEventMouseDown,
        "touchmove": CPDOMEventMouseMoved,
        "touchend": CPDOMEventMouseUp,
        "touchcancel": CPDOMEventMouseUp
    };

KeyCodesToPrevent[CPKeyCodes.A] = YES;

// MARK: - Run loop

/*
    Number of incomplete browser adapter operations. An operation handles browser
    events, performs a browser effect, or attaches or detaches a CPPlatformWindow.
*/
var OperationCount = 0;

var PerformOperation = function(aFunction)
{
    OperationCount++;

    try
    {
        aFunction();
    }
    finally
    {
        OperationCount--;
    }
};

/*
    Passes events to the input manager, and then performs a run loop pass. At the
    end of the pass, the input manager writes the contents of the general
    pasteboard to the clipboard. The browser permits this only until the handler
    of its copy or cut event returns.

    Events raised within another operation cause no pass. For example, the input
    manager removes the focus from the hidden element during a composition. The
    browser reports the end of the composition within this operation.
*/
var HandleEvents = function(events)
{
    try
    {
        PerformOperation(function()
        {
            [[_CPInputManager sharedInputManager] handleEvents:events];
        });
    }
    finally
    {
        if (OperationCount === 0)
        {
            [events[0].window _updateEventGuard];
            [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
        }
    }
};

/*
    Returns the click count: 1 for a single click, 2 for a double click, and so on.

    aPreviousEvent              Previous press or release, or nil.
*/
var ClickCount = function(aPreviousEvent, aTimestamp, aLocation, isTouch)
{
    if (!aPreviousEvent)
        return 1;

    var previousLocation = [aPreviousEvent locationInWindow],
        distance = isTouch ? TouchClickDistance : ClickDistance,
        interval = isTouch ? TouchClickInterval : [CPEvent doubleClickInterval],
        isMultipleClick = aTimestamp - [aPreviousEvent timestamp] < interval &&
                          ABS(previousLocation.x - aLocation.x) < distance &&
                          ABS(previousLocation.y - aLocation.y) < distance;

    return isMultipleClick ? [aPreviousEvent clickCount] + 1 : 1;
};

/*
    Connects the input manager to the browser, and converts the browser's key,
    mouse, and touch events to CPEvents.
*/
@implementation CPPlatformWindow (Input)

// MARK: - Browser adapter

/*
    Returns the browser adapter shared by all CPPlatformWindow instances, or nil
    without a DOM.
*/
+ (JSObject)_textInputAdapter
{
    if (!TextInputAdapter && CPDOMAvailable)
        TextInputAdapter = [self _newTextInputAdapter];

    return TextInputAdapter;
}

+ (JSObject)_newTextInputAdapter
{
    var adapter = _CPTextInputAdapterMake(_CPCurrentKeyboard(), {
            handleEvents: HandleEvents,
            applicationEvent: function(aBrowserEvent, aPlatformWindow)
            {
                return [aPlatformWindow _applicationEventForBrowserEvent:aBrowserEvent];
            },
            reportRefusal: function(aType)
            {
                CPLog.warn("Text input was refused: " + aType);
            }
        });

    return {
        performBrowserEffect: function(anEffect)
        {
            PerformOperation(function() { adapter.performBrowserEffect(anEffect); });
        },
        applicationEvent: adapter.applicationEvent,
        attachWindow: function(aPlatformWindow, aBrowserWindow)
        {
            PerformOperation(function() { adapter.attachWindow(aPlatformWindow, aBrowserWindow); });
        },
        detachWindow: function(aPlatformWindow)
        {
            PerformOperation(function() { adapter.detachWindow(aPlatformWindow); });
        }
    };
}

// MARK: - Application events

/*
    Returns nil if the input manager must not send an event to the application.
    One example is a press on the <input> or <textarea> element of a text field.
    The method _sendPressAndReleaseForEvent: has already sent it.
*/
- (CPEvent)_applicationEventForBrowserEvent:(DOMEvent)aDOMEvent
{
    var type = aDOMEvent.type;

    if (type === "keydown" || type === "keyup")
        return [self _keyEventForBrowserEvent:aDOMEvent];

    if (MouseEventTypes[type])
        aDOMEvent = [self _mouseEventForTouchEvent:aDOMEvent];

    var event = [self _mouseEventForBrowserEvent:aDOMEvent];

    /*
        Discards the event during native drag and drop. The method dragEvent:
        reports the drag to the drag server. The event was created only to record
        the state of the mouse buttons.
    */
    if ([CPPlatform supportsDragAndDrop] && [[CPDragServer sharedDragServer] isDragging])
        return nil;

    return event;
}

- (CPEvent)_keyEventForBrowserEvent:(DOMEvent)aDOMEvent
{
    return [_CPPlatformKeyTranslation keyEventFromDOMEvent:aDOMEvent
                                                  keyboard:_CPCurrentKeyboard()
                                                  location:_lastMouseEventLocation || CGPointMakeZero()
                                                 timestamp:[CPEvent currentTimestamp]
                                              windowNumber:[[CPApp keyWindow] windowNumber]
                                                 isARepeat:aDOMEvent.type === "keydown" && !!aDOMEvent.repeat];
}

/*
    Substitutes the left mouse button for one finger on a touch screen. Support for
    touch screens is limited to this substitution and to scrolling with two
    fingers. The browser reports a touchpad as a mouse, not as a touch screen.
*/
- (DOMEvent)_mouseEventForTouchEvent:(DOMEvent)aDOMEvent
{
    var touch = aDOMEvent.touches[0] || aDOMEvent.changedTouches[0];

    return {
        type: MouseEventTypes[aDOMEvent.type],
        target: aDOMEvent.target,
        button: 0,
        clientX: touch.clientX,
        clientY: touch.clientY + _DOMWindow.document.body.scrollTop,
        shiftKey: NO,
        ctrlKey: NO,
        altKey: NO,
        metaKey: NO,
        _isFromTouch: YES
    };
}

- (CPEvent)_mouseEventForBrowserEvent:(DOMEvent)aDOMEvent
{
    switch (aDOMEvent.type)
    {
        case CPDOMEventMouseDown:
            return [self _pressEventForBrowserEvent:aDOMEvent];

        case CPDOMEventMouseUp:
            return [self _releaseEventForBrowserEvent:aDOMEvent];

        default:
            return [self _movementEventForBrowserEvent:aDOMEvent];
    }
}

- (CPEvent)_pressEventForBrowserEvent:(DOMEvent)aDOMEvent
{
    [_CPToolTip invalidateCurrentToolTipIfNeeded];

    if (_mouseIsDown)
        return nil;

    _mouseIsDown = YES;
    _mouseDownIsRightClick = [_CPPlatformKeyTranslation isSecondaryClick:aDOMEvent keyboard:_CPCurrentKeyboard()];
    _firstMouseDownButton = aDOMEvent.button;
    _mouseDownWindow = [self _mouseHitTest:CGPointMake(aDOMEvent.clientX, aDOMEvent.clientY)];
    _preventsContextMenu = YES;

    var tagName = aDOMEvent.target.tagName,
        isInputElement = tagName === "INPUT" || tagName === "TEXTAREA",
        event = [self _mouseEventWithType:_mouseDownIsRightClick ? CPRightMouseDown : CPLeftMouseDown
                             browserEvent:aDOMEvent
                       previousClickEvent:_lastMouseDown];

    [self _setDraggable:!isInputElement];

    if (isInputElement)
    {
        _DOMEventMode = YES;
        [self _sendPressAndReleaseForEvent:event];

        return nil;
    }

    _lastMouseDown = event;

    /* Leaves the press to the browser. A native drag begins with the browser's default action. */
    if ([CPPlatform supportsDragAndDrop])
        [self _propagateCurrentDOMEvent:YES];

    return event;
}

- (CPEvent)_releaseEventForBrowserEvent:(DOMEvent)aDOMEvent
{
    if (!_mouseIsDown || aDOMEvent.button !== _firstMouseDownButton)
        return nil;

    var isTrackedByBrowser = _DOMEventMode,
        event = [self _mouseEventWithType:_mouseDownIsRightClick ? CPRightMouseUp : CPLeftMouseUp
                             browserEvent:aDOMEvent
                       previousClickEvent:_lastMouseUp];

    _mouseIsDown = NO;
    _mouseDownIsRightClick = NO;
    _firstMouseDownButton = -1;
    _mouseDownWindow = nil;
    _lastMouseUp = event;
    _DOMEventMode = NO;

    return isTrackedByBrowser ? nil : event;
}

- (CPEvent)_movementEventForBrowserEvent:(DOMEvent)aDOMEvent
{
    if (_DOMEventMode)
        return nil;

    var type = CPMouseMoved,
        previousLocation = _lastMouseEventLocation;

    if (_mouseIsDown)
        type = _mouseDownIsRightClick ? CPRightMouseDragged : CPLeftMouseDragged;

    var event = [self _mouseEventWithType:type browserEvent:aDOMEvent previousClickEvent:nil],
        location = [event locationInWindow];

    if (previousLocation)
    {
        event._deltaX = location.x - previousLocation.x;
        event._deltaY = location.y - previousLocation.y;
    }

    return event;
}

/*
    aPreviousEvent              Previous press for a press, previous release for a
                                release, and nil for a movement.
*/
- (CPEvent)_mouseEventWithType:(CPEventType)aType
                  browserEvent:(DOMEvent)aDOMEvent
            previousClickEvent:(CPEvent)aPreviousEvent
{
    var location = CGPointMake(aDOMEvent.clientX, aDOMEvent.clientY),
        theWindow = _mouseDownWindow || [self _mouseHitTest:location],
        timestamp = [CPEvent currentTimestamp],
        modifierFlags = [_CPPlatformKeyTranslation modifierFlagsFromDOMEvent:aDOMEvent keyboard:_CPCurrentKeyboard()];

    if (theWindow)
        location = [theWindow convertPlatformWindowToBase:location];

    var clickCount = ClickCount(aPreviousEvent, timestamp, location, !!aDOMEvent._isFromTouch),
        event = _CPEventFromNativeMouseEvent(aDOMEvent, aType, location, modifierFlags, timestamp,
                                             [theWindow windowNumber], nil, -1, clickCount, 0);

    event._DOMEvent = aDOMEvent;
    event._deltaX = 0;
    event._deltaY = 0;

    _lastMouseEventLocation = location;

    return event;
}

/*
    Sends a press on an <input> or <textarea> element to the application, followed
    immediately by its release. A text field displays such an element during
    editing or selection of its text. The element belongs to _CPFieldEditor or
    CPTokenField.

    The browser tracks the mouse in the element, positions the insertion point, and
    selects text. _CPFieldEditor must therefore leave its selection unchanged. It
    recognizes the press by the missing _DOMEvent of the CPEvent.
*/
- (void)_sendPressAndReleaseForEvent:(CPEvent)aPressEvent
{
    var types = [aPressEvent type] === CPRightMouseDown ? [CPRightMouseDown, CPRightMouseUp] :
                                                          [CPLeftMouseDown, CPLeftMouseUp];

    for (var i = 0; i < types.length; i++)
        [CPApp sendEvent:[CPEvent mouseEventWithType:types[i]
                                            location:[aPressEvent locationInWindow]
                                       modifierFlags:[aPressEvent modifierFlags]
                                           timestamp:[aPressEvent timestamp]
                                        windowNumber:[aPressEvent windowNumber]
                                             context:nil
                                         eventNumber:-1
                                          clickCount:[aPressEvent clickCount]
                                            pressure:0]];
}

/*
    Enables or disables native drag and drop for the body element. A press on the
    <input> or <textarea> element of a text field disables it. Dragging then
    selects text.
*/
- (void)_setDraggable:(BOOL)isDraggable
{
    if (![CPPlatform supportsDragAndDrop])
        return;

    _DOMBodyElement.setAttribute("draggable", isDraggable ? "true" : "false");
    _DOMBodyElement.style["-khtml-user-drag"] = isDraggable ? "element" : "none";
}

// MARK: - Mouse movements without a pressed button

/*
    Sends a mouse movement to the application if no button is pressed. The browser
    adapter reports movements with a pressed button.
*/
- (void)_mouseMoveEvent:(DOMEvent)aDOMEvent
{
    if (aDOMEvent.buttons !== 0)
        return;

    var event = [self _applicationEventForBrowserEvent:aDOMEvent];

    if (event)
        [CPApp sendEvent:event];

    [self _updateEventGuard];
    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
}

/*
    Shows the event guard while a view tracks the mouse. The event guard is an
    empty element that covers the page. It prevents an <iframe> from receiving the
    mouse events.
*/
- (void)_updateEventGuard
{
    if (!_DOMEventGuard)
        return;

    var isTracking = CPApp._eventListeners.some(function(aListener)
    {
        return aListener._callback !== _CPRunModalLoop && (aListener._mask & CPLeftMouseDraggedMask) !== 0;
    });

    _DOMEventGuard.style.display = isTracking ? "" : "none";
}

// MARK: - Browser default actions

/* @ignore
    Leaves the current event to the browser if aFlag is YES. NO revokes an earlier
    YES.
*/
- (void)_propagateCurrentDOMEvent:(BOOL)aFlag
{
    [[_CPInputManager sharedInputManager] setLeavesCurrentEventToBrowser:aFlag];
}

/* @ignore
    Permits or prevents the browser's context menu for the current press.
*/
- (void)_propagateContextMenuDOMEvent:(BOOL)aFlag
{
    _preventsContextMenu = !aFlag;

    if (aFlag && CPBrowserIsEngine(CPGeckoBrowserEngine))
        [self _propagateCurrentDOMEvent:YES];
}

/*
    Returns whether the application has reserved the key of anEvent.
*/
+ (BOOL)_preventsKeyOfEvent:(CPEvent)anEvent
{
    var keyCode = [anEvent keyCode];

    if (KeyCodesToPrevent[keyCode] || CharacterKeysToPrevent[[anEvent charactersIgnoringModifiers]])
        return YES;

    /*
        The key code of a letter or digit key is the character code of its digit or
        uppercase letter. This also applies to keyboard layouts without Latin
        letters, such as Russian. Other keys are excluded: the key code of F5, for
        example, is the character code of "t".
    */
    var isLetterOrDigit = (keyCode >= CPKeyCodes.A && keyCode <= CPKeyCodes.Z) ||
                          (keyCode >= CPKeyCodes.ZERO && keyCode <= CPKeyCodes.NINE);

    return isLetterOrDigit && !!CharacterKeysToPrevent[String.fromCharCode(keyCode).toLowerCase()];
}

/*!
    Reserves keys for the application. By default, a key pressed with Command or
    Control, or a function key, performs the browser's own shortcut unless the
    application handles it. The browser never receives a reserved key, unless a
    view explicitly leaves the key press to it.

    Each call adds to the reserved keys.

    @param characters an array of characters
*/
+ (void)preventCharacterKeysFromPropagating:(CPArray)characters
{
    for (var i = 0; i < characters.length; i++)
        [self preventCharacterKeyFromPropagating:characters[i]];
}

/*!
    Reserves a key for the application.
    @param character the character that the key produces without Shift
    @see preventCharacterKeysFromPropagating:
*/
+ (void)preventCharacterKeyFromPropagating:(CPString)character
{
    CharacterKeysToPrevent[("" + character).toLowerCase()] = YES;
}

/*!
    Releases all keys reserved by character.
*/
+ (void)clearCharacterKeysToPreventFromPropagating
{
    CharacterKeysToPrevent = {};
}

/*!
    Reserves keys for the application.
    @param keyCodes an array of key codes, such as \c CPKeyCodes.F5
    @see preventCharacterKeysFromPropagating:
*/
+ (void)preventKeyCodesFromPropagating:(CPArray)keyCodes
{
    for (var i = 0; i < keyCodes.length; i++)
        [self preventKeyCodeFromPropagating:keyCodes[i]];
}

/*!
    Reserves a key for the application.
    @param keyCode a key code, such as \c CPKeyCodes.F5
    @see preventCharacterKeysFromPropagating:
*/
+ (void)preventKeyCodeFromPropagating:(CPString)keyCode
{
    KeyCodesToPrevent[keyCode] = YES;
}

/*!
    Releases all keys reserved by key code, including Command-A, which is
    reserved by default.
*/
+ (void)clearKeyCodesToPreventFromPropagating
{
    KeyCodesToPrevent = {};
}

@end
