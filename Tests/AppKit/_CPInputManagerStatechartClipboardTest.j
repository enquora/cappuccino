/*
 *  _CPInputManagerStatechartClipboardTest.j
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
    Activation = [@"TakeFocus"].concat(Match);

/*
    Tests clipboard access, the replay of input held during it, and paste.
*/
@implementation _CPInputManagerStatechartClipboardTest : _CPInputManagerStatechartTestCase

/*
    Starts in aContext, waiting for the answer to a paste that aSession
    requested.
*/
- (void)startWaitingInContext:(CPString)aContext session:(JSObject)aSession
{
    [self startInContext:aContext];
    [self assertEvent:_CPInputManagerEventForTest(@"PasteRequested", { session: aSession })
             performs:[@"ReadClipboard"]];
    [self assert:@"Waiting" equals:[self stateOf:@"ClipboardAccess"].name];
}

- (CPArray)effectsNamed:(CPString)aName
{
    return effects.filter(function(anEffect) { return anEffect.name === aName; });
}

// MARK: - Clipboard access

- (void)testInputIsReplayedInOrderAfterThePaste
{
    [self startWaitingInContext:@"ContextActive" session:session];

    [self assertEvent:_CPInputManagerEventForTest(@"KeyPress") performs:[@"AllowDefault"]];
    [self assertEvent:_CPInputManagerEventForTest(@"Text") performs:[@"PreventDefault"]];
    [self assertEvent:_CPInputManagerEventForTest(@"KeyRelease") performs:[@"PreventDefault"]];

    [self deliverDuringKeyPress:_CPInputManagerEventForTest(@"Claim", { session: session })];

    [self assertEvent:_CPInputManagerEventForTest(@"ClipboardRead")
             performs:[@"Replay", @"SendAction", @"Replay", @"SendEvent", @"Replay", @"InsertText"]
                          .concat(Match, [@"Replay", @"SendEvent"])];
    [self assert:@"paste:" equals:effects[1].action];
    [self assert:@"contents" equals:effects[1].cause.contents];
    [self assert:@"Handling" equals:[self stateOf:@"ClipboardAccess"].name];
}

- (void)testRefusedAccessIsReportedAndTheInputReplayed
{
    [self startWaitingInContext:@"ContextActive" session:session];
    [self assertEvent:_CPInputManagerEventForTest(@"PointerPress") performs:[@"PreventDefault"]];

    [self assertEvent:_CPInputManagerEventForTest(@"ClipboardRefused")
             performs:[@"ReportRefusal", @"Replay", @"SendEvent"]];
    [self assert:@"PasteRequested" equals:effects[0].type];
    [self assert:@"Handling" equals:[self stateOf:@"ClipboardAccess"].name];
}

- (void)testAFailedReadIsEquivalentToARefusal
{
    [self startInContext:@"ContextActive"];
    [self assertEvent:_CPInputManagerEventForTest(@"PasteRequested")
        withFailureOf:@"ReadClipboard"
             performs:[@"ReadClipboard", @"ReportRefusal"]];
    [self assert:@"Handling" equals:[self stateOf:@"ClipboardAccess"].name];
}

/*
    Each row: held event, decision in an active context, decision without a
    context.
*/
- (void)testDecisionsOnArrival
{
    var allow = [@"AllowDefault"],
        prevent = [@"PreventDefault"],
        rows = [
            [_CPInputManagerEventForTest(@"KeyPress"), allow, prevent],
            [_CPInputManagerEventForTest(@"KeyPress", { kind: @"other" }), prevent, prevent],
            [_CPInputManagerEventForTest(@"KeyPress", { kind: @"shortcut" }), prevent, prevent],
            [_CPInputManagerEventForTest(@"KeyTaken"), allow, allow],
            [_CPInputManagerEventForTest(@"PasteKey"), allow, allow],
            [_CPInputManagerEventForTest(@"KeyRelease"), prevent, prevent],
            [_CPInputManagerEventForTest(@"ModifierChanged"), prevent, prevent],
            [_CPInputManagerEventForTest(@"PointerPress"), prevent, prevent],
            [_CPInputManagerEventForTest(@"PointerDrag"), prevent, prevent],
            [_CPInputManagerEventForTest(@"PointerRelease"), prevent, prevent],
            [_CPInputManagerEventForTest(@"Text"), prevent, prevent],
            [_CPInputManagerEventForTest(@"Command"), prevent, prevent],
            [_CPInputManagerEventForTest(@"Paste"), prevent, prevent],
            [_CPInputManagerEventForTest(@"PasteRequested"), [], []]
        ],
        contexts = [@"ContextActive", @"NoContext"];

    for (var i = 0; i < rows.length; i++)
    {
        for (var j = 0; j < contexts.length; j++)
        {
            [self startWaitingInContext:contexts[j] session:null];
            [self assertEvent:rows[i][0] performs:rows[i][j + 1]];

            var held = [self stateOf:@"ClipboardAccess"].held;

            [self assert:1 equals:held.length message:rows[i][0].name];
            [self assert:rows[i][j + 1][0] || null equals:held[0].decision message:rows[i][0].name];
        }
    }
}

- (void)testInputThatCannotBeHeldIsRefused
{
    var events = [
            _CPInputManagerEventForTest(@"KeyPress", { kind: @"copyOrCut" }),
            _CPInputManagerEventForTest(@"Copy"),
            _CPInputManagerEventForTest(@"Cut"),
            _CPInputManagerEventForTest(@"Recompose"),
            _CPInputManagerEventForTest(@"Text", { range: @"range" })
        ];

    [self startWaitingInContext:@"ContextActive" session:session];

    for (var i = 0; i < events.length; i++)
        [self assertEvent:events[i] performs:Refusal];

    [self assertEvent:_CPInputManagerEventForTest(@"CompositionStart") performs:[@"ReportRefusal", @"EndComposition"]];
    [self assert:0 equals:[self stateOf:@"ClipboardAccess"].held.length];
}

/*
    A context change marks held input. The text of a marked key is refused, even
    if it arrives after the change.
*/
- (void)testInputForThePreviousContextIsRefused
{
    [self startWaitingInContext:@"ContextActive" session:session];

    kernel.handleEvent(_CPInputManagerEventForTest(@"KeyRelease"));
    kernel.handleEvent(_CPInputManagerEventForTest(@"PointerPress"));
    kernel.handleEvent(_CPInputManagerEventForTest(@"KeyPress"));
    [self assertEvent:_CPInputManagerEventForTest(@"ContextChanged", { context: @"TextView", session: otherSession })
             performs:Activation];
    kernel.handleEvent(_CPInputManagerEventForTest(@"Text"));

    [self assert:[NO, NO, YES, NO]
          equals:[self stateOf:@"ClipboardAccess"].held.map(function(anArrival) { return anArrival.isMarked; })];

    [self assertEvent:_CPInputManagerEventForTest(@"ClipboardRead")
             performs:[@"Replay", @"ReportRefusal", @"Replay", @"SendEvent", @"Replay", @"SendEvent",
                       @"Replay", @"ReportRefusal", @"Replay", @"ReportRefusal"]];
    [self assert:[@"PasteAnswered", @"KeyPress", @"Text"]
          equals:[self effectsNamed:@"ReportRefusal"].map(function(anEffect) { return anEffect.type; })];
}

- (void)testAnUnchangedContextDoesNotMarkHeldInput
{
    [self startWaitingInContext:@"ContextActive" session:session];

    kernel.handleEvent(_CPInputManagerEventForTest(@"KeyPress"));
    kernel.handleEvent(_CPInputManagerEventForTest(@"ContextChanged", { context: @"TextView", session: session }));
    [self assertFalse:[self stateOf:@"ClipboardAccess"].held[0].isMarked];
}

/*
    The second request is held, and requires access again when it is replayed.
*/
- (void)testASecondRequestRequiresASecondAccess
{
    [self startWaitingInContext:@"ContextActive" session:session];

    [self assertEvent:_CPInputManagerEventForTest(@"PasteRequested", { session: session, action: @"pasteAsPlainText:" })
             performs:Nothing];
    kernel.handleEvent(_CPInputManagerEventForTest(@"PointerDrag"));

    [self assertEvent:_CPInputManagerEventForTest(@"ClipboardRead")
             performs:[@"Replay", @"SendAction", @"Replay", @"ReadClipboard"]];
    [self assert:@"Waiting" equals:[self stateOf:@"ClipboardAccess"].name];
    [self assertFalse:[self stateOf:@"ClipboardAccess"].replaying];
    [self assert:1 equals:[self stateOf:@"ClipboardAccess"].held.length];

    [self assertEvent:_CPInputManagerEventForTest(@"ClipboardRead")
             performs:[@"Replay", @"SendAction", @"Replay", @"SendEvent"]];
    [self assert:@"pasteAsPlainText:" equals:effects[1].action];
    [self assert:@"Handling" equals:[self stateOf:@"ClipboardAccess"].name];
}

/*
    A held key requests a paste, but access fails while the Replay of the key is
    pending. The result of that Replay releases the next event.
*/
- (void)testAccessThatFailsDuringAReplayDoesNotReplayTwice
{
    [self startWaitingInContext:@"NoContext" session:null];

    kernel.handleEvent(_CPInputManagerEventForTest(@"KeyPress"));
    kernel.handleEvent(_CPInputManagerEventForTest(@"PointerDrag"));
    [self deliverDuringKeyPress:_CPInputManagerEventForTest(@"PasteRequested")];

    [self assertEvent:_CPInputManagerEventForTest(@"ClipboardRefused")
        withFailureOf:@"ReadClipboard"
             performs:[@"ReportRefusal", @"Replay", @"SendEvent", @"ReadClipboard", @"ReportRefusal",
                       @"Replay", @"SendEvent"]];
    [self assert:@"Handling" equals:[self stateOf:@"ClipboardAccess"].name];
}

- (void)testAFailedReplayReleasesTheNextEvent
{
    [self startWaitingInContext:@"NoContext" session:null];

    kernel.handleEvent(_CPInputManagerEventForTest(@"KeyPress"));
    kernel.handleEvent(_CPInputManagerEventForTest(@"PointerDrag"));

    [self assertEvent:_CPInputManagerEventForTest(@"ClipboardRefused")
        withFailureOf:@"SendEvent"
             performs:[@"ReportRefusal", @"Replay", @"SendEvent", @"Replay", @"SendEvent"]];
    [self assert:@"Handling" equals:[self stateOf:@"ClipboardAccess"].name];
}

/*
    The default action of each event was prevented on arrival.
*/
- (void)testAnUnhandledHeldEventIsReported
{
    [self startWaitingInContext:@"NoContext" session:null];

    kernel.handleEvent(_CPInputManagerEventForTest(@"KeyPress", { kind: @"shortcut" }));
    kernel.handleEvent(_CPInputManagerEventForTest(@"PointerPress"));
    kernel.handleEvent(_CPInputManagerEventForTest(@"KeyRelease"));

    handlers.SendEvent = function() { return NO; };

    [self assertEvent:_CPInputManagerEventForTest(@"ClipboardRefused")
             performs:[@"ReportRefusal", @"Replay", @"SendEvent", @"ReportRefusal", @"Replay", @"SendEvent",
                       @"ReportRefusal", @"Replay", @"SendEvent"]];
}

/*
    The default action of the key was permitted on arrival, but the application
    handles the key.
*/
- (void)testTheTextOfAHandledHeldKeyIsRefused
{
    [self startWaitingInContext:@"ContextActive" session:session];

    kernel.handleEvent(_CPInputManagerEventForTest(@"KeyPress"));
    kernel.handleEvent(_CPInputManagerEventForTest(@"Text"));

    [self assertEvent:_CPInputManagerEventForTest(@"ClipboardRefused")
             performs:[@"ReportRefusal", @"Replay", @"SendEvent", @"Replay", @"ReportRefusal"]];
}

/*
    The default action of the key was prevented on arrival. Its Claim supplies
    the text.
*/
- (void)testTheCharactersOfAPreventedHeldKeyAreInserted
{
    [self startWaitingInContext:@"NoContext" session:null];

    kernel.handleEvent(_CPInputManagerEventForTest(@"KeyPress"));

    handlers.SendEvent = function()
    {
        kernel.handleEvent(_CPInputManagerEventForTest(@"ContextChanged", { context: @"TextView", session: session }));
        kernel.handleEvent(_CPInputManagerEventForTest(@"Claim", { session: session }));

        return YES;
    };

    [self assertEvent:_CPInputManagerEventForTest(@"ClipboardRefused")
             performs:[@"ReportRefusal", @"Replay", @"SendEvent"].concat(Activation, [@"InsertText"], Match)];
}

// MARK: - Paste

- (void)testAPasteSendsTheOldestRecordedKey
{
    var stateDuringPaste = nil;

    [self startInContext:@"ContextActive"];

    kernel.handleEvent(_CPInputManagerEventForTest(@"PasteKey", { browserEvent: @"first" }));
    kernel.handleEvent(_CPInputManagerEventForTest(@"PasteKey", { browserEvent: @"second" }));

    handlers.SendEvent = function()
    {
        stateDuringPaste = [self stateOf:@"PasteContents"];

        return YES;
    };

    [self assertEvent:_CPInputManagerEventForTest(@"Paste") performs:[@"SendEvent", @"PreventDefault"]];
    [self assert:@"first" equals:effects[0].event.browserEvent];
    [self assertTrue:effects[0].session === session];
    [self assert:@"Paste" equals:effects[0].cause.name];
    [self assertObject:{ name: @"Available", contents: @"contents" } equals:stateDuringPaste];
    [self assert:@"Unavailable" equals:[self stateOf:@"PasteContents"].name];
    [self assert:1 equals:[self stateOf:@"Paste"].presses.length];

    [self assertEvent:_CPInputManagerEventForTest(@"Paste") performs:[@"SendEvent", @"PreventDefault"]];
    [self assert:@"second" equals:effects[0].event.browserEvent];
    [self assert:@"Idle" equals:[self stateOf:@"Paste"].name];
}

- (void)testAPasteWithoutARecordedKeySendsTheAction
{
    [self startInContext:@"ContextActive"];

    kernel.handleEvent(_CPInputManagerEventForTest(@"Paste"));
    [self assert:@"paste:" equals:effects[0].action];
    [self assertNull:effects[0].session];
}

- (void)testARequestDuringAPasteIsExecutedImmediately
{
    [self startInContext:@"ContextActive"];

    handlers.SendAction = function()
    {
        delete handlers.SendAction;
        kernel.handleEvent(_CPInputManagerEventForTest(@"PasteRequested", {
            session: session,
            action: @"pasteAsPlainText:"
        }));
        [self assert:@"Available" equals:[self stateOf:@"PasteContents"].name];

        return YES;
    };

    [self assertEvent:_CPInputManagerEventForTest(@"Paste") performs:[@"SendAction", @"SendAction", @"PreventDefault"]];
    [self assert:@"pasteAsPlainText:" equals:effects[1].action];
    [self assert:@"Unavailable" equals:[self stateOf:@"PasteContents"].name];
}

- (void)testAPasteWhoseMessageFailsIsRefused
{
    [self startInContext:@"ContextNative"];
    [self assertEvent:_CPInputManagerEventForTest(@"Paste")
        withFailureOf:@"SendAction"
             performs:[@"SendAction"].concat(Refusal)];
    [self assert:@"Unavailable" equals:[self stateOf:@"PasteContents"].name];
}

/*
    The default action of the paste was prevented on arrival.
*/
- (void)testAnUnhandledHeldPasteIsRefused
{
    [self startWaitingInContext:@"ContextNative" session:nativeSession];

    kernel.handleEvent(_CPInputManagerEventForTest(@"Paste"));

    handlers.SendAction = function() { return NO; };

    [self assertEvent:_CPInputManagerEventForTest(@"ClipboardRefused")
             performs:[@"ReportRefusal", @"Replay", @"SendAction", @"ReportRefusal"]];
}

@end
