/*
 *  _CPTextInputAdapterTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-29.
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

@import "_CPTextInputAdapterTestCase.j"

@implementation _CPTextInputAdapterTest : _CPTextInputAdapterTestCase

// MARK: - Windows

- (void)testAnAttachedWindowReportsItsKeyboardFocus
{
    var focusedBrowserWindow = new _CPTextInputAdapterTestBrowserWindow(),
        otherBrowserWindow = new _CPTextInputAdapterTestBrowserWindow();

    otherBrowserWindow.document.isFocused = false;
    adapter.attachWindow(@"B", focusedBrowserWindow);
    adapter.attachWindow(@"C", otherBrowserWindow);

    [self assert:1 equals:events.length];
    [self assert:@"KeyboardRegained" equals:events[0].name];
    [self assert:@"B" equals:events[0].window];
}

- (void)testADetachedWindowRaisesNoEvents
{
    var element = [self element];

    adapter.detachWindow(platformWindow);
    [self assertEvents:[{ name: @"KeyboardLost" }]];

    [self dispatch:@"mousedown" to:page with:{}];
    [self dispatch:@"focus" to:browserWindow with:{}];
    [self dispatch:@"input" to:element with:{ inputType: @"insertText" }];

    [self assertEvents:[]];
    [self assert:0 equals:page.body.childNodes.length];
}

- (void)testAnEffectOnAnUnknownWindowFails
{
    [self assertThrows:function() { [self perform:@"TakeFocus" with:{ window: @"B" }]; }];
}

- (void)testEventsNotCausedByTheUserAreIgnored
{
    [self dispatch:@"mousedown" to:page with:{ isTrusted: false }];

    [self assertEvents:[]];
}

// MARK: - Keyboard focus

- (void)testAWindowReportsChangesOfItsKeyboardFocus
{
    [self dispatch:@"blur" to:browserWindow with:{}];
    [self dispatch:@"focus" to:browserWindow with:{}];
    [self dispatch:@"pagehide" to:browserWindow with:{}];

    [self assertEvents:[{ name: @"KeyboardLost" }, { name: @"KeyboardRegained" }, { name: @"KeyboardLost" }]];
}

- (void)testAHiddenPageLosesKeyboardFocus
{
    [self dispatch:@"visibilitychange" to:page with:{}];
    [self assertEvents:[]];

    page.visibilityState = @"hidden";
    [self dispatch:@"visibilitychange" to:page with:{}];
    [self assertEvents:[{ name: @"KeyboardLost" }]];
}

- (void)testTheElementReceivesTheFocus
{
    [self perform:@"TakeFocus" with:{}];

    [self assert:[self element] same:page.activeElement];

    [self perform:@"ReleaseFocus" with:{}];

    [self assert:page.body same:page.activeElement];
    [self assertEvents:[]];
}

- (void)testARefusedFocusFails
{
    page.refusesFocus = true;

    [self assertThrows:function() { [self perform:@"TakeFocus" with:{}]; }];
}

- (void)testTheElementReportsALostFocus
{
    [self perform:@"TakeFocus" with:{}];
    page.moveFocus(page.body);

    [self assertEvents:[{ name: @"ElementLostFocus" }]];
}

- (void)testAFocusTakenByAnotherElementIsNotReported
{
    [self perform:@"TakeFocus" with:{}];
    page.moveFocus(page.createElement());

    [self assertEvents:[]];
}

/*
    The blur event of the element does not name an <iframe> that receives the
    focus.
*/
- (void)testAFocusTakenByAFrameIsNotReported
{
    page.activeElement = page.createElement();
    [self dispatch:@"blur" to:[self element] with:{ relatedTarget: nil }];

    [self assertEvents:[]];
}

- (void)testAFocusLostTogetherWithTheWindowIsNotReported
{
    [self perform:@"TakeFocus" with:{}];
    page.isFocused = false;
    page.moveFocus(page.body);

    [self assertEvents:[]];
}

- (void)testEndingACompositionReturnsTheFocus
{
    [self perform:@"TakeFocus" with:{}];

    [self element].addEventListener("blur", function()
    {
        [self dispatch:@"compositionend" to:[self element] with:{ data: @"x" }];
    });

    [self perform:@"EndComposition" with:{}];

    [self assert:[self element] same:page.activeElement];
    [self assertEvents:[{ name: @"CompositionEnd", text: @"x" }]];
}

- (void)testEndingACompositionLeavesTheFocusOfAnotherElement
{
    [self perform:@"EndComposition" with:{}];

    [self assert:page.body same:page.activeElement];
}

// MARK: - Pointer

- (void)testAMouseIsReportedWhileAButtonIsPressed
{
    [self dispatch:@"mousemove" to:page with:{ buttons: 0 }];
    [self dispatch:@"mousedown" to:page with:{ buttons: 1 }];
    [self dispatch:@"mousemove" to:page with:{ buttons: 1 }];
    [self dispatch:@"mouseup" to:page with:{ buttons: 0 }];

    [self assertEvents:[{ name: @"PointerPress" }, { name: @"PointerDrag" }, { name: @"PointerRelease" }]];
}

- (void)testATouchWithOneFingerIsReported
{
    [self dispatch:@"touchstart" to:page with:{ touches: [1] }];
    [self dispatch:@"touchmove" to:page with:{ touches: [1] }];
    [self dispatch:@"touchend" to:page with:{ touches: [] }];
    [self dispatch:@"touchcancel" to:page with:{ touches: [] }];

    [self assertEvents:[
        { name: @"PointerPress" },
        { name: @"PointerDrag" },
        { name: @"PointerRelease" },
        { name: @"PointerRelease" }
    ]];
}

- (void)testAGestureWithSeveralFingersIsNotReported
{
    [self dispatch:@"touchstart" to:page with:{ touches: [1, 2] }];
    [self dispatch:@"touchmove" to:page with:{ touches: [1, 2] }];
    [self dispatch:@"touchend" to:page with:{ touches: [1] }];

    [self assertEvents:[]];
}

// MARK: - Decisions

- (void)testADecisionAppliesToItsBrowserEvent
{
    var browserEvent = [self dispatch:@"mousedown" to:page with:{}];

    [self perform:@"AllowDefault" with:{ browserEvent: browserEvent }];
    [self assertFalse:browserEvent.isDefaultPrevented];

    [self perform:@"PreventDefault" with:{ browserEvent: browserEvent }];
    [self assertTrue:browserEvent.isDefaultPrevented];

    [self perform:@"PreventDefault" with:{ browserEvent: nil }];
}

- (void)testARefusalIsReportedByItsType
{
    [self perform:@"ReportRefusal" with:{ type: @"formatBold" }];

    [self assert:[@"formatBold"] equals:refusals];
}

// MARK: - Calls of handleEvents

- (void)testABrowserEventCausesOneCall
{
    [self dispatch:@"mousedown" to:page with:{}];

    [self assert:1 equals:callCount];
}

- (void)testABrowserEventWithoutMeaningCausesNoCall
{
    [self dispatch:@"mousemove" to:page with:{ buttons: 0 }];

    [self assert:0 equals:callCount];
}

- (void)testABrowserEventDuringAnotherOneCausesACallOfItsOwn
{
    eventHandler = function(anEvent)
    {
        if (anEvent.name === "PointerPress")
            [self dispatch:@"blur" to:browserWindow with:{}];
    };

    [self dispatch:@"mousedown" to:page with:{}];

    [self assertEvents:[{ name: @"PointerPress" }, { name: @"KeyboardLost" }]];
    [self assert:2 equals:callCount];
}

@end
