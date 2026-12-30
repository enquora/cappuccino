/*
 *  _CPTextInputAdapterTextTest.j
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

@implementation _CPTextInputAdapterTextTest : _CPTextInputAdapterTestCase

- (void)setUp
{
    [super setUp];

    [self restoreText:@"cafe" selection:CPMakeRange(4, 0)];
}

- (void)announceInput:(CPString)aType data:(CPString)aString targetRange:(CPRange)aRange
{
    var ranges = aRange ? [[self browserRange:aRange]] : [];

    [self dispatch:@"beforeinput" to:[self element] with:{
        inputType: aType,
        data: aString,
        getTargetRanges: function() { return ranges; }
    }];
}

- (void)reportInput:(CPString)aType data:(CPString)aString
{
    [self dispatch:@"input" to:[self element] with:{ inputType: aType, data: aString }];
}

- (void)composeText:(CPString)aString elementText:(CPString)anElementText selection:(CPRange)aRange
{
    [self changeElementToText:anElementText selection:aRange];
    [self reportInput:@"insertCompositionText" data:aString];
}

// MARK: - Text and commands

- (void)testTextAtTheSelectionHasNoRange
{
    [self announceInput:@"insertText" data:@"s" targetRange:CPMakeRange(4, 0)];
    [self announceInput:@"insertText" data:@"s" targetRange:nil];

    [self assertEvents:[
        { name: @"Text", text: @"s", range: nil },
        { name: @"Text", text: @"s", range: nil }
    ]];
}

- (void)testTextThatReplacesOtherTextHasARange
{
    [self announceInput:@"insertText" data:@"é" targetRange:CPMakeRange(3, 1)];

    [self assertEvents:[{ name: @"Text", text: @"é", range: { location: 3, length: 1 } }]];
}

/*
    The browser can select the text that it is about to replace (e.g., the "e" for
    which "é" is chosen from a popup). The CPView does not know this selection:
    without a range, it would insert "é" after the "e".
*/
- (void)testTheRangeIsDeterminedFromTheRestoredSelection
{
    [self selectRange:CPMakeRange(0, 4)];
    [self dispatch:@"selectionchange" to:page with:{}];
    [self takeEvents];

    [self announceInput:@"insertText" data:@"tea" targetRange:CPMakeRange(0, 4)];

    [self assertEvents:[{ name: @"Text", text: @"tea", range: { location: 0, length: 4 } }]];
}

- (void)testReplacementTextCanBeADataTransfer
{
    [self dispatch:@"beforeinput" to:[self element] with:{
        inputType: @"insertReplacementText",
        data: nil,
        dataTransfer: new _CPTextInputAdapterTestClipboardData({ "text/plain": @"é" }, []),
        getTargetRanges: function() { return []; }
    }];

    [self assertEvents:[{ name: @"Text", text: @"é", range: nil }]];
}

- (void)testInputWithoutTextIsUnknown
{
    [self announceInput:@"insertText" data:nil targetRange:nil];

    [self assertEvents:[{ name: @"Unknown", type: @"insertText" }]];
}

- (void)testACommandHasASelector
{
    var selectors = {
            insertParagraph: @"insertNewline:",
            insertLineBreak: @"insertLineBreak:",
            deleteContentBackward: @"deleteBackward:",
            deleteContentForward: @"deleteForward:",
            deleteWordBackward: @"deleteWordBackward:",
            deleteWordForward: @"deleteWordForward:",
            deleteSoftLineBackward: @"deleteToBeginningOfLine:",
            deleteSoftLineForward: @"deleteToEndOfLine:",
            deleteHardLineBackward: @"deleteToBeginningOfParagraph:",
            deleteHardLineForward: @"deleteToEndOfParagraph:",
            deleteContent: @"delete:",
            insertTranspose: @"transpose:",
            insertFromYank: @"yank:",
            historyUndo: @"undo:",
            historyRedo: @"redo:"
        },
        types = Object.keys(selectors);

    for (var i = 0; i < types.length; i++)
    {
        [self announceInput:types[i] data:nil targetRange:nil];
        [self assertEvents:[{ name: @"Command", selector: selectors[types[i]] }]];
    }
}

- (void)testOtherInputIsUnknown
{
    var types = [@"formatBold", @"insertFromPaste", @"insertFromDrop", @"insertLink", @"notYetInvented"];

    for (var i = 0; i < types.length; i++)
    {
        [self announceInput:types[i] data:nil targetRange:nil];
        [self assertEvents:[{ name: @"Unknown", type: types[i] }]];
    }
}

- (void)testAnUnannouncedChangeOfTheElementIsReported
{
    [self reportInput:@"insertText" data:@"x"];

    [self assertEvents:[{ name: @"ElementChanged" }]];
}

// MARK: - Compositions

- (void)testACompositionReportsItsTextAndSelection
{
    [self dispatch:@"compositionstart" to:[self element] with:{}];
    [self announceInput:@"insertCompositionText" data:@"に" targetRange:CPMakeRange(4, 0)];
    [self composeText:@"に" elementText:@"cafeに" selection:CPMakeRange(5, 0)];
    [self composeText:@"にほ" elementText:@"cafeにほ" selection:CPMakeRange(5, 1)];
    [self changeElementToText:@"cafe日" selection:CPMakeRange(5, 0)];
    [self dispatch:@"compositionend" to:[self element] with:{ data: @"日" }];

    [self assertEvents:[
        { name: @"CompositionStart" },
        { name: @"CompositionText", text: @"に", selection: { location: 1, length: 0 } },
        { name: @"CompositionText", text: @"にほ", selection: { location: 1, length: 1 } },
        { name: @"CompositionEnd", text: @"日" }
    ]];
}

- (void)testASelectionBeyondTheCompositionIsLimitedToIt
{
    [self dispatch:@"compositionstart" to:[self element] with:{}];
    [self composeText:@"xy" elementText:@"cafexy" selection:CPMakeRange(2, 3)];

    [self assertEvents:[
        { name: @"CompositionStart" },
        { name: @"CompositionText", text: @"xy", selection: { location: 0, length: 1 } }
    ]];
}

- (void)testInputReportedByAnotherEventIsIgnored
{
    [self announceInput:@"insertCompositionText" data:@"x" targetRange:nil];
    [self announceInput:@"insertFromComposition" data:@"x" targetRange:nil];
    [self announceInput:@"deleteCompositionText" data:nil targetRange:nil];
    [self reportInput:@"insertFromComposition" data:@"x"];
    [self reportInput:@"deleteCompositionText" data:nil];
    [self reportInput:@"deleteByComposition" data:nil];

    [self assertEvents:[]];
    [self assert:0 equals:callCount];
}

- (void)testARecomposedRangeIsAnnounced
{
    [self announceInput:@"deleteByComposition" data:nil targetRange:CPMakeRange(1, 3)];

    [self assertEvents:[{ name: @"Recompose", range: { location: 1, length: 3 } }]];
}

- (void)testACompositionThatReplacesSelectedTextIsPrecededByItsRange
{
    [self selectRange:CPMakeRange(3, 1)];
    [self dispatch:@"compositionstart" to:[self element] with:{}];

    [self assert:1 equals:callCount];
    [self assertNull:events[0].browserEvent];
    [self assertEvents:[
        { name: @"Recompose", range: { location: 3, length: 1 } },
        { name: @"CompositionStart" }
    ]];

    [self composeText:@"é" elementText:@"café" selection:CPMakeRange(4, 0)];

    [self assertEvents:[{ name: @"CompositionText", text: @"é", selection: { location: 1, length: 0 } }]];
}

/*
    A range would end the composition in progress.
*/
- (void)testASecondCompositionStartHasNoRange
{
    [self dispatch:@"compositionstart" to:[self element] with:{}];
    [self composeText:@"x" elementText:@"cafex" selection:CPMakeRange(5, 0)];
    [self takeEvents];

    [self dispatch:@"compositionstart" to:[self element] with:{}];

    [self assertEvents:[{ name: @"CompositionStart" }]];
}

// MARK: - Selection

- (void)testTheRestoredSelectionIsNotReported
{
    [self dispatch:@"selectionchange" to:page with:{}];

    [self assertEvents:[]];
    [self assert:0 equals:callCount];
}

- (void)testASelectionWithinACompositionIsReportedOnce
{
    [self dispatch:@"compositionstart" to:[self element] with:{}];
    [self composeText:@"xyz" elementText:@"cafexyz" selection:CPMakeRange(7, 0)];
    [self dispatch:@"selectionchange" to:page with:{}];
    [self takeEvents];

    [self selectRange:CPMakeRange(5, 2)];
    [self dispatch:@"selectionchange" to:page with:{}];
    [self dispatch:@"selectionchange" to:page with:{}];

    [self assertEvents:[{ name: @"CompositionSelection", selection: { location: 1, length: 2 } }]];
}

- (void)testASelectionOutsideACompositionRefersToTheElement
{
    [self selectRange:CPMakeRange(1, 2)];
    [self dispatch:@"selectionchange" to:page with:{}];

    [self assertEvents:[{ name: @"CompositionSelection", selection: { location: 1, length: 2 } }]];
}

- (void)testASelectionOutsideTheElementIsIgnored
{
    page.selection.setBaseAndExtent(page.body, 0, page.body, 0);
    [self dispatch:@"selectionchange" to:page with:{}];

    [self assertEvents:[]];
}

@end
