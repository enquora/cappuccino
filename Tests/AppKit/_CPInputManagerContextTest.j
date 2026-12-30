/*
 *  _CPInputManagerContextTest.j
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

@import "_CPInputManagerTestCase.j"

/*
    Names of the browser effects performed if the comparison finds the expected
    marked text in textView. They synchronize the text, selection, and position
    of the hidden element with those of textView.
*/
var Match = [@"RestoreElement", @"PositionElement"];

@implementation _CPInputManagerContextTest : _CPInputManagerTestCase

- (JSObject)session
{
    return [self stateOf:@"InputContext"].session;
}

// MARK: - Current context

- (void)testATextViewHasTheContextOfItsInputContext
{
    [self startWithFirstResponder:textView];

    [self assert:@"ContextActive" equals:[self stateOf:@"InputContext"].name];
    [self assert:[textView inputContext] same:[self session].owner];
    [self assert:platformWindow same:[self session].window];
    [self assert:[textView inputContext] same:[CPTextInputContext currentInputContext]];
}

- (void)testANativeFieldHasANativeContext
{
    var field = [[_CPInputManagerTestNativeField alloc] init];

    [self startWithFirstResponder:field];

    [self assert:@"ContextNative" equals:[self stateOf:@"InputContext"].name];
    [self assert:field same:[self session].owner];
    [self assert:platformWindow same:[self session].window];
    [self assertNull:[CPTextInputContext currentInputContext]];
}

- (void)testAllOtherRespondersHaveNoContext
{
    [self startWithFirstResponder:textView];
    [self makeFirstResponder:[[CPResponder alloc] init]];
    [self assert:@"NoContext" equals:[self stateOf:@"InputContext"].name];

    [self makeFirstResponder:textView];
    [textView setEditable:NO];
    [inputManager updateContext];
    [self assert:@"NoContext" equals:[self stateOf:@"InputContext"].name];

    [textView setEditable:YES];
    [inputManager updateContext];
    [self assert:@"ContextActive" equals:[self stateOf:@"InputContext"].name];

    [application setKeyWindow:nil];
    [inputManager updateContext];
    [self assert:@"NoContext" equals:[self stateOf:@"InputContext"].name];
}

- (void)testTheSessionIsRetainedWhileTheContextIsUnchanged
{
    [self startWithFirstResponder:textView];

    var session = [self session];

    [inputManager updateContext];

    [self assert:session same:[self session]];
    [self assert:[] equals:effects];
}

- (void)testEachChangeOfTheContextCreatesASession
{
    [self startWithFirstResponder:textView];

    var sessions = [[self session]],
        otherWindow = [[_CPInputManagerTestWindow alloc] init];

    [self makeFirstResponder:[[_CPInputManagerTestTextView alloc] init]];
    sessions.push([self session]);

    [self makeFirstResponder:textView];
    sessions.push([self session]);

    [otherWindow setPlatformWindow:[[_CPInputManagerTestPlatformWindow alloc] init]];
    [otherWindow setFirstResponder:textView];
    [application setKeyWindow:otherWindow];
    [inputManager updateContext];
    sessions.push([self session]);

    [self assert:4 equals:new Set(sessions).size];
    [self assert:@"ContextSuspended" equals:[self stateOf:@"InputContext"].name];
}

- (void)testAnEndedContextIsReplacedByANewOne
{
    [self startWithFirstResponder:textView];

    var session = [self session];

    [inputManager endContext];
    [self assert:@"NoContext" equals:[self stateOf:@"InputContext"].name];

    [inputManager updateContext];
    [self assert:@"ContextActive" equals:[self stateOf:@"InputContext"].name];
    [self assert:session notSame:[self session]];
}

- (void)testEndingTheContextUnmarksTheText
{
    [self startWithFirstResponder:textView];
    [self deliver:@"CompositionStart" with:{}];
    [self deliver:@"CompositionText" with:{ text: @"x", selection: CPMakeRange(1, 0) }];
    [self assertTrue:[textView hasMarkedText]];

    [inputManager endContext];

    [self assertFalse:[textView hasMarkedText]];
    [self assert:@"x" equals:[textView string]];
}

- (void)testAContextChangeDuringAnotherReplacesIt
{
    var otherTextView = [[_CPInputManagerTestTextView alloc] init];

    [self startWithFirstResponder:textView];
    [self deliver:@"CompositionStart" with:{}];
    [self deliver:@"CompositionText" with:{ text: @"x", selection: CPMakeRange(1, 0) }];

    var session = [self session];

    [textView setEditHandler:function(aSelector)
    {
        if (aSelector === @selector(unmarkText))
            [self makeFirstResponder:textView];
    }];

    [self makeFirstResponder:otherTextView];

    [self assert:session same:[self session]];
    [self assert:0 equals:[otherTextView readCount]];
}

// MARK: - Activation

- (void)testActivationFollowsTheContextAndTheKeyboard
{
    var otherTextView = [[_CPInputManagerTestTextView alloc] init],
        log = [];

    [[textView inputContext] setName:@"A"];
    [[textView inputContext] setLog:log];
    [[otherTextView inputContext] setName:@"B"];
    [[otherTextView inputContext] setLog:log];

    [self startWithFirstResponder:textView];
    [self assertValue:[[@"activate", @"A", true]] equals:log.splice(0)];

    [self makeFirstResponder:otherTextView];
    [self assertValue:[[@"deactivate", @"A", false], [@"activate", @"B", true]] equals:log.splice(0)];

    [self deliver:@"KeyboardLost" with:{}];
    [self assertValue:[[@"deactivate", @"B", false]] equals:log.splice(0)];
    [self assertNull:[CPTextInputContext currentInputContext]];

    [self deliver:@"KeyboardRegained" with:{}];
    [self assertValue:[[@"activate", @"B", true]] equals:log.splice(0)];

    [inputManager updateContext];
    [self assertValue:[] equals:log];
}

// MARK: - Changes of the text

- (void)testChangesAreReportedOnceAtTheEndOfThePass
{
    [self startWithFirstResponder:textView];

    [[textView inputContext] invalidateCharacterCoordinates];
    [[textView inputContext] invalidateCharacterCoordinates];
    [self assert:[] equals:effects];

    [self endRunLoopPass];
    [self assert:Match equals:[self effectNames]];

    [self endRunLoopPass];
    [self assert:Match equals:[self effectNames]];
}

- (void)testAChangeDuringLayoutIsReportedAtTheEndOfTheSamePass
{
    [self startWithFirstResponder:textView];

    [[CPRunLoop currentRunLoop] performBlock:function() { [[textView inputContext] invalidateCharacterCoordinates]; }
                                    argument:nil
                                       order:0
                                       modes:[CPDefaultRunLoopMode]];

    [self endRunLoopPass];
    [self assert:Match equals:[self effectNames]];
}

/*
    textView reports the insertion as a change. The comparison sent after the
    insertion already reads that change, so the end of the pass adds no second
    comparison.
*/
- (void)testATypedCharacterCausesOneComparison
{
    [textView setEditHandler:function() { [[textView inputContext] invalidateCharacterCoordinates]; }];
    [self interpretEventsInTextView:textView];
    [self startWithFirstResponder:textView];

    var readCount = [textView readCount];

    [self deliver:@"KeyPress" forEvent:[self keyEventWithCharacters:@"a" modifierFlags:0] with:{}];
    [self deliver:@"Text" with:{ text: @"a" }];
    [self endRunLoopPass];

    [self assert:@"a" equals:[textView string]];
    [self assert:[@"AllowDefault", @"PreventDefault"].concat(Match) equals:[self effectNames]];
    [self assert:readCount + 1 equals:[textView readCount]];
}

- (void)testAChangeRemainsPendingDuringAMessage
{
    [self startWithFirstResponder:textView];

    [application setEventHandler:function()
    {
        [[textView inputContext] invalidateCharacterCoordinates];
        [self endRunLoopPass];
        [self assert:[] equals:effects];
    }];

    [self deliver:@"PointerPress" forEvent:[self mouseEvent] with:{}];
    [self assert:[@"PreventDefault"] equals:[self effectNames]];

    [self endRunLoopPass];
    [self assert:[@"PreventDefault"].concat(Match) equals:[self effectNames]];
}

- (void)testChangesOfOtherTextViewsAreIgnored
{
    [self startWithFirstResponder:textView];

    [[[[_CPInputManagerTestTextView alloc] init] inputContext] invalidateCharacterCoordinates];
    [self endRunLoopPass];

    [self assert:[] equals:effects];
}

- (void)testDiscardedMarkedTextEndsTheComposition
{
    [self startWithFirstResponder:textView];
    [self deliver:@"CompositionStart" with:{}];
    [self deliver:@"CompositionText" with:{ text: @"x", selection: CPMakeRange(1, 0) }];
    effects = [];

    [[[[_CPInputManagerTestTextView alloc] init] inputContext] discardMarkedText];
    [self assert:@"Composing" equals:[self stateOf:@"Composition"].name];

    [textView unmarkText];
    [[textView inputContext] discardMarkedText];

    [self assert:@"None" equals:[self stateOf:@"Composition"].name];
    [self assert:[@"EndComposition"].concat(Match) equals:[self effectNames]];
}

// MARK: - Errors

- (void)testAnErrorOfTheTextViewIsThrownAfterCleanup
{
    [self startWithFirstResponder:textView];
    [textView setEditHandler:function() { throw new Error("simulated failure"); }];

    [self assertThrows:function() { [self deliver:@"Text" with:{ text: @"a" }]; }];

    [self assert:@"ContextActive" equals:[self stateOf:@"InputContext"].name];
    [self assert:[@"PreventDefault"].concat(Match) equals:[self effectNames]];
}

- (void)testAnErrorDoesNotPreventTheRemainingEvents
{
    [self startWithFirstResponder:textView];
    [textView setEditHandler:function() { throw new Error("simulated failure"); }];

    var events = [
        _CPInputManagerEventForTest(@"Text", { window: platformWindow, text: @"a" }),
        _CPInputManagerEventForTest(@"KeyboardLost", { window: platformWindow })
    ];

    [self assertThrows:function() { [inputManager handleEvents:events]; }];

    [self assert:@"ContextSuspended" equals:[self stateOf:@"InputContext"].name];
}

- (void)testTheFirstErrorIsThrownAndTheOthersAreLogged
{
    var failureCount = 0,
        thrownMessage = nil,
        loggedMessages = [],
        logError = CPLog.error;

    [self startWithFirstResponder:textView];
    [textView setEditHandler:function()
    {
        failureCount++;
        throw new Error("failure " + failureCount);
    }];

    CPLog.error = function(aMessage) { loggedMessages.push(aMessage); };

    try
    {
        [inputManager handleEvents:[
            _CPInputManagerEventForTest(@"Text", { window: platformWindow, text: @"a" }),
            _CPInputManagerEventForTest(@"Text", { window: platformWindow, text: @"b" }),
            _CPInputManagerEventForTest(@"Text", { window: platformWindow, text: @"c" })
        ]];
    }
    catch (anError)
    {
        thrownMessage = anError.message;
    }
    finally
    {
        CPLog.error = logError;
    }

    [self assert:@"failure 1" equals:thrownMessage];
    [self assert:[@"_CPInputManager: Error: failure 2", @"_CPInputManager: Error: failure 3"] equals:loggedMessages];
}

@end
