/*
 *  _CPInputManagerStatechartTraceTest.j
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
@import <AppKit/_CPStatechart.js>
@import <AppKit/_CPInputManagerStatechart.j>

@import "_CPInputManagerStatechartFixture.j"
@import "_CPInputManagerStatechartTestCase.j"

/*
    Contexts in which each event is delivered. Each expected result is listed in
    this order.
*/
var Contexts = [@"NoContext", @"ContextNative", @"ContextActive", @"Composing", @"ContextSuspended"];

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
    Tests that the statechart is complete and unambiguous, and which effects each
    event has in each input context.
*/
@implementation _CPInputManagerStatechartTraceTest : _CPInputManagerStatechartTestCase

/*
    Asserts one row of the trace. expected contains the effect names for each
    entry of Contexts. anEvent is an event, or a function that creates it from
    the current session.
*/
- (void)assertTraceOf:(id)anEvent with:(JSObject)otherStates performs:(CPArray)expected
{
    for (var i = 0; i < Contexts.length; i++)
    {
        [self startIn:[self statesOfContext:Contexts[i] with:otherStates]];

        var currentSession = [self stateOf:@"InputContext"].session || null,
            event = typeof anEvent === "function" ? anEvent(currentSession) : anEvent;

        [self assert:expected[i] equals:[self effectsOfEvent:event] message:event.name + @" in " + Contexts[i]];
    }
}

- (void)assertTraceOf:(id)anEvent performs:(CPArray)expected
{
    [self assertTraceOf:anEvent with:{} performs:expected];
}

- (void)testTheStatechartHasNoDefects
{
    [self assert:[] equals:_CPStatechartDefects(_CPInputManagerStatechartDescription())];
}

- (void)testTraceOfKeys
{
    var sent = [@"SendEvent", @"PreventDefault"],
        allowed = [@"AllowDefault"],
        released = [@"AllowDefault", @"SendEvent"];

    [self assertTraceOf:_CPInputManagerEventForTest(@"KeyPress")
               performs:[sent, sent, sent, sent, Activation.concat(sent)]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"KeyTaken")
               performs:[sent, allowed, allowed, allowed, Activation.concat(allowed)]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"PasteKey")
               performs:[allowed, allowed, allowed, allowed, Activation.concat(allowed)]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"KeyRelease")
               performs:[released, released, released, released, released]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"ModifierChanged")
               performs:[released, released, released, released, released]];
}

- (void)testTraceOfPointerEvents
{
    var sent = [@"SendEvent", @"PreventDefault"];

    [self assertTraceOf:_CPInputManagerEventForTest(@"PointerPress")
               performs:[sent, sent, sent, sent, Activation.concat(sent)]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"PointerDrag") performs:[sent, sent, sent, sent, sent]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"PointerRelease") performs:[sent, sent, sent, sent, sent]];
}

- (void)testTraceOfText
{
    var inserted = [@"PreventDefault", @"InsertText"].concat(Match),
        performed = [@"PreventDefault", @"DoCommand"];

    [self assertTraceOf:_CPInputManagerEventForTest(@"Text")
               performs:[Refusal, Refusal, inserted, EndOfComposition.concat(inserted), Refusal]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"Command")
               performs:[Refusal, Refusal, performed, EndOfComposition.concat(performed), Refusal]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"Unknown")
               performs:[Refusal, Refusal, Refusal, Refusal, Refusal]];
}

- (void)testTraceOfCompositions
{
    var refusedStart = [@"ReportRefusal", @"EndComposition"],
        restarted = [@"UnmarkText", @"Query", @"PositionElement"],
        refused = [@"ReportRefusal"],
        marked = [@"SetMarkedText"].concat(MatchWhileComposing),
        announced = [@"PreventDefault"];

    [self assertTraceOf:_CPInputManagerEventForTest(@"CompositionStart")
               performs:[refusedStart, refusedStart, Nothing, restarted, refusedStart]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"CompositionText")
               performs:[refused, refused, refused.concat(Match), marked, refused]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"CompositionSelection")
               performs:[Nothing, Nothing, Nothing, marked, Nothing]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"CompositionEnd")
               performs:[refused, refused, refused.concat(Match), [@"InsertText"].concat(Match), refused]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"Recompose")
               performs:[Refusal, Refusal, announced, EndOfComposition.concat(announced), Refusal]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"CompositionDiscarded")
               performs:[Nothing, Nothing, Nothing, [@"EndComposition"].concat(Match), Nothing]];
}

- (void)testTraceOfPaste
{
    var sent = [@"SendAction", @"PreventDefault"],
        sentKey = [@"SendEvent", @"PreventDefault"],
        left = [@"SendAction", @"AllowDefault"],
        refused = [@"SendAction"].concat(Refusal),
        paste = _CPInputManagerEventForTest(@"Paste"),
        key = _CPInputManagerEventForTest(@"PasteKey"),
        pressOf = function(aSession, isMarked)
        {
            return {
                Paste: {
                    name: @"PasteAwaited",
                    presses: [{ event: key, session: aSession, isMarked: isMarked }]
                }
            };
        };

    [self assertTraceOf:paste with:pressOf(otherSession, NO) performs:[Refusal, Refusal, Refusal, Refusal, Refusal]];
    [self assertTraceOf:paste with:pressOf(null, YES) performs:[Refusal, Refusal, Refusal, Refusal, Refusal]];
    [self assertTraceOf:paste
                   with:pressOf(null, NO)
               performs:[sentKey, sentKey, sentKey, EndOfComposition.concat(sentKey), sentKey]];
    [self assertTraceOf:paste performs:[sent, sent, sent, EndOfComposition.concat(sent), sent]];

    handlers.SendAction = function() { return NO; };

    [self assertTraceOf:paste performs:[refused, left, refused, EndOfComposition.concat(refused), refused]];
}

- (void)testTraceOfCopyAndCut
{
    var prevented = [@"SendAction", @"PreventDefault"],
        left = [@"SendAction", @"AllowDefault"],
        copy = _CPInputManagerEventForTest(@"Copy"),
        cut = _CPInputManagerEventForTest(@"Cut");

    [self assertTraceOf:copy performs:[prevented, prevented, prevented, prevented, prevented]];
    [self assertTraceOf:cut performs:[prevented, prevented, prevented, prevented, prevented]];

    handlers.SendAction = function() { return NO; };

    [self assertTraceOf:copy performs:[left, left, prevented, prevented, prevented]];
    [self assertTraceOf:cut performs:[left, left, prevented, prevented, prevented]];
}

- (void)testTraceOfPasteboardEvents
{
    var request = function(aSession) { return _CPInputManagerEventForTest(@"PasteRequested", { session: aSession }); },
        read = [@"ReadClipboard"],
        sent = [@"SendAction"],
        written = [@"WriteClipboard"];

    [self assertTraceOf:request performs:[read, read, read, EndOfComposition.concat(read), read]];
    [self assertTraceOf:request
                   with:{ PasteContents: { name: @"Available", contents: @"contents" } }
               performs:[sent, sent, sent, sent, sent]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"PasteboardChanged")
               performs:[written, written, written, written, written]];
}

- (void)testTraceOfTheElement
{
    var taken = [@"TakeFocus"];

    [self assertTraceOf:_CPInputManagerEventForTest(@"ElementChanged")
               performs:[Nothing, Nothing, [@"ReportRefusal"].concat(Match), Nothing, Nothing]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"ElementLostFocus")
               performs:[Nothing, Nothing, taken, taken, Nothing]];
}

- (void)testTraceOfKeyboardFocus
{
    var unmarked = [@"UnmarkText"];

    [self assertTraceOf:_CPInputManagerEventForTest(@"KeyboardLost")
               performs:[Nothing, Nothing, Nothing, unmarked, Nothing]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"KeyboardRegained")
               performs:[Nothing, Nothing, Nothing, Nothing, Activation]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"KeyboardRegained", { window: @"B" })
               performs:[Nothing, Nothing, Nothing, unmarked, Nothing]];
}

- (void)testTraceOfContextChanges
{
    var toTextView = _CPInputManagerEventForTest(@"ContextChanged", { context: @"TextView", session: otherSession }),
        toTextViewInB = _CPInputManagerEventForTest(@"ContextChanged", { context: @"TextView", session: sessionInB }),
        toNativeField = _CPInputManagerEventForTest(@"ContextChanged", {
            context: @"Native",
            session: _CPInputManagerSessionForTest(5, @"A")
        }),
        toNone = _CPInputManagerEventForTest(@"ContextChanged"),
        toSame = function(aSession) { return _CPInputManagerEventForTest(@"ContextChanged", { session: aSession }); },
        released = [@"ReleaseFocus"];

    [self assertTraceOf:toTextView
               performs:[Activation, Activation, Activation, EndOfComposition.concat(Activation), Activation]];
    [self assertTraceOf:toTextViewInB performs:[Nothing, Nothing, Nothing, EndOfComposition, Nothing]];
    [self assertTraceOf:toNativeField performs:[Nothing, Nothing, Nothing, EndOfComposition, Nothing]];
    [self assertTraceOf:toNone performs:[Nothing, Nothing, released, EndOfComposition.concat(released), released]];
    [self assertTraceOf:toSame performs:[Nothing, Nothing, Nothing, Nothing, Nothing]];
}

- (void)testTraceOfTheTextView
{
    [self assertTraceOf:_CPInputManagerEventForTest(@"TextViewChanged")
               performs:[Nothing, Nothing, Match, MatchWhileComposing, Nothing]];
}

/*
    Claims and chords raised while KeyClaim is Unclaimed.
*/
- (void)testTraceOfInterpretedKeys
{
    var claim = function(aSession) { return _CPInputManagerEventForTest(@"Claim", { session: aSession }); },
        refused = [@"ReportRefusal"],
        inserted = [@"InsertText"].concat(Match);

    [self assertTraceOf:claim
               performs:[refused, refused, inserted, EndOfComposition.concat(inserted), [@"InsertText"]]];
    [self assertTraceOf:_CPInputManagerEventForTest(@"ChordBegan")
               performs:[Nothing, Nothing, Nothing, EndOfComposition, Nothing]];
}

- (void)testTraceOfClipboardAnswers
{
    var names = [@"ClipboardRead", @"ClipboardRefused", @"Replayed"];

    for (var i = 0; i < Contexts.length; i++)
    {
        for (var j = 0; j < names.length; j++)
        {
            [self startInContext:Contexts[i]];
            [self assertThrows:function() { kernel.handleEvent(_CPInputManagerEventForTest(names[j])); }];
        }
    }
}

@end
