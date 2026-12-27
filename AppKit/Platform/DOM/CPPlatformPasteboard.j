/*
 * CPPlatformPasteboard.j
 * AppKit
 *
 * Created by Alexander Ljungberg.
 * Copyright 2013, SlevenBits Ltd.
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

@import <Foundation/CPItemProvider.j>
@import <Foundation/CPObject.j>
@import <Foundation/CPRunLoop.j>

@import "CPCompatibility.j"
@import "CPEvent.j"
@import "CPPasteboard.j"
@import "CPPlatform.j"
@import "CPPlatformWindow+DOMKeys.j"

@class _CPNativeInputManager

@global CPApp
@global CPPlatformWindow

// From CPPlatformWindow+DOM.j
@global _CPDOMEventStop

var hasEditableTarget = function(aDOMEvent)
{
    var target = aDOMEvent.target || aDOMEvent.srcElement;

    if (!target)
        return NO;

    if (target.contentEditable == "true")
        return YES;

    var nodeName = target.nodeName.toUpperCase();

    return nodeName === "INPUT" || nodeName == "TEXTAREA";
}

// The hidden DOM element that receives keyboard input for text views. _CPNativeInputManager creates it.
var ElementOfTextViews = nil;

// The Command-V key event that is held back until the browser sends the matching paste event, or nil.
var WaitingPasteKeyEvent = nil;

// PasteboardIsUpToDate is YES while a browser paste event is being handled. The general pasteboard has then already been
// updated from that event, and ImagesOfPasteEvent holds item providers for any images it contained.
var PasteboardIsUpToDate = NO,
    ImagesOfPasteEvent = [];

// ChangeCountOfCopiedText is the change count of the general pasteboard at the time the application last wrote to the
// system clipboard. ClipboardMayHaveChanged is YES if another application may have written to the clipboard since then.
var ChangeCountOfCopiedText = CPNotFound,
    ClipboardMayHaveChanged = YES;

var isEventOfTextView = function(aDOMEvent)
{
    return !!ElementOfTextViews && ElementOfTextViews.contains(aDOMEvent.target);
}

/*
 * This class encapsulates copy and paste related functionality for the
 * DOM environment. While originally all of this code was apread out in a
 * dozen places in CPPlatformWindow+DOM.j, this class serves to collect
 * and isolate that code for easier testing and maintenance.
 *
 * Text reaches the system clipboard in two ways:
 *
 * - For a key such as Command-C, Command-X or Command-V, the browser sends a
 *   clipboard event after the key event. The event carries the data of the
 *   clipboard, and RTF as well as plain text.
 * - For a menu item or a button it sends no such event. The asynchronous
 *   Clipboard API is used then. It carries only plain text in current
 *   browsers.
 *
 * The general pasteboard holds what the application copied last, with the
 * attributes of the text. It is pasted for as long as the system clipboard
 * holds the same text.
 *
 * A text view pastes whenever it receives paste:, regardless of the sender.
 * This class updates the general pasteboard from the system clipboard first.
 *
 * Command-V in a text view is dispatched like any other key event: to the menu,
 * whose Paste item sends paste:, or to the text view. If the application copied
 * the text itself, the event may be dispatched immediately, without involving
 * the browser. Otherwise it is held back until the browser's paste event,
 * because only then can the clipboard be read without prompting the user.
 *
 * The instances, one for each platform window, handle the events that reach
 * the window. The class methods serve the views.
 */
@implementation CPPlatformPasteboard : CPObject
{
    DOMWindow   _DOMWindow;

    DOMElement  _DOMPasteboardElement;

    BOOL        supportsNativeCopyAndPaste;
    BOOL        hasBugWhichPreventsNonEditablePaste;
    BOOL        hasBugWhichPreventsNonEditablePasteRedirect;

    BOOL        currentEventIsNativePasteEvent;
    BOOL        currentEventIsNativeCopyOrCutEvent;
    BOOL        currentEventShouldBeSuppressed;
    BOOL        currentEventShouldDefinitelyBubble;
    BOOL        currentEventShouldDefinitelyNotBubble;

    BOOL        _ignoreNativeCopyOrCutEvent;
    BOOL        _ignoreNativePastePreparation;

    JSObject    _clipboardListeners;
}

// MARK: -
// MARK: The system clipboard

/* @ignore
    Returns whether the browser itself takes part in copy: or cut:. For a key, it sends a clipboard event of its own
    after the key event. The action can also come from that event, and this class is then the sender.
*/
+ (BOOL)_browserSendsEventForActionOfSender:(id)aSender
{
    return aSender === self || [[CPApp currentEvent] type] === CPKeyDown;
}

/* @ignore
    Returns whether the page can write to the system clipboard outside of the browser's clipboard events. The browser
    offers this only in a secure context.
*/
+ (BOOL)_canWriteToSystemClipboard
{
    return CPDOMAvailable && typeof navigator !== "undefined" && !!navigator.clipboard && !!navigator.clipboard.writeText;
}

/* @ignore
    Returns whether the page can read the system clipboard outside of the browser's clipboard events.
*/
+ (BOOL)_canReadSystemClipboard
{
    return CPDOMAvailable && typeof navigator !== "undefined" && !!navigator.clipboard && !!navigator.clipboard.readText;
}

/* @ignore
    Copies aString to the system clipboard for an action, unless the browser sends an event for it. The browser accepts
    this only while it handles something that the user did, such as a click on a menu item.
*/
+ (void)_copyStringToSystemClipboard:(CPString)aString forActionOfSender:(id)aSender
{
    if ([self _browserSendsEventForActionOfSender:aSender] || ![self _canWriteToSystemClipboard])
        return;

    var changeCount = [[CPPasteboard generalPasteboard] changeCount];

    navigator.clipboard.writeText(aString || "").then(function()
    {
        if (changeCount === [[CPPasteboard generalPasteboard] changeCount])
            [self _didCopyToSystemClipboard];
    },
    function(anError)
    {
        CPLog.warn("CPPlatformPasteboard: the browser refused to write to the clipboard: " + anError);
    });
}

/* @ignore
    Notes that the system clipboard now holds the text that is on the general pasteboard.
*/
+ (void)_didCopyToSystemClipboard
{
    ChangeCountOfCopiedText = [[CPPasteboard generalPasteboard] changeCount];
    ClipboardMayHaveChanged = NO;
}

/* @ignore
    Returns whether Command-V can paste without waiting for the browser's paste event. This requires that the application
    was the last to write to the system clipboard, and that the page can read the clipboard. Browsers based on Blink,
    such as Chrome, are excluded because they require permission to read any text.

    If another application has changed the clipboard without the page losing focus, the correct text is still pasted,
    because it is read from the system clipboard. The browser may ask the user for permission in that case.
*/
+ (BOOL)_canPasteWithoutPasteEvent
{
    return !ClipboardMayHaveChanged &&
           ChangeCountOfCopiedText === [[CPPasteboard generalPasteboard] changeCount] &&
           [self _canReadSystemClipboard] &&
           !CPBrowserIsEngine(CPBlinkBrowserEngine);
}

/* @ignore
    Brings the general pasteboard up to date with the system clipboard, and calls aFunction, which pastes from it.
    aFunction receives an array of item providers for the images that the browser's paste event brings in place of a
    text. Otherwise the array is empty.

    During a paste event, aFunction is called at once. Without such an event, for example after a click on a menu item,
    reading the system clipboard takes a moment. If it holds no text, or if the browser refuses access, for example
    because the user declines, aFunction is not called. In a browser without the Clipboard API, the general pasteboard
    is taken as it is.
*/
+ (void)_updateGeneralPasteboardAndPerform:(Function)aFunction
{
    if (PasteboardIsUpToDate)
    {
        aFunction(ImagesOfPasteEvent);
        return;
    }

    // A menu item's key equivalent, such as Shift-Command-V, may also be a paste command of the browser. Stop the DOM
    // event so that the text is not pasted twice.
    var event = [CPApp currentEvent];

    if ([event type] === CPKeyDown && event._DOMEvent)
        _CPDOMEventStop(event._DOMEvent);

    if (![self _canReadSystemClipboard])
    {
        aFunction([]);
        return;
    }

    navigator.clipboard.readText().then(function(aString)
    {
        // FIXME: An image that was copied alone is on the general pasteboard, but the system clipboard has no text then.
        if (aString)
        {
            [self _updateGeneralPasteboardWithString:aString RTF:nil];
            aFunction([]);
        }
        else
            ClipboardMayHaveChanged = YES;

        // The answer comes outside the run loop. One pass closes the undo group and displays the change.
        [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
    },
    function(anError)
    {
        // The next Command-V waits for the browser's paste event.
        ClipboardMayHaveChanged = YES;

        CPLog.warn("CPPlatformPasteboard: the browser refused to read the clipboard: " + anError);
    });
}

/* @ignore
    Brings the general pasteboard up to date with the system clipboard, which holds aString and, if the browser gives
    it, the same text as anRTFString. If the general pasteboard has the same, the application copied it last, and the
    general pasteboard keeps what else it holds, such as images. Otherwise the text was copied elsewhere, and replaces
    everything on the general pasteboard. Without a text, the general pasteboard stays as it is.

    2026-12-26: Problem: where the system clipboard changes line ends, text of several lines that was copied in the
    application lost its attributes on the general pasteboard after it was pasted once. Cause: the texts were compared
    in several places, and one of them did not allow for other line ends.
*/
+ (void)_updateGeneralPasteboardWithString:(CPString)aString RTF:(CPString)anRTFString
{
    if (!aString && !anRTFString)
        return;

    var pasteboard = [CPPasteboard generalPasteboard],
        string = [pasteboard stringForType:CPStringPboardType] || "",
        newString = aString || "",
        isSameText = string.replace(/\r\n?/g, "\n") === newString.replace(/\r\n?/g, "\n");

    if (isSameText && (!anRTFString || anRTFString === [pasteboard stringForType:CPRTFPboardType]))
        return;

    [pasteboard declareTypes:anRTFString ? [CPStringPboardType, CPRTFPboardType] : [CPStringPboardType] owner:nil];
    [pasteboard setString:newString forType:CPStringPboardType];

    if (anRTFString)
        [pasteboard setString:anRTFString forType:CPRTFPboardType];
}

/* @ignore
    Handles a browser paste event. Updates the general pasteboard with aString and anRTFString, the text and RTF from the
    event, and then calls aFunction, which causes paste: to be sent.
*/
+ (void)_handlePasteEvent:(DOMEvent)aDOMEvent string:(CPString)aString RTF:(CPString)anRTFString usingFunction:(Function)aFunction
{
    var files = aDOMEvent && aDOMEvent.clipboardData && aDOMEvent.clipboardData.files;

    [self _updateGeneralPasteboardWithString:aString RTF:anRTFString];

    // If the update left the change count of the general pasteboard unchanged, the RTF is what the application copied, and
    // the system clipboard has not changed since. Otherwise the change count prevents the shortcut.
    if (anRTFString)
        ClipboardMayHaveChanged = NO;

    // An image, such as a screenshot, is pasted if the clipboard holds no text.
    PasteboardIsUpToDate = YES;
    ImagesOfPasteEvent = !aString && files && files.length ? [CPItemProvider _itemProvidersWithFiles:files] : [];

    try
    {
        aFunction();
    }
    finally
    {
        PasteboardIsUpToDate = NO;
        ImagesOfPasteEvent = [];
    }

    // One pass of the run loop closes the undo group and displays the change.
    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
}

// MARK: -
// MARK: The clipboard events of an element

/* @ignore
    Has the browser copy, cut and paste in the first responder of the key window while anElement has the focus. Text
    views show their text themselves, and take the typing from this element.

    A paste event stops here. The others go on to the window, see -nativeCopyOrCutEvent:.

    FIXME: The element keeps the focus after a text view has given up first responder. If the new first responder cannot
    copy, an exception is raised here, and only the window handles the event.
*/
+ (void)_handleClipboardEventsOfElement:(DOMElement)anElement
{
    ElementOfTextViews = anElement;

    anElement.addEventListener("copy", function(anEvent) { [self _elementDidReceiveCopyOrCutEvent:anEvent]; });
    anElement.addEventListener("cut", function(anEvent) { [self _elementDidReceiveCopyOrCutEvent:anEvent]; });
    anElement.addEventListener("paste", function(anEvent) { [self _elementDidReceivePasteEvent:anEvent]; });
}

+ (void)_elementDidReceiveCopyOrCutEvent:(DOMEvent)anEvent
{
    var responder = [[CPApp keyWindow] firstResponder],
        pasteboard = [CPPasteboard generalPasteboard];

    anEvent.preventDefault();

    [responder copy:self];

    var rtf = [pasteboard stringForType:CPRTFPboardType];

    anEvent.clipboardData.setData("text/plain", [pasteboard stringForType:CPStringPboardType] || "");

    if (rtf)
        anEvent.clipboardData.setData("text/rtf", rtf);

    [self _didCopyToSystemClipboard];

    if (anEvent.type !== "cut")
        return;

    // The delay prevents flickering.
    setTimeout(function()
    {
        [responder deleteBackward:self];
    }, 20);
}

/* @ignore
    Pastes in a text view. The event comes after Command-V, after another key that the browser knows, or from the
    browser's own menu.

    2026-12-26: Until now, paste: did nothing if a key had sent it. The text was inserted here, outside of the responder
    chain. The window then handled the same event again, and sent paste: once more, which did nothing either. Now
    paste: is sent once and does the work, and the event goes no further.
*/
+ (void)_elementDidReceivePasteEvent:(DOMEvent)anEvent
{
    var keyEvent = WaitingPasteKeyEvent,
        clipboardData = anEvent.clipboardData;

    WaitingPasteKeyEvent = nil;

    // The browser must not put the text into the element, and the window must not handle the event too.
    _CPDOMEventStop(anEvent);

    [self _handlePasteEvent:anEvent string:clipboardData.getData("text/plain") RTF:clipboardData.getData("text/rtf") usingFunction:function()
    {
        if (keyEvent)
        {
            [CPApp sendEvent:keyEvent];
            return;
        }

        // In a browser, the same key with Shift or Option pastes the text without its attributes.
        var withoutAttributes = [[CPApp currentEvent] modifierFlags] & (CPShiftKeyMask | CPAlternateKeyMask);

        [CPApp sendAction:withoutAttributes ? @selector(pasteAsPlainText:) : @selector(paste:) to:nil from:nil];
    }];
}

/* @ignore
    Returns whether anEvent is the press of Command-V, or of Control-V where Control takes the place of Command.
*/
+ (BOOL)_isPasteKeyEvent:(CPEvent)anEvent
{
    var modifierFlags = [anEvent modifierFlags] & (CPShiftKeyMask | CPControlKeyMask | CPAlternateKeyMask | CPCommandKeyMask);

    return [anEvent type] === CPKeyDown && modifierFlags === CPPlatformActionKeyMask && [anEvent charactersIgnoringModifiers] === @"v";
}

// MARK: -
// MARK: The clipboard events of a window

- (id)init
{
    if (self = [super init])
    {
        supportsNativeCopyAndPaste                  = CPFeatureIsCompatible(CPJavaScriptClipboardEventsFeature);
        hasBugWhichPreventsNonEditablePaste         = CPPlatformHasBug(CPJavaScriptPasteRequiresEditableTarget);
        hasBugWhichPreventsNonEditablePasteRedirect = CPPlatformHasBug(CPJavaScriptPasteCantRefocus);
    }

    return self;
}

- (void)setDOMWindow:(DOMWindow)aDOMWindow
{
    if (_DOMWindow === aDOMWindow)
        return;

    if (_DOMWindow)
        [self destroyDOMElements];

    _DOMWindow = aDOMWindow;

    if (_DOMWindow)
        [self createDOMElements];
}

- (void)createDOMElements
{
    var theDocument = _DOMWindow.document,
        _DOMBodyElement = theDocument.getElementById("cappuccino-body") || theDocument.body;

    // Create Native Pasteboard handler.
    _DOMPasteboardElement = theDocument.createElement("textarea");

    _DOMPasteboardElement.style.position = "absolute";
    _DOMPasteboardElement.style.top = "-10000px";
    _DOMPasteboardElement.style.zIndex = "999";
    _DOMPasteboardElement.className = "cpdontremove";

    _DOMBodyElement.appendChild(_DOMPasteboardElement);

    _DOMPasteboardElement.blur();

    var copyEventCallback = function (anEvent) { return [self beforeCopyEvent:anEvent]; },
        nativeBeforeClipboardEventCallback = function (anEvent) { return [self nativeBeforeClipboardEvent:anEvent]; },
        nativeCopyOrCutEventCallback = function (anEvent) { return [self nativeCopyOrCutEvent:anEvent]; },
        pasteEventCallback = function (anEvent) { return [self beforePasteEvent:anEvent]; },
        nativePasteEventCallback = function (anEvent) { return [self nativePasteEvent:anEvent]; };

    if (theDocument.addEventListener)
    {
        if (supportsNativeCopyAndPaste)
        {
            _clipboardListeners = [
                [_DOMWindow, "beforecopy",  nativeBeforeClipboardEventCallback],
                [_DOMWindow, "beforecut",   nativeBeforeClipboardEventCallback],
                [_DOMWindow, "beforepaste", nativeBeforeClipboardEventCallback],
                [_DOMWindow, "copy",        nativeCopyOrCutEventCallback],
                [_DOMWindow, "cut",         nativeCopyOrCutEventCallback],
                [_DOMWindow, "paste",       nativePasteEventCallback]
            ];
        }
        else
        {
            _clipboardListeners = [
                [theDocument, "beforepaste", pasteEventCallback],
                [theDocument, "beforecopy",  copyEventCallback],
                [theDocument, "beforecut",   copyEventCallback]
            ];
        }

        // Another application may change the system clipboard while the window does not have the focus.
        _clipboardListeners.push([_DOMWindow, "blur", function() { ClipboardMayHaveChanged = YES; }]);

        for (var i = 0; i < _clipboardListeners.length; i++)
            _clipboardListeners[i][0].addEventListener(_clipboardListeners[i][1], _clipboardListeners[i][2], NO);

        // "unload" is blocked by the permissions policy in current Chrome and prevents the
        // back/forward cache. "pagehide" fires reliably instead. If event.persisted is true the
        // page goes into the bfcache and may be restored, so the listeners must stay.
        _DOMWindow.addEventListener("pagehide", function(anEvent)
        {
            if (!anEvent.persisted)
                [self _removeClipboardListeners];
        }, NO);
    }
    else
    {
        // TODO If we wanted IE 8 and lower copy and paste it'd go here.
    }
}

- (void)destroyDOMElements
{
    [self _removeClipboardListeners];

    var theDocument = _DOMWindow.document,
        _DOMBodyElement = theDocument.getElementById("cappuccino-body") || theDocument.body;

    _DOMBodyElement.removeChild(_DOMPasteboardElement);
    _DOMPasteboardElement = nil;
}

- (void)_removeClipboardListeners
{
    if (!_clipboardListeners)
        return;

    for (var i = 0; i < _clipboardListeners.length; i++)
        _clipboardListeners[i][0].removeEventListener(_clipboardListeners[i][1], _clipboardListeners[i][2], NO);

    _clipboardListeners = nil;
}

- (void)windowMaySendKeyEvent:(CPEvent)anEvent
{
    // Reset our opinions.
    currentEventIsNativePasteEvent          = NO;
    currentEventIsNativeCopyOrCutEvent      = NO;
    currentEventShouldBeSuppressed          = NO;
    currentEventShouldDefinitelyNotBubble   = NO;
    currentEventShouldDefinitelyBubble      = NO;

    if (!anEvent)
        return;

    if ([anEvent type] !== CPKeyDown)
    {
        // Reset these flags on key up.
        _ignoreNativePastePreparation = NO;
        _ignoreNativeCopyOrCutEvent = NO;
        return;
    }

    // Discard a Command-V event for which the browser never sent a paste event.
    WaitingPasteKeyEvent = nil;

    var modifierFlags = [anEvent modifierFlags];

    if (!(modifierFlags & (CPControlKeyMask | CPCommandKeyMask)))
        return;

    var aDOMEvent = anEvent._DOMEvent,
        characters = [anEvent characters],
        mayRequireDOMPasteboardElement = [self _mayRequireDOMPasteboardElementHack:aDOMEvent flags:modifierFlags];

    /*
        Text that the application copied itself can be pasted without the browser's paste event. The key event is then not
        passed on to the browser.

        FIXME: In Safari, the first Command-V pastes a copied word with its attributes, but later ones can insert it as
        plain text. The cause is unknown.
    */
    if (isEventOfTextView(aDOMEvent) && [CPPlatformPasteboard _isPasteKeyEvent:anEvent])
    {
        if ([CPPlatformPasteboard _canPasteWithoutPasteEvent])
        {
            currentEventShouldDefinitelyNotBubble = YES;

            return;
        }

        // The browser handles the key first. The application receives it when the browser's paste event arrives.
        [_CPNativeInputManager moveInsertionPointToElement];

        WaitingPasteKeyEvent = anEvent;
        currentEventShouldBeSuppressed = YES;
        currentEventShouldDefinitelyBubble = YES;

        return;
    }

    if (characters === "v" && mayRequireDOMPasteboardElement)
    {
        if (supportsNativeCopyAndPaste && hasBugWhichPreventsNonEditablePaste && hasBugWhichPreventsNonEditablePasteRedirect && !hasEditableTarget(aDOMEvent))
        {
            // You can't paste from the system clipboard into a non-editable area in Safari, neither using native
            // copy and paste nor our _DOMPasteboardElement hack. We will paste from the Cappuccino pasteboard only
            // and allow Safari to "beep" to indicate something went wrong.

            // The key down will not result in a paste event being sent by Safari, so it's not a paste event.
            currentEventIsNativePasteEvent = NO;
            // Yes to get the beep.
            currentEventShouldDefinitelyBubble = YES;
        }
        else if (!(supportsNativeCopyAndPaste || hasBugWhichPreventsNonEditablePaste) && !_ignoreNativePastePreparation)
        {
            // We don't support native copy and paste so we must focus the _DOMPasteboardElement to receive the
            // paste content. This needs to be done at keyDown time (or in the case of modern Safari, before the keyDown,
            // which unfortunately isn't possible. See above.)
            _DOMPasteboardElement.focus();
            _DOMPasteboardElement.select();
            _DOMPasteboardElement.value = "";
            _DOMWindow.setNativeTimeout(function () { [self _checkDOMPasteboardElement]; }, 0);

            currentEventIsNativePasteEvent = YES;
        }
        else if (supportsNativeCopyAndPaste)
            currentEventIsNativePasteEvent = YES;

        if (currentEventIsNativePasteEvent)
        {
            // We need the event to propagate or nothing will be pasted.
            currentEventShouldDefinitelyBubble = YES;

            // And we don't send the keydown because either our native paste envent handler will send it,
            // or the _checkDOMPasteboardElement check will.
            currentEventShouldBeSuppressed = YES;
        }
    }
    else if ((characters == "c" || characters == "x") && mayRequireDOMPasteboardElement)
    {
        currentEventIsNativeCopyOrCutEvent = YES;

        // If _ignoreNativeCopyOrCutEvent, we already handled the copy/cut in beforeCopyEvent:.
        // If supportsNativeCopyAndPaste, we will be handling it in the nativebeforeCopyEvent: handler.
        // In both of those cases we don't want to send the event on keydown too, or we'll get 2X copy/cut operations.
        if (supportsNativeCopyAndPaste || _ignoreNativeCopyOrCutEvent)
            currentEventShouldBeSuppressed = YES;
    }

    if (CPFeatureIsCompatible(CPBackspaceTriggersPageBack) && characters === CPDeleteCharacter && !hasEditableTarget(aDOMEvent))
        currentEventShouldBeSuppressed = YES;

    if (!currentEventShouldBeSuppressed)
    {
        if (characters === "v")
            anEvent._suppressCappuccinoPaste = YES;
        else if (characters === "x")
            anEvent._suppressCappuccinoCut = YES;
    }
}

- (BOOL)windowShouldSuppressKeyEvent
{
    return currentEventShouldBeSuppressed;
}

- (void)windowDidSendKeyEvent:(CPEvent)anEvent
{
    // Now that the copy event has been sent through the Cappuccino event stack, we can load any Cappuccino
    // pasteboard string into our DOMPasteboardElement hack, if necessary.
    if (!supportsNativeCopyAndPaste && currentEventIsNativeCopyOrCutEvent)
        [self _primeDOMPasteboardElement];
}

- (BOOL)windowShouldStopPropagation
{
    return currentEventShouldDefinitelyNotBubble;
}

- (BOOL)windowShouldNotStopPropagation
{
    return currentEventShouldDefinitelyBubble;
}

/* @ignore
    Returns a key event that stands for a clipboard event of the browser.

    2026-12-26: Problem: a clipboard event raised an exception if the application had not received any event before it.
    This can happen with a command in the browser's own menu. Cause: the location was taken from the current event, and
    there was none.
*/
- (CPEvent)_fakeClipboardEvent:(DOMEvent)aDOMEvent type:(CPString)aType
{
    var keyCode = aType === "x" ? CPKeyCodes.X : (aType === "c" ? CPKeyCodes.C : CPKeyCodes.V),
        characters = aType,
        timestamp = [CPEvent currentTimestamp],  // fake event, might as well use current timestamp
        windowNumber = [[CPApp keyWindow] windowNumber],
        modifierFlags = CPPlatformActionKeyMask,
        location = [[CPApp currentEvent] locationInWindow] || CGPointMakeZero(),
        anEvent = [CPEvent keyEventWithType:CPKeyDown location:location modifierFlags:modifierFlags
                                  timestamp:timestamp windowNumber:windowNumber context:nil
                                 characters:characters charactersIgnoringModifiers:characters isARepeat:NO keyCode:keyCode isActionKey:YES];

    anEvent._data1 = @{ "simulated": YES };
    anEvent._DOMEvent = aDOMEvent;

    return anEvent;
}

- (void)beforeCopyEvent:(DOMEvent)aDOMEvent
{
    if ([self _mayRequireDOMPasteboardElementHack:aDOMEvent flags:CPPlatformActionKeyMask] && !_ignoreNativeCopyOrCutEvent)
    {
        // we have to send out a fake copy or cut event so that we can force the copy/cut mechanisms to take place
        var anEvent = [self _fakeClipboardEvent:aDOMEvent type:(aDOMEvent.type === "beforecut" ? "x" : "c")];

        [CPApp sendEvent:anEvent];

        // Once we've sent it, we can load the copy information into the pasteboard hack.
        [self _primeDOMPasteboardElement];

        //then we have to IGNORE the real keyboard event to prevent a double copy
        //safari also sends the beforecopy event twice, so we additionally check here and prevent two events
        _ignoreNativeCopyOrCutEvent = YES;
    }

    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
}

- (BOOL)beforePasteEvent:(DOMEvent)aDOMEvent
{
    // Set up to capture the paste in a temporary input field. We'll send the event after capture.
    if ([self _mayRequireDOMPasteboardElementHack:aDOMEvent flags:CPPlatformActionKeyMask])
    {
        _DOMPasteboardElement.focus();
        _DOMPasteboardElement.select();
        _DOMPasteboardElement.value = "";

        _ignoreNativePastePreparation = YES;
    }

    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
}

/*
Return true if the event may be a copy and paste event, but the target is not an input or text area.
*/
- (BOOL)_mayRequireDOMPasteboardElementHack:(DOMEvent)aDOMEvent flags:(unsigned)modifierFlags
{
    return !hasEditableTarget(aDOMEvent) && (modifierFlags & CPPlatformActionKeyMask);
}

- (void)_primeDOMPasteboardElement
{
    var pasteboard = [CPPasteboard generalPasteboard],
        types = [pasteboard types];

    if (types.length)
    {
        if ([types indexOfObjectIdenticalTo:CPStringPboardType] !== CPNotFound)
            _DOMPasteboardElement.value = [pasteboard stringForType:CPStringPboardType];
        else
            _DOMPasteboardElement.value = [pasteboard _generateStateUID];

        _DOMPasteboardElement.focus();
        _DOMPasteboardElement.select();

        window.setNativeTimeout(function() { [self _clearDOMPasteboardElement]; }, 0);
    }
}

- (void)_checkDOMPasteboardElement
{
    if (supportsNativeCopyAndPaste)
    {
        [self _clearDOMPasteboardElement];
        return;
    }

    var value = _DOMPasteboardElement.value;

    [self _clearDOMPasteboardElement];

    [CPPlatformPasteboard _handlePasteEvent:nil string:value RTF:nil usingFunction:function()
    {
        [CPApp sendEvent:[self _fakeClipboardEvent:nil type:@"v"]];
    }];
}

- (void)_clearDOMPasteboardElement
{
    _DOMPasteboardElement.value = "";
    _DOMPasteboardElement.blur();
}

- (BOOL)nativeBeforeClipboardEvent:(DOMEvent)aDOMEvent
{
    // Our job here is to return "false" if the given clipboard operation should be enabled even in a situation where
    // the browser might normally grey the option out.

    // Allow these fields to do their own thing.
    if (hasEditableTarget(aDOMEvent))
        return true;

    var returnValue = YES;

    switch (aDOMEvent.type)
    {
        case "beforecopy":
            returnValue = !([CPApp targetForAction:@selector(copy:)]);
            break;
        case "beforecut":
            returnValue = !([CPApp targetForAction:@selector(cut:)]);
            break;
        case "beforepaste":
            returnValue = !([CPApp targetForAction:@selector(paste:)]);
            break;
    }

    if (!returnValue)
        _CPDOMEventStop(aDOMEvent, self);

    return returnValue;
}

- (BOOL)nativePasteEvent:(DOMEvent)aDOMEvent
{
    // This shouldn't happen.
    if (!supportsNativeCopyAndPaste)
        return;

    var value,
        RTF = nil;

    if (aDOMEvent.clipboardData && aDOMEvent.clipboardData.setData)
    {
        value = aDOMEvent.clipboardData.getData('text/plain');
        RTF = aDOMEvent.clipboardData.getData('text/rtf');
    }
    else
        value = _DOMWindow.clipboardData.getData("Text");

    var anEvent = [self _fakeClipboardEvent:aDOMEvent type:"v"],
        platformWindow = [[anEvent window] platformWindow];

    anEvent._suppressCappuccinoPaste = YES;

    // By default we'll stop the native handling of the event since we're handling it ourselves. However, we need to
    // stop it before we send the event so that the event can overrule our choice. CPTextField for instance wants the
    // default handling when focused (which is to insert into the field).
    [platformWindow _propagateCurrentDOMEvent:NO];

    [CPPlatformPasteboard _handlePasteEvent:aDOMEvent string:value RTF:RTF usingFunction:function()
    {
        [CPApp sendEvent:anEvent];
    }];

    if (![platformWindow _willPropagateCurrentDOMEvent])
        _CPDOMEventStop(aDOMEvent, self);

    return false;
}

- (BOOL)nativeCopyOrCutEvent:(DOMEvent)aDOMEvent
{
    // This shouldn't happen.
    if (!supportsNativeCopyAndPaste)
        return;

    var anEvent = [self _fakeClipboardEvent:aDOMEvent type:(aDOMEvent.type.indexOf("cut") != CPNotFound ? "x" : "c")],
        platformWindow = [[anEvent window] platformWindow];

    anEvent._suppressCappuccinoCut = YES;

    [platformWindow _propagateCurrentDOMEvent:NO];

    // Let the app react through copy: and cut: actions.
    [CPApp sendEvent:anEvent];
    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];

    // If StopDOMEventPropagation was set to NO, we don't try to write to the system clipboard. The control that did this
    // wants to use the default copy/cut functionality.
    if (![platformWindow _willPropagateCurrentDOMEvent])
    {
        // Now the app should have written whatever it wants to have copied to the Cappuccino clipboard. So now we need
        // to write it to the system board.
        _CPDOMEventStop(aDOMEvent, self);

        var pasteboard = [CPPasteboard generalPasteboard];

        if ([[pasteboard types] containsObject:CPStringPboardType])
        {
            var stringValue = [pasteboard stringForType:CPStringPboardType];

            if (aDOMEvent.clipboardData && aDOMEvent.clipboardData.setData)
                aDOMEvent.clipboardData.setData('text/plain', stringValue);
            else
                _DOMWindow.clipboardData.setData('Text', stringValue);

            [CPPlatformPasteboard _didCopyToSystemClipboard];
        }
    }

    return ![platformWindow _willPropagateCurrentDOMEvent];
}

@end

