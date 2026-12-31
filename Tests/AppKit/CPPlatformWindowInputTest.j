/*
 *  CPPlatformWindowInputTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-30.
 *  Copyright David Richardson 2026.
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

@import <AppKit/AppKit.j>

@import "_CPTextInputAdapterTestObjects.j"

@class CPPlatformWindowInputTestApplication

@global CPApp
@global _CPRunModalLoop

@implementation CPPlatformWindowInputTest : OJTestCase
{
    CPPlatformWindowInputTestApplication    application;
    CPPlatformWindow                        platformWindow;
    JSObject                                adapter;
    JSObject                                browserWindow;
    JSObject                                page;

    JSObject                                passObserver;
    int                                     passCount;
}

- (void)setUp
{
    application = [[CPPlatformWindowInputTestApplication alloc] init];
    [application setSentEvents:[]];

    browserWindow = new _CPTextInputAdapterTestBrowserWindow();
    page = browserWindow.document;

    platformWindow = [[CPPlatformWindow alloc] _init];
    platformWindow._DOMWindow = browserWindow;
    platformWindow._DOMBodyElement = page.body;

    adapter = [CPPlatformWindow _newTextInputAdapter];
    [_CPInputManager setSharedInputManager:[[_CPInputManager alloc] initWithApplication:application adapter:adapter]];

    passCount = 0;
    passObserver = CFRunLoopObserverCreate(1 << 5, true, 0, function() { passCount++; }, 0);
    CFRunLoopAddObserver([CPRunLoop mainRunLoop], passObserver);

    adapter.attachWindow(platformWindow, browserWindow);
}

- (void)tearDown
{
    CFRunLoopRemoveObserver([CPRunLoop mainRunLoop], passObserver);
    [_CPInputManager setSharedInputManager:nil];
}

// MARK: - Execution

- (JSObject)dispatch:(CPString)aType with:(JSObject)someProperties
{
    return page.dispatchEvent([self browserEventWithType:aType properties:someProperties]);
}

- (JSObject)browserEventWithType:(CPString)aType properties:(JSObject)someProperties
{
    var properties = { target: page.body, button: 0, buttons: 1, clientX: 0, clientY: 0 };

    return new _CPTextInputAdapterTestEvent(aType, Object.assign(properties, someProperties));
}

- (JSObject)pressKey
{
    return [self dispatch:@"keydown" with:{ key: @"a", code: @"KeyA", keyCode: 65 }];
}

- (CPArray)takeTypes
{
    var events = [application sentEvents];

    [application setSentEvents:[]];

    return events.map(function(anEvent) { return [anEvent type]; });
}

- (CPEvent)lastEvent
{
    return [[application sentEvents] lastObject];
}

// MARK: - Run loop

- (void)testEachBrowserEventCausesOnePass
{
    var passCountDuringEvent;

    [application setEventHandler:function() { passCountDuringEvent = passCount; }];

    [self pressKey];
    [self assert:0 equals:passCountDuringEvent];
    [self assert:1 equals:passCount];

    [self dispatch:@"mousedown" with:{}];
    [self assert:1 equals:passCountDuringEvent];
    [self assert:2 equals:passCount];
}

- (void)testAPassFollowsAnError
{
    [application setEventHandler:function() { throw new Error("test"); }];

    [self assertThrows:function() { [self pressKey]; }];
    [self assert:1 equals:passCount];
}

- (void)testAnEventDuringAnotherCausesNoPass
{
    [application setEventHandler:function()
    {
        [application setEventHandler:nil];
        [self dispatch:@"mousedown" with:{}];
        [self assert:0 equals:passCount];
    }];

    [self pressKey];

    [self assert:[CPKeyDown, CPLeftMouseDown] equals:[self takeTypes]];
    [self assert:1 equals:passCount];
}

- (void)testAnEffectCausesNoPass
{
    var element = page.body.firstChild.firstChild,
        didEndComposition = NO;

    element.focus();
    element.addEventListener("blur", function()
    {
        didEndComposition = YES;
        element.dispatchEvent(new _CPTextInputAdapterTestEvent("compositionend", { data: @"" }));
    });

    adapter.performBrowserEffect({ name: "EndComposition", window: platformWindow });

    [self assertTrue:didEndComposition];
    [self assert:0 equals:passCount];
}

- (void)testAttachingAndDetachingAWindowCauseNoPass
{
    [self assert:0 equals:passCount];

    adapter.detachWindow(platformWindow);
    [self assert:0 equals:passCount];
}

- (void)testThereIsNoAdapterWithoutADOM
{
    [self assertNull:[CPPlatformWindow _textInputAdapter]];
}

- (void)testARefusalIsLogged
{
    var warnings = [],
        logger = function(aMessage) { warnings.push(aMessage); };

    CPLogRegisterSingle(logger, "warn");

    try
    {
        adapter.performBrowserEffect({ name: "ReportRefusal", type: @"insertFromDrop" });
    }
    finally
    {
        CPLogUnregister(logger);
    }

    [self assert:1 equals:warnings.length];
    [self assertTrue:warnings[0].indexOf("insertFromDrop") !== -1];
}

// MARK: - Mouse

- (void)testAPressADragAndAReleaseReachTheApplication
{
    var press = [self dispatch:@"mousedown" with:{ clientX: 10, clientY: 20 }];

    [self assert:1 equals:[[self lastEvent] clickCount]];

    var drag = [self dispatch:@"mousemove" with:{ clientX: 13, clientY: 24 }];

    [self assert:@"{13, 24}" equals:CPStringFromPoint([[self lastEvent] locationInWindow])];
    [self assert:3 equals:[[self lastEvent] deltaX]];
    [self assert:4 equals:[[self lastEvent] deltaY]];

    var release = [self dispatch:@"mouseup" with:{ clientX: 13, clientY: 24, buttons: 0 }];

    [self assert:[CPLeftMouseDown, CPLeftMouseDragged, CPLeftMouseUp] equals:[self takeTypes]];
    [self assertTrue:press.isDefaultPrevented && drag.isDefaultPrevented && release.isDefaultPrevented];
}

- (void)testTheSecondaryButton
{
    [self dispatch:@"mousedown" with:{ button: 2, buttons: 2 }];
    [self dispatch:@"mousemove" with:{ button: 0, buttons: 2 }];
    [self dispatch:@"mouseup" with:{ button: 2, buttons: 0 }];

    [self assert:[CPRightMouseDown, CPRightMouseDragged, CPRightMouseUp] equals:[self takeTypes]];
}

- (void)testAMovementWithoutAPressedButtonBypassesTheInputManager
{
    [platformWindow _mouseMoveEvent:[self browserEventWithType:@"mousemove" properties:{ buttons: 0 }]];

    [self assert:[CPMouseMoved] equals:[self takeTypes]];
    [self assert:1 equals:passCount];

    [platformWindow _mouseMoveEvent:[self browserEventWithType:@"mousemove" properties:{ buttons: 1 }]];

    [self assert:[] equals:[self takeTypes] message:@"received through the adapter"];
    [self assert:1 equals:passCount];
}

- (void)testClicksInQuickSuccessionAreCounted
{
    [1, 2, 3].forEach(function(aCount)
    {
        [self dispatch:@"mousedown" with:{ clientX: 10 }];
        [self assert:aCount equals:[[self lastEvent] clickCount]];

        [self dispatch:@"mouseup" with:{ clientX: 10 }];
        [self assert:aCount equals:[[self lastEvent] clickCount]];
    });

    [self dispatch:@"mousedown" with:{ clientX: 100 }];
    [self assert:1 equals:[[self lastEvent] clickCount] message:@"at a different location"];
}

- (void)testClicksOnAnInputElementAndBesideItAreCountedTogether
{
    var element = page.createElement();

    element.tagName = @"INPUT";

    [element, page.body, element].forEach(function(aTarget, anIndex)
    {
        [self dispatch:@"mousedown" with:{ target: aTarget }];
        [self assert:anIndex + 1 equals:[[self lastEvent] clickCount]];
        [self dispatch:@"mouseup" with:{ target: aTarget }];
    });
}

- (void)testAnotherButtonIsIgnoredWhileAButtonIsPressed
{
    [1, 2].forEach(function(aButton)
    {
        [self dispatch:@"mousedown" with:{}];
        [self dispatch:@"mousedown" with:{ button: aButton }];
        [self dispatch:@"mousemove" with:{}];
        [self dispatch:@"mouseup" with:{ button: aButton }];
        [self dispatch:@"mousemove" with:{}];
        [self dispatch:@"mouseup" with:{}];

        [self assert:[CPLeftMouseDown, CPLeftMouseDragged, CPLeftMouseDragged, CPLeftMouseUp]
              equals:[self takeTypes]
             message:@"button " + aButton];
    });
}

- (void)testAReleaseWithoutAPressIsNotSent
{
    var release = [self dispatch:@"mouseup" with:{}];

    [self assert:[] equals:[self takeTypes]];
    [self assertFalse:release.isDefaultPrevented];
}

- (void)testTheWindowOfThePressReceivesAllEventsUntilTheRelease
{
    var makeWindow = function()
        {
            return [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 100.0, 100.0)
                                               styleMask:CPTitledWindowMask];
        },
        firstWindow = makeWindow(),
        secondWindow = makeWindow();

    platformWindow._only = firstWindow;
    [self dispatch:@"mousedown" with:{}];

    platformWindow._only = secondWindow;
    [self dispatch:@"mousemove" with:{}];
    [self dispatch:@"mouseup" with:{}];
    [self dispatch:@"mousedown" with:{}];

    var windows = [application sentEvents].map(function(anEvent) { return [anEvent window]; });

    [self assertTrue:windows[0] === firstWindow && windows[1] === firstWindow && windows[2] === firstWindow];
    [self assert:secondWindow same:windows[3]];
}

- (void)testTheContextMenuOfTheBrowserIsPreventedUnlessAViewPermitsIt
{
    var contextMenuIsPrevented = function()
        {
            var event = [self browserEventWithType:@"contextmenu" properties:{ button: 2 }];

            [platformWindow contextMenuEvent:event];

            return event.isDefaultPrevented;
        };

    [self dispatch:@"mousedown" with:{ button: 2 }];
    [self assertTrue:contextMenuIsPrevented()];

    [platformWindow _propagateContextMenuDOMEvent:YES];
    [self assertFalse:contextMenuIsPrevented()];

    [self dispatch:@"mouseup" with:{ button: 2 }];
    [self dispatch:@"mousedown" with:{ button: 2 }];
    [self assertTrue:contextMenuIsPrevented() message:@"the permission applies to one press"];
}

// MARK: - Elements with native text input

- (void)testEventsOfAnInputElementAreSentAndLeftToTheBrowser
{
    [@"INPUT", @"TEXTAREA"].forEach(function(aTagName)
    {
        var element = page.createElement();

        element.tagName = aTagName;

        var press = [self dispatch:@"mousedown" with:{ target: element }],
            drag = [self dispatch:@"mousemove" with:{ target: element }],
            dragOutside = [self dispatch:@"mousemove" with:{}],
            releaseOutside = [self dispatch:@"mouseup" with:{}];

        [self assert:[CPLeftMouseDown, CPLeftMouseDragged, CPLeftMouseDragged, CPLeftMouseUp]
              equals:[self takeTypes]
             message:aTagName];

        [press, drag, dragOutside, releaseOutside].forEach(function(anEvent, anIndex)
        {
            [self assertFalse:anEvent.isDefaultPrevented message:aTagName + " " + anIndex];
        });

        press = [self dispatch:@"mousedown" with:{}];
        [self dispatch:@"mouseup" with:{}];
        [self assertTrue:press.isDefaultPrevented message:@"after " + aTagName];
        [self takeTypes];
    });
}

- (void)testAViewCanRevokeADragLeftToTheBrowser
{
    var element = page.createElement();

    element.tagName = @"INPUT";

    [self dispatch:@"mousedown" with:{ target: element }];
    [application setEventHandler:function() { [platformWindow _propagateCurrentDOMEvent:NO]; }];

    var drag = [self dispatch:@"mousemove" with:{ target: element }];

    [application setEventHandler:nil];

    var nextDrag = [self dispatch:@"mousemove" with:{ target: element }];

    [self dispatch:@"mouseup" with:{ target: element }];
    [self assertTrue:drag.isDefaultPrevented];
    [self assertFalse:nextDrag.isDefaultPrevented message:@"the decision applies to one event"];
}

// MARK: - Touch

- (void)testATouchWithOneFingerIsSentAsTheLeftMouseButton
{
    var touch = { clientX: 10, clientY: 20 },
        events = [
            { type: @"touchstart", touches: [touch], changedTouches: [touch] },
            { type: @"touchmove", touches: [touch], changedTouches: [touch] },
            { type: @"touchend", touches: [], changedTouches: [touch] },
            { type: @"touchstart", touches: [touch], changedTouches: [touch] },
            { type: @"touchcancel", touches: [], changedTouches: [touch] }
        ];

    page.body.scrollTop = 5;

    events.forEach(function(aTouchEvent)
    {
        var browserEvent = [self dispatch:aTouchEvent.type with:aTouchEvent];

        [self assertTrue:browserEvent.isDefaultPrevented message:aTouchEvent.type];
        [self assert:@"{10, 25}"
              equals:CPStringFromPoint([[self lastEvent] locationInWindow])
             message:aTouchEvent.type];
    });

    [self assert:[CPLeftMouseDown, CPLeftMouseDragged, CPLeftMouseUp, CPLeftMouseDown, CPLeftMouseUp]
          equals:[self takeTypes]];
}

// MARK: - Native drag and drop

- (void)testAPressStartsANativeDrag
{
    var element = page.createElement(),
        platformClass = objj_getMetaClass("CPPlatform"),
        previousImplementation = class_replaceMethod(platformClass, @selector(supportsDragAndDrop), function()
        {
            return YES;
        });

    element.tagName = @"INPUT";

    try
    {
        var press = [self dispatch:@"mousedown" with:{}];

        [self assertFalse:press.isDefaultPrevented];
        [self assert:@"true" equals:page.body.attributes.draggable];

        [CPDragServer sharedDragServer]._isDragging = YES;
        [self dispatch:@"mousemove" with:{}];
        [self assert:[CPLeftMouseDown] equals:[self takeTypes]];

        [CPDragServer sharedDragServer]._isDragging = NO;
        [self dispatch:@"mouseup" with:{}];
        [self assert:[CPLeftMouseUp] equals:[self takeTypes]];

        [application setEventHandler:function() { [platformWindow _propagateCurrentDOMEvent:NO]; }];
        press = [self dispatch:@"mousedown" with:{}];
        [self assertTrue:press.isDefaultPrevented message:@"a view revokes the decision"];
        [self dispatch:@"mouseup" with:{}];

        [self dispatch:@"mousedown" with:{ target: element }];
        [self assert:@"false" equals:page.body.attributes.draggable];
    }
    finally
    {
        [CPDragServer sharedDragServer]._isDragging = NO;
        class_replaceMethod(platformClass, @selector(supportsDragAndDrop), previousImplementation);
    }
}

// MARK: - Event guard

- (void)testTheEventGuardIsShownWhileAViewTracksTheMouse
{
    var eventGuard = page.createElement();

    platformWindow._DOMEventGuard = eventGuard;

    [application setCallback:_CPRunModalLoop forNextEventMatchingMask:CPAnyEventMask
                   untilDate:nil inMode:nil dequeue:YES];
    [self dispatch:@"mousedown" with:{}];
    [self assert:@"none" equals:eventGuard.style.display message:@"a modal window does not track the mouse"];

    [application setCallback:function() { } forNextEventMatchingMask:CPLeftMouseDraggedMask | CPLeftMouseUpMask
                   untilDate:nil inMode:nil dequeue:YES];
    [self dispatch:@"mousemove" with:{}];
    [self assert:@"" equals:eventGuard.style.display];

    application._eventListeners = [];
    [self dispatch:@"mouseup" with:{}];
    [self assert:@"none" equals:eventGuard.style.display];
}

@end

@implementation CPPlatformWindowInputTestApplication : CPApplication
{
    CPArray     sentEvents      @accessors;
    Function    eventHandler    @accessors;     // function(event); called by sendEvent:
}

- (void)sendEvent:(CPEvent)anEvent
{
    sentEvents.push(anEvent);

    if (eventHandler)
        eventHandler(anEvent);
}

@end
