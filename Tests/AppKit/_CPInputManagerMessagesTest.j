/*
 *  _CPInputManagerMessagesTest.j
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

@implementation _CPInputManagerMessagesTest : _CPInputManagerTestCase

- (void)startWithString:(CPString)aString selectedRange:(CPRange)aRange
{
    [textView setString:aString];
    [textView setSelectedRange:aRange];
    [self startWithFirstResponder:textView];
}

// MARK: - Text and commands

- (void)testTextReplacesTheSelection
{
    [self startWithString:@"one" selectedRange:CPMakeRange(1, 1)];
    [self deliver:@"Text" with:{ text: @"xy" }];

    [self assertValue:[[@selector(insertText:replacementRange:), @"xy", CPMakeRange(CPNotFound, 0)]]
               equals:[textView messages]];
    [self assert:@"oxye" equals:[textView string]];
}

/*
    The browser's range is relative to the hidden element, whose text starts at
    the beginning of the paragraph.
*/
- (void)testARangeIsConvertedToTheTextOfTheTextView
{
    [self startWithString:@"one\ntwe" selectedRange:CPMakeRange(7, 0)];
    [self deliver:@"Text" with:{ text: @"é", range: CPMakeRange(2, 1) }];

    [self assertValue:[[@selector(insertText:replacementRange:), @"é", CPMakeRange(6, 1)]] equals:[textView messages]];
    [self assert:@"one\ntwé" equals:[textView string]];
}

- (void)testMarkedText
{
    [self startWithString:@"one\ntwo" selectedRange:CPMakeRange(7, 0)];

    [self deliver:@"Recompose" with:{ range: CPMakeRange(1, 2) }];
    [self deliver:@"CompositionStart" with:{}];
    [self deliver:@"CompositionText" with:{ text: @"xyz", selection: CPMakeRange(1, 2) }];
    [self deliver:@"CompositionText" with:{ text: @"xy", selection: CPMakeRange(2, 0) }];
    [self deliver:@"CompositionEnd" with:{ text: @"xy" }];

    var setMarkedText = @selector(setMarkedText:selectedRange:replacementRange:);

    [self assertValue:[
                          [setMarkedText, @"xyz", CPMakeRange(1, 2), CPMakeRange(5, 2)],
                          [setMarkedText, @"xy", CPMakeRange(2, 0), CPMakeRange(CPNotFound, 0)],
                          [@selector(insertText:replacementRange:), @"xy", CPMakeRange(CPNotFound, 0)]
                      ]
               equals:[textView messages]];
    [self assert:@"one\ntxy" equals:[textView string]];
    [self assertFalse:[textView hasMarkedText]];
}

/*
    The kernel freezes each event, including its ranges. The input manager passes
    copies to the CPTextInputClient; otherwise, changes that the CPTextInputClient
    makes to a range in place would be silently ignored.
*/
- (void)testTheTextViewReceivesMutableRanges
{
    [self startWithString:@"one" selectedRange:CPMakeRange(3, 0)];
    [self deliver:@"Recompose" with:{ range: CPMakeRange(0, 3) }];
    [self deliver:@"CompositionStart" with:{}];
    [self deliver:@"CompositionText" with:{ text: @"x", selection: CPMakeRange(1, 0) }];

    var message = [textView messages][0];

    [self assertFalse:Object.isFrozen(message[2])];
    [self assertFalse:Object.isFrozen(message[3])];
}

- (void)testACommandCountsAsAChange
{
    [self startWithString:@"one" selectedRange:CPMakeRange(3, 0)];
    [self deliver:@"Command" with:{ selector: @"deleteBackward:" }];

    [self assertValue:[[@selector(doCommandBySelector:), @"deleteBackward:"]] equals:[textView messages]];
    [self assert:[@"PreventDefault"] equals:[self effectNames]];

    [self endRunLoopPass];
    [self assert:[@"PreventDefault", @"RestoreElement", @"PositionElement"] equals:[self effectNames]];
}

// MARK: - Text of the hidden element

- (CPArray)elementRows
{
    return [
        [@"", CPMakeRange(0, 0), @"", CPMakeRange(0, 0)],
        [@"one two", CPMakeRange(3, 0), @"one", CPMakeRange(3, 0)],
        [@"one two", CPMakeRange(4, 2), @"one tw", CPMakeRange(4, 2)],
        [@"one\ntwo", CPMakeRange(6, 0), @"tw", CPMakeRange(2, 0)],
        [@"one\ntwo", CPMakeRange(4, 0), @"", CPMakeRange(0, 0)],
        [@"one\ntwo", CPMakeRange(3, 0), @"one", CPMakeRange(3, 0)],
        [@"one\r\ntwo", CPMakeRange(6, 0), @"t", CPMakeRange(1, 0)],
        [@"one\u2029two", CPMakeRange(6, 0), @"tw", CPMakeRange(2, 0)],
        [@"one\ntwo\nthree", CPMakeRange(5, 5), @"two\nth", CPMakeRange(1, 5)],
        [@"one\n", CPMakeRange(4, 0), @"", CPMakeRange(0, 0)],
        [@"one", CPMakeRange(CPNotFound, 0), @"", CPMakeRange(0, 0)]
    ];
}

- (void)assertElementRowsInTextView:(id)aTextView
{
    [self elementRows].forEach(function(aRow, anIndex)
    {
        [aTextView setString:aRow[0]];
        [aTextView setSelectedRange:aRow[1]];
        [self startWithFirstResponder:nil];
        [self makeFirstResponder:aTextView];

        var effect = [self effectsNamed:@"RestoreElement"][0];

        [self assert:aRow[2] equals:effect.text message:@"row " + anIndex];
        [self assert:JSON.stringify(aRow[3]) equals:JSON.stringify(effect.selection) message:@"row " + anIndex];
        [self assert:platformWindow same:effect.window];
    });
}

- (void)testTheElementHoldsTheParagraphUpToTheEndOfTheSelection
{
    [self assertElementRowsInTextView:textView];
}

- (void)testTheTextIsReadThroughTheRequiredMethods
{
    [self assertElementRowsInTextView:[[_CPInputManagerTestMinimalTextView alloc] init]];
}

/*
    attributedSubstringForProposedRange:actualRange: can return more text than
    requested, for example to include a whole grapheme cluster. The input manager
    uses actualRange to extract the marked text; otherwise, the comparison would
    find a mismatch and end the composition.
*/
- (void)testMarkedTextIsReadFromAnAdjustedRange
{
    var minimalTextView = [[_CPInputManagerTestMinimalTextView alloc] init];

    [minimalTextView setString:@"one"];
    [minimalTextView setSelectedRange:CPMakeRange(3, 0)];
    [minimalTextView setAdjustment:2];
    [self startWithFirstResponder:minimalTextView];

    [self deliver:@"CompositionStart" with:{}];
    [self deliver:@"CompositionText" with:{ text: @"xy", selection: CPMakeRange(2, 0) }];

    [self assert:@"Composing" equals:[self stateOf:@"Composition"].name];
    [self assertTrue:[minimalTextView hasMarkedText]];
}

- (void)testUnexpectedMarkedTextIsUnmarked
{
    [self startWithString:@"one" selectedRange:CPMakeRange(3, 0)];
    [textView setMarkedText:@"xy" selectedRange:CPMakeRange(2, 0) replacementRange:CPMakeRange(CPNotFound, 0)];
    [[textView inputContext] invalidateCharacterCoordinates];
    [self endRunLoopPass];

    [self assertFalse:[textView hasMarkedText]];
    [self assert:@"onexy" equals:[self effectsNamed:@"RestoreElement"][0].text];
}

/*
    In screen coordinates, the origin of the selection is (130, 200), and that of
    the platform window is (10, 20).
*/
- (void)testTheElementIsPositionedInTheCoordinateSystemOfTheWindow
{
    [self startWithString:@"one" selectedRange:CPMakeRange(3, 0)];
    [[textView inputContext] invalidateCharacterCoordinates];
    [self endRunLoopPass];

    var effect = [self effectsNamed:@"PositionElement"][0];

    [self assertValue:CGRectMake(120, 180, 0, 15) equals:effect.rect];
    [self assert:platformWindow same:effect.window];
}

@end
