/*
 *  _CPInputManagerStatechartTest.j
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

@import <Foundation/Foundation.j>

@import "_CPInputManagerStatechartFixture.j"
@import "_CPInputManagerStatechartTestCase.j"

/*
    Recurring effect sequences.
*/
var Nothing = [],
    Refusal = [@"ReportRefusal", @"PreventDefault"],
    Match = [@"Comparison", @"RestoreElement", @"PositionElement"],
    MatchWhileComposing = [@"Comparison", @"PositionElement"],
    Activation = [@"TakeFocus"].concat(Match),
    EndOfComposition = [@"EndComposition", @"UnmarkText", @"Query", @"RestoreElement", @"PositionElement"];

/*
    Tests the rules for input contexts, key claims, chords, preparation,
    compositions, and cleanup.
*/
@implementation _CPInputManagerStatechartTest : _CPInputManagerStatechartTestCase

// MARK: - Context

- (void)testTheKeyboardStateFollowsTheWindows
{
    [self startIn:{}];

    [self assertEvent:_CPInputManagerEventForTest(@"KeyboardRegained", { window: @"A" }) performs:Nothing];
    [self assertEvent:_CPInputManagerEventForTest(@"KeyboardRegained", { window: @"B" }) performs:Nothing];
    [self assertEvent:_CPInputManagerEventForTest(@"KeyboardLost", { window: @"A" }) performs:Nothing];
    [self assert:@"B" equals:[self stateOf:@"Keyboard"].window];

    [self assertEvent:_CPInputManagerEventForTest(@"KeyboardLost", { window: @"B" }) performs:Nothing];
    [self assert:@"Absent" equals:[self stateOf:@"Keyboard"].name];
}

- (void)testTheContextFollowsTheKeyboard
{
    [self startInContext:@"ContextActive"];

    [self assertEvent:_CPInputManagerEventForTest(@"KeyboardLost", { window: @"B" }) performs:Nothing];
    [self assert:@"ContextActive" equals:[self stateOf:@"InputContext"].name];

    [self assertEvent:_CPInputManagerEventForTest(@"KeyboardLost") performs:Nothing];
    [self assert:@"ContextSuspended" equals:[self stateOf:@"InputContext"].name];

    [self assertEvent:_CPInputManagerEventForTest(@"KeyboardRegained") performs:Activation];
    [self assert:@"ContextActive" equals:[self stateOf:@"InputContext"].name];
    [self assertTrue:[self stateOf:@"InputContext"].session === session];
}

- (void)testElementEventsOfAnotherWindowAreIgnored
{
    [self startInContext:@"ContextActive"];

    [self assertEvent:_CPInputManagerEventForTest(@"ElementChanged", { window: @"B" }) performs:Nothing];
    [self assertEvent:_CPInputManagerEventForTest(@"ElementLostFocus", { window: @"B" }) performs:Nothing];
}

/*
    Element effects target the window of the session and carry the values of the
    comparison.
*/
- (void)testTheElementReceivesTheContentsOfTheTextView
{
    [self startIn:{
        Keyboard: { name: @"Present", window: @"B" },
        InputContext: { name: @"ContextActive", session: sessionInB }
    }];

    [self assertEvent:_CPInputManagerEventForTest(@"TextViewChanged") performs:Match];
    [self assertTrue:effects[0].session === sessionInB];
    [self assertObject:{ name: @"RestoreElement", window: @"B", text: @"text", selection: 4 } equals:effects[1]];
    [self assertObject:{ name: @"PositionElement", window: @"B", rect: @"rect" } equals:effects[2]];
}

// MARK: - Keys

- (void)testTheTextOfAClaimedKeyIsInsertedOnce
{
    [self startInContext:@"ContextActive"];
    [self deliverDuringKeyPress:_CPInputManagerEventForTest(@"Claim", { session: session })];

    [self assertEvent:_CPInputManagerEventForTest(@"KeyPress") performs:[@"SendEvent", @"AllowDefault"]];
    [self assert:@"Claimed" equals:[self stateOf:@"KeyClaim"].name];

    [self assertEvent:_CPInputManagerEventForTest(@"Text") performs:[@"PreventDefault", @"InsertText"].concat(Match)];
    [self assert:@"a" equals:effects[1].text];
    [self assertTrue:effects[1].session === session];
}

- (void)testAClaimOfANativeFieldIsLeftToTheBrowser
{
    [self startInContext:@"ContextNative"];
    [self deliverDuringKeyPress:_CPInputManagerEventForTest(@"Claim", { session: nativeSession })];

    [self assertEvent:_CPInputManagerEventForTest(@"KeyPress") performs:[@"SendEvent", @"AllowDefault"]];
}

/*
    The browser delivers only the text of the offered key.
*/
- (void)testAClaimOfAnotherEventIsInsertedImmediately
{
    [self startInContext:@"ContextActive"];
    [self deliverDuringKeyPress:_CPInputManagerEventForTest(@"Claim", { session: session, browserEvent: @"earlier" })];

    [self assertEvent:_CPInputManagerEventForTest(@"KeyPress")
             performs:[@"SendEvent", @"InsertText"].concat(Match, [@"PreventDefault"])];
    [self assert:@"c" equals:effects[1].text];
    [self assert:@"Unclaimed" equals:[self stateOf:@"KeyClaim"].name];
}

- (void)testAClaimWithoutACurrentContextOrCharactersIsRefused
{
    [self startInContext:@"ContextActive"];

    [self assertEvent:_CPInputManagerEventForTest(@"Claim", { session: otherSession }) performs:[@"ReportRefusal"]];
    [self assertEvent:_CPInputManagerEventForTest(@"Claim", { session: session, characters: @"" })
             performs:[@"ReportRefusal"]];
}

- (void)testAnUnhandledKeyIsLeftToTheBrowserOnlyIfItIsAShortcut
{
    var decisions = {
        text: @"PreventDefault",
        other: @"PreventDefault",
        shortcut: @"AllowDefault",
        copyOrCut: @"AllowDefault"
    };

    handlers.SendEvent = function() { return NO; };

    Object.keys(decisions).forEach(function(aKind)
    {
        [self startInContext:@"ContextActive"];
        [self assertEvent:_CPInputManagerEventForTest(@"KeyPress", { kind: aKind })
                 performs:[@"SendEvent", decisions[aKind]]];
        [self assert:@"Unclaimed" equals:[self stateOf:@"KeyClaim"].name];
    });
}

- (void)testAnUnhandledPointerEventIsLeftToTheBrowser
{
    var names = [@"PointerPress", @"PointerDrag", @"PointerRelease"];

    handlers.SendEvent = function() { return NO; };

    for (var i = 0; i < names.length; i++)
    {
        [self startInContext:@"ContextActive"];
        [self assertEvent:_CPInputManagerEventForTest(names[i]) performs:[@"SendEvent", @"AllowDefault"]];
    }
}

- (void)testAKeyWhoseMessageFailsIsPrevented
{
    [self startInContext:@"ContextActive"];
    [self assertEvent:_CPInputManagerEventForTest(@"KeyPress")
        withFailureOf:@"SendEvent"
             performs:[@"SendEvent", @"PreventDefault"].concat(Match)];
}

- (void)testOnlyTheReleaseOfItsKeyEndsAClaim
{
    [self startIn:[self statesOfContext:@"ContextActive" with:{
        KeyClaim: { name: @"Claimed", key: _CPInputManagerEventForTest(@"KeyPress"), session: session }
    }]];

    kernel.handleEvent(_CPInputManagerEventForTest(@"KeyRelease", { code: @"KeyB" }));
    [self assert:@"Claimed" equals:[self stateOf:@"KeyClaim"].name];

    kernel.handleEvent(_CPInputManagerEventForTest(@"KeyRelease"));
    [self assert:@"Unclaimed" equals:[self stateOf:@"KeyClaim"].name];
}

- (void)testAPointerPressEndsAClaim
{
    [self startIn:[self statesOfContext:@"ContextActive" with:{
        KeyClaim: { name: @"Claimed", key: _CPInputManagerEventForTest(@"KeyPress"), session: session }
    }]];

    kernel.handleEvent(_CPInputManagerEventForTest(@"PointerPress"));
    [self assert:@"Unclaimed" equals:[self stateOf:@"KeyClaim"].name];
}

/*
    otherSession claimed the key and has ended; session is current.
*/
- (void)testTheTextOfAnEndedSessionIsRefused
{
    var states = [self statesOfContext:@"ContextActive" with:{
            KeyClaim: { name: @"Claimed", key: _CPInputManagerEventForTest(@"KeyPress"), session: otherSession }
        }];

    [self startIn:states];
    [self assertEvent:_CPInputManagerEventForTest(@"Text") performs:Refusal];
    [self assertEvent:_CPInputManagerEventForTest(@"Command") performs:Refusal];
    [self assertEvent:_CPInputManagerEventForTest(@"CompositionStart") performs:[@"ReportRefusal", @"EndComposition"]];
}

- (void)testAClaimSurvivesTheSuspensionOfItsContext
{
    [self startIn:[self statesOfContext:@"ContextSuspended" with:{
        KeyClaim: { name: @"Claimed", key: _CPInputManagerEventForTest(@"KeyPress"), session: session }
    }]];

    [self assertEvent:_CPInputManagerEventForTest(@"Text") performs:[@"PreventDefault", @"InsertText"]];
    [self assertEvent:_CPInputManagerEventForTest(@"Command") performs:[@"PreventDefault", @"DoCommand"]];
}

- (void)testTextOfAnotherWindowIsRefused
{
    [self startInContext:@"ContextActive"];
    [self assertEvent:_CPInputManagerEventForTest(@"Text", { window: @"B" }) performs:Refusal];

    [self startIn:[self statesOfContext:@"Composing" with:{
        KeyClaim: { name: @"Claimed", key: _CPInputManagerEventForTest(@"KeyTaken"), session: session }
    }]];
    [self assertEvent:_CPInputManagerEventForTest(@"Text", { window: @"B" }) performs:Refusal];
    [self assert:@"Composing" equals:[self stateOf:@"Composition"].name];
}

/*
    The context remains suspended while its window lacks keyboard focus.
*/
- (void)testAKeyTakenInASuspendedContextIsDeclined
{
    [self startIn:[self statesOfContext:@"ContextSuspended" with:{ Keyboard: { name: @"Absent" } }]];

    [self assertEvent:_CPInputManagerEventForTest(@"KeyTaken") performs:Refusal];
    [self assert:@"Declined" equals:[self stateOf:@"KeyClaim"].name];
    [self assertEvent:_CPInputManagerEventForTest(@"Text") performs:Refusal];
}

// MARK: - Chords

- (void)testAChordContinuesWithTheNextKey
{
    [self startInContext:@"ContextActive"];
    [self deliverDuringKeyPress:_CPInputManagerEventForTest(@"ChordBegan")];

    [self assertEvent:_CPInputManagerEventForTest(@"KeyPress") performs:[@"SendEvent", @"PreventDefault"]];
    [self assertNull:effects[0].prefix];
    [self assertObject:{ name: @"ChordPending", prefix: @"^x" } equals:[self stateOf:@"KeyBinding"]];

    [self assertEvent:_CPInputManagerEventForTest(@"KeyPress") performs:[@"SendEvent", @"PreventDefault"]];
    [self assert:@"^x" equals:effects[0].prefix];
    [self assert:@"Direct" equals:[self stateOf:@"KeyBinding"].name];
}

- (void)testAChordEndsTheComposition
{
    [self startInContext:@"Composing"];
    [self deliverDuringKeyPress:_CPInputManagerEventForTest(@"ChordBegan")];

    [self assertEvent:_CPInputManagerEventForTest(@"KeyPress")
             performs:[@"SendEvent"].concat(EndOfComposition, [@"PreventDefault"])];
    [self assert:@"ChordPending" equals:[self stateOf:@"KeyBinding"].name];
    [self assert:@"None" equals:[self stateOf:@"Composition"].name];
}

- (void)testEventsThatEndAChord
{
    var changed = _CPInputManagerEventForTest(@"ContextChanged", { context: @"TextView", session: otherSession }),
        unchanged = _CPInputManagerEventForTest(@"ContextChanged", { context: @"TextView", session: session }),
        ending = [@"KeyPress", @"KeyTaken", @"PasteKey", @"PointerPress", @"KeyboardLost", @"CompositionStart"]
            .map(function(aName) { return _CPInputManagerEventForTest(aName); }).concat(changed),
        others = [@"KeyRelease", @"ModifierChanged", @"PointerDrag", @"PointerRelease", @"TextViewChanged"]
            .map(function(aName) { return _CPInputManagerEventForTest(aName); }).concat(unchanged);

    var stateAfter = function(anEvent)
    {
        [self startIn:[self statesOfContext:@"ContextActive" with:{
            KeyBinding: { name: @"ChordPending", prefix: @"^x" }
        }]];
        kernel.handleEvent(anEvent);

        return [self stateOf:@"KeyBinding"].name;
    };

    for (var i = 0; i < ending.length; i++)
        [self assert:@"Direct" equals:stateAfter(ending[i]) message:ending[i].name];

    for (var i = 0; i < others.length; i++)
        [self assert:@"ChordPending" equals:stateAfter(others[i]) message:others[i].name];
}

// MARK: - Preparation

- (void)testAFailedActivationStillSendsTheKey
{
    var keyPress = _CPInputManagerEventForTest(@"KeyPress"),
        sent = [@"SendEvent", @"PreventDefault"];

    [self startInContext:@"ContextSuspended"];
    [self assertEvent:keyPress withFailureOf:@"TakeFocus" performs:[@"TakeFocus"].concat(sent)];
    [self assert:@"ContextSuspended" equals:[self stateOf:@"InputContext"].name];

    [self startInContext:@"ContextSuspended"];
    [self assertEvent:keyPress
        withFailureOf:@"Comparison"
             performs:[@"TakeFocus", @"Comparison", @"UnmarkText"].concat(sent)];
    [self assert:@"ContextSuspended" equals:[self stateOf:@"InputContext"].name];
}

- (void)testAContextInAWindowWithoutKeyboardFocusIsNotActivated
{
    [self startIn:[self statesOfContext:@"ContextSuspended" with:{ Keyboard: { name: @"Present", window: @"B" } }]];
    [self assertEvent:_CPInputManagerEventForTest(@"KeyPress") performs:[@"SendEvent", @"PreventDefault"]];
}

/*
    The context changes while the composition is being ended for the text.
*/
- (void)testAContextChangeEndsThePreparation
{
    [self startInContext:@"Composing"];

    handlers.UnmarkText = function() { kernel.handleEvent(_CPInputManagerEventForTest(@"ContextChanged")); };

    [self assertEvent:_CPInputManagerEventForTest(@"Text")
             performs:[@"EndComposition", @"UnmarkText", @"ReleaseFocus"].concat(Refusal)];
    [self assert:@"Ready" equals:[self stateOf:@"Preparation"].name];
}

/*
    The context changes again while the composition is being ended for the first
    change.
*/
- (void)testALaterContextChangeReplacesTheHeldOne
{
    [self startInContext:@"Composing"];

    handlers.UnmarkText = function() { kernel.handleEvent(_CPInputManagerEventForTest(@"ContextChanged")); };

    [self assertEvent:_CPInputManagerEventForTest(@"ContextChanged", { context: @"TextView", session: otherSession })
             performs:EndOfComposition.concat([@"ReleaseFocus"])];
    [self assert:@"NoContext" equals:[self stateOf:@"InputContext"].name];
}

/*
    The browser reports the end of the composition during EndComposition, after
    the statechart has ended it.
*/
- (void)testTheEndOfAnEndedCompositionIsRefused
{
    [self startInContext:@"Composing"];

    handlers.EndComposition = function() { kernel.handleEvent(_CPInputManagerEventForTest(@"CompositionEnd")); };

    [self assertEvent:_CPInputManagerEventForTest(@"Text")
             performs:[@"EndComposition", @"ReportRefusal"].concat(Match,
                                                                   EndOfComposition.slice(1),
                                                                   [@"PreventDefault", @"InsertText"],
                                                                   Match)];
}

// MARK: - Compositions

- (void)testTheAnnouncedRangeIsReplacedOnce
{
    [self startInContext:@"ContextActive"];

    kernel.handleEvent(_CPInputManagerEventForTest(@"Recompose"));
    [self assertObject:{ name: @"Announced", range: @"range" } equals:[self stateOf:@"Composition"]];

    kernel.handleEvent(_CPInputManagerEventForTest(@"CompositionSelection"));
    [self assert:@"Announced" equals:[self stateOf:@"Composition"].name];

    kernel.handleEvent(_CPInputManagerEventForTest(@"CompositionStart"));
    [self assert:@"range" equals:[self stateOf:@"Composition"].replacementRange];

    [self assertEvent:_CPInputManagerEventForTest(@"CompositionText")
             performs:[@"SetMarkedText"].concat(MatchWhileComposing)];
    [self assert:@"range" equals:effects[0].replacementRange];

    [self assertEvent:_CPInputManagerEventForTest(@"CompositionText", { text: @"xy" })
             performs:[@"SetMarkedText"].concat(MatchWhileComposing)];
    [self assertNull:effects[0].replacementRange];
    [self assert:@"xy" equals:[self stateOf:@"Composition"].text];

    [self assertEvent:_CPInputManagerEventForTest(@"CompositionEnd", { text: @"xyz" })
             performs:[@"InsertText"].concat(Match)];
    [self assertNull:effects[0].replacementRange];
    [self assert:@"xyz" equals:effects[0].text];
}

- (void)testACompositionThatOnlyEndsReplacesTheAnnouncedRange
{
    [self startIn:[self statesOfContext:@"Composing" with:{
        Composition: { name: @"Composing", text: @"", selection: null, replacementRange: @"range" }
    }]];

    [self assertEvent:_CPInputManagerEventForTest(@"CompositionEnd") performs:[@"InsertText"].concat(Match)];
    [self assert:@"range" equals:effects[0].replacementRange];
}

- (void)testTheNextEventEndsAnAnnouncement
{
    var names = [@"KeyRelease", @"PointerDrag", @"Text", @"CompositionText", @"TextViewChanged", @"KeyboardLost"];

    for (var i = 0; i < names.length; i++)
    {
        [self startIn:[self statesOfContext:@"ContextActive" with:{
            Composition: { name: @"Announced", range: @"range" }
        }]];
        kernel.handleEvent(_CPInputManagerEventForTest(names[i]));
        [self assert:@"None" equals:[self stateOf:@"Composition"].name message:names[i]];
    }
}

- (void)testAMovedSelectionKeepsTheMarkedText
{
    [self startInContext:@"Composing"];

    kernel.handleEvent(_CPInputManagerEventForTest(@"CompositionSelection"));
    [self assert:@"x" equals:effects[0].text];
    [self assert:0 equals:effects[0].selection];
}

/*
    The previous composition ended without a compositionend event.
*/
- (void)testANewCompositionReplacesThePreviousOne
{
    [self startInContext:@"Composing"];

    kernel.handleEvent(_CPInputManagerEventForTest(@"CompositionStart"));
    [self assertObject:{ name: @"Composing", text: @"", selection: null, replacementRange: null }
                equals:[self stateOf:@"Composition"]];
}

- (void)testEventsOfAnotherWindowDoNotChangeTheComposition
{
    var refused = [@"ReportRefusal"].concat(MatchWhileComposing),
        inB = { window: @"B" };

    [self startInContext:@"Composing"];

    var composition = [self stateOf:@"Composition"];

    [self assertEvent:_CPInputManagerEventForTest(@"CompositionText", inB) performs:refused];
    [self assertEvent:_CPInputManagerEventForTest(@"CompositionEnd", inB) performs:refused];
    [self assertEvent:_CPInputManagerEventForTest(@"CompositionSelection", inB) performs:Nothing];
    [self assertEvent:_CPInputManagerEventForTest(@"Recompose", inB) performs:Refusal];
    [self assertEvent:_CPInputManagerEventForTest(@"CompositionStart", inB)
             performs:[@"ReportRefusal", @"EndComposition"]];
    [self assert:@"B" equals:effects[1].window];
    [self assertTrue:[self stateOf:@"Composition"] === composition];
}

- (void)testACompositionThatCannotBeginWhileComposingIsAnError
{
    [self startIn:[self statesOfContext:@"Composing" with:{
        KeyClaim: { name: @"Declined", key: _CPInputManagerEventForTest(@"KeyTaken") }
    }]];

    [self assertThrows:function() { kernel.handleEvent(_CPInputManagerEventForTest(@"CompositionStart")); }];
}

// MARK: - Cleanup

/*
    The CPTextInputClient vetoes the marked text.
*/
- (void)testAVetoedCompositionIsEnded
{
    [self startInContext:@"Composing"];

    handlers.Comparison = function() { return { text: @"", selection: 0, rect: @"rect", markedText: @"" }; };

    [self assertEvent:_CPInputManagerEventForTest(@"CompositionText", { text: @"xy" })
             performs:[@"SetMarkedText", @"Comparison"].concat(EndOfComposition)];
    [self assert:@"None" equals:[self stateOf:@"Composition"].name];
}

/*
    Each row: context, event, failing effect, performed effects, state of
    InputContext afterwards.
*/
- (void)testFailuresDuringCleanup
{
    var text = _CPInputManagerEventForTest(@"Text"),
        compositionText = _CPInputManagerEventForTest(@"CompositionText"),
        inserted = [@"PreventDefault", @"InsertText"],
        ended = EndOfComposition,
        rows = [
            [@"ContextActive", text, @"InsertText", inserted.concat(Match), @"ContextActive"],
            [@"ContextActive", text, @"Comparison", inserted.concat([@"Comparison", @"UnmarkText"]),
                @"ContextSuspended"],
            [@"ContextActive", text, @"RestoreElement", inserted.concat([@"Comparison", @"RestoreElement"]),
                @"ContextSuspended"],

            [@"Composing", compositionText, @"SetMarkedText", [@"SetMarkedText"].concat(ended), @"ContextActive"],
            [@"Composing", compositionText, @"Comparison", [@"SetMarkedText", @"Comparison", @"UnmarkText"],
                @"ContextSuspended"],
            [@"Composing", compositionText, @"PositionElement",
                [@"SetMarkedText", @"Comparison", @"PositionElement", @"UnmarkText"], @"ContextSuspended"],

            [@"Composing", text, @"EndComposition", [@"EndComposition", @"UnmarkText"].concat(Refusal),
                @"ContextSuspended"],
            [@"Composing", text, @"UnmarkText", ended.concat(inserted, Match), @"ContextActive"],
            [@"Composing", text, @"Query", [@"EndComposition", @"UnmarkText", @"Query"].concat(Refusal),
                @"ContextSuspended"],
            [@"Composing", text, @"RestoreElement",
                [@"EndComposition", @"UnmarkText", @"Query", @"RestoreElement"].concat(inserted), @"ContextSuspended"],

            [@"Composing", _CPInputManagerEventForTest(@"ElementLostFocus"), @"TakeFocus",
                [@"TakeFocus", @"UnmarkText"], @"ContextSuspended"],
            [@"ContextActive", _CPInputManagerEventForTest(@"ContextChanged"), @"ReleaseFocus", [@"ReleaseFocus"],
                @"NoContext"],
            [@"ContextActive", _CPInputManagerEventForTest(@"PasteboardChanged"), @"WriteClipboard",
                [@"WriteClipboard"], @"ContextActive"]
        ];

    for (var i = 0; i < rows.length; i++)
    {
        [self startInContext:rows[i][0]];
        [self assertEvent:rows[i][1] withFailureOf:rows[i][2] performs:rows[i][3]];
        [self assert:rows[i][4] equals:[self stateOf:@"InputContext"].name message:@"row " + i];
        [self assert:@"Ready" equals:[self stateOf:@"Preparation"].name message:@"row " + i];
    }
}

- (void)testAFailureDuringASuspensionLeavesNoComposition
{
    [self startInContext:@"Composing"];
    [self assertEvent:_CPInputManagerEventForTest(@"KeyboardLost")
        withFailureOf:@"UnmarkText"
             performs:[@"UnmarkText"]];
    [self assert:@"None" equals:[self stateOf:@"Composition"].name];
}

/*
    The session ends between the step that emits InsertText and its validity
    check.
*/
- (void)testARejectedMessageIsReported
{
    [self startInContext:@"ContextActive"];

    handlers.PreventDefault = function() { kernel.handleEvent(_CPInputManagerEventForTest(@"ContextChanged")); };

    [self assertEvent:_CPInputManagerEventForTest(@"Text")
             performs:[@"PreventDefault", @"ReleaseFocus", @"ReportRefusal"]];
    [self assert:@"InsertText" equals:effects[2].type];
}

- (void)testARefusalReportsTheTypeOfAnUnknownEvent
{
    [self startInContext:@"ContextActive"];

    kernel.handleEvent(_CPInputManagerEventForTest(@"Unknown"));
    [self assert:@"formatBold" equals:effects[0].type];
}

@end
