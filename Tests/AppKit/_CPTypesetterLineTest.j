/*
 *  _CPTypesetterLineTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-31.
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

@import <AppKit/CPApplication.j>
@import <AppKit/CPLayoutManager.j>
@import <AppKit/CPTextContainer.j>
@import <AppKit/CPTextStorage.j>
@import <AppKit/CPTypesetter.j>

/*
    Enables tests of lines that CPSimpleTypesetter would not produce, replacing
    its line breaking with given ranges; nil restores it.
*/
@implementation _CPTypesetterLineTestTypesetter : CPSimpleTypesetter
{
    CPArray _lineRanges @accessors(property=lineRanges);
}

- (unsigned)layoutParagraphAtPoint:(CGPoint)lineFragmentOrigin
{
    if (!_lineRanges)
        return [super layoutParagraphAtPoint:lineFragmentOrigin];

    [self beginParagraph];

    var paragraphRange = [[_layout paragraph] range];

    _lineRanges.forEach(function(aRange)
    {
        if (!CPLocationInRange(aRange.location, paragraphRange))
            return;

        [self beginLineWithGlyphAtIndex:aRange.location];
        [self endLineWithGlyphRange:aRange];
    });

    [self endParagraph];

    return [_layout nextGlyphIndex];
}

@end

/*
    Enables a test that CPTypesetter forwards
    layoutCharactersInRange:forLayoutManager:maximumNumberOfLineFragments:, which
    CPLayoutManager sends, to the glyph-based method, implementing only the latter.
*/
@implementation _CPTypesetterLineTestGlyphBasedTypesetter : CPTypesetter

- (void)layoutGlyphsInLayoutManager:(CPLayoutManager)layoutManager
        startingAtGlyphIndex:(unsigned)glyphIndex
        maxNumberOfLineFragments:(unsigned)maxNumLines
        nextGlyphIndex:(UIntegerReference)nextGlyph
{
    [[CPSimpleTypesetter sharedInstance] layoutGlyphsInLayoutManager:layoutManager
                                                startingAtGlyphIndex:glyphIndex
                                            maxNumberOfLineFragments:maxNumLines
                                                      nextGlyphIndex:nextGlyph];
}

@end

/*
    Enables a test that a nested layout pass leaves the outer one intact, laying
    out a second text within each line of the first.
*/
@implementation _CPTypesetterLineTestNestingTypesetter : CPSimpleTypesetter
{
    CPLayoutManager _nestedLayoutManager    @accessors(property=nestedLayoutManager);
    int             _numberOfNestedLayouts  @accessors(readonly, property=numberOfNestedLayouts);
}

- (id)init
{
    if (self = [super init])
        _numberOfNestedLayouts = 0;

    return self;
}

- (float)lineSpacingAfterGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect
{
    if (_nestedLayoutManager && [self layoutManager] !== _nestedLayoutManager)
    {
        var textContainer = [[_nestedLayoutManager textContainers] firstObject];

        [_nestedLayoutManager textContainerChangedGeometry:textContainer];
        [_nestedLayoutManager ensureLayoutForTextContainer:textContainer];
        _numberOfNestedLayouts++;
    }

    return [super lineSpacingAfterGlyphAtIndex:glyphIndex withProposedLineFragmentRect:rect];
}

@end

@implementation _CPTypesetterLineTestFailingTypesetter : CPSimpleTypesetter

- (void)beginParagraph
{
    [CPException raise:CPInternalInconsistencyException reason:@"_CPTypesetterLineTest"];
}

@end

/*
    Characters are 10 points wide and lines 11 points high. Text containers are 110 points wide with 5 points of line
    fragment padding, so an unindented line starts at 5 points and holds 10 characters.
*/
@implementation _CPTypesetterLineTest : OJTestCase
{
    CPFont          font;
    CPArray         containerHeights;
    CPLayoutManager layoutManager;
    CPTextStorage   textStorage;
    CPTypesetter    typesetter;
    JSObject        measuringMethod;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    // Fonts are shared, so a unique name keeps these metrics from leaking into other tests.
    font = [CPFont fontWithName:@"_CPTypesetterLineTest" size:10.0];
    font._ascender = 8.0;
    font._descender = -2.0;
    font._lineHeight = 11.0;

    containerHeights = [1e7];
    typesetter = [[_CPTypesetterLineTestTypesetter alloc] init];

    measuringMethod = class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), function(aReceiver, aSelector, aFont, aSpacing)
    {
        return 10.0 * aReceiver.length;
    });
}

- (void)tearDown
{
    class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), measuringMethod);
}

// MARK: Helpers

- (CPParagraphStyle)styleWithAlignment:(CPTextAlignment)anAlignment
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setAlignment:anAlignment];

    return style;
}

/*
    Indents first lines by 20 points and later lines by 40, with 3 points of space before each paragraph and 7 after it.
*/
- (CPParagraphStyle)styleWithIndentsAndSpacing
{
    var style = [self styleWithAlignment:CPLeftTextAlignment];

    [style setFirstLineHeadIndent:20.0];
    [style setHeadIndent:40.0];
    [style setParagraphSpacing:7.0];
    [style setParagraphSpacingBefore:3.0];

    return style;
}

- (void)layOutString:(CPString)aString style:(CPParagraphStyle)aStyle
{
    layoutManager = [[CPLayoutManager alloc] init];
    textStorage = [[CPTextStorage alloc] initWithString:aString attributes:@{CPFontAttributeName: font, CPParagraphStyleAttributeName: aStyle}];

    [layoutManager setTypesetter:typesetter];

    containerHeights.forEach(function(aHeight)
    {
        var textContainer = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(110.0, aHeight)];

        [textContainer setLineFragmentPadding:5.0];
        [layoutManager addTextContainer:textContainer];
    });

    [textStorage addLayoutManager:layoutManager];
}

/*
    Returns the left edge of each character at someIndexes.
*/
- (CPArray)positionsOfCharactersAtIndexes:(CPArray)someIndexes
{
    return someIndexes.map(function(anIndex)
    {
        var textContainer = [layoutManager textContainerForGlyphAtIndex:anIndex effectiveRange:nil];

        return CGRectGetMinX([layoutManager boundingRectForGlyphRange:CPMakeRange(anIndex, 1) inTextContainer:textContainer]);
    });
}

/*
    Describes each line by its range, text container index, line fragment top and height, and the left edge of its first
    character.
*/
- (CPArray)descriptionsOfLines
{
    var textContainers = [layoutManager textContainers],
        count = [layoutManager firstUnlaidCharacterIndex],
        range = CPMakeRange(0, 0),
        descriptions = [];

    for (var index = 0; index < count; index = CPMaxRange(range))
    {
        var rect = [layoutManager lineFragmentRectForGlyphAtIndex:index effectiveRange:range],
            containerIndex = textContainers.indexOf([layoutManager textContainerForGlyphAtIndex:index effectiveRange:nil]),
            position = [self positionsOfCharactersAtIndexes:[index]][0];

        descriptions.push([CPStringFromRange(range), containerIndex, CGRectGetMinY(rect), CGRectGetHeight(rect), position].join(" "));
    }

    return descriptions;
}

/*
    Edits the text and verifies the resulting incremental layout against a complete one.
*/
- (void)replaceCharactersInRange:(CPRange)aRange withString:(CPString)aString
{
    [textStorage replaceCharactersInRange:aRange withString:aString];

    var descriptions = [self descriptionsOfLines],
        extraRect = CPStringFromRect([layoutManager extraLineFragmentRect]),
        message = @"after a change in " + CPStringFromRange(aRange);

    // Forces a complete layout.
    [layoutManager textContainerChangedGeometry:[[layoutManager textContainers] firstObject]];

    [self assert:[self descriptionsOfLines] equals:descriptions message:message];
    [self assert:CPStringFromRect([layoutManager extraLineFragmentRect]) equals:extraRect message:message];
}

// MARK: Horizontal placement

/*
    The lines are 40, 20, and 20 points wide, excluding trailing spaces.
*/
- (void)testEachGivenLineIsAligned
{
    var alignments = [CPLeftTextAlignment, CPCenterTextAlignment, CPRightTextAlignment, CPJustifiedTextAlignment],
        expectedPositions = [[5.0, 5.0, 5.0], [35.0, 45.0, 45.0], [65.0, 85.0, 85.0], [5.0, 5.0, 5.0]];

    [typesetter setLineRanges:[CPMakeRange(0, 5), CPMakeRange(5, 3), CPMakeRange(8, 2)]];

    for (var i = 0; i < alignments.length; i++)
    {
        [self layOutString:@"aaaa aa aa" style:[self styleWithAlignment:alignments[i]]];

        [self assert:expectedPositions[i] equals:[self positionsOfCharactersAtIndexes:[0, 5, 8]] message:@"alignment " + alignments[i]];
    }
}

/*
    The visible text of the first line is 30 points wide; its only space absorbs the remaining 70.
*/
- (void)testAGivenLineIsJustified
{
    var strings = [@"a b c d", @"a\u00A0b c d"];

    [typesetter setLineRanges:[CPMakeRange(0, 4), CPMakeRange(4, 3)]];

    for (var i = 0; i < strings.length; i++)
    {
        [self layOutString:strings[i] style:[self styleWithAlignment:CPJustifiedTextAlignment]];

        [self assert:[5.0, 95.0, 5.0, 25.0] equals:[self positionsOfCharactersAtIndexes:[0, 2, 4, 6]] message:@"text " + i];
    }
}

/*
    The visible text of the first line is 130 points wide, exceeding the room of 100.
*/
- (void)testALineWiderThanItsRoomIsNotJustified
{
    [typesetter setLineRanges:[CPMakeRange(0, 14), CPMakeRange(14, 1)]];
    [self layOutString:@"aaaaaa aaaaaa a" style:[self styleWithAlignment:CPJustifiedTextAlignment]];

    var usedRect = [layoutManager lineFragmentUsedRectForGlyphAtIndex:0 effectiveRange:nil];

    [self assert:[5.0, 65.0, 75.0] equals:[self positionsOfCharactersAtIndexes:[0, 6, 7]]];
    [self assert:[0.0, 110.0] equals:[CGRectGetMinX(usedRect), CGRectGetWidth(usedRect)]];
}

/*
    "a b" ends its paragraph; "c d" ends at a line separator.
*/
- (void)testTheLastLineOfAParagraphIsNotJustified
{
    [self layOutString:@"a b\nc d\u2028e f" style:[self styleWithAlignment:CPJustifiedTextAlignment]];

    [self assert:[25.0, 95.0, 25.0] equals:[self positionsOfCharactersAtIndexes:[2, 6, 10]]];
}

- (void)testOnlyWrappedLinesAreJustified
{
    var modes = [CPLineBreakByWordWrapping, CPLineBreakByCharWrapping, CPLineBreakByClipping, CPLineBreakByTruncatingTail],
        expectedPositions = [95.0, 95.0, 25.0, 25.0];

    for (var i = 0; i < modes.length; i++)
    {
        var style = [self styleWithAlignment:CPJustifiedTextAlignment];

        [style setLineBreakMode:modes[i]];
        [self layOutString:@"a b\u2028c" style:style];

        [self assert:[expectedPositions[i]] equals:[self positionsOfCharactersAtIndexes:[2]] message:@"mode " + modes[i]];
    }
}

// MARK: Line terminators

- (void)testALineTerminatorContinuesTheParagraph
{
    var terminators = [@"\u000B", @"\u000C", @"\u0085", @"\u2028"];

    for (var i = 0; i < terminators.length; i++)
    {
        [self layOutString:@"a" + terminators[i] + @"b" style:[self styleWithIndentsAndSpacing]];

        [self assert:[@"{0, 2} 0 0 11 25", @"{2, 1} 0 11 11 45"] equals:[self descriptionsOfLines] message:@"terminator " + i];
    }
}

- (void)testAParagraphSeparatorBeginsAParagraph
{
    var separators = [@"\n", @"\r", @"\u2029"];

    for (var i = 0; i < separators.length; i++)
    {
        [self layOutString:@"a" + separators[i] + @"b" style:[self styleWithIndentsAndSpacing]];

        [self assert:[@"{0, 2} 0 0 18 25", @"{2, 1} 0 18 14 25"] equals:[self descriptionsOfLines] message:@"separator " + i];
    }

    [self layOutString:@"a\r\nb" style:[self styleWithIndentsAndSpacing]];
    [self assert:[@"{0, 3} 0 0 18 25", @"{3, 1} 0 18 14 25"] equals:[self descriptionsOfLines]];
}

/*
    The line separator first occupies its own line at the start of the second paragraph, then joins the second paragraph
    to the third.
*/
- (void)testAChangedLineTerminatorChangesTheLinesBelow
{
    [self layOutString:@"a\nbb\ncc\n" style:[self styleWithIndentsAndSpacing]];

    [self replaceCharactersInRange:CPMakeRange(2, 0) withString:@"\u2028"];
    [self assert:[@"{0, 2} 0 0 18 25", @"{2, 1} 0 18 14 25", @"{3, 3} 0 32 18 45", @"{6, 3} 0 50 21 25"] equals:[self descriptionsOfLines]];

    [self replaceCharactersInRange:CPMakeRange(2, 1) withString:@"\n"];
    [self replaceCharactersInRange:CPMakeRange(2, 1) withString:@"\u2028"];
    [self replaceCharactersInRange:CPMakeRange(2, 1) withString:@""];

    [self replaceCharactersInRange:CPMakeRange(4, 1) withString:@"\u2028"];
    [self assert:[@"{0, 2} 0 0 18 25", @"{2, 3} 0 18 14 25", @"{5, 3} 0 32 18 45"] equals:[self descriptionsOfLines]];

    [self replaceCharactersInRange:CPMakeRange(4, 1) withString:@"\r\n"];
    [self replaceCharactersInRange:CPMakeRange(4, 1) withString:@""];
}

// MARK: Text containers

- (void)testAContainerBreakContinuesTheTextInTheNextTextContainer
{
    containerHeights = [1e7, 1e7];

    // Ends the first text container with U+000C, the ASCII "form feed", which advanced a printer to the next page.
    [self layOutString:@"a\u000Cb\nc" style:[self styleWithIndentsAndSpacing]];

    [self assert:[@"{0, 2} 0 0 11 25", @"{2, 2} 1 0 18 45", @"{4, 1} 1 18 14 25"] equals:[self descriptionsOfLines]];
}

- (void)testTheFirstLineOfEachTextContainerBeginsAtItsTop
{
    containerHeights = [1e7, 1e7];
    [self layOutString:@"a\nb\nc" style:[self styleWithAlignment:CPLeftTextAlignment]];
    [[[layoutManager textContainers] firstObject] setMaximumNumberOfLines:1];

    [self assert:[@"{0, 2} 0 0 11 5", @"{2, 2} 1 0 11 5", @"{4, 1} 1 11 11 5"] equals:[self descriptionsOfLines]];
}

/*
    The third line crosses the bottom edge of the first text container, so the fourth starts the second one.
*/
- (void)testLinesMoveBetweenTextContainers
{
    containerHeights = [30.0, 1e7];
    [self layOutString:@"a\nb\nc\nd\ne\nf" style:[self styleWithAlignment:CPLeftTextAlignment]];

    [self assert:[@"{0, 2} 0 0 11 5", @"{2, 2} 0 11 11 5", @"{4, 2} 0 22 11 5", @"{6, 2} 1 0 11 5", @"{8, 2} 1 11 11 5", @"{10, 1} 1 22 11 5"]
          equals:[self descriptionsOfLines]];

    // Adds and removes an empty line in the first text container, then in the second.
    [self replaceCharactersInRange:CPMakeRange(2, 0) withString:@"\n"];
    [self replaceCharactersInRange:CPMakeRange(2, 1) withString:@""];
    [self replaceCharactersInRange:CPMakeRange(8, 0) withString:@"\n"];
    [self replaceCharactersInRange:CPMakeRange(8, 1) withString:@""];
}

/*
    Verifies that the empty line after the text moves to the second text
    container when a line is added above it, and back when that line is removed,
    but stays there after a container break.
*/
- (void)testTheEmptyLineAfterTheTextMovesBetweenTextContainers
{
    var strings = [@"a\nb\n", @"a\nb\u000C"],
        expectedIndexes = [[0, 1, 0], [1, 1, 1]];

    containerHeights = [30.0, 1e7];

    for (var i = 0; i < strings.length; i++)
    {
        [self layOutString:strings[i] style:[self styleWithAlignment:CPLeftTextAlignment]];

        var textContainers = [layoutManager textContainers],
            indexes = [textContainers.indexOf([layoutManager extraLineFragmentTextContainer])];

        [self replaceCharactersInRange:CPMakeRange(2, 0) withString:@"\n"];
        indexes.push(textContainers.indexOf([layoutManager extraLineFragmentTextContainer]));

        [self replaceCharactersInRange:CPMakeRange(2, 1) withString:@""];
        indexes.push(textContainers.indexOf([layoutManager extraLineFragmentTextContainer]));

        [self assert:expectedIndexes[i] equals:indexes message:@"text " + i];
    }
}

// MARK: The empty line after the text

- (void)testOnlyAnEmptyOrTerminatedTextHasAnExtraLineFragment
{
    var strings = [@"", @"a", @"a ", @"a\n", @"a\u2028", @"a\u000C"],
        expectedResults = [YES, NO, NO, YES, YES, YES];

    for (var i = 0; i < strings.length; i++)
    {
        [self layOutString:strings[i] style:[self styleWithAlignment:CPLeftTextAlignment]];

        [self assert:expectedResults[i] equals:!![layoutManager extraLineFragmentTextContainer] message:@"text " + i];
    }
}

- (void)testTheExtraLineFragmentIsAligned
{
    var alignments = [CPLeftTextAlignment, CPCenterTextAlignment, CPRightTextAlignment, CPJustifiedTextAlignment, CPNaturalTextAlignment],
        expectedPositions = [0.0, 50.0, 100.0, 0.0, 0.0];

    for (var i = 0; i < alignments.length; i++)
    {
        [self layOutString:@"a\n" style:[self styleWithAlignment:alignments[i]]];

        [self assert:CPStringFromRect(CGRectMake(expectedPositions[i], 11.0, 10.0, 11.0))
              equals:CPStringFromRect([layoutManager extraLineFragmentUsedRect])
             message:@"alignment " + alignments[i]];
    }
}

/*
    Verifies that the extra line fragment starts a new paragraph after a line
    feed (applying paragraph spacing before and first-line indent), yet continues
    the current paragraph after a line separator (U+2028) or container break
    (U+000C).
*/
- (void)testTheExtraLineFragmentHasTheIndentAndSpacingOfItsParagraph
{
    var strings = [@"a\n", @"a\u2028", @"a\u000C"],
        expectedRects = [CGRectMake(0.0, 18.0, 110.0, 14.0), CGRectMake(0.0, 11.0, 110.0, 11.0), CGRectMake(0.0, 0.0, 110.0, 11.0)],
        expectedUsedRects = [CGRectMake(20.0, 21.0, 10.0, 11.0), CGRectMake(40.0, 11.0, 10.0, 11.0), CGRectMake(40.0, 0.0, 10.0, 11.0)];

    containerHeights = [1e7, 1e7];

    for (var i = 0; i < strings.length; i++)
    {
        [self layOutString:strings[i] style:[self styleWithIndentsAndSpacing]];

        [self assert:CPStringFromRect(expectedRects[i]) equals:CPStringFromRect([layoutManager extraLineFragmentRect]) message:@"text " + i];
        [self assert:CPStringFromRect(expectedUsedRects[i]) equals:CPStringFromRect([layoutManager extraLineFragmentUsedRect]) message:@"text " + i];
    }
}

- (void)testDeletingTheTextLeavesOnlyTheExtraLineFragment
{
    [self layOutString:@"a\nb\n" style:[self styleWithAlignment:CPLeftTextAlignment]];
    [self replaceCharactersInRange:CPMakeRange(0, 4) withString:@""];

    [self assert:[] equals:[self descriptionsOfLines]];
    [self assert:[[layoutManager textContainers] firstObject] same:[layoutManager extraLineFragmentTextContainer]];
    [self assert:0.0 equals:CGRectGetMinY([layoutManager extraLineFragmentRect])];
}

// MARK: The layout in progress

- (void)testALayoutEndsAfterItsMaximumNumberOfLines
{
    var nextIndex = CPNotFound;

    [self layOutString:@"a\nb\nc\n" style:[self styleWithAlignment:CPLeftTextAlignment]];

    // Leaves only the first of the three lines, since storing a line discards those after it.
    [typesetter layoutGlyphsInLayoutManager:layoutManager startingAtGlyphIndex:0 maxNumberOfLineFragments:1 nextGlyphIndex:@ref(nextIndex)];

    [self assert:2 equals:nextIndex];
    [self assert:2 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assertNull:[layoutManager extraLineFragmentTextContainer]];

    [typesetter layoutGlyphsInLayoutManager:layoutManager startingAtGlyphIndex:2 maxNumberOfLineFragments:-1 nextGlyphIndex:@ref(nextIndex)];

    [self assert:6 equals:nextIndex];
    [self assert:[@"{0, 2} 0 0 11 5", @"{2, 2} 0 11 11 5", @"{4, 2} 0 22 11 5"] equals:[self descriptionsOfLines]];
    [self assert:[[layoutManager textContainers] firstObject] same:[layoutManager extraLineFragmentTextContainer]];
}

/*
    Verifies that a layout pass starting after a container break (U+000C) begins
    in the next text container, although the preceding one has room left.
*/
- (void)testALayoutContinuesAfterAContainerBreakInTheNextTextContainer
{
    containerHeights = [1e7, 1e7];
    [self layOutString:@"a\u000Cb" style:[self styleWithAlignment:CPLeftTextAlignment]];

    [typesetter layoutGlyphsInLayoutManager:layoutManager startingAtGlyphIndex:0 maxNumberOfLineFragments:1 nextGlyphIndex:nil];
    [typesetter layoutGlyphsInLayoutManager:layoutManager startingAtGlyphIndex:2 maxNumberOfLineFragments:-1 nextGlyphIndex:nil];

    [self assert:[@"{0, 2} 0 0 11 5", @"{2, 1} 1 0 11 5"] equals:[self descriptionsOfLines]];
}

/*
    Verifies that a layout request covers entire paragraphs, even if it names a
    single character or a maximum number of lines.
*/
- (void)testARangeOfCharactersIsLaidOutInEntireParagraphs
{
    var layOut = function(aRange, aMaximum)
        {
            return CPStringFromRange([typesetter layoutCharactersInRange:aRange forLayoutManager:layoutManager maximumNumberOfLineFragments:aMaximum]);
        };

    // Divides the second paragraph into two lines with U+2028 (line separator), which does not end a paragraph.
    [self layOutString:@"a\nb\u2028c\nd" style:[self styleWithAlignment:CPLeftTextAlignment]];

    [self assert:@"{2, 4}" equals:layOut(CPMakeRange(4, 1), -1)];
    [self assert:6 equals:[layoutManager firstUnlaidCharacterIndex]];

    [self assert:@"{0, 2}" equals:layOut(CPMakeRange(0, 7), 1) message:@"a maximum of one line"];
    [self assert:@"{0, 6}" equals:layOut(CPMakeRange(0, 7), 2) message:@"a maximum of two lines"];
    [self assert:@"{0, 7}" equals:layOut(CPMakeRange(0, 7), -1)];
}

- (void)testATypesetterCanImplementOnlyTheGlyphBasedMethod
{
    typesetter = [[_CPTypesetterLineTestGlyphBasedTypesetter alloc] init];

    [self layOutString:@"a\nb\nc" style:[self styleWithIndentsAndSpacing]];
    [self assert:[@"{0, 2} 0 0 18 25", @"{2, 2} 0 18 21 25", @"{4, 1} 0 39 14 25"] equals:[self descriptionsOfLines]];

    [self replaceCharactersInRange:CPMakeRange(3, 0) withString:@"\n"];
    [self replaceCharactersInRange:CPMakeRange(3, 1) withString:@""];
}

- (void)testEveryLineBeginsWhereThePrecedingOneEnds
{
    // Leaves out the space, then leaves out the first letter, then begins with an empty line.
    var lineRanges = [[CPMakeRange(0, 2), CPMakeRange(3, 2)], [CPMakeRange(1, 4)], [CPMakeRange(0, 0), CPMakeRange(0, 5)]];

    for (var i = 0; i < lineRanges.length; i++)
    {
        [typesetter setLineRanges:lineRanges[i]];

        [self assertThrows:function() { [self layOutString:@"aa aa" style:[self styleWithAlignment:CPLeftTextAlignment]]; }];
        [self assert:0 equals:[layoutManager firstUnlaidCharacterIndex] message:@"lines " + i];
    }
}

/*
    Line spacing is 9 points in the nested text and 4 points in the outer one.
*/
- (void)testALayoutCanStartDuringAnother
{
    var firstStyle = [self styleWithAlignment:CPLeftTextAlignment],
        secondStyle = [self styleWithAlignment:CPRightTextAlignment];

    [firstStyle setLineSpacing:9.0];
    [secondStyle setLineSpacing:4.0];

    typesetter = [[_CPTypesetterLineTestNestingTypesetter alloc] init];
    [self layOutString:@"a\nbb\ncc" style:firstStyle];

    var nestedLayoutManager = layoutManager;

    [typesetter setNestedLayoutManager:nestedLayoutManager];
    [self layOutString:@"d\ne" style:secondStyle];

    [self assert:2 equals:[typesetter numberOfNestedLayouts]];
    [self assert:[@"{0, 2} 0 0 15 95", @"{2, 1} 0 15 15 95"] equals:[self descriptionsOfLines]];

    layoutManager = nestedLayoutManager;
    [self assert:[@"{0, 2} 0 0 20 5", @"{2, 3} 0 20 20 5", @"{5, 2} 0 40 20 5"] equals:[self descriptionsOfLines]];
}

- (void)testATypesetterRefersToNoTextAfterALayout
{
    [self layOutString:@"a" style:[self styleWithAlignment:CPLeftTextAlignment]];

    [self assertNull:[typesetter layoutManager]];
    [self assertNull:[typesetter currentTextContainer]];
    [self assertNull:[typesetter textContainers]];
}

- (void)testATypesetterRefersToNoTextAfterAnException
{
    var exception = nil;

    typesetter = [[_CPTypesetterLineTestFailingTypesetter alloc] init];

    try
    {
        [self layOutString:@"a" style:[self styleWithAlignment:CPLeftTextAlignment]];
    }
    catch (anException)
    {
        exception = anException;
    }

    [self assert:CPInternalInconsistencyException equals:[exception name]];
    [self assertNull:[typesetter layoutManager]];
}

@end
