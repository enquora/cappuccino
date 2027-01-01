/*
 *  CPTypesetterTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-23.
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
@import <AppKit/CPTextAttachment.j>
@import <AppKit/CPTextContainer.j>
@import <AppKit/CPTextList.j>
@import <AppKit/CPTextView.j>
@import <AppKit/CPTypesetter.j>

/*
    The most lines the typesetter lays out in one pass of these tests. No text here needs as many.
*/
var CPTypesetterTestMaximumLineCount = 20;

/*
    Stops after a fixed number of lines, so a test of text that would be laid out without end fails
    and does not hang.
*/
@implementation _CPTypesetterTestLimitedTypesetter : CPSimpleTypesetter

- (void)layoutGlyphsInLayoutManager:(CPLayoutManager)layoutManager
        startingAtGlyphIndex:(unsigned)glyphIndex
        maxNumberOfLineFragments:(unsigned)maxNumLines
        nextGlyphIndex:(UIntegerReference)nextGlyph
{
    [super layoutGlyphsInLayoutManager:layoutManager
                  startingAtGlyphIndex:glyphIndex
              maxNumberOfLineFragments:CPTypesetterTestMaximumLineCount
                        nextGlyphIndex:nextGlyph];
}

@end

/*
    Puts 7 points of space before a paragraph, whatever its style says. It notes the glyphs and the rectangles that it
    is asked about.
*/
@implementation _CPTypesetterTestSpacingTypesetter : CPSimpleTypesetter
{
    CPArray _questions @accessors(readonly, property=questions);
}

- (id)init
{
    if (self = [super init])
        _questions = [];

    return self;
}

- (float)paragraphSpacingBeforeGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect
{
    _questions.push(glyphIndex + @" " + CPStringFromRect(rect));

    return 7.0;
}

@end

/*
    Notes the writing direction for which it is asked to find each tab stop.
*/
@implementation _CPTypesetterTestTabTypesetter : CPSimpleTypesetter
{
    CPArray _directions @accessors(readonly, property=directions);
}

- (id)init
{
    if (self = [super init])
        _directions = [];

    return self;
}

- (CPTextTab)textTabForWidth:(double)aWidth writingDirection:(CPWritingDirection)direction
{
    _directions.push(direction);

    return [super textTabForWidth:aWidth writingDirection:direction];
}

@end

/*
    Fills the rest of its line, half as high as it is wide, and records its last arguments.
*/
@implementation _CPTypesetterTestFittingAttachment : CPTextAttachment
{
    CPArray _lastArguments @accessors(readonly, property=lastArguments);
}

- (CGRect)attachmentBoundsForTextContainer:(CPTextContainer)aTextContainer
                      proposedLineFragment:(CGRect)aRect
                             glyphPosition:(CGPoint)aPoint
                            characterIndex:(unsigned)anIndex
{
    var width = CGRectGetWidth(aRect) - [aTextContainer lineFragmentPadding] - aPoint.x;

    _lastArguments = [aTextContainer, CPStringFromRect(aRect), CPStringFromPoint(aPoint), anIndex];

    return CGRectMake(0.0, 0.0, width, width / 2.0);
}

@end

/*
    The container is 300 points wide and its line fragment padding is 5 points, so a line has 290
    points of room, and an unindented line starts at 5. Without a browser, text has no size: letters
    are 0 points wide, and the minimum line height gives the lines their height. A test that needs
    wider letters sends -makeLettersTenPointsWide first.
*/
@implementation CPTypesetterTest : OJTestCase
{
    CPTextContainer container;
    CPLayoutManager layoutManager;
    CPTextStorage   textStorage;
    JSObject        measuringMethod;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    container = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(300.0, 1e7)];
    layoutManager = [[CPLayoutManager alloc] init];
    textStorage = [[CPTextStorage alloc] init];

    [container setLineFragmentPadding:5.0];
    [layoutManager setTypesetter:[[_CPTypesetterTestLimitedTypesetter alloc] init]];
    [layoutManager addTextContainer:container];
    [textStorage addLayoutManager:layoutManager];
}

- (void)tearDown
{
    if (measuringMethod)
        class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), measuringMethod);
}

// MARK: Helpers

/*
    Measures each character as 10 points wide and adds its kerning. A line end has no width, as in a browser.
    -tearDown puts the method that measures text back.
*/
- (void)makeLettersTenPointsWide
{
    measuringMethod = class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), function(aReceiver, aSelector, aFont, aSpacing)
    {
        return (10.0 + (aSpacing && parseFloat(aSpacing.letterSpacing) || 0.0)) * aReceiver.replace(/\n/g, "").length;
    });
}

- (CPParagraphStyle)styleWithFirstLineHeadIndent:(float)aFirstLineHeadIndent headIndent:(float)aHeadIndent tailIndent:(float)aTailIndent
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setFirstLineHeadIndent:aFirstLineHeadIndent];
    [style setHeadIndent:aHeadIndent];
    [style setTailIndent:aTailIndent];
    [style setMinimumLineHeight:20.0];

    return style;
}

/*
    The style of an item in a list of one level: the marker stands at 11 points, and the text at 36.
*/
- (CPParagraphStyle)listItemStyleWithTailIndent:(float)aTailIndent
{
    var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:36.0 tailIndent:aTailIndent];

    [style setTabStops:[[[CPTextTab alloc] initWithType:CPLeftTabStopType location:11.0],
                        [[CPTextTab alloc] initWithType:CPLeftTabStopType location:36.0]]];

    return style;
}

- (CPView)viewWithSize:(CGSize)aSize
{
    return [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, aSize.width, aSize.height)];
}

/*
    Returns an attachment with a fixed size and no image, so that no image needs to load.
*/
- (CPTextAttachment)attachmentWithSize:(CGSize)aSize
{
    var attachment = [[CPTextAttachment alloc] initWithData:nil ofType:@"image/png"];

    [attachment setBounds:CGRectMake(0.0, 0.0, aSize.width, aSize.height)];

    return attachment;
}

/*
    Lays out aString in one paragraph style. Each attachment character stands for the next of
    someAttachments, which are attachments or views.
*/
- (void)layOutString:(CPString)aString attachments:(CPArray)someAttachments style:(CPParagraphStyle)aStyle
{
    var text = [[CPAttributedString alloc] initWithString:@""],
        pieces = aString.split(_CPAttachmentCharacterAsString);

    for (var i = 0; i < pieces.length; i++)
    {
        if (pieces[i].length)
            [text appendAttributedString:[[CPAttributedString alloc] initWithString:pieces[i]]];

        if (i < someAttachments.length)
            [text appendAttributedString:[CPTextStorage attributedStringWithAttachment:someAttachments[i]]];
    }

    [text addAttribute:CPParagraphStyleAttributeName value:aStyle range:CPMakeRange(0, [text length])];
    [textStorage replaceCharactersInRange:CPMakeRange(0, [textStorage length]) withAttributedString:text];
}

/*
    Returns the upper left corner of the text in a line fragment. The used rectangle begins with the padding.
*/
- (CGPoint)originOfLineFragmentAtIndex:(unsigned)anIndex
{
    var rect = [layoutManager lineFragmentUsedRectForGlyphAtIndex:anIndex effectiveRange:nil];

    return CGPointMake(CGRectGetMinX(rect) + [container lineFragmentPadding], CGRectGetMinY(rect));
}

- (void)assertOrigin:(CGPoint)anOrigin ofLineFragmentAtIndex:(unsigned)anIndex
{
    [self assert:CPStringFromPoint(anOrigin) equals:CPStringFromPoint([self originOfLineFragmentAtIndex:anIndex])];
}

- (void)assertRange:(CPRange)aRange ofLineFragmentAtIndex:(unsigned)anIndex
{
    var range = CPMakeRange(CPNotFound, 0);

    [layoutManager lineFragmentRectForGlyphAtIndex:anIndex effectiveRange:range];

    [self assert:CPStringFromRange(aRange) equals:CPStringFromRange(range)];
}

- (float)displayedWidthOfAttachment:(CPTextAttachment)anAttachment
{
    return [[anAttachment _attachmentView] frameSize].width;
}

// MARK: Attachments that are too wide

- (void)testViewWiderThanTheIndentsStaysOnItsLine
{
    var style = [self styleWithFirstLineHeadIndent:36.0 headIndent:36.0 tailIndent:0.0],
        range = CPMakeRange(CPNotFound, 0);

    [self makeLettersTenPointsWide];

    // Narrower than the container's 290 points, and wider than the 254 between the indents.
    [self layOutString:_CPAttachmentCharacterAsString + @"b" attachments:[[self viewWithSize:CGSizeMake(280.0, 50.0)]] style:style];

    [layoutManager lineFragmentRectForGlyphAtIndex:0 effectiveRange:range];

    [self assert:0 equals:range.location message:@"the view has a line fragment"];
    [self assert:1 equals:range.length];
    [self assertOrigin:CGPointMake(41.0, 0.0) ofLineFragmentAtIndex:0];
    [self assertOrigin:CGPointMake(41.0, 50.0) ofLineFragmentAtIndex:1];
}

- (void)testViewWiderThanTheIndentsMovesBelowTheMarkerOfAListItem
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"\t1.\t" + _CPAttachmentCharacterAsString + @"b"
           attachments:[[self viewWithSize:CGSizeMake(280.0, 50.0)]]
                 style:[self listItemStyleWithTailIndent:0.0]];

    [self assertOrigin:CGPointMake(5.0, 0.0) ofLineFragmentAtIndex:0];
    [self assertOrigin:CGPointMake(41.0, 20.0) ofLineFragmentAtIndex:4];
    [self assertOrigin:CGPointMake(41.0, 70.0) ofLineFragmentAtIndex:5];
}

- (void)testViewWiderThanTheContainerGetsALineOfItsOwn
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"ab" + _CPAttachmentCharacterAsString + @"cd"
           attachments:[[self viewWithSize:CGSizeMake(400.0, 50.0)]]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    [self assertOrigin:CGPointMake(5.0, 0.0) ofLineFragmentAtIndex:0];
    [self assertOrigin:CGPointMake(5.0, 20.0) ofLineFragmentAtIndex:2];
    [self assertOrigin:CGPointMake(5.0, 70.0) ofLineFragmentAtIndex:3];
}

// MARK: The size of an image

- (void)testImageWiderThanItsLineKeepsItsSize
{
    var attachment = [self attachmentWithSize:CGSizeMake(1000.0, 500.0)];

    [self layOutString:@"\t1.\t" + _CPAttachmentCharacterAsString attachments:[attachment] style:[self listItemStyleWithTailIndent:-20.0]];

    [self assert:CPStringFromSize(CGSizeMake(1000.0, 500.0)) equals:CPStringFromSize([[attachment _attachmentView] frameSize])];
    [self assertRange:CPMakeRange(0, 4) ofLineFragmentAtIndex:0];
    [self assertRange:CPMakeRange(4, 1) ofLineFragmentAtIndex:4];
    [self assert:[41.0, 1000.0] equals:[self extentOfCharacterAtIndex:4]];
}

- (void)testImagesWiderThanTheirLinesStandBelowEachOther
{
    var first = [self attachmentWithSize:CGSizeMake(1000.0, 500.0)],
        second = [self attachmentWithSize:CGSizeMake(1000.0, 500.0)];

    [self layOutString:_CPAttachmentCharacterAsString + _CPAttachmentCharacterAsString
           attachments:[first, second]
                 style:[self styleWithFirstLineHeadIndent:36.0 headIndent:36.0 tailIndent:0.0]];

    [self assertOrigin:CGPointMake(41.0, 0.0) ofLineFragmentAtIndex:0];
    [self assertOrigin:CGPointMake(41.0, 500.0) ofLineFragmentAtIndex:1];
}

- (void)testImageKeepsItsSizeWhereTheLineHasRoom
{
    var attachment = [self attachmentWithSize:CGSizeMake(200.0, 100.0)];

    // The first line has 290 points of room. A line of its own would have only 90.
    [self layOutString:@"a" + _CPAttachmentCharacterAsString
           attachments:[attachment]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:200.0 tailIndent:0.0]];

    [self assert:200.0 equals:[self displayedWidthOfAttachment:attachment]];
    [self assertOrigin:CGPointMake(5.0, 0.0) ofLineFragmentAtIndex:1];
}

/*
    The attachment starts at 41 points and leaves the 5 points of line fragment padding at the right edge.
*/
- (void)testAnAttachmentCanFitItselfToItsLine
{
    var attachment = [[_CPTypesetterTestFittingAttachment alloc] initWithData:nil ofType:@"image/png"];

    [self layOutString:@"\t1.\t" + _CPAttachmentCharacterAsString attachments:[attachment] style:[self listItemStyleWithTailIndent:0.0]];

    [self assertRange:CPMakeRange(0, 5) ofLineFragmentAtIndex:4];
    [self assert:[41.0, 254.0] equals:[self extentOfCharacterAtIndex:4]];
    [self assert:CPStringFromSize(CGSizeMake(254.0, 127.0)) equals:CPStringFromSize([[attachment _attachmentView] frameSize])];
    [self assert:127.0 equals:CGRectGetHeight([layoutManager lineFragmentRectForGlyphAtIndex:4 effectiveRange:nil])];

    [container setContainerSize:CGSizeMake(200.0, 1e7)];
    [self assert:CPStringFromSize(CGSizeMake(154.0, 77.0)) equals:CPStringFromSize([[attachment _attachmentView] frameSize])];
}

/*
    The font's ascender is 8 points, and the second line starts at 11. In the second text, written from right to left,
    the attachment lies to the left of the letter at the right margin.
*/
- (void)testAnAttachmentReceivesItsPlaceInTheLine
{
    var strings = [@"a\nb" + _CPAttachmentCharacterAsString, @"a\n\u05D0" + _CPAttachmentCharacterAsString],
        expectedPositions = [CGPointMake(15.0, 8.0), CGPointMake(285.0, 8.0)],
        style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0];

    [style setMinimumLineHeight:0.0];
    [self makeLettersTenPointsWide];

    for (var i = 0; i < strings.length; i++)
    {
        var attachment = [[_CPTypesetterTestFittingAttachment alloc] initWithData:nil ofType:@"image/png"];

        [self layOutString:strings[i] attachments:[attachment] style:style];
        [textStorage addAttribute:CPFontAttributeName
                            value:[self fontOfSize:10.0 ascender:8.0 descender:-2.0 lineHeight:11.0]
                            range:CPMakeRange(0, 4)];

        [self assert:[container, CPStringFromRect(CGRectMake(0.0, 11.0, 300.0, 11.0)), CPStringFromPoint(expectedPositions[i]), 3]
              equals:[attachment lastArguments]
             message:@"text " + i];
    }
}

/*
    The font needs 8 points above the baseline and 3 below it; the attachment spans 25 above and 5 below.
*/
- (void)testAnAttachmentCanExtendBelowTheBaseline
{
    var attachment = [[CPTextAttachment alloc] initWithData:nil ofType:@"image/png"];

    [attachment setBounds:CGRectMake(0.0, -5.0, 20.0, 30.0)];
    [self layOutString:@"a" + _CPAttachmentCharacterAsString views:[attachment] minimumLineHeight:0.0 maximumLineHeight:0.0];

    [self assert:[30.0, 25.0] equals:[self heightAndBaselineOfLineAtIndex:0]];
}

// MARK: The width of the container

/*
    29 letters fit into a line. "seven" does not fit behind the first six words, and starts a new line. With
    a width of 0 or less there is no limit, and the text stays on one line.
*/
- (void)testTextDoesNotWrapWithoutALimitToTheWidth
{
    var widths = [300.0, 0.0, 300.0, -1.0];

    [self makeLettersTenPointsWide];
    [self layOutString:@"one two three four five six seven eight"
           attachments:[]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    for (var i = 0; i < widths.length; i++)
    {
        [container setSize:CGSizeMake(widths[i], 1e7)];

        if (widths[i] > 0.0)
            [self assertRange:CPMakeRange(28, 11) ofLineFragmentAtIndex:28];
        else
            [self assertRange:CPMakeRange(0, 39) ofLineFragmentAtIndex:28];
    }
}

/*
    A selection that goes on in the next line reaches to the right edge of the container. A container
    without a limit is as wide as a new one, which has a width of 1e7.
*/
- (void)testASelectionReachesTheEdgeOfTheContainer
{
    var widths = [300.0, 0.0],
        expectedWidths = [295.0, 1e7 - 5.0];

    [self makeLettersTenPointsWide];
    [self layOutString:@"one\ntwo"
           attachments:[]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    for (var i = 0; i < widths.length; i++)
    {
        [container setSize:CGSizeMake(widths[i], 1e7)];

        var rects = [layoutManager rectArrayForCharacterRange:CPMakeRange(0, 7)
                                 withinSelectedCharacterRange:CPMakeRange(0, 7)
                                              inTextContainer:container
                                                    rectCount:nil];

        [self assert:2 equals:rects.length];
        [self assert:expectedWidths[i] equals:CGRectGetWidth(rects[0])];
    }
}

// MARK: The maximum number of lines

/*
    Two of these words fit into a line, with the space after each.
*/
- (void)testWrappedLinesCountTowardsTheMaximum
{
    var maximums = [1, 2, 3, 0],
        expectedEnds = [22, 44, 54, 54];

    [self makeLettersTenPointsWide];
    [self layOutString:@"aaaaaaaaaa bbbbbbbbbb cccccccccc dddddddddd eeeeeeeeee"
           attachments:[]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    for (var i = 0; i < maximums.length; i++)
    {
        [container setMaximumNumberOfLines:maximums[i]];

        [self assert:expectedEnds[i]
              equals:[layoutManager firstUnlaidCharacterIndex]
             message:@"maximum " + maximums[i]];
    }
}

/*
    The text container always holds three lines. When a line is added or removed, the text after it moves
    down or up, and the last line changes. The layout then begins in the middle of the text, where the lines
    before the change count as well.
*/
- (void)testAChangeOfTheTextKeepsTheMaximumNumberOfLines
{
    [container setMaximumNumberOfLines:3];
    [self layOutString:@"one\ntwo\nthree\nfour\nfive"
           attachments:[]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    [self assert:14 equals:[layoutManager firstUnlaidCharacterIndex]];

    // Nothing has changed, so no line is added.
    [layoutManager _validateLayoutAndGlyphs];
    [self assert:14 equals:[layoutManager firstUnlaidCharacterIndex]];

    // An empty line before "three", and back.
    [textStorage replaceCharactersInRange:CPMakeRange(8, 0) withString:@"\n"];
    [self assert:9 equals:[layoutManager firstUnlaidCharacterIndex]];

    [textStorage replaceCharactersInRange:CPMakeRange(8, 1) withString:@""];
    [self assert:14 equals:[layoutManager firstUnlaidCharacterIndex]];

    // Without "one", "four" becomes the third line.
    [textStorage replaceCharactersInRange:CPMakeRange(0, 4) withString:@""];
    [self assert:15 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assertOrigin:CGPointMake(5.0, 40.0) ofLineFragmentAtIndex:10];

    // A change in "five", which has no line.
    [textStorage replaceCharactersInRange:CPMakeRange(17, 0) withString:@"\n\n"];
    [self assert:15 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assertOrigin:CGPointMake(5.0, 40.0) ofLineFragmentAtIndex:10];
}

/*
    The empty line after a final line end is a line as well, and has no place in a text container that is full.
*/
- (void)testTheEmptyLastLineCountsTowardsTheMaximum
{
    [container setMaximumNumberOfLines:1];
    [self layOutString:@"one\n"
           attachments:[]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    [self assert:4 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assertNull:[layoutManager extraLineFragmentTextContainer]];

    [container setMaximumNumberOfLines:2];

    [self assert:4 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assert:container same:[layoutManager extraLineFragmentTextContainer]];
}

/*
    The point is after the last character that is laid out, so the fraction is 1. The insertion point then goes
    to 8, or to 18.
*/
- (void)testAPointBelowTheLastLineIsTheEndOfTheLaidOutText
{
    var maximums = [2, 0],
        expectedIndexes = [7, 17];

    [self layOutString:@"one\ntwo\nthree\nfour"
           attachments:[]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    for (var i = 0; i < maximums.length; i++)
    {
        var fraction = [];

        [container setMaximumNumberOfLines:maximums[i]];

        [self assert:expectedIndexes[i]
              equals:[layoutManager glyphIndexForPoint:CGPointMake(10.0, 1000.0) inTextContainer:container fractionOfDistanceThroughGlyph:fraction]
             message:@"maximum " + maximums[i]];
        [self assert:1.0 equals:fraction[0] message:@"fraction, maximum " + maximums[i]];
    }
}

// MARK: The rectangles of a line

/*
    Returns where a rectangle begins, and its width.
*/
- (CPArray)extentOfRect:(CGRect)aRect
{
    return [CGRectGetMinX(aRect), CGRectGetWidth(aRect)];
}

- (CPArray)extentOfLineAtIndex:(unsigned)anIndex
{
    return [self extentOfRect:[layoutManager lineFragmentRectForGlyphAtIndex:anIndex effectiveRange:nil]];
}

- (CPArray)usedExtentOfLineAtIndex:(unsigned)anIndex
{
    return [self extentOfRect:[layoutManager lineFragmentUsedRectForGlyphAtIndex:anIndex effectiveRange:nil]];
}

/*
    The paragraph is indented by 40 points, so 250 are left. The text is 30 points wide, and the padding at its
    two ends 10.
*/
- (void)testTheUsedRectangleFollowsTheAlignment
{
    var alignments = [CPLeftTextAlignment, CPCenterTextAlignment, CPRightTextAlignment, CPJustifiedTextAlignment],
        expectedOrigins = [40.0, 150.0, 260.0, 40.0];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < alignments.length; i++)
    {
        var style = [self styleWithFirstLineHeadIndent:40.0 headIndent:40.0 tailIndent:0.0],
            message = @"alignment " + alignments[i];

        [style setAlignment:alignments[i]];
        [self layOutString:@"abc" attachments:[] style:style];

        [self assert:[0.0, 300.0] equals:[self extentOfLineAtIndex:0] message:message];
        [self assert:[expectedOrigins[i], 40.0] equals:[self usedExtentOfLineAtIndex:0] message:message];
    }
}

/*
    The justified text fills the room between the margins, and the space at the end of the line stands outside
    them. The view is wider than the text container.
*/
- (void)testTheUsedRectangleStaysInTheLine
{
    [self makeLettersTenPointsWide];

    [self layOutString:@"aaaaaaaaaa bbbbbbbbbb cccccccccc" attachments:[] style:[self styleWithAlignment:CPJustifiedTextAlignment]];
    [self assert:[0.0, 300.0] equals:[self usedExtentOfLineAtIndex:0]];
    [self assert:[0.0, 110.0] equals:[self usedExtentOfLineAtIndex:22]];

    [self layOutString:_CPAttachmentCharacterAsString
           attachments:[[self viewWithSize:CGSizeMake(400.0, 50.0)]]
                 style:[self styleWithAlignment:CPCenterTextAlignment]];
    [self assert:[0.0, 300.0] equals:[self extentOfLineAtIndex:0]];
    [self assert:[0.0, 300.0] equals:[self usedExtentOfLineAtIndex:0]];
}

/*
    The longer line is 60 points wide.
*/
- (void)testTheUsedRectangleOfATextContainerIsAroundItsLines
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"abc\nabcdef" attachments:[] style:[self styleWithAlignment:CPRightTextAlignment]];

    [self assert:[230.0, 70.0] equals:[self extentOfRect:[layoutManager usedRectForTextContainer:container]]];
}

/*
    The empty line holds no glyphs, so it uses only the padding.
*/
- (void)testTheEmptyLastLineIsAsWideAsItsTextContainer
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"abc\n" attachments:[] style:[self styleWithAlignment:CPLeftTextAlignment]];

    [self assert:[0.0, 300.0] equals:[self extentOfRect:[layoutManager extraLineFragmentRect]]];
    [self assert:[0.0, 10.0] equals:[self extentOfRect:[layoutManager extraLineFragmentUsedRect]]];
}

// MARK: Line break modes

- (void)layOutString:(CPString)aString lineBreakMode:(CPLineBreakMode)aMode
{
    var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0];

    [style setLineBreakMode:aMode];
    [self layOutString:aString attachments:[] style:style];
}

- (CPString)lettersWithCount:(int)aCount
{
    return new Array(aCount + 1).join("a");
}

/*
    Returns the range of each line fragment. Each line has one.
*/
- (CPArray)rangesOfLineFragments
{
    var ranges = [],
        range = CPMakeRange(0, 0),
        count = [layoutManager firstUnlaidCharacterIndex];

    for (var i = 0; i < count; i = MAX(i + 1, CPMaxRange(range)))
    {
        [layoutManager lineFragmentRectForGlyphAtIndex:i effectiveRange:range];
        ranges.push(CPStringFromRange(range));
    }

    return ranges;
}

/*
    Returns where a character begins, and its width.
*/
- (CPArray)extentOfCharacterAtIndex:(unsigned)anIndex
{
    var rect = [layoutManager boundingRectForGlyphRange:CPMakeRange(anIndex, 1) inTextContainer:container];

    return [CGRectGetMinX(rect), CGRectGetWidth(rect)];
}

/*
    29 letters fit into a line.
*/
- (void)testEachModeBreaksTheLinesOfAParagraphInItsOwnWay
{
    var modes = [CPLineBreakByWordWrapping, CPLineBreakByCharWrapping, CPLineBreakByClipping,
                 CPLineBreakByTruncatingHead, CPLineBreakByTruncatingTail, CPLineBreakByTruncatingMiddle],
        expectedRanges = [[@"{0, 22}", @"{22, 22}", @"{44, 2}"],
                          [@"{0, 29}", @"{29, 15}", @"{44, 2}"],
                          [@"{0, 44}", @"{44, 2}"],
                          [@"{0, 44}", @"{44, 2}"],
                          [@"{0, 44}", @"{44, 2}"],
                          [@"{0, 44}", @"{44, 2}"]];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < modes.length; i++)
    {
        [self layOutString:@"aaaaaaaaaa bbbbbbbbbb cccccccccc dddddddddd\nee" lineBreakMode:modes[i]];

        [self assert:expectedRanges[i] equals:[self rangesOfLineFragments] message:@"mode " + modes[i]];
    }
}

/*
    A word longer than its line breaks at the same place in both modes, unless word wrapping can end the line before it.
    Character wrapping treats a space like any other character; word wrapping keeps it at the end of its line.
*/
- (void)testALineBreaksBeforeTheFirstCharacterThatDoesNotFit
{
    var modes = [CPLineBreakByWordWrapping, CPLineBreakByCharWrapping],
        strings = [[self lettersWithCount:35], @"\t" + [self lettersWithCount:35], [self lettersWithCount:29] + @" bb"],
        expectedRanges = [[[@"{0, 29}", @"{29, 6}"], [@"{0, 1}", @"{1, 29}", @"{30, 6}"], [@"{0, 30}", @"{30, 2}"]],
                          [[@"{0, 29}", @"{29, 6}"], [@"{0, 27}", @"{27, 9}"], [@"{0, 29}", @"{29, 3}"]]];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < modes.length; i++)
    {
        for (var j = 0; j < strings.length; j++)
        {
            [self layOutString:strings[j] lineBreakMode:modes[i]];

            [self assert:expectedRanges[i][j] equals:[self rangesOfLineFragments] message:@"mode " + modes[i] + @", text " + j];
        }
    }
}

/*
    An emoji, or a letter with a separate accent, moves to the next line as a whole if its last part does not fit.
    The thumb with a skin tone takes up 4 indexes, and the family 8. Each index is 10 points wide.
*/
- (void)testALineBreakKeepsACharacterWhole
{
    var modes = [CPLineBreakByWordWrapping, CPLineBreakByCharWrapping],
        thumb = @"\uD83D\uDC4D\uD83C\uDFFD",
        family = @"\uD83D\uDC68\u200D\uD83D\uDC69\u200D\uD83D\uDC67",
        strings = [
            [self lettersWithCount:27] + thumb + @"b",
            [self lettersWithCount:25] + thumb + @"b",
            [self lettersWithCount:22] + family,
            [self lettersWithCount:28] + @"e\u0301b",
            @"\t" + [self lettersWithCount:25] + @"e\u0301b",
            [self lettersWithCount:20] + @" " + [self lettersWithCount:6] + thumb,
            // A space with a separate accent is one character, and not a place to break the line.
            [self lettersWithCount:28] + @" \u0301bb"
        ],
        expectedRanges = [
            [@"{0, 27}", @"{27, 5}"],
            [@"{0, 29}", @"{29, 1}"],
            [@"{0, 22}", @"{22, 8}"],
            [@"{0, 28}", @"{28, 3}"],
            nil,
            [@"{0, 27}", @"{27, 4}"],
            [@"{0, 28}", @"{28, 4}"]
        ],
        // Only word wrapping moves the word after the tab down whole.
        expectedRangesWithTab = [[@"{0, 1}", @"{1, 28}"], [@"{0, 26}", @"{26, 3}"]];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < modes.length; i++)
    {
        for (var j = 0; j < strings.length; j++)
        {
            [self layOutString:strings[j] lineBreakMode:modes[i]];

            [self assert:expectedRanges[j] || expectedRangesWithTab[i]
                  equals:[self rangesOfLineFragments]
                 message:@"mode " + modes[i] + @", text " + j];
        }
    }
}

/*
    Each line takes at least one whole character, even if the character is wider than the line.
*/
- (void)testAnEmojiWiderThanItsLineStaysWhole
{
    var modes = [CPLineBreakByWordWrapping, CPLineBreakByCharWrapping],
        thumb = @"\uD83D\uDC4D\uD83C\uDFFD";

    // The line has room for 3 of the 4 parts.
    [container setSize:CGSizeMake(40.0, 1e7)];
    [self makeLettersTenPointsWide];

    for (var i = 0; i < modes.length; i++)
    {
        [self layOutString:thumb + thumb + @"b" lineBreakMode:modes[i]];

        [self assert:[@"{0, 4}", @"{4, 4}", @"{8, 1}"] equals:[self rangesOfLineFragments] message:@"mode " + modes[i]];
    }
}

/*
    The typesetter looks for the end of a character in 32 indexes of the text, and in more if it is not there.
    A letter can have any number of accents.
*/
- (void)testALetterWithManyAccentsStaysWhole
{
    var lengths = [30, 31, 32, 33, 64, 100];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < lengths.length; i++)
    {
        var length = lengths[i],
            letter = @"e" + new Array(length).join(@"\u0301");

        // The letter is wider than the line, and the thumb with a skin tone goes to the next one.
        [self layOutString:letter + @"\uD83D\uDC4D\uD83C\uDFFD" lineBreakMode:CPLineBreakByCharWrapping];

        [self assert:[CPStringFromRange(CPMakeRange(0, length)), CPStringFromRange(CPMakeRange(length, 4))]
              equals:[self rangesOfLineFragments]
             message:length + @" indexes"];
    }
}

/*
    In a browser, the first parts of an emoji can be wider than the whole, because they show as emoji of their
    own. Here the family is as wide as a letter, and its first parts are up to 7 times as wide.
*/
- (void)testAnEmojiIsMeasuredAsAWhole
{
    var modes = [CPLineBreakByWordWrapping, CPLineBreakByCharWrapping],
        family = @"\uD83D\uDC68\u200D\uD83D\uDC69\u200D\uD83D\uDC67";

    measuringMethod = class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), function(aReceiver, aSelector, aFont, aSpacing)
    {
        return 10.0 * aReceiver.replace(/\n/g, "").split(family).join("a").length;
    });

    for (var i = 0; i < modes.length; i++)
    {
        [self layOutString:[self lettersWithCount:28] + family + @"b" lineBreakMode:modes[i]];

        [self assert:[@"{0, 36}", @"{36, 1}"] equals:[self rangesOfLineFragments] message:@"mode " + modes[i]];
    }

    // The whole text fits, so nothing is clipped.
    [self layOutString:[self lettersWithCount:27] + family + @"b" lineBreakMode:CPLineBreakByClipping];
    [self assert:[275.0, 10.0] equals:[self extentOfCharacterAtIndex:27]];
    [self assert:[285.0, 10.0] equals:[self extentOfCharacterAtIndex:35]];

    // There is room for the family beside the ellipsis.
    [self layOutString:[self lettersWithCount:27] + family + [self lettersWithCount:10] lineBreakMode:CPLineBreakByTruncatingTail];
    [self assert:@"{35, 10}" equals:[self missingRangeAtIndex:0]];
}

/*
    The accent joins the last letter of the line above. The letter no longer fits there, and moves down.
*/
- (void)testAnAccentAddedAtTheStartOfALineTakesItsLetterAlong
{
    [self makeLettersTenPointsWide];
    [self layOutString:[self lettersWithCount:29] + @"bbb" lineBreakMode:CPLineBreakByCharWrapping];
    [self assert:[@"{0, 29}", @"{29, 3}"] equals:[self rangesOfLineFragments]];

    [textStorage replaceCharactersInRange:CPMakeRange(29, 0) withString:@"\u0301"];
    [self assert:[@"{0, 28}", @"{28, 5}"] equals:[self rangesOfLineFragments]];

    [textStorage replaceCharactersInRange:CPMakeRange(29, 1) withString:@""];
    [self assert:[@"{0, 29}", @"{29, 3}"] equals:[self rangesOfLineFragments]];
}

/*
    The tab ends 5 points before the margin, so not even the first letter after it fits.
*/
- (void)testAWordWithoutRoomAfterATabStartsTheNextLine
{
    var modes = [CPLineBreakByWordWrapping, CPLineBreakByCharWrapping];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < modes.length; i++)
    {
        var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0];

        [style setTabStops:[[[CPTextTab alloc] initWithType:CPLeftTabStopType location:285.0]]];
        [style setLineBreakMode:modes[i]];
        [self layOutString:@"a\tbb" attachments:[] style:style];

        [self assertOrigin:CGPointMake(5.0, 20.0) ofLineFragmentAtIndex:2];
        [self assertRange:CPMakeRange(2, 2) ofLineFragmentAtIndex:2];
    }
}

/*
    The line has room for 29 letters and a half. The selection ends with the line.
*/
- (void)testAClippedLineEndsAtTheMargin
{
    [container setSize:CGSizeMake(305.0, 1e7)];
    [self makeLettersTenPointsWide];
    [self layOutString:[self lettersWithCount:35] + @"\nb" lineBreakMode:CPLineBreakByClipping];

    [self assert:[285.0, 10.0] equals:[self extentOfCharacterAtIndex:28]];
    [self assert:[295.0, 5.0] equals:[self extentOfCharacterAtIndex:29]];
    [self assert:[300.0, 0.0] equals:[self extentOfCharacterAtIndex:30]];
    [self assert:[300.0, 0.0] equals:[self extentOfCharacterAtIndex:34]];
    [self assert:[5.0, 10.0] equals:[self extentOfCharacterAtIndex:36]];
    [self assertOrigin:CGPointMake(5.0, 20.0) ofLineFragmentAtIndex:36];

    // The padding belongs to it as well.
    [self assert:305.0 equals:CGRectGetWidth([layoutManager usedRectForTextContainer:container])];

    var rects = [layoutManager rectArrayForCharacterRange:CPMakeRange(25, 10)
                             withinSelectedCharacterRange:CPMakeRange(25, 10)
                                          inTextContainer:container
                                                rectCount:nil];

    [self assert:1 equals:rects.length];
    [self assert:255.0 equals:CGRectGetMinX(rects[0])];
    [self assert:45.0 equals:CGRectGetWidth(rects[0])];
}

- (void)testTabsStayOnAClippedLine
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"a\tb\n" + [self lettersWithCount:35] + @"\tb\nc" lineBreakMode:CPLineBreakByClipping];

    [self assert:[33.0, 10.0] equals:[self extentOfCharacterAtIndex:2]];
    [self assert:[285.0, 10.0] equals:[self extentOfCharacterAtIndex:32]];
    [self assert:[295.0, 0.0] equals:[self extentOfCharacterAtIndex:40]];
    [self assertOrigin:CGPointMake(5.0, 40.0) ofLineFragmentAtIndex:42];
}

/*
    A line that is too long begins at the left, however the paragraph is aligned.
*/
- (void)testAClippedLineBeginsAtTheLeft
{
    var alignments = [CPCenterTextAlignment, CPRightTextAlignment],
        expectedOrigins = [140.0, 275.0];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < alignments.length; i++)
    {
        var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0];

        [style setAlignment:alignments[i]];
        [style setLineBreakMode:CPLineBreakByClipping];
        [self layOutString:[self lettersWithCount:35] + @"\nbb" attachments:[] style:style];

        [self assert:[5.0, 10.0] equals:[self extentOfCharacterAtIndex:0]];
        [self assert:[expectedOrigins[i], 10.0] equals:[self extentOfCharacterAtIndex:36]];
    }
}

/*
    Lines above the last one break as the paragraph says. So does the last line, if the mode of the text
    container is word wrapping, its default.
*/
- (void)testTheModeOfTheTextContainerIsForItsLastLine
{
    var modes = [CPLineBreakByWordWrapping, CPLineBreakByCharWrapping, CPLineBreakByClipping],
        expectedRanges = [[@"{0, 22}", @"{22, 22}"],
                          [@"{0, 22}", @"{22, 29}"],
                          [@"{0, 22}", @"{22, 33}"]],
        string = @"aaaaaaaaaa bbbbbbbbbb cccccccccc dddddddddd eeeeeeeeee\nf";

    [self makeLettersTenPointsWide];
    [self layOutString:string lineBreakMode:CPLineBreakByWordWrapping];
    [container setMaximumNumberOfLines:2];

    for (var i = 0; i < modes.length; i++)
    {
        [container setLineBreakMode:modes[i]];

        [self assert:expectedRanges[i] equals:[self rangesOfLineFragments] message:@"mode " + modes[i]];
    }

    // Without a maximum, the text container has room for every line.
    [container setMaximumNumberOfLines:0];
    [self assert:[@"{0, 22}", @"{22, 22}", @"{44, 11}", @"{55, 1}"] equals:[self rangesOfLineFragments]];

    [container setLineBreakMode:CPLineBreakByWordWrapping];
    [container setMaximumNumberOfLines:1];
    [self layOutString:string lineBreakMode:CPLineBreakByCharWrapping];
    [self assert:[@"{0, 29}"] equals:[self rangesOfLineFragments]];
}

/*
    After a change, only some of the lines are laid out again. A complete layout of the same text shows
    where they belong.
*/
- (void)testAChangeOfTheTextKeepsTheLineBreakMode
{
    var modes = [CPLineBreakByCharWrapping, CPLineBreakByClipping],
        // The characters that are replaced, and the text that takes their place.
        changes = [
            [CPMakeRange(3, 0), @"xx"],
            [CPMakeRange(38, 4), @""],
            [CPMakeRange(38, 0), @"\n"],
            [CPMakeRange(43, 1), @""]
        ];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < modes.length; i++)
    {
        for (var j = 0; j < changes.length; j++)
        {
            [self layOutString:@"aaaaaaaaaa bbbbbbbbbb cccccccccc dddddddddd\nee\nff" lineBreakMode:modes[i]];
            [textStorage replaceCharactersInRange:changes[j][0] withString:changes[j][1]];

            var message = @"mode " + modes[i] + @", change " + j,
                lastCharacter = [textStorage length] - 1,
                ranges = [self rangesOfLineFragments],
                origin = CPStringFromPoint([self originOfLineFragmentAtIndex:lastCharacter]);

            // Lays out the whole text.
            [layoutManager textContainerChangedGeometry:container];

            [self assert:[self rangesOfLineFragments] equals:ranges message:message];
            [self assert:CPStringFromPoint([self originOfLineFragmentAtIndex:lastCharacter]) equals:origin message:message];
        }
    }
}

// MARK: Lines with an ellipsis

/*
    The three modes, in the order of the expected values in the tests below: head, tail, middle.
*/
- (CPArray)truncatingModes
{
    return [CPLineBreakByTruncatingHead, CPLineBreakByTruncatingTail, CPLineBreakByTruncatingMiddle];
}

/*
    Returns the range of the text that is missing from the line with a character.
*/
- (CPString)missingRangeAtIndex:(unsigned)anIndex
{
    return CPStringFromRange([layoutManager truncatedGlyphRangeInLineFragmentForGlyphAtIndex:anIndex]);
}

- (CPString)noRange
{
    return CPStringFromRange(CPMakeRange(CPNotFound, 0));
}

/*
    Returns the runs that show the line with a character. In a browser, each run with text is an element.
*/
- (CPArray)runsOfLineAtIndex:(unsigned)anIndex
{
    return [layoutManager _lineFragmentForLocation:anIndex]._runs;
}

/*
    Returns the text that the line with a character shows, without its line end.
*/
- (CPString)textShownOnLineAtIndex:(unsigned)anIndex
{
    var runs = [self runsOfLineAtIndex:anIndex],
        text = @"";

    for (var i = 0; i < runs.length; i++)
        text += [runs[i] string] || @"";

    return text.replace(/\n/g, "");
}

/*
    The line has room for 28 letters and the ellipsis. In the middle mode, the beginning and the end keep 14
    letters each. The line end is not missing.
*/
- (void)testAnEllipsisStandsInPlaceOfTheMissingText
{
    var modes = [self truncatingModes],
        expectedRanges = [@"{0, 7}", @"{28, 7}", @"{14, 7}"],
        expectedTexts = [@"…hijklmnopqrstuvwxyzABCDEFGHI", @"abcdefghijklmnopqrstuvwxyzAB…", @"abcdefghijklmn…vwxyzABCDEFGHI"];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < modes.length; i++)
    {
        var message = @"mode " + modes[i];

        [self layOutString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHI\nb" lineBreakMode:modes[i]];

        [self assert:expectedTexts[i] equals:[self textShownOnLineAtIndex:0] message:message];
        [self assert:expectedRanges[i] equals:[self missingRangeAtIndex:0] message:message];
        [self assert:expectedRanges[i] equals:[self missingRangeAtIndex:20] message:message];
        [self assert:expectedRanges[i] equals:[self missingRangeAtIndex:35] message:message];

        [self assert:@"b" equals:[self textShownOnLineAtIndex:36] message:message];
        [self assert:[self noRange] equals:[self missingRangeAtIndex:36] message:message];
    }
}

/*
    The first missing character has the width of the ellipsis, and the others have none.
*/
- (void)testTheMissingTextTakesNoRoomBesideTheEllipsis
{
    var modes = [self truncatingModes],
        indexes = [0, 1, 13, 14, 15, 21, 28, 29, 34, 35],
        expectedExtents = [
            [[5.0, 10.0], [15.0, 0.0], [75.0, 10.0], [85.0, 10.0], [95.0, 10.0], [155.0, 10.0], [225.0, 10.0], [235.0, 10.0], [285.0, 10.0], [295.0, 0.0]],
            [[5.0, 10.0], [15.0, 10.0], [135.0, 10.0], [145.0, 10.0], [155.0, 10.0], [215.0, 10.0], [285.0, 10.0], [295.0, 0.0], [295.0, 0.0], [295.0, 0.0]],
            [[5.0, 10.0], [15.0, 10.0], [135.0, 10.0], [145.0, 10.0], [155.0, 0.0], [155.0, 10.0], [225.0, 10.0], [235.0, 10.0], [285.0, 10.0], [295.0, 0.0]]
        ];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < modes.length; i++)
    {
        [self layOutString:[self lettersWithCount:35] + @"\nb" lineBreakMode:modes[i]];

        for (var j = 0; j < indexes.length; j++)
            [self assert:expectedExtents[i][j]
                  equals:[self extentOfCharacterAtIndex:indexes[j]]
                 message:@"mode " + modes[i] + @", character " + indexes[j]];

        [self assert:300.0 equals:CGRectGetWidth([layoutManager usedRectForTextContainer:container])];
        [self assertOrigin:CGPointMake(5.0, 20.0) ofLineFragmentAtIndex:36];
    }
}

/*
    29 letters fill the line. The other modes never show an ellipsis.
*/
- (void)testTextThatIsNotTruncatedHasNoEllipsis
{
    var modes = [self truncatingModes],
        otherModes = [CPLineBreakByWordWrapping, CPLineBreakByCharWrapping, CPLineBreakByClipping];

    [self assert:[self noRange] equals:[self missingRangeAtIndex:0]];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < modes.length; i++)
    {
        [self layOutString:[self lettersWithCount:29] + @"\nb" lineBreakMode:modes[i]];

        [self assert:[self lettersWithCount:29] equals:[self textShownOnLineAtIndex:0] message:@"mode " + modes[i]];
        [self assert:[self noRange] equals:[self missingRangeAtIndex:0] message:@"mode " + modes[i]];
    }

    for (var i = 0; i < otherModes.length; i++)
    {
        [self layOutString:[self lettersWithCount:35] lineBreakMode:otherModes[i]];

        [self assert:[self noRange] equals:[self missingRangeAtIndex:0] message:@"mode " + otherModes[i]];
    }
}

/*
    A tab keeps the width that it has in the complete line.
*/
- (void)testALineWithTabsIsTruncatedAsAWhole
{
    [self makeLettersTenPointsWide];

    // The tabs end at 28 and 56 points. 22 letters and the ellipsis fit after them.
    [self layOutString:@"a\tb\t" + [self lettersWithCount:30] lineBreakMode:CPLineBreakByTruncatingTail];

    [self assert:@"{26, 8}" equals:[self missingRangeAtIndex:0]];
    [self assert:@"{26, 8}" equals:[self missingRangeAtIndex:33]];
    [self assert:[33.0, 10.0] equals:[self extentOfCharacterAtIndex:2]];
    [self assert:[281.0, 10.0] equals:[self extentOfCharacterAtIndex:26]];
    [self assert:[291.0, 0.0] equals:[self extentOfCharacterAtIndex:33]];

    // The tabs are 8 and 18 points wide.
    [self layOutString:[self lettersWithCount:30] + @"\ta\tb" lineBreakMode:CPLineBreakByTruncatingHead];

    [self assert:@"{0, 7}" equals:[self missingRangeAtIndex:33]];
    [self assert:[15.0, 10.0] equals:[self extentOfCharacterAtIndex:7]];
    [self assert:[245.0, 8.0] equals:[self extentOfCharacterAtIndex:30]];
    [self assert:[253.0, 10.0] equals:[self extentOfCharacterAtIndex:31]];
    [self assert:[263.0, 18.0] equals:[self extentOfCharacterAtIndex:32]];
    [self assert:[281.0, 10.0] equals:[self extentOfCharacterAtIndex:33]];
    [self assertOrigin:CGPointMake(5.0, 0.0) ofLineFragmentAtIndex:31];

    // The missing text begins before the tab and ends after it.
    [self layOutString:[self lettersWithCount:20] + @"\t" + [self lettersWithCount:20] lineBreakMode:CPLineBreakByTruncatingMiddle];

    [self assert:@"{14, 13}" equals:[self missingRangeAtIndex:40]];
    [self assert:[self lettersWithCount:14] + @"…" + [self lettersWithCount:14] equals:[self textShownOnLineAtIndex:0]];
    [self assert:[155.0, 0.0] equals:[self extentOfCharacterAtIndex:20]];
    [self assert:[155.0, 10.0] equals:[self extentOfCharacterAtIndex:27]];

    // The letters fit, and trailing white space needs no room.
    [self layOutString:[self lettersWithCount:28] + @"\t" lineBreakMode:CPLineBreakByTruncatingTail];

    [self assert:[self noRange] equals:[self missingRangeAtIndex:0]];
}

- (unsigned)numberOfViewsOnLineAtIndex:(unsigned)anIndex
{
    var runs = [self runsOfLineAtIndex:anIndex],
        count = 0;

    for (var i = 0; i < runs.length; i++)
    {
        if ([runs[i] attachmentView])
            count++;
    }

    return count;
}

/*
    The view is 100 points wide. At the head, 16 letters, the view and the last two letters remain.
*/
- (void)testAnAttachmentInTheMissingTextDoesNotShow
{
    var string = [self lettersWithCount:25] + _CPAttachmentCharacterAsString + @"aa",
        modes = [CPLineBreakByTruncatingTail, CPLineBreakByTruncatingHead],
        expectedRanges = [@"{25, 3}", @"{0, 9}"],
        expectedCounts = [0, 1];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < modes.length; i++)
    {
        var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0];

        [style setLineBreakMode:modes[i]];
        [self layOutString:string attachments:[[self viewWithSize:CGSizeMake(100.0, 50.0)]] style:style];

        [self assert:expectedRanges[i] equals:[self missingRangeAtIndex:0] message:@"mode " + modes[i]];
        [self assert:expectedCounts[i] equals:[self numberOfViewsOnLineAtIndex:0] message:@"mode " + modes[i]];
    }
}

/*
    The two parts of the emoji are 10 points wide each. There is room for the first part only.
*/
- (void)testAnEmojiIsMissingAsAWhole
{
    [self makeLettersTenPointsWide];
    [self layOutString:[self lettersWithCount:27] + @"\uD83D\uDE00" + [self lettersWithCount:10] lineBreakMode:CPLineBreakByTruncatingTail];

    [self assert:@"{27, 12}" equals:[self missingRangeAtIndex:0]];
    [self assert:[self lettersWithCount:27] + @"…" equals:[self textShownOnLineAtIndex:0]];

    [self layOutString:[self lettersWithCount:10] + @"\uD83D\uDE00" + [self lettersWithCount:27] lineBreakMode:CPLineBreakByTruncatingHead];

    [self assert:@"{0, 12}" equals:[self missingRangeAtIndex:0]];
    [self assert:@"…" + [self lettersWithCount:27] equals:[self textShownOnLineAtIndex:0]];
}

/*
    The line has room for 29 letters and a half, so 5 points are left beside the text.
*/
- (void)testALineWithAnEllipsisIsAligned
{
    var alignments = [CPLeftTextAlignment, CPCenterTextAlignment, CPRightTextAlignment, CPJustifiedTextAlignment],
        expectedOrigins = [5.0, 7.5, 10.0, 5.0];

    [container setSize:CGSizeMake(305.0, 1e7)];
    [self makeLettersTenPointsWide];

    for (var i = 0; i < alignments.length; i++)
    {
        var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0];

        [style setAlignment:alignments[i]];
        [style setLineBreakMode:CPLineBreakByTruncatingTail];
        [self layOutString:[self lettersWithCount:35] attachments:[] style:style];

        [self assert:[expectedOrigins[i], 10.0] equals:[self extentOfCharacterAtIndex:0] message:@"alignment " + alignments[i]];
        [self assert:[expectedOrigins[i] + 280.0, 10.0] equals:[self extentOfCharacterAtIndex:28] message:@"alignment " + alignments[i]];
    }
}

/*
    The line has room for half a letter.
*/
- (void)testALineTooNarrowForTheEllipsisEndsAtTheMargin
{
    [container setSize:CGSizeMake(15.0, 1e7)];
    [self makeLettersTenPointsWide];
    [self layOutString:@"aaa" lineBreakMode:CPLineBreakByTruncatingTail];

    [self assert:@"{0, 3}" equals:[self missingRangeAtIndex:0]];
    [self assert:[5.0, 5.0] equals:[self extentOfCharacterAtIndex:0]];
    [self assert:[10.0, 0.0] equals:[self extentOfCharacterAtIndex:2]];
}

- (void)testTheEllipsisHasTheColorOfTheTextThatItReplaces
{
    [self makeLettersTenPointsWide];
    [self layOutString:[self lettersWithCount:35] lineBreakMode:CPLineBreakByTruncatingTail];
    [textStorage addAttribute:CPForegroundColorAttributeName value:[CPColor redColor] range:CPMakeRange(20, 15)];

    var runs = [self runsOfLineAtIndex:0];

    [self assert:[[self lettersWithCount:20], [self lettersWithCount:8], @"…"] equals:[[runs[0] string], [runs[1] string], [runs[2] string]]];
    [self assertTrue:![[runs[0] color] isEqual:[CPColor redColor]]];
    [self assertTrue:[[runs[2] color] isEqual:[CPColor redColor]]];
}

/*
    The rectangle covers the upper half of the first line, which is 12 points high. Text that takes no room
    counts if there is a visible character after it. Without the last characters, the view would not draw them.
*/
- (void)testTheRangeOfALinePartlyInViewIncludesItsLastCharacter
{
    var modes = [CPLineBreakByWordWrapping, CPLineBreakByClipping, CPLineBreakByTruncatingHead, CPLineBreakByTruncatingTail, CPLineBreakByTruncatingMiddle],
        expectedRanges = [@"{0, 29}", @"{0, 29}", @"{0, 35}", @"{0, 29}", @"{0, 35}"],
        font = [self fontOfSize:10.0 ascender:8.0 descender:-2.0 lineHeight:12.0];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < modes.length; i++)
    {
        [self layOutString:[self lettersWithCount:35] naturalHeightWithLineBreakMode:modes[i]];
        [textStorage addAttribute:CPFontAttributeName value:font range:CPMakeRange(0, 35)];

        [self assert:expectedRanges[i]
              equals:CPStringFromRange([layoutManager glyphRangeForBoundingRect:CGRectMake(0.0, 0.0, 300.0, 6.0) inTextContainer:container])
             message:@"mode " + modes[i]];
    }
}

/*
    Lays out aString in lines that are 12 points high, with letters that are 10 points wide.
*/
- (void)layOutStringTwelvePointsHigh:(CPString)aString
{
    var font = [self fontOfSize:10.0 ascender:8.0 descender:-2.0 lineHeight:12.0];

    [self makeLettersTenPointsWide];
    [self layOutString:aString naturalHeightWithLineBreakMode:CPLineBreakByWordWrapping];
    [textStorage addAttribute:CPFontAttributeName value:font range:CPMakeRange(0, [aString length])];
}

/*
    The thumb with a skin tone takes up four places in the text, each 10 points wide.
*/
- (void)testTheWidthOfAnEmojiBelongsToItsFirstPlaceInTheText
{
    [self layOutStringTwelvePointsHigh:@"a\uD83D\uDC4D\uD83C\uDFFDb"];

    var expected = [[5.0, 10.0], [15.0, 40.0], [55.0, 0.0], [55.0, 0.0], [55.0, 0.0], [55.0, 10.0]];

    for (var i = 0; i < expected.length; i++)
        [self assert:expected[i] equals:[self extentOfCharacterAtIndex:i] message:@"index " + i];

    var points = [16.0, 25.0, 54.0],
        expectedFractions = [0.025, 0.25, 0.975];

    for (var i = 0; i < points.length; i++)
    {
        var fraction = [];

        [self assert:1
              equals:[layoutManager glyphIndexForPoint:CGPointMake(points[i], 5.0) inTextContainer:container fractionOfDistanceThroughGlyph:fraction]
             message:@"at " + points[i]];
        [self assert:expectedFractions[i] equals:fraction[0] message:@"fraction at " + points[i]];
    }
}

- (void)testTheRangeOfALinePartlyInViewIncludesTheWholeEmojiAtItsEnd
{
    [self layOutStringTwelvePointsHigh:@"a\uD83D\uDC4D\uD83C\uDFFD"];

    [self assert:@"{0, 5}" equals:CPStringFromRange([layoutManager glyphRangeForBoundingRect:CGRectMake(0.0, 0.0, 300.0, 6.0) inTextContainer:container])];
}

/*
    The first line holds "aaaa " and the second a word of 26 letters. The typesetter measures the word on the
    first line, up to the first letter that does not fit, before it moves the word down.
*/
- (void)testTheRectangleAroundTwoLinesIsAsWideAsTheirText
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"aaaa " + [self lettersWithCount:26] lineBreakMode:CPLineBreakByWordWrapping];

    [self assert:[@"{0, 5}", @"{5, 26}"] equals:[self rangesOfLineFragments]];

    // The last letter of the first word, the space, and the first two letters of the second word.
    var rect = [layoutManager boundingRectForGlyphRange:CPMakeRange(3, 4) inTextContainer:container];

    [self assert:5.0 equals:CGRectGetMinX(rect)];
    [self assert:55.0 equals:CGRectGetMaxX(rect)];
}

/*
    The second line holds the rest of its paragraph, 32 characters. The first line breaks between words.
*/
- (void)testATextContainerTruncatesItsLastLine
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"aaaaaaaaaa bbbbbbbbbb cccccccccc dddddddddd eeeeeeeeee\nf" lineBreakMode:CPLineBreakByWordWrapping];
    [container setMaximumNumberOfLines:2];
    [container setLineBreakMode:CPLineBreakByTruncatingTail];

    [self assert:[@"{0, 22}", @"{22, 33}"] equals:[self rangesOfLineFragments]];
    [self assert:[self noRange] equals:[self missingRangeAtIndex:0]];
    [self assert:@"{50, 4}" equals:[self missingRangeAtIndex:22]];
    [self assert:@"cccccccccc dddddddddd eeeeee…" equals:[self textShownOnLineAtIndex:22]];
}

/*
    Returns where each character stands, the missing text of its line, and the text that its line shows.
*/
- (CPArray)descriptionOfLayout
{
    var descriptions = [],
        count = [textStorage length];

    for (var i = 0; i < count; i++)
        descriptions.push([CPStringFromRect([layoutManager boundingRectForGlyphRange:CPMakeRange(i, 1) inTextContainer:container]),
                           [self missingRangeAtIndex:i],
                           [self textShownOnLineAtIndex:i]].join(@" "));

    return descriptions;
}

/*
    After a change, only some of the lines are laid out again. A complete layout of the same text shows
    what they should be. The long line has a tab.
*/
- (void)testAChangeOfTheTextKeepsTheEllipsis
{
    var modes = [self truncatingModes],
        // The characters that are replaced, and the text that takes their place.
        changes = [
            [CPMakeRange(0, 0), @"x"],
            [CPMakeRange(2, 1), @""],
            [CPMakeRange(3, 0), @"\n"],
            [CPMakeRange(6, 1), @""],
            [CPMakeRange(20, 0), @"xx"],
            [CPMakeRange(38, 1), @""],
            [CPMakeRange(20, 0), @"\n"],
            [CPMakeRange(41, 1), @""],
            [CPMakeRange(10, 25), @""]
        ];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < modes.length; i++)
    {
        for (var j = 0; j < changes.length; j++)
        {
            [self layOutString:@"aa\n\n" + [self lettersWithCount:35] + @"\tb\nc" lineBreakMode:modes[i]];
            [textStorage replaceCharactersInRange:changes[j][0] withString:changes[j][1]];

            var description = [self descriptionOfLayout];

            // Lays out the whole text.
            [layoutManager textContainerChangedGeometry:container];

            [self assert:[self descriptionOfLayout] equals:description message:@"mode " + modes[i] + @", change " + j];
        }
    }
}

- (void)testLargeImageInsertedInAListItemOfATextView
{
    var theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 1024.0, 768.0) styleMask:CPWindowNotSizable],
        textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 300.0)],
        attachment = [self attachmentWithSize:CGSizeMake(1000.0, 500.0)];

    [textView setRichText:YES];
    [[textView layoutManager] setTypesetter:[[_CPTypesetterTestLimitedTypesetter alloc] init]];
    [[theWindow contentView] addSubview:textView];
    [theWindow makeFirstResponder:textView];

    [textView setString:@"one"];
    [textView setSelectedRange:CPMakeRange(0, 3)];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0]];

    // The image takes the place of the item's text, after the marker.
    [textView setSelectedRange:CPMakeRange(4, 3)];
    [textView _insertTextAttachments:[attachment]];

    [self assert:@"\t1.\t" + _CPAttachmentCharacterAsString equals:[textView string]];
    [self assert:1000.0 equals:[self displayedWidthOfAttachment:attachment]];
}

// MARK: Widths

/*
    Here a "T" after a space is 2 points closer to it, as in fonts that have a kerning for the space. The words after
    it move with it. At the start of a line, there is no space before the "T".
*/
- (void)testAWordIsMeasuredWithTheSpaceBeforeIt
{
    var modes = [CPLineBreakByWordWrapping, CPLineBreakByCharWrapping, CPLineBreakByClipping, CPLineBreakByTruncatingTail];

    measuringMethod = class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), function(aReceiver, aSelector, aFont, aSpacing)
    {
        return 10.0 * aReceiver.replace(/\n/g, "").length - 2.0 * (aReceiver.split(" T").length - 1);
    });

    for (var i = 0; i < modes.length; i++)
    {
        [self layOutString:@"a Tb  Tc d\nTe" lineBreakMode:modes[i]];

        [self assert:[[15.0, 10.0], [25.0, 8.0], [33.0, 10.0], [43.0, 10.0], [53.0, 10.0], [63.0, 8.0], [71.0, 10.0], [81.0, 10.0], [91.0, 10.0], [5.0, 10.0]]
              equals:[1, 2, 3, 4, 5, 6, 7, 8, 9, 11].map(function(anIndex) { return [self extentOfCharacterAtIndex:anIndex]; })
             message:@"mode " + modes[i]];
    }

    // The line has room for 28 letters and a space.
    [self layOutString:[self lettersWithCount:28] + @" Tb" lineBreakMode:CPLineBreakByWordWrapping];
    [self assert:[@"{0, 29}", @"{29, 2}"] equals:[self rangesOfLineFragments]];
    [self assert:[5.0, 10.0] equals:[self extentOfCharacterAtIndex:29]];
}

// MARK: Kerning

/*
    Lays out a text whose first characters have a kerning of 5 points. They are 15 points wide, and the others 10.
*/
- (void)layOutString:(CPString)aString kernedLength:(unsigned)aLength style:(CPParagraphStyle)aStyle
{
    if (!measuringMethod)
        [self makeLettersTenPointsWide];

    var text = [[CPAttributedString alloc] initWithString:aString attributes:@{CPParagraphStyleAttributeName: aStyle}];

    if (aLength)
        [text addAttribute:CPKernAttributeName value:5.0 range:CPMakeRange(0, aLength)];

    [textStorage replaceCharactersInRange:CPMakeRange(0, [textStorage length]) withAttributedString:text];
}

/*
    A line has room for 29 letters, or for 19 kerned ones.
*/
- (void)testKernedTextIsMeasuredWithItsKerning
{
    var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0];

    [self layOutString:@"aaaaa" kernedLength:3 style:style];
    [self assert:[[5.0, 15.0], [35.0, 15.0], [50.0, 10.0], [60.0, 10.0]]
          equals:[[self extentOfCharacterAtIndex:0], [self extentOfCharacterAtIndex:2], [self extentOfCharacterAtIndex:3], [self extentOfCharacterAtIndex:4]]];

    [self layOutString:[self lettersWithCount:25] kernedLength:0 style:style];
    [self assert:[@"{0, 25}"] equals:[self rangesOfLineFragments]];

    [self layOutString:[self lettersWithCount:25] kernedLength:25 style:style];
    [self assert:[@"{0, 19}", @"{19, 6}"] equals:[self rangesOfLineFragments]];
}

/*
    Three kerned letters are 45 points wide, so they begin 45 points before a right tab stop at 200.
*/
- (void)testKernedTextEndsAtARightTabStop
{
    var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0];

    [style setTabStops:[[[CPTextTab alloc] initWithTextAlignment:CPRightTextAlignment location:200.0 options:nil]]];
    [self layOutString:@"\taaa" kernedLength:4 style:style];

    [self assert:[160.0, 15.0] equals:[self extentOfCharacterAtIndex:1]];
}

/*
    The ellipsis takes the attributes of the character that it replaces, so it is 15 points wide here. That leaves
    room for 18 letters.
*/
- (void)testTheEllipsisOfKernedTextIsKerned
{
    var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0];

    [style setLineBreakMode:CPLineBreakByTruncatingTail];
    [self layOutString:[self lettersWithCount:30] kernedLength:30 style:style];

    [self assert:@"{18, 12}" equals:[self missingRangeAtIndex:0]];
    [self assert:[275.0, 15.0] equals:[self extentOfCharacterAtIndex:18]];
}

// MARK: Text after an attachment

- (void)testTextAfterAnImageWiderThanItsLineStartsTheNextLine
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"\t1.\t" + _CPAttachmentCharacterAsString + @"Table Example"
           attachments:[[self attachmentWithSize:CGSizeMake(1000.0, 500.0)]]
                 style:[self listItemStyleWithTailIndent:0.0]];

    [self assertOrigin:CGPointMake(41.0, 20.0) ofLineFragmentAtIndex:4];
    [self assertRange:CPMakeRange(4, 1) ofLineFragmentAtIndex:4];
    [self assertOrigin:CGPointMake(41.0, 520.0) ofLineFragmentAtIndex:5];
    [self assertRange:CPMakeRange(5, 13) ofLineFragmentAtIndex:5];
}

- (void)testAWordThatFitsOnlyPartlyAfterAnAttachmentMovesAsAWhole
{
    // The line has room for three letters after the view.
    [self makeLettersTenPointsWide];
    [self layOutString:_CPAttachmentCharacterAsString + @"words"
           attachments:[[self viewWithSize:CGSizeMake(260.0, 50.0)]]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    [self assertOrigin:CGPointMake(5.0, 50.0) ofLineFragmentAtIndex:1];
    [self assertRange:CPMakeRange(1, 5) ofLineFragmentAtIndex:1];
}

- (void)testAWordThatFitsAfterAnAttachmentStaysBesideIt
{
    [self makeLettersTenPointsWide];
    [self layOutString:_CPAttachmentCharacterAsString + @"ab cdef"
           attachments:[[self viewWithSize:CGSizeMake(240.0, 50.0)]]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    [self assert:[245.0, 10.0] equals:[self extentOfCharacterAtIndex:1]];
    [self assertRange:CPMakeRange(0, 4) ofLineFragmentAtIndex:1];
    [self assertOrigin:CGPointMake(5.0, 50.0) ofLineFragmentAtIndex:4];
}

- (void)testASpaceOrALineEndAfterAnAttachmentStaysOnItsLine
{
    var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0];

    [self makeLettersTenPointsWide];
    [self layOutString:_CPAttachmentCharacterAsString + @" a" attachments:[[self viewWithSize:CGSizeMake(290.0, 50.0)]] style:style];

    [self assertRange:CPMakeRange(0, 2) ofLineFragmentAtIndex:1];
    [self assertOrigin:CGPointMake(5.0, 50.0) ofLineFragmentAtIndex:2];

    [self layOutString:_CPAttachmentCharacterAsString + @"\na" attachments:[[self viewWithSize:CGSizeMake(290.0, 50.0)]] style:style];

    [self assertRange:CPMakeRange(0, 2) ofLineFragmentAtIndex:1];
    [self assertOrigin:CGPointMake(5.0, 50.0) ofLineFragmentAtIndex:2];
}

- (void)testAWordMovesBackBesideAnAttachmentWhenItFitsAgain
{
    [self makeLettersTenPointsWide];
    [self layOutString:_CPAttachmentCharacterAsString + @"word"
           attachments:[[self viewWithSize:CGSizeMake(270.0, 50.0)]]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    [self assertOrigin:CGPointMake(5.0, 50.0) ofLineFragmentAtIndex:1];

    [textStorage deleteCharactersInRange:CPMakeRange(2, 3)];

    [self assertRange:CPMakeRange(0, 2) ofLineFragmentAtIndex:1];
    [self assert:[275.0, 10.0] equals:[self extentOfCharacterAtIndex:1]];
}

/*
    After a change above them, lines that look the same are moved and not laid out again. The break
    after the view has to be kept.
*/
- (void)testAChangeAboveAnAttachmentKeepsTheBreakAfterIt
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"a\n" + _CPAttachmentCharacterAsString + @"word"
           attachments:[[self viewWithSize:CGSizeMake(290.0, 50.0)]]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"b"];

    [self assertOrigin:CGPointMake(5.0, 20.0) ofLineFragmentAtIndex:3];
    [self assertOrigin:CGPointMake(5.0, 70.0) ofLineFragmentAtIndex:4];
    [self assertRange:CPMakeRange(4, 4) ofLineFragmentAtIndex:4];
}

// MARK: One line fragment for each line

- (CPParagraphStyle)styleWithAlignment:(CPTextAlignment)anAlignment
{
    var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0];

    [style setAlignment:anAlignment];

    return style;
}

/*
    Tabs and attachments are glyphs of their line, and every glyph is as high as the line.
*/
- (void)testALineWithTabsAndAttachmentsIsOneLineFragment
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"a\tb" + _CPAttachmentCharacterAsString + @"c\nd"
           attachments:[[self viewWithSize:CGSizeMake(40.0, 50.0)]]
                 style:[self styleWithAlignment:CPLeftTextAlignment]];

    [self assert:[@"{0, 6}", @"{6, 1}"] equals:[self rangesOfLineFragments]];
    [self assertOrigin:CGPointMake(5.0, 50.0) ofLineFragmentAtIndex:6];

    for (var i = 0; i < 6; i++)
    {
        var rect = [layoutManager boundingRectForGlyphRange:CPMakeRange(i, 1) inTextContainer:container];

        [self assertOrigin:CGPointMake(5.0, 0.0) ofLineFragmentAtIndex:i];
        [self assert:[0.0, 50.0] equals:[CGRectGetMinY(rect), CGRectGetHeight(rect)] message:@"index " + i];
    }
}

- (void)testTheSelectionOnALineWithATabIsOneRectangle
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"one\ttwo\nthree" attachments:[] style:[self styleWithAlignment:CPLeftTextAlignment]];

    // The tab ends 56 points from the beginning of the line. The selection goes from "n" to "w".
    var rects = [layoutManager rectArrayForCharacterRange:CPMakeRange(1, 5)
                             withinSelectedCharacterRange:CPMakeRange(1, 5)
                                          inTextContainer:container
                                                rectCount:nil];

    [self assert:1 equals:rects.length];
    [self assert:[15.0, 66.0] equals:[CGRectGetMinX(rects[0]), CGRectGetWidth(rects[0])]];
}

/*
    With the tab, the first line is 38 points wide, and "b" begins 28 points after "a". With the view, the second
    is 60 points wide, and "b" begins 50 points after "a". There is room for 290 points.
*/
- (void)testALineWithATabOrAnAttachmentIsAlignedAsAWhole
{
    var alignments = [CPLeftTextAlignment, CPCenterTextAlignment, CPRightTextAlignment, CPJustifiedTextAlignment],
        expectedOriginsWithTab = [5.0, 131.0, 257.0, 5.0],
        expectedOriginsWithView = [5.0, 120.0, 235.0, 5.0];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < alignments.length; i++)
    {
        var style = [self styleWithAlignment:alignments[i]],
            message = @"alignment " + alignments[i];

        [self layOutString:@"a\tb" attachments:[] style:style];
        [self assert:[expectedOriginsWithTab[i], 10.0] equals:[self extentOfCharacterAtIndex:0] message:message];
        [self assert:[expectedOriginsWithTab[i] + 28.0, 10.0] equals:[self extentOfCharacterAtIndex:2] message:message];

        [self layOutString:@"a" + _CPAttachmentCharacterAsString + @"b" attachments:[[self viewWithSize:CGSizeMake(40.0, 50.0)]] style:style];
        [self assert:[expectedOriginsWithView[i], 10.0] equals:[self extentOfCharacterAtIndex:0] message:message];
        [self assert:[expectedOriginsWithView[i] + 50.0, 10.0] equals:[self extentOfCharacterAtIndex:2] message:message];
    }
}

/*
    The view goes to the next line, and its width does not count on the line with the text.
*/
- (void)testTextBeforeAnAttachmentOnTheNextLineIsAligned
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"ab" + _CPAttachmentCharacterAsString
           attachments:[[self viewWithSize:CGSizeMake(400.0, 50.0)]]
                 style:[self styleWithAlignment:CPRightTextAlignment]];

    [self assert:[@"{0, 2}", @"{2, 1}"] equals:[self rangesOfLineFragments]];
    [self assert:[275.0, 10.0] equals:[self extentOfCharacterAtIndex:0]];
}

/*
    The first line ends with "d ", and the word after it is on the second. The space at the end of a line keeps
    its width. A tab ends the text that is justified, but an attachment does not.
*/
- (void)testAJustifiedLineWidensTheSpacesAfterItsLastTab
{
    var word = [self lettersWithCount:25];

    [self makeLettersTenPointsWide];

    // The tab ends at 56 points. Without the space at its end, the line is 86 points wide.
    [self layOutString:@"a b\tc d " + word attachments:[] style:[self styleWithAlignment:CPJustifiedTextAlignment]];

    var runs = [self runsOfLineAtIndex:0];

    [self assert:[@"{0, 8}", @"{8, 25}"] equals:[self rangesOfLineFragments]];
    [self assert:[25.0, 10.0] equals:[self extentOfCharacterAtIndex:2]];
    [self assert:[61.0, 10.0] equals:[self extentOfCharacterAtIndex:4]];
    [self assert:[285.0, 10.0] equals:[self extentOfCharacterAtIndex:6]];

    // In a browser, each run is an element, which widens its spaces itself.
    [self assert:[@"a b", @"c d "] equals:[[runs[0] string], [runs[2] string]]];
    [self assert:[0.0, 204.0] equals:[[runs[0] wordSpacing], [runs[2] wordSpacing]]];

    // With the view, the line is 100 points wide and has two spaces.
    [self layOutString:@"a b" + _CPAttachmentCharacterAsString + @"c d " + word
           attachments:[[self viewWithSize:CGSizeMake(40.0, 50.0)]]
                 style:[self styleWithAlignment:CPJustifiedTextAlignment]];

    [self assert:[@"{0, 8}", @"{8, 25}"] equals:[self rangesOfLineFragments]];
    [self assert:[120.0, 10.0] equals:[self extentOfCharacterAtIndex:2]];
    [self assert:[285.0, 10.0] equals:[self extentOfCharacterAtIndex:6]];
}

/*
    Returns the distance of the baseline from the upper edge of the text container.
*/
- (float)baselineOfCharacterAtIndex:(unsigned)anIndex
{
    var rect = [layoutManager boundingRectForGlyphRange:CPMakeRange(anIndex, 1) inTextContainer:container],
        font = [textStorage attribute:CPFontAttributeName atIndex:anIndex effectiveRange:nil];

    return CGRectGetMinY(rect) + [layoutManager _characterOffsetAtLocation:anIndex] + [font ascender];
}

- (void)testTheTextBeforeAndAfterATabHasOneBaseline
{
    var sizes = [10.0, 20.0],
        ranges = [CPMakeRange(0, 2), CPMakeRange(2, 1)];

    [self layOutString:@"a\tb" attachments:[] style:[self styleWithAlignment:CPLeftTextAlignment]];

    for (var i = 0; i < sizes.length; i++)
    {
        // Fonts are shared, so these have a name of their own.
        var font = [CPFont fontWithName:@"CPTypesetterTest" size:sizes[i]];

        font._ascender = 0.8 * sizes[i];
        font._descender = -0.2 * sizes[i];
        font._lineHeight = 1.2 * sizes[i];

        [textStorage addAttribute:CPFontAttributeName value:font range:ranges[i]];
    }

    [self assert:16.0 equals:[self baselineOfCharacterAtIndex:0]];
    [self assert:16.0 equals:[self baselineOfCharacterAtIndex:2]];
}

/*
    The same view twice is one range of equal attributes in the text storage.
*/
- (void)testTheSameAttachmentTwiceIsNotShownAsText
{
    var view = [self viewWithSize:CGSizeMake(40.0, 50.0)];

    [self layOutString:_CPAttachmentCharacterAsString + _CPAttachmentCharacterAsString
           attachments:[view, view]
                 style:[self styleWithAlignment:CPLeftTextAlignment]];

    [self assert:@"" equals:[self textShownOnLineAtIndex:0]];
    [self assert:2 equals:[self numberOfViewsOnLineAtIndex:0]];
    [self assert:[45.0, 40.0] equals:[self extentOfCharacterAtIndex:1]];
}

/*
    The image of a dragged selection holds whole lines, in which everything that is not selected is invisible. Such
    an attachment keeps its room, so the letters after it stay in their place.
*/
- (void)testAnInvisibleAttachmentKeepsItsRoom
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"a" + _CPAttachmentCharacterAsString + @"b"
           attachments:[[self viewWithSize:CGSizeMake(100.0, 50.0)]]
                 style:[self styleWithAlignment:CPLeftTextAlignment]];

    [self assert:1 equals:[self numberOfViewsOnLineAtIndex:0]];

    [textStorage addAttribute:_CPAttachmentInvisible value:YES range:CPMakeRange(1, 1)];

    [self assert:0 equals:[self numberOfViewsOnLineAtIndex:0]];
    [self assert:@"ab" equals:[self textShownOnLineAtIndex:0]];
    [self assert:[115.0, 10.0] equals:[self extentOfCharacterAtIndex:2]];
}

/*
    After a change, only some of the lines are laid out again. A complete layout of the same text shows
    what they should be.
*/
- (void)testAChangeOfTheTextKeepsLinesWithTabs
{
    var alignments = [CPLeftTextAlignment, CPRightTextAlignment],
        // The characters that are replaced, and the text that takes their place.
        changes = [
            [CPMakeRange(0, 0), @"\t"],
            [CPMakeRange(1, 1), @""],
            [CPMakeRange(4, 0), @"\t"],
            [CPMakeRange(4, 0), @"\n"],
            [CPMakeRange(4, 1), @""],
            [CPMakeRange(5, 1), @""],
            [CPMakeRange(9, 0), @"\t"],
            [CPMakeRange(8, 1), @"\n"],
            [CPMakeRange(11, 1), @""],
            [CPMakeRange(14, 1), @""]
        ];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < alignments.length; i++)
    {
        for (var j = 0; j < changes.length; j++)
        {
            [self layOutString:@"a\tb\n\n\tcc\tdd\nee\tff\ng" attachments:[] style:[self styleWithAlignment:alignments[i]]];
            [textStorage replaceCharactersInRange:changes[j][0] withString:changes[j][1]];

            var description = [self descriptionOfLayout];

            // Lays out the whole text.
            [layoutManager textContainerChangedGeometry:container];

            [self assert:[self descriptionOfLayout] equals:description message:@"alignment " + alignments[i] + @", change " + j];
        }
    }
}

// MARK: Tab stops

- (CPParagraphStyle)styleWithTabStopOfType:(CPTabStopType)aType location:(float)aLocation
{
    var style = [self styleWithAlignment:CPLeftTextAlignment];

    [style setTabStops:[[[CPTextTab alloc] initWithType:aType location:aLocation]]];

    return style;
}

/*
    The stop is at 100 points, which is 105 with the line fragment padding. Four letters are 40 points wide.
*/
- (void)testTextIsCenteredOnACenterTabStop
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"aa\taaaa" attachments:[] style:[self styleWithTabStopOfType:CPCenterTabStopType location:100.0]];

    [self assert:[[25.0, 60.0], [85.0, 10.0], [115.0, 10.0]]
          equals:[[self extentOfCharacterAtIndex:2], [self extentOfCharacterAtIndex:3], [self extentOfCharacterAtIndex:6]]];
}

/*
    The user's locale determines the separator; a number without one ends at the stop.
*/
- (void)testTheDecimalSeparatorStandsAtADecimalTabStop
{
    var separator = (1.5).toLocaleString().charAt(1);

    [self makeLettersTenPointsWide];
    [self layOutString:@"\t12" + separator + @"5\n\t125"
           attachments:[]
                 style:[self styleWithTabStopOfType:CPDecimalTabStopType location:100.0]];

    [self assert:[[85.0, 10.0], [105.0, 10.0]] equals:[[self extentOfCharacterAtIndex:1], [self extentOfCharacterAtIndex:3]]];
    [self assert:[[75.0, 10.0], [95.0, 10.0]] equals:[[self extentOfCharacterAtIndex:7], [self extentOfCharacterAtIndex:9]]];
}

/*
    The first tab goes to the stop at 30 points, and the others to 50 and to 100.
*/
- (void)testATabPastTheLastTabStopGoesToTheNextDefaultInterval
{
    var style = [self styleWithTabStopOfType:CPLeftTabStopType location:30.0];

    [style setDefaultTabInterval:50.0];

    [self makeLettersTenPointsWide];
    [self layOutString:@"\ta\ta\ta" attachments:[] style:style];

    [self assert:[[35.0, 10.0], [55.0, 10.0], [105.0, 10.0]]
          equals:[[self extentOfCharacterAtIndex:1], [self extentOfCharacterAtIndex:3], [self extentOfCharacterAtIndex:5]]];
}

/*
    The only stop is at 30 points and the default interval is 0, so the second tab extends from 40 points to the margin.
*/
- (void)testATabPastTheLastTabStopEndsItsLineWithoutADefaultInterval
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"\ta\tb" attachments:[] style:[self styleWithTabStopOfType:CPLeftTabStopType location:30.0]];

    [self assert:[@"{0, 3}", @"{3, 1}"] equals:[self rangesOfLineFragments]];
    [self assert:[45.0, 250.0] equals:[self extentOfCharacterAtIndex:2]];
}

// MARK: Paragraphs

/*
    The first line begins at 300 points, and the margin is at 290. The line end of the empty paragraph has no room
    there. The paragraph after it still begins with the indent of a first line, and not with that of the others.
*/
- (void)testAParagraphAfterAnEmptyOneWithoutRoomHasTheIndentOfItsFirstLine
{
    var style = [self styleWithFirstLineHeadIndent:300.0 headIndent:20.0 tailIndent:0.0];

    [self layOutString:@"\na" attachments:[] style:style];

    [self assertRange:CPMakeRange(0, 1) ofLineFragmentAtIndex:0];
    [self assert:305.0 equals:[self originOfLineFragmentAtIndex:1].x];
}

/*
    The text after the tab ends at the stop, 100 points in, and the line end does not belong to it. The next paragraph
    begins with the indent of a first line, and the last line is empty.
*/
- (void)testALineFeedAndACarriageReturnEndALineAndAParagraph
{
    var lineEnds = [@"\n", @"\r"],
        lastLines = [],
        style = [self styleWithFirstLineHeadIndent:20.0 headIndent:40.0 tailIndent:0.0];

    [style setTabStops:[[[CPTextTab alloc] initWithType:CPRightTabStopType location:100.0]]];
    [self makeLettersTenPointsWide];

    for (var i = 0; i < lineEnds.length; i++)
    {
        [self layOutString:@"\tab" + lineEnds[i] + @"cd" + lineEnds[i] attachments:[] style:style];

        [self assert:[@"{0, 4}", @"{4, 3}"] equals:[self rangesOfLineFragments]];
        [self assert:[85.0, 10.0] equals:[self extentOfCharacterAtIndex:1]];
        [self assertOrigin:CGPointMake(25.0, 20.0) ofLineFragmentAtIndex:4];

        [self assert:container same:[layoutManager extraLineFragmentTextContainer]];
        lastLines.push(CPStringFromRect([layoutManager extraLineFragmentRect]));
    }

    [self assert:lastLines[0] equals:lastLines[1]];
}

// MARK: Lines with several fonts

/*
    Fonts are shared, so these have a name of their own. The line height also holds the leading of the font.
*/
- (CPFont)fontOfSize:(float)aSize ascender:(float)anAscender descender:(float)aDescender lineHeight:(float)aLineHeight
{
    var font = [CPFont fontWithName:@"CPTypesetterTest" size:aSize];

    font._ascender = anAscender;
    font._descender = aDescender;
    font._lineHeight = aLineHeight;

    return font;
}

/*
    Returns a font without leading.
*/
- (CPFont)fontOfSize:(float)aSize ascender:(float)anAscender descender:(float)aDescender
{
    return [self fontOfSize:aSize ascender:anAscender descender:aDescender lineHeight:anAscender - aDescender];
}

/*
    Lays out aString without a minimum line height. The font then decides how high the lines are.
*/
- (void)layOutString:(CPString)aString naturalHeightWithLineBreakMode:(CPLineBreakMode)aMode
{
    var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0];

    [style setMinimumLineHeight:0.0];
    [style setLineBreakMode:aMode];
    [self layOutString:aString attachments:[] style:style];
}

- (CPArray)heightAndBaselineOfLineAtIndex:(unsigned)anIndex
{
    return [CGRectGetHeight([layoutManager lineFragmentRectForGlyphAtIndex:anIndex effectiveRange:nil]),
            [layoutManager locationForGlyphAtIndex:anIndex].y];
}

/*
    The larger text does not fit on the first line. That line is as high as it is without the larger text. The first
    mode breaks it at the space, and the second one before the first character that does not fit.
*/
- (void)testALineThatBreaksBeforeLargerTextKeepsItsHeight
{
    var modes = [CPLineBreakByWordWrapping, CPLineBreakByCharWrapping],
        texts = [[self lettersWithCount:20] + @" ", [self lettersWithCount:29]],
        expectedRanges = [[@"{0, 21}", @"{21, 10}"], [@"{0, 29}", @"{29, 10}"]],
        smallFont = [self fontOfSize:10.0 ascender:8.0 descender:-2.0],
        largeFont = [self fontOfSize:20.0 ascender:16.0 descender:-4.0];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < modes.length; i++)
    {
        var length = texts[i].length,
            message = @"mode " + modes[i];

        [self layOutString:texts[i] naturalHeightWithLineBreakMode:modes[i]];
        [textStorage addAttribute:CPFontAttributeName value:smallFont range:CPMakeRange(0, length)];

        var expected = [self heightAndBaselineOfLineAtIndex:0];

        [self layOutString:texts[i] + [self lettersWithCount:10] naturalHeightWithLineBreakMode:modes[i]];
        [textStorage addAttribute:CPFontAttributeName value:smallFont range:CPMakeRange(0, length)];
        [textStorage addAttribute:CPFontAttributeName value:largeFont range:CPMakeRange(length, 10)];

        var secondLine = [self heightAndBaselineOfLineAtIndex:length];

        [self assert:expectedRanges[i] equals:[self rangesOfLineFragments] message:message];
        [self assert:expected equals:[self heightAndBaselineOfLineAtIndex:0] message:message];
        [self assertTrue:(secondLine[0] > expected[0]) message:message + @", the second line is higher"];
        [self assertTrue:(secondLine[1] > expected[1]) message:message + @", the second line has a lower baseline"];
    }
}

/*
    Here each letter is as wide as its font is large. The typesetter measures the text, and the run draws it. Both
    have to use the same smaller font, and the same distance from the baseline of the line at 8.5 points.
*/
- (void)testSuperscriptAndSubscriptAreDrawnAsTheyWereMeasured
{
    var font = [self fontOfSize:10.0 ascender:8.0 descender:-2.0],
        scriptFont = [self fontOfSize:6.5 ascender:5.0 descender:-1.5],
        expectedExtents = [[5.0, 10.0], [15.0, 6.5], [21.5, 6.5]],
        expectedFonts = [font, scriptFont, scriptFont],
        expectedBaselines = [8.5, 5.0, 10.0];

    measuringMethod = class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), function(aReceiver, aSelector, aFont, aSpacing)
    {
        return [aFont size] * aReceiver.length;
    });

    [self layOutString:@"aaa" naturalHeightWithLineBreakMode:CPLineBreakByWordWrapping];
    [textStorage addAttribute:CPFontAttributeName value:font range:CPMakeRange(0, 3)];
    [textStorage addAttribute:CPSuperscriptAttributeName value:1 range:CPMakeRange(1, 1)];
    [textStorage addAttribute:CPSuperscriptAttributeName value:-1 range:CPMakeRange(2, 1)];

    var runs = [self runsOfLineAtIndex:0];

    for (var i = 0; i < 3; i++)
    {
        var message = @"index " + i,
            runFont = [runs[i] font];

        [self assert:expectedExtents[i] equals:[self extentOfCharacterAtIndex:i] message:message];
        [self assertTrue:(runFont === expectedFonts[i]) message:message + @", the font"];

        // The upper edge of the letter with its ascender, and the baseline that the run draws on.
        [self assert:expectedBaselines[i] equals:[layoutManager _characterOffsetAtLocation:i] + [runFont ascender] message:message];
        [self assert:expectedBaselines[i] equals:[layoutManager locationForGlyphAtIndex:i].y message:message];
    }
}

// MARK: The height of a line

/*
    From its ascender to its descender the font takes 10 points. Its line height, which a cell uses too, is 11 points.
*/
- (void)testALineIsAsHighAsTheLineHeightOfItsFont
{
    var font = [self fontOfSize:10.0 ascender:8.0 descender:-2.0 lineHeight:11.0];

    [self layOutString:@"a\nb" naturalHeightWithLineBreakMode:CPLineBreakByWordWrapping];
    [textStorage addAttribute:CPFontAttributeName value:font range:CPMakeRange(0, 3)];

    [self assert:[11.0, 8.0] equals:[self heightAndBaselineOfLineAtIndex:0]];
    [self assertOrigin:CGPointMake(5.0, 11.0) ofLineFragmentAtIndex:2];
}

/*
    Both fonts are 14 points high. The first reaches 12 points above the baseline, and the second 6 points below it.
*/
- (void)testALineHasRoomForItsHighestAndForItsLowestText
{
    var highFont = [self fontOfSize:14.0 ascender:12.0 descender:-2.0],
        lowFont = [self fontOfSize:15.0 ascender:8.0 descender:-6.0];

    [self layOutString:@"ab\nc" naturalHeightWithLineBreakMode:CPLineBreakByWordWrapping];
    [textStorage addAttribute:CPFontAttributeName value:highFont range:CPMakeRange(0, 4)];
    [textStorage addAttribute:CPFontAttributeName value:lowFont range:CPMakeRange(1, 1)];

    [self assert:[18.0, 12.0] equals:[self heightAndBaselineOfLineAtIndex:0]];
    [self assertOrigin:CGPointMake(5.0, 18.0) ofLineFragmentAtIndex:3];
}

/*
    Lays out aString in a font that is 11 points high and has its baseline 8 points down. Each attachment character
    stands for the next of someViews.
*/
- (void)layOutString:(CPString)aString views:(CPArray)someViews minimumLineHeight:(float)aMinimum maximumLineHeight:(float)aMaximum
{
    var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0],
        font = [self fontOfSize:10.0 ascender:8.0 descender:-2.0 lineHeight:11.0];

    [style setMinimumLineHeight:aMinimum];
    [style setMaximumLineHeight:aMaximum];
    [self layOutString:aString attachments:someViews style:style];
    [textStorage addAttribute:CPFontAttributeName value:font range:CPMakeRange(0, [aString length])];
}

/*
    A view stands on the baseline. The text needs 3 points below it.
*/
- (void)testALineWithAViewHasRoomBelowItsBaseline
{
    var heights = [5.0, 9.0, 50.0],
        expected = [[11.0, 8.0], [12.0, 9.0], [53.0, 50.0]];

    for (var i = 0; i < heights.length; i++)
    {
        [self layOutString:@"a" + _CPAttachmentCharacterAsString
                     views:[[self viewWithSize:CGSizeMake(20.0, heights[i])]]
         minimumLineHeight:0.0
         maximumLineHeight:0.0];

        [self assert:expected[i] equals:[self heightAndBaselineOfLineAtIndex:0] message:@"height " + heights[i]];
    }
}

/*
    The first line has room for 29 letters, so the view goes to the second one. The font of the view is larger than that
    of the letters, and the view is lower than both.
*/
- (void)testAViewThatMovesToTheNextLineTakesTheHeightOfItsFontAlong
{
    var largeFont = [self fontOfSize:20.0 ascender:16.0 descender:-4.0];

    [self makeLettersTenPointsWide];
    [self layOutString:[self lettersWithCount:25] + _CPAttachmentCharacterAsString
                 views:[[self viewWithSize:CGSizeMake(100.0, 5.0)]]
     minimumLineHeight:0.0
     maximumLineHeight:0.0];
    [textStorage addAttribute:CPFontAttributeName value:largeFont range:CPMakeRange(25, 1)];

    [self assert:[@"{0, 25}", @"{25, 1}"] equals:[self rangesOfLineFragments]];
    [self assert:[11.0, 8.0] equals:[self heightAndBaselineOfLineAtIndex:0]];
    [self assert:[20.0, 16.0] equals:[self heightAndBaselineOfLineAtIndex:25]];
}

/*
    The text needs 3 points below the baseline at every height, so a limit changes only the room above the text. 0 is no
    limit. The view would make the line 53 points high.
*/
- (void)testTheLineHeightLimitsChangeTheRoomAboveTheText
{
    // The minimum, the maximum, and the expected height and baseline.
    var limits = [[0.0, 0.0, 11.0, 8.0], [20.0, 0.0, 20.0, 17.0], [5.0, 20.0, 11.0, 8.0], [0.0, 6.0, 6.0, 3.0], [15.0, 15.0, 15.0, 12.0]];

    for (var i = 0; i < limits.length; i++)
    {
        var limit = limits[i],
            message = @"limits " + limit[0] + @" and " + limit[1];

        [self layOutString:@"a\nb" views:[] minimumLineHeight:limit[0] maximumLineHeight:limit[1]];

        [self assert:[limit[2], limit[3]] equals:[self heightAndBaselineOfLineAtIndex:0] message:message];
        [self assert:limit[2] equals:CGRectGetHeight([layoutManager lineFragmentUsedRectForGlyphAtIndex:0 effectiveRange:nil]) message:message];
        [self assertOrigin:CGPointMake(5.0, limit[2]) ofLineFragmentAtIndex:2];

        // The upper edge of the letter is 8 points above the baseline.
        [self assert:limit[3] - 8.0 equals:[layoutManager _characterOffsetAtLocation:0] message:message];
    }

    [self layOutString:_CPAttachmentCharacterAsString
                 views:[[self viewWithSize:CGSizeMake(20.0, 50.0)]]
     minimumLineHeight:0.0
     maximumLineHeight:20.0];
    [self assert:[20.0, 17.0] equals:[self heightAndBaselineOfLineAtIndex:0]];
}

/*
    The font needs 11 points, and the maximum leaves 9. The line spacing of 10 points is added below the text, and the
    maximum does not limit it.
*/
- (void)testTheLineSpacingIsAPartOfTheLine
{
    var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0],
        font = [self fontOfSize:10.0 ascender:8.0 descender:-2.0 lineHeight:11.0];

    [style setMinimumLineHeight:0.0];
    [style setMaximumLineHeight:9.0];
    [style setLineSpacing:10.0];
    [self layOutString:@"a\nb" attachments:[] style:style];
    [textStorage addAttribute:CPFontAttributeName value:font range:CPMakeRange(0, 3)];

    [self assert:[19.0, 6.0] equals:[self heightAndBaselineOfLineAtIndex:0]];
    [self assert:19.0 equals:CGRectGetHeight([layoutManager lineFragmentUsedRectForGlyphAtIndex:0 effectiveRange:nil])];
    [self assertOrigin:CGPointMake(5.0, 19.0) ofLineFragmentAtIndex:2];
}

/*
    The font needs 11 points, with the baseline 8 points down. The multiple changes the room above the text, and the
    limits apply to the result. The line spacing of 4 points is not multiplied. A multiple of 0 has no effect.
*/
- (void)testTheLineHeightMultipleIsAppliedBeforeTheLimits
{
    // The multiple, the minimum, the maximum, and the expected height and baseline.
    var cases = [[0.0, 0.0, 0.0, 15.0, 8.0],
                 [2.0, 0.0, 0.0, 26.0, 19.0],
                 [0.5, 0.0, 0.0, 9.5, 2.5],
                 [2.0, 30.0, 0.0, 34.0, 27.0],
                 [2.0, 0.0, 15.0, 19.0, 12.0]];

    for (var i = 0; i < cases.length; i++)
    {
        var style = [self styleWithSpaceBefore:0.0 after:0.0];

        [style setLineHeightMultiple:cases[i][0]];
        [style setMinimumLineHeight:cases[i][1]];
        [style setMaximumLineHeight:cases[i][2]];
        [style setLineSpacing:4.0];
        [self layOutString:@"a\nb" style:style];

        [self assert:[cases[i][3], cases[i][4]] equals:[self heightAndBaselineOfLineAtIndex:0] message:@"case " + i];
        [self assertOrigin:CGPointMake(5.0, cases[i][3]) ofLineFragmentAtIndex:2];
    }
}

// MARK: The space between paragraphs

- (CPParagraphStyle)styleWithSpaceBefore:(float)aSpaceBefore after:(float)aSpaceAfter
{
    var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0];

    [style setMinimumLineHeight:0.0];
    [style setParagraphSpacingBefore:aSpaceBefore];
    [style setParagraphSpacing:aSpaceAfter];

    return style;
}

/*
    Lays out aString in a font that is 11 points high and has its baseline 8 points down.
*/
- (void)layOutString:(CPString)aString style:(CPParagraphStyle)aStyle
{
    var font = [self fontOfSize:10.0 ascender:8.0 descender:-2.0 lineHeight:11.0];

    [self layOutString:aString attachments:[] style:aStyle];
    [textStorage addAttribute:CPFontAttributeName value:font range:CPMakeRange(0, [aString length])];
}

/*
    Returns the upper edge and the height of a line, those of its used rectangle, and the distance from the upper edge
    of the line down to its baseline.
*/
- (CPArray)verticalPlaceOfLineAtIndex:(unsigned)anIndex
{
    var rect = [layoutManager lineFragmentRectForGlyphAtIndex:anIndex effectiveRange:nil],
        usedRect = [layoutManager lineFragmentUsedRectForGlyphAtIndex:anIndex effectiveRange:nil];

    return [CGRectGetMinY(rect), CGRectGetHeight(rect), CGRectGetMinY(usedRect), CGRectGetHeight(usedRect), [layoutManager locationForGlyphAtIndex:anIndex].y];
}

/*
    The second paragraph has two lines. Only the first of them has the space of 5 points before the paragraph, and only
    the second one the space of 3 points after it. No paragraph follows the last one, and none is before the first. The
    line spacing of 2 points is below each line, and in the used rectangle.
*/
- (void)testTheSpaceBetweenParagraphsIsInTheRectanglesOfTheirLines
{
    var style = [self styleWithSpaceBefore:5.0 after:3.0],
        indexes = [0, 2, 31, 38],
        expectedPlaces = [[0.0, 16.0, 0.0, 13.0, 8.0], [16.0, 18.0, 21.0, 13.0, 13.0], [34.0, 16.0, 34.0, 13.0, 8.0], [50.0, 18.0, 55.0, 13.0, 13.0]];

    [style setLineSpacing:2.0];
    [self makeLettersTenPointsWide];
    [self layOutString:@"a\n" + [self lettersWithCount:35] + @"\na" style:style];

    [self assert:[@"{0, 2}", @"{2, 29}", @"{31, 7}", @"{38, 1}"] equals:[self rangesOfLineFragments]];

    for (var i = 0; i < indexes.length; i++)
    {
        [self assert:expectedPlaces[i] equals:[self verticalPlaceOfLineAtIndex:indexes[i]] message:@"line " + i];

        // The baseline measured from the upper edge of the letter.
        [self assert:expectedPlaces[i][0] + expectedPlaces[i][4] equals:[self baselineOfCharacterAtIndex:indexes[i]] message:@"line " + i];
    }
}

/*
    The first text container has room for one line, so the second paragraph is the first one in the second container.
    After a change of a letter, the layout begins at the line above that letter.
*/
- (void)testTheFirstParagraphInATextContainerHasNoSpaceBeforeIt
{
    var indexes = [0, 2, 4, 6],
        heights = function() { return indexes.map(function(anIndex) { return [self verticalPlaceOfLineAtIndex:anIndex][1]; }); };

    [container setMaximumNumberOfLines:1];
    [layoutManager addTextContainer:[[CPTextContainer alloc] initWithContainerSize:CGSizeMake(300.0, 1e7)]];
    [self layOutString:@"a\nb\nc\nd" style:[self styleWithSpaceBefore:5.0 after:0.0]];

    [self assert:[11.0, 11.0, 16.0, 16.0] equals:heights()];

    for (var i = 0; i < indexes.length; i++)
    {
        [textStorage replaceCharactersInRange:CPMakeRange(indexes[i], 1) withString:@"x"];

        [self assert:[11.0, 11.0, 16.0, 16.0] equals:heights() message:@"after a change at " + indexes[i]];
    }
}

/*
    The highlight and the background of three paragraphs have no gaps. The rectangle around a letter, which gives the
    insertion point its place, does not include the space between the paragraphs.
*/
- (void)testTheHighlightCoversTheSpaceBetweenParagraphs
{
    var selections = [CPMakeRange(0, 5), CPMakeRange(CPNotFound, 0)];

    [self makeLettersTenPointsWide];
    [self layOutString:@"a\nb\nc" style:[self styleWithSpaceBefore:5.0 after:3.0]];

    for (var i = 0; i < selections.length; i++)
    {
        var rects = [layoutManager rectArrayForCharacterRange:CPMakeRange(0, 5)
                                 withinSelectedCharacterRange:selections[i]
                                              inTextContainer:container
                                                    rectCount:nil];

        [self assert:[[0.0, 14.0], [14.0, 19.0], [33.0, 16.0]]
              equals:rects.map(function(aRect) { return [CGRectGetMinY(aRect), CGRectGetHeight(aRect)]; })
             message:@"selection " + i];
    }

    [self assert:CPStringFromRect(CGRectMake(5.0, 19.0, 10.0, 11.0))
          equals:CPStringFromRect([layoutManager boundingRectForGlyphRange:CPMakeRange(2, 1) inTextContainer:container])];
}

/*
    The typesetter asks about the first line of the second paragraph, and never about the first line of the text.
*/
- (void)testASubclassCanChangeTheSpaceBeforeAParagraph
{
    var typesetter = [[_CPTypesetterTestSpacingTypesetter alloc] init];

    [layoutManager setTypesetter:typesetter];
    [self layOutString:@"a\nb" style:[self styleWithSpaceBefore:5.0 after:0.0]];

    [self assert:[11.0, 18.0, 18.0, 11.0, 15.0] equals:[self verticalPlaceOfLineAtIndex:2]];
    [self assert:@"2 " + CPStringFromRect(CGRectMake(0.0, 11.0, 300.0, 11.0)) equals:[[typesetter questions] lastObject]];
    [self assertTrue:[typesetter questions].every(function(aQuestion) { return aQuestion.indexOf("2 ") === 0; })];
}

/*
    After a change, only some of the lines are laid out again. A complete layout of the same text shows where all of
    them should be. The first line of a paragraph has room for 27 letters, so "bb" is on a wrapped line. Every second
    change reverses the one before it.
*/
- (void)testAChangeOfTheTextKeepsTheSpaceBetweenParagraphs
{
    var style = [self styleWithSpaceBefore:5.0 after:3.0],
        // The characters that are replaced, and the text that takes their place.
        changes = [
            [CPMakeRange(31, 0), @"\n"], [CPMakeRange(31, 1), @""],
            [CPMakeRange(2, 0), @"\n"], [CPMakeRange(2, 1), @""],
            [CPMakeRange(2, 1), @""], [CPMakeRange(2, 0), @"\n"],
            [CPMakeRange(33, 1), @" "], [CPMakeRange(33, 1), @"\n"],
            [CPMakeRange(0, 0), @"x"], [CPMakeRange(0, 1), @""],
            [CPMakeRange(40, 0), @"x"], [CPMakeRange(40, 1), @""],
            [CPMakeRange(39, 1), @""], [CPMakeRange(39, 0), @"\n"]
        ],
        placesInLayout = function()
        {
            var places = [CPStringFromRect([layoutManager extraLineFragmentRect])];

            for (var index = 0; index < [textStorage length]; index++)
                places.push([self verticalPlaceOfLineAtIndex:index].concat([self extentOfCharacterAtIndex:index]).join(" "));

            return places;
        };

    [style setFirstLineHeadIndent:20.0];
    [style setHeadIndent:10.0];
    [self makeLettersTenPointsWide];
    [self layOutString:@"a\n\n" + [self lettersWithCount:27] + @" bb\ncc\ndd\n" style:style];

    [self assert:[@"{0, 2}", @"{2, 1}", @"{3, 28}", @"{31, 3}", @"{34, 3}", @"{37, 3}"] equals:[self rangesOfLineFragments]];

    for (var i = 0; i < changes.length; i++)
    {
        [textStorage replaceCharactersInRange:changes[i][0] withString:changes[i][1]];

        var placesAfterChange = placesInLayout();

        // Lays out the whole text.
        [layoutManager textContainerChangedGeometry:container];

        [self assert:placesInLayout() equals:placesAfterChange message:@"change " + i];
    }
}

// MARK: The writing direction

/*
    Returns a word in Hebrew, which is written from right to left.
*/
- (CPString)hebrewWordWithLength:(int)aLength
{
    return new Array(aLength + 1).join("\u05D0");
}

/*
    Returns digits, which have no writing direction of their own.
*/
- (CPString)digitsWithCount:(int)aCount
{
    return new Array(aCount + 1).join("1");
}

/*
    The third text is in Arabic. Each text is 30 points wide, and the padding at its two ends 10. At the right, its used
    rectangle begins 260 points from the left.
*/
- (void)testNaturalAlignmentFollowsTheWritingDirection
{
    var hebrew = [self hebrewWordWithLength:3],
        cases = [
            [@"abc", CPWritingDirectionNatural, 0.0],
            [hebrew, CPWritingDirectionNatural, 260.0],
            [@"\u0627\u0628\u062A", CPWritingDirectionNatural, 260.0],
            [@"123", CPWritingDirectionNatural, 0.0],
            [@"abc", CPWritingDirectionRightToLeft, 260.0],
            [hebrew, CPWritingDirectionLeftToRight, 0.0]
        ];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < cases.length; i++)
    {
        var style = [self styleWithAlignment:CPNaturalTextAlignment];

        [style setBaseWritingDirection:cases[i][1]];
        [self layOutString:cases[i][0] attachments:[] style:style];

        [self assert:[cases[i][2], 40.0] equals:[self usedExtentOfLineAtIndex:0] message:@"case " + i];
    }
}

/*
    Text without a paragraph style has the default one.
*/
- (void)testTextWithoutAParagraphStyleHasNaturalAlignment
{
    [self makeLettersTenPointsWide];
    [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"abc\n" + [self hebrewWordWithLength:3]];

    [self assert:[0.0, 40.0] equals:[self usedExtentOfLineAtIndex:0]];
    [self assert:[260.0, 40.0] equals:[self usedExtentOfLineAtIndex:4]];
}

/*
    The lines have room for 290 points. The indent of the first line is 40 points. The tail indent ends the line 20
    points before the other margin, or 150 points after the margin at which the line begins.
*/
- (void)testTheIndentsAreMeasuredFromTheMarginWhereTheParagraphBegins
{
    var alignments = [CPLeftTextAlignment, CPCenterTextAlignment, CPRightTextAlignment, CPNaturalTextAlignment, CPJustifiedTextAlignment],
        cases = [
            [@"abc", -20.0, [40.0, 140.0, 240.0, 40.0, 40.0]],
            [@"abc", 150.0, [40.0, 80.0, 120.0, 40.0, 40.0]],
            [[self hebrewWordWithLength:3], -20.0, [20.0, 120.0, 220.0, 220.0, 220.0]],
            [[self hebrewWordWithLength:3], 150.0, [140.0, 180.0, 220.0, 220.0, 220.0]]
        ];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < cases.length; i++)
    {
        for (var j = 0; j < alignments.length; j++)
        {
            var style = [self styleWithFirstLineHeadIndent:40.0 headIndent:0.0 tailIndent:cases[i][1]];

            [style setAlignment:alignments[j]];
            [self layOutString:cases[i][0] attachments:[] style:style];

            [self assert:[cases[i][2][j], 40.0] equals:[self usedExtentOfLineAtIndex:0] message:@"case " + i + @", alignment " + alignments[j]];
        }
    }
}

/*
    The first line has 27 letters beside its indent of 20 points, and the second one 28 beside its indent of 10.
*/
- (void)testWrappedLinesHaveTheHeadIndentAtTheRight
{
    var style = [self styleWithFirstLineHeadIndent:20.0 headIndent:10.0 tailIndent:0.0];

    [self makeLettersTenPointsWide];
    [self layOutString:[self hebrewWordWithLength:58] attachments:[] style:style];

    [self assert:[@"{0, 27}", @"{27, 28}", @"{55, 3}"] equals:[self rangesOfLineFragments]];
    [self assert:[0.0, 280.0] equals:[self usedExtentOfLineAtIndex:0]];
    [self assert:[0.0, 290.0] equals:[self usedExtentOfLineAtIndex:27]];
    [self assert:[250.0, 40.0] equals:[self usedExtentOfLineAtIndex:55]];
}

/*
    The first text has three words of 10 letters, and the last of them is on the second line. The first line of the
    second text has one word of 3 letters, so it has no space that can become wider.
*/
- (void)testAJustifiedLineThatIsNotFilledStandsAtTheRight
{
    var style = [self styleWithAlignment:CPJustifiedTextAlignment],
        word = [self hebrewWordWithLength:10];

    [self makeLettersTenPointsWide];

    [self layOutString:word + @" " + word + @" " + word attachments:[] style:style];
    [self assert:[0.0, 300.0] equals:[self usedExtentOfLineAtIndex:0]];
    [self assert:[190.0, 110.0] equals:[self usedExtentOfLineAtIndex:22]];

    [self layOutString:[self hebrewWordWithLength:3] + @" " + [self lettersWithCount:28] attachments:[] style:style];
    [self assert:[@"{0, 4}", @"{4, 28}"] equals:[self rangesOfLineFragments]];
    [self assert:[260.0, 40.0] equals:[self usedExtentOfLineAtIndex:0]];
}

/*
    The line has room for 29 letters and a half, so 5 points are left beside the text.
*/
- (void)testALineWithAnEllipsisStandsAtTheRight
{
    var style = [self styleWithAlignment:CPNaturalTextAlignment];

    [style setLineBreakMode:CPLineBreakByTruncatingTail];
    [container setSize:CGSizeMake(305.0, 1e7)];
    [self makeLettersTenPointsWide];
    [self layOutString:[self hebrewWordWithLength:35] attachments:[] style:style];

    [self assert:@"{28, 7}" equals:[self missingRangeAtIndex:0]];
    [self assert:[5.0, 300.0] equals:[self usedExtentOfLineAtIndex:0]];
}

/*
    The tab ends at the tab stop, 56 points from the margin. The line is therefore 66 points wide.
*/
- (void)testATabStopIsMeasuredFromTheMarginWhereTheParagraphBegins
{
    var typesetter = [[_CPTypesetterTestTabTypesetter alloc] init],
        style = [self styleWithAlignment:CPNaturalTextAlignment];

    [style setTabStops:[[[CPTextTab alloc] initWithType:CPLeftTabStopType location:56.0]]];
    [layoutManager setTypesetter:typesetter];
    [self makeLettersTenPointsWide];
    [self layOutString:@"a\tb\n\u05D0\t\u05D1" attachments:[] style:style];

    [self assert:[CPWritingDirectionLeftToRight, CPWritingDirectionRightToLeft]
          equals:[typesetter directions].filter(function(aDirection, anIndex, someDirections) { return aDirection !== someDirections[anIndex - 1]; })];
    [self assert:[0.0, 76.0] equals:[self usedExtentOfLineAtIndex:0]];
    [self assert:[224.0, 76.0] equals:[self usedExtentOfLineAtIndex:4]];
}

/*
    After a change, only some of the lines are laid out again. A complete layout of the same text shows what they should
    be. The second paragraph has three lines, and its only letter is on the last one.

    Without indents, the first two lines of this paragraph fill their room, so they look the same in both directions.
    With indents, each of its lines has another place in the other direction.
*/
- (void)testAChangeOfTheTextCanReverseAParagraph
{
    var text = @"a\n" + [self digitsWithCount:70] + @" a\n" + [self hebrewWordWithLength:3] + @"\n1",
        styles = [
            [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0],
            [self styleWithFirstLineHeadIndent:20.0 headIndent:10.0 tailIndent:0.0]
        ],
        // The characters that are replaced, and the text that takes their place.
        changes = [
            [CPMakeRange(73, 1), @"\u05D0"],
            [CPMakeRange(73, 1), @""],
            [CPMakeRange(73, 2), @""],
            [CPMakeRange(74, 1), @""],
            [CPMakeRange(72, 0), @"\n"],
            [CPMakeRange(50, 0), @"\u05D0"],
            [CPMakeRange(2, 1), @"\u05D0"],
            [CPMakeRange(2, 0), @"\u05D0"],
            [CPMakeRange(1, 1), @" "],
            [CPMakeRange(75, 0), @"a"],
            [CPMakeRange(75, 3), @""],
            [CPMakeRange(78, 1), @""]
        ];

    [self makeLettersTenPointsWide];

    for (var i = 0; i < styles.length; i++)
    {
        for (var j = 0; j < changes.length; j++)
        {
            [self layOutString:text attachments:[] style:styles[i]];
            [textStorage replaceCharactersInRange:changes[j][0] withString:changes[j][1]];

            var description = [self descriptionOfLayout];

            // Lays out the whole text.
            [layoutManager textContainerChangedGeometry:container];

            [self assert:[self descriptionOfLayout] equals:description message:@"style " + i + @", change " + j];
        }
    }
}

/*
    The paragraph has three lines of digits. The letter that is added at its end and removed again is the only one.
*/
- (void)testALetterOnTheLastLineMovesTheFirstLine
{
    var style = [self styleWithFirstLineHeadIndent:20.0 headIndent:10.0 tailIndent:0.0];

    [self makeLettersTenPointsWide];
    [self layOutString:[self digitsWithCount:60] attachments:[] style:style];
    [self assert:[20.0, 280.0] equals:[self usedExtentOfLineAtIndex:0]];

    [textStorage replaceCharactersInRange:CPMakeRange(60, 0) withString:@"\u05D0"];
    [self assert:[0.0, 280.0] equals:[self usedExtentOfLineAtIndex:0]];

    [textStorage replaceCharactersInRange:CPMakeRange(60, 1) withString:@""];
    [self assert:[20.0, 280.0] equals:[self usedExtentOfLineAtIndex:0]];
}

@end
