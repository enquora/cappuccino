/*
 *  CPLayoutManagerTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-25.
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
@import <AppKit/CPTextContainer.j>
@import <AppKit/CPLayoutManager.j>
@import <AppKit/CPTextStorage.j>
@import <AppKit/CPTextView.j>
@import <AppKit/CPTypesetter.j>

/*
    The tops of the lines that were drawn.
*/
var CPLayoutManagerTestDrawnLines = [];

/*
    Notes that it was drawn. Without a browser there is nothing to draw into.
*/
@implementation _CPLayoutManagerTestLineFragment : _CPLineFragment

- (void)showGlyphsInRange:(CPRange)aRange inTextView:(CPTextView)aTextView atPoint:(CGPoint)aPoint
{
    CPLayoutManagerTestDrawnLines.push(CGRectGetMinY(_fragmentRect));
}

@end

/*
    The glyph ranges of the lines that were laid out.
*/
var CPLayoutManagerTestLaidOutLines = [];

/*
    Notes that it was made, which happens whenever its line is laid out.
*/
@implementation _CPLayoutManagerTestNotedLineFragment : _CPLineFragment

- (id)initWithRange:(CPRange)aRange textContainer:(CPTextContainer)aContainer textStorage:(CPTextStorage)aTextStorage
{
    CPLayoutManagerTestLaidOutLines.push(CPStringFromRange(aRange));

    return [super initWithRange:aRange textContainer:aContainer textStorage:aTextStorage];
}

@end

/*
    The colors of the lines that were written, with an empty string for each time that text lost its lines.
*/
var CPLayoutManagerTestLineColors = [];

/*
    Notes the colors of the lines that it would write. Without a browser there is no element to write them in.
*/
@implementation _CPLayoutManagerTestNotingElement : _CPTextRunElement

- (void)_writeParts:(CPArray)someParts
{
    CPLayoutManagerTestLineColors.push([self _decorationParts].map(function(aLine) { return aLine.properties.textDecorationColor; }).join(" "));
}

@end

/*
    The messages for lines that a layout manager got, with the arguments of each.
*/
var CPLayoutManagerTestLineMessages = [];

/*
    Notes the lines that it is told to draw. It never draws an underline, and a strikethrough only if it is not told
    to leave it out.
*/
@implementation _CPLayoutManagerTestLinesLayoutManager : CPLayoutManager
{
    BOOL _omitsStrikethrough @accessors(property=omitsStrikethrough);
}

- (void)drawUnderlineForGlyphRange:(CPRange)glyphRange underlineType:(CPUnderlineStyle)underlineVal baselineOffset:(float)baselineOffset lineFragmentRect:(CGRect)lineRect lineFragmentGlyphRange:(CPRange)lineGlyphRange containerOrigin:(CGPoint)containerOrigin
{
    CPLayoutManagerTestLineMessages.push({
        line: @"underline",
        range: CPStringFromRange(glyphRange),
        style: underlineVal,
        baselineOffset: baselineOffset,
        lineRect: CPStringFromRect(lineRect),
        lineRange: CPStringFromRange(lineGlyphRange),
        origin: CPStringFromPoint(containerOrigin)
    });
}

- (void)drawStrikethroughForGlyphRange:(CPRange)glyphRange strikethroughType:(CPUnderlineStyle)strikethroughVal baselineOffset:(float)baselineOffset lineFragmentRect:(CGRect)lineRect lineFragmentGlyphRange:(CPRange)lineGlyphRange containerOrigin:(CGPoint)containerOrigin
{
    CPLayoutManagerTestLineMessages.push({
        line: @"strikethrough",
        range: CPStringFromRange(glyphRange),
        style: strikethroughVal,
        baselineOffset: baselineOffset,
        lineRect: CPStringFromRect(lineRect),
        lineRange: CPStringFromRange(lineGlyphRange),
        origin: CPStringFromPoint(containerOrigin)
    });

    if (!_omitsStrikethrough)
        [super drawStrikethroughForGlyphRange:glyphRange
                            strikethroughType:strikethroughVal
                               baselineOffset:baselineOffset
                             lineFragmentRect:lineRect
                       lineFragmentGlyphRange:lineGlyphRange
                              containerOrigin:containerOrigin];
}

@end

/*
    Notes the glyphs that have a line, before the white space at the ends of the line is left out. It draws no lines.
*/
@implementation _CPLayoutManagerTestLineRangesLayoutManager : CPLayoutManager

- (void)underlineGlyphRange:(CPRange)glyphRange underlineType:(CPUnderlineStyle)underlineVal lineFragmentRect:(CGRect)lineRect lineFragmentGlyphRange:(CPRange)lineGlyphRange containerOrigin:(CGPoint)containerOrigin
{
    CPLayoutManagerTestLineMessages.push(@"underline " + CPStringFromRange(glyphRange));
}

- (void)strikethroughGlyphRange:(CPRange)glyphRange strikethroughType:(CPUnderlineStyle)strikethroughVal lineFragmentRect:(CGRect)lineRect lineFragmentGlyphRange:(CPRange)lineGlyphRange containerOrigin:(CGPoint)containerOrigin
{
    CPLayoutManagerTestLineMessages.push(@"strikethrough " + CPStringFromRange(glyphRange));
}

@end

/*
    Underlines the glyphs of the first line after it has drawn them.
*/
@implementation _CPLayoutManagerTestMarkingLayoutManager : CPLayoutManager

- (void)drawGlyphsForGlyphRange:(CPRange)aRange atPoint:(CGPoint)aPoint
{
    [super drawGlyphsForGlyphRange:aRange atPoint:aPoint];

    var lineRange = CPMakeRange(0, 0),
        lineRect = [self lineFragmentRectForGlyphAtIndex:0 effectiveRange:lineRange];

    [self underlineGlyphRange:lineRange
                underlineType:CPUnderlineStyleSingle
             lineFragmentRect:lineRect
       lineFragmentGlyphRange:lineRange
              containerOrigin:aPoint];
}

@end

/*
    Makes a plain object with a style where a browser would make an element.
*/
@implementation _CPLayoutManagerTestDrawnElement : _CPTextRunElement

- (DOMElement)_newElementForText
{
    return {style: {}};
}

@end

/*
    The backgrounds that were filled, each with the characters, the rectangles, the color, and the color that was set
    in the graphics context.
*/
var CPLayoutManagerTestFills = [];

/*
    Notes the backgrounds that it would fill.
*/
@implementation _CPLayoutManagerTestFillingLayoutManager : CPLayoutManager

- (void)fillBackgroundRectArray:(CPArray)rectArray count:(unsigned)rectCount forCharacterRange:(CPRange)charRange color:(CPColor)aColor
{
    var graphicsPort = [[CPGraphicsContext currentContext] graphicsPort];

    CPLayoutManagerTestFills.push({
        range: CPStringFromRange(charRange),
        rects: rectArray.slice(0, rectCount).map(function(aRect) { return CPStringFromRect(aRect); }),
        color: aColor,
        fillStyle: graphicsPort ? graphicsPort.gState.fillStyle : nil
    });
}

@end

/*
    The steps in which a text was drawn, with the glyphs of each.
*/
var CPLayoutManagerTestSteps = [];

/*
    Notes the steps, and draws nothing.
*/
@implementation _CPLayoutManagerTestStepsLayoutManager : CPLayoutManager

- (void)drawBackgroundForGlyphRange:(CPRange)aRange atPoint:(CGPoint)aPoint
{
    CPLayoutManagerTestSteps.push(@"background " + CPStringFromRange(aRange));
}

- (void)drawGlyphsForGlyphRange:(CPRange)aRange atPoint:(CGPoint)aPoint
{
    CPLayoutManagerTestSteps.push(@"glyphs " + CPStringFromRange(aRange));
}

@end

/*
    Shows text that has an attribute of the application in red. No temporary attribute is set.
*/
@implementation _CPLayoutManagerTestRuleLayoutManager : CPLayoutManager

- (CPDictionary)temporaryAttributesAtCharacterIndex:(unsigned)charIndex effectiveRange:(CPRangePointer)effectiveRange
{
    var isRed = [[self textStorage] attribute:@"CPLayoutManagerTestRule" atIndex:charIndex effectiveRange:effectiveRange];

    return isRed ? @{CPForegroundColorAttributeName: [CPColor redColor]} : @{};
}

@end

/*
    Is the delegate of a layout manager, and keeps what it is told about the layout. Text containers are named by
    their index. It can change something itself when the layout of a text container is complete.
*/
@implementation _CPLayoutManagerTestDelegate : CPObject <CPLayoutManagerDelegate>
{
    CPArray     _messages           @accessors(property=messages);
    Function    _changeOnCompletion @accessors(property=changeOnCompletion);
}

- (id)init
{
    if (self = [super init])
        _messages = [];

    return self;
}

- (void)layoutManagerDidInvalidateLayout:(CPLayoutManager)sender
{
    _messages.push(@"invalid");
}

- (void)layoutManager:(CPLayoutManager)aLayoutManager didCompleteLayoutForTextContainer:(CPTextContainer)aTextContainer atEnd:(BOOL)layoutFinishedFlag
{
    var name = aTextContainer ? [[aLayoutManager textContainers] indexOfObjectIdenticalTo:aTextContainer] : @"none";

    _messages.push(@"complete " + name + (layoutFinishedFlag ? @" at end" : @""));

    if (_changeOnCompletion)
        _changeOnCompletion(aTextContainer, layoutFinishedFlag);
}

- (void)layoutManager:(CPLayoutManager)aLayoutManager textContainer:(CPTextContainer)aTextContainer didChangeGeometryFromSize:(CGSize)oldSize
{
    _messages.push(@"geometry " + [[aLayoutManager textContainers] indexOfObjectIdenticalTo:aTextContainer] + @" " + CPStringFromSize(oldSize));
}

@end

/*
    Is the delegate of a layout manager, and decides about the temporary attributes with a function.
*/
@implementation _CPLayoutManagerTestAttributesDelegate : CPObject <CPLayoutManagerDelegate>
{
    Function _answer @accessors(property=answer);
}

- (CPDictionary)layoutManager:(CPLayoutManager)aLayoutManager shouldUseTemporaryAttributes:(CPDictionary)attrs forDrawingToScreen:(BOOL)toScreen atCharacterIndex:(unsigned)charIndex effectiveRange:(CPRangePointer)effectiveCharRange
{
    return _answer(attrs, toScreen, charIndex, effectiveCharRange);
}

@end

/*
    Enables tests of mid-layout changes and recovery from failure, injecting a
    one-time action or an exception after a paragraph's lines are stored.
*/
@implementation _CPLayoutManagerTestTypesetter : CPSimpleTypesetter
{
    Function    _action @accessors(property=action);
    BOOL        _fails  @accessors(property=fails);
}

- (void)endParagraph
{
    [super endParagraph];

    var action = _action;

    _action = nil;

    if (action)
        action();

    if (_fails)
        [CPException raise:CPGenericException reason:@"The typesetter fails."];
}

@end

/*
    A dynamic color. It has another value in the Dark Aqua appearance, and another one in a dark theme.
*/
@implementation _CPLayoutManagerTestColor : _CPDynamicColor
{
    CPTheme _darkTheme @accessors(property=darkTheme);
}

- (CPColor)_valueInAppearance:(CPAppearance)anAppearance
{
    if (_CPThemeCurrentDrawing() === _darkTheme)
        return [CPColor greenColor];

    return [anAppearance name] === CPAppearanceNameDarkAqua ? [CPColor whiteColor] : [CPColor blackColor];
}

- (_CPDynamicColor)_dynamicCopy
{
    var color = [[_CPLayoutManagerTestColor alloc] _initDynamicColor];

    [color setDarkTheme:_darkTheme];

    return color;
}

@end

/*
    A change of the text lays the text out at once. These tests are about the layout at any other time: after
    it was invalidated, and after an exception.

    Without a browser, text has no size. In these tests letters are 0 points wide, and the font makes a line
    12 points high. To see whether the text was laid out again, a test makes the font taller and the lines 24
    points high. The layout manager is not told of that.
*/
@implementation CPLayoutManagerTest : OJTestCase
{
    CPFont          font;
    CPTextStorage   textStorage;
    CPLayoutManager layoutManager;
    CPTextContainer firstContainer;
    CPTextContainer secondContainer;
    JSObject        measuringMethod;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    // Fonts are shared, so this one has a name of its own. Its line height contains 2 points of leading.
    font = [CPFont fontWithName:@"CPLayoutManagerTest" size:10.0];

    font._ascender = 8.0;
    font._descender = -2.0;
    font._lineHeight = 12.0;

    CPLayoutManagerTestDrawnLines = [];
    CPLayoutManagerTestLaidOutLines = [];
    CPLayoutManagerTestFills = [];
    CPLayoutManagerTestSteps = [];
    CPLayoutManagerTestLineColors = [];
    CPLayoutManagerTestLineMessages = [];

    // Another test can have left its graphics context.
    [CPGraphicsContext setCurrentContext:nil];
}

- (void)tearDown
{
    if (measuringMethod)
        class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), measuringMethod);
}

// MARK: Helpers

/*
    Lays out four lines. They begin at 0, 4, 8 and 14, and the text has 18 characters. The first text
    container has room for all of them, but only for three lines that are 24 points high. The second one takes
    the rest.
*/
- (void)layOutFourLines
{
    [self layOutText:@"one\ntwo\nthree\nfour"];
}

/*
    Lays out a text with lines that are 12 points high, in the two text containers of -layOutFourLines.
*/
- (void)layOutText:(CPString)aString
{
    font._ascender = 8.0;
    font._lineHeight = 12.0;

    textStorage = [[CPTextStorage alloc] initWithString:aString attributes:@{CPFontAttributeName: font}];
    layoutManager = [[CPLayoutManager alloc] init];
    firstContainer = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(300.0, 50.0)];
    secondContainer = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(300.0, 50.0)];

    [layoutManager setLineFragmentFactory:[_CPLayoutManagerTestLineFragment class]];
    [textStorage addLayoutManager:layoutManager];
    [layoutManager addTextContainer:firstContainer];
    [layoutManager addTextContainer:secondContainer];
}

/*
    Makes the font taller. The next layout then makes lines that are 24 points high.
*/
- (void)makeTheFontTaller
{
    font._ascender = 18.0;
    font._lineHeight = 24.0;
}

/*
    Makes the lines 24 points high, and invalidates the layout of all the text.
*/
- (void)makeTheLinesTaller
{
    [self makeTheFontTaller];
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(0, [textStorage length]) actualCharacterRange:nil];
}

/*
    Lays out four lines in one text container. They begin at 0, 4, 8 and 10, and aView is on the third.
*/
- (void)layOutFourLinesWithView:(CPView)aView
{
    var text = [[CPAttributedString alloc] initWithString:@"one\ntwo\n"];

    [text appendAttributedString:[CPTextStorage attributedStringWithAttachment:aView]];
    [text appendAttributedString:[[CPAttributedString alloc] initWithString:@"\nfour"]];

    textStorage = [[CPTextStorage alloc] initWithAttributedString:text];
    layoutManager = [[CPLayoutManager alloc] init];
    firstContainer = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(300.0, 1e7)];

    [textStorage addLayoutManager:layoutManager];
    [layoutManager addTextContainer:firstContainer];
}

/*
    Returns a text view that shows the four lines of -layOutFourLines. All of them are in its text container.
*/
- (CPTextView)textViewWithFourLines
{
    [self layOutFourLines];
    [layoutManager removeTextContainerAtIndex:1];

    return [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0) textContainer:firstContainer];
}

- (float)topOfLineAtIndex:(unsigned)anIndex
{
    return CGRectGetMinY([layoutManager lineFragmentRectForGlyphAtIndex:anIndex effectiveRange:nil]);
}

/*
    Returns an object that can say how a run looks in the page. It needs no page for that.
*/
- (_CPTextRunElement)elementForRun:(_CPTextRun)aRun
{
    return [[_CPTextRunElement alloc] initWithRun:aRun];
}

/*
    Shows the first run of the text with an element of this class. A plain object with a style stands in for the page
    element, and counts as being in the page already.
*/
- (void)showFirstRunWithElementOfClass:(Class)aClass
{
    var run = layoutManager._lineFragments[0]._runs[0],
        element = [[aClass alloc] initWithRun:run];

    element._DOMElement = {style: {}};
    element._isInPage = YES;
    [run setElement:element];
}

/*
    Returns the page element that shows the first run of the text.
*/
- (JSObject)pageElementOfFirstRun
{
    return [layoutManager._lineFragments[0]._runs[0] element]._DOMElement;
}

// MARK: - Layout on demand

/*
    Each method answers for lines that are 24 points high, although nothing else has asked for them before.
*/
- (void)testTextIsLaidOutWhenAPositionIsAskedFor
{
    var visibleRect = CGRectMake(0.0, 0.0, 300.0, 24.0),
        secondLine = CPMakeRange(4, 1),
        answers =
        {
            // Four lines were in the first text container, and now there are three.
            "glyphRangeForTextContainer:": [@"{0, 14}", function()
            {
                return CPStringFromRange([layoutManager glyphRangeForTextContainer:firstContainer]);
            }],
            "textContainerForGlyphAtIndex:effectiveRange:": [1, function()
            {
                return [[layoutManager textContainers] indexOfObjectIdenticalTo:[layoutManager textContainerForGlyphAtIndex:14 effectiveRange:nil]];
            }],

            // The second line began 12 points down, and now it begins at 24.
            "lineFragmentRectForGlyphAtIndex:effectiveRange:": [24.0, function()
            {
                return CGRectGetMinY([layoutManager lineFragmentRectForGlyphAtIndex:4 effectiveRange:nil]);
            }],
            "lineFragmentUsedRectForGlyphAtIndex:effectiveRange:": [24.0, function()
            {
                return CGRectGetMinY([layoutManager lineFragmentUsedRectForGlyphAtIndex:4 effectiveRange:nil]);
            }],
            "boundingRectForGlyphRange:inTextContainer:": [24.0, function()
            {
                return CGRectGetMinY([layoutManager boundingRectForGlyphRange:secondLine inTextContainer:firstContainer]);
            }],
            "rectArrayForCharacterRange:withinSelectedCharacterRange:inTextContainer:rectCount:": [24.0, function()
            {
                return CGRectGetMinY([layoutManager rectArrayForCharacterRange:secondLine
                                                  withinSelectedCharacterRange:secondLine
                                                               inTextContainer:firstContainer
                                                                     rectCount:nil][0]);
            }],
            "drawGlyphsForGlyphRange:atPoint:": [@"24", function()
            {
                [layoutManager drawGlyphsForGlyphRange:secondLine atPoint:CGPointMakeZero()];

                return CPLayoutManagerTestDrawnLines.join(" ");
            }],

            // The baseline was 8 points down in the line, and now it is at 18.
            "locationForGlyphAtIndex:": [18.0, function()
            {
                return [layoutManager locationForGlyphAtIndex:4].y;
            }],

            // There was room for two lines, and now there is for one.
            "glyphRangeForBoundingRect:inTextContainer:": [@"{0, 4}", function()
            {
                return CPStringFromRange([layoutManager glyphRangeForBoundingRect:visibleRect inTextContainer:firstContainer]);
            }],

            // The point was beside the third line, and now it is beside the second.
            "glyphIndexForPoint:inTextContainer:": [7, function()
            {
                return [layoutManager glyphIndexForPoint:CGPointMake(100.0, 30.0) inTextContainer:firstContainer];
            }]
        };

    for (var name in answers)
    {
        [self layOutFourLines];
        [self makeTheLinesTaller];
        [self assert:answers[name][0] equals:answers[name][1]() message:name];
    }
}

/*
    Letters become 10 points wide. The line has room for 29 of its 40 letters, one of which goes to the
    ellipsis.
*/
- (void)testTextIsLaidOutWhenTheMissingTextIsAskedFor
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setLineBreakMode:CPLineBreakByTruncatingTail];

    [self layOutFourLines];
    [textStorage replaceCharactersInRange:CPMakeRange(0, 18) withString:@"aaaaaaaaaabbbbbbbbbbccccccccccdddddddddd"];
    [textStorage addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 40)];
    [self assert:CPNotFound equals:[layoutManager truncatedGlyphRangeInLineFragmentForGlyphAtIndex:0].location];

    measuringMethod = class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), function(aReceiver, aSelector, aFont, aSpacing)
    {
        return 10.0 * aReceiver.length;
    });

    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(0, 40) actualCharacterRange:nil];
    [self assert:@"{28, 12}" equals:CPStringFromRange([layoutManager truncatedGlyphRangeInLineFragmentForGlyphAtIndex:0])];
}

- (void)testEnsureLayoutLaysTheTextOut
{
    var requests =
        {
            "ensureLayoutForCharacterRange:": function()
            {
                [layoutManager ensureLayoutForCharacterRange:CPMakeRange(0, 18)];
            },
            "ensureLayoutForGlyphRange:": function()
            {
                [layoutManager ensureLayoutForGlyphRange:CPMakeRange(0, 18)];
            },
            "ensureLayoutForTextContainer:": function()
            {
                [layoutManager ensureLayoutForTextContainer:secondContainer];
            },
            "ensureLayoutForBoundingRect:inTextContainer:": function()
            {
                [layoutManager ensureLayoutForBoundingRect:CGRectMake(0.0, 0.0, 300.0, 50.0) inTextContainer:secondContainer];
            }
        };

    for (var name in requests)
    {
        [self layOutFourLines];
        [self makeTheLinesTaller];
        [self assert:0 equals:[layoutManager firstUnlaidCharacterIndex] message:name];

        requests[name]();
        [self assert:18 equals:[layoutManager firstUnlaidCharacterIndex] message:name];
        [self assert:72.0 equals:CGRectGetHeight([layoutManager usedRectForTextContainer:firstContainer]) message:name];
    }
}

/*
    These methods report the layout as it is. The line above an invalidated line is invalid as well, because a
    word can move up to it.
*/
- (void)testSomeMethodsReportTheLayoutWithoutChangingIt
{
    var invalidRange = CPMakeRange(0, 0),
        visibleRect = CGRectMake(0.0, 0.0, 300.0, 24.0);

    [self layOutFourLines];
    [self makeTheFontTaller];
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(8, 1) actualCharacterRange:invalidRange];

    [self assert:@"{4, 14}" equals:CPStringFromRange(invalidRange)];
    [self assert:4 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assert:12.0 equals:CGRectGetHeight([layoutManager usedRectForTextContainer:firstContainer]) message:@"only the first line is laid out"];

    // The places that the invalid lines had.
    [self assert:24.0 equals:CGRectGetMinY([layoutManager lineFragmentRectForGlyphAtIndex:8 effectiveRange:nil withoutAdditionalLayout:YES])];
    [self assert:24.0 equals:CGRectGetMinY([layoutManager lineFragmentUsedRectForGlyphAtIndex:8 effectiveRange:nil withoutAdditionalLayout:YES])];
    [self assert:@"{0, 8}" equals:CPStringFromRange([layoutManager glyphRangeForBoundingRectWithoutAdditionalLayout:visibleRect inTextContainer:firstContainer])];
    [self assert:firstContainer same:[layoutManager textContainerForGlyphAtIndex:14 effectiveRange:nil withoutAdditionalLayout:YES]];
    [self assert:4 equals:[layoutManager firstUnlaidCharacterIndex] message:@"nothing has been laid out"];

    // The second line stays at 12, and is now 24 points high.
    [self assert:36.0 equals:CGRectGetMinY([layoutManager lineFragmentRectForGlyphAtIndex:8 effectiveRange:nil withoutAdditionalLayout:NO])];
    [self assert:18 equals:[layoutManager firstUnlaidCharacterIndex]];

    // The older form of the method.
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(8, 1) isSoft:NO actualCharacterRange:nil];
    [self assert:4 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assert:36.0 equals:CGRectGetMinY([layoutManager lineFragmentUsedRectForGlyphAtIndex:8 effectiveRange:nil withoutAdditionalLayout:NO])];
    [self assert:18 equals:[layoutManager firstUnlaidCharacterIndex]];
}

// MARK: - The text container of a glyph

/*
    Asserts that a glyph is in aTextContainer, and that the effective range is that of all glyphs there.
*/
- (void)assertGlyphAtIndex:(unsigned)anIndex isInTextContainer:(CPTextContainer)aTextContainer withRange:(CPString)aRange withoutAdditionalLayout:(BOOL)flag
{
    var range = CPMakeRange(0, 0);

    [self assert:aTextContainer same:[layoutManager textContainerForGlyphAtIndex:anIndex effectiveRange:range withoutAdditionalLayout:flag]];
    [self assert:aRange equals:CPStringFromRange(range) message:@"glyph " + anIndex];
}

/*
    The four lines are in the first text container. When they are 24 points high, the last one is in the second.
*/
- (void)testTheEffectiveRangeIsThatOfAllGlyphsInTheTextContainer
{
    [self layOutFourLines];
    [self makeTheLinesTaller];

    // The last layout.
    [self assertGlyphAtIndex:0 isInTextContainer:firstContainer withRange:@"{0, 18}" withoutAdditionalLayout:YES];
    [self assertGlyphAtIndex:14 isInTextContainer:firstContainer withRange:@"{0, 18}" withoutAdditionalLayout:YES];
    [self assert:0 equals:[layoutManager firstUnlaidCharacterIndex] message:@"nothing has been laid out"];

    // The new one.
    [self assertGlyphAtIndex:0 isInTextContainer:firstContainer withRange:@"{0, 14}" withoutAdditionalLayout:NO];
    [self assertGlyphAtIndex:5 isInTextContainer:firstContainer withRange:@"{0, 14}" withoutAdditionalLayout:NO];
    [self assertGlyphAtIndex:13 isInTextContainer:firstContainer withRange:@"{0, 14}" withoutAdditionalLayout:NO];
    [self assertGlyphAtIndex:14 isInTextContainer:secondContainer withRange:@"{14, 4}" withoutAdditionalLayout:NO];
    [self assertGlyphAtIndex:17 isInTextContainer:secondContainer withRange:@"{14, 4}" withoutAdditionalLayout:NO];
}

/*
    The third line begins at 8. It is in no text container while two lines are the maximum.
*/
- (void)testAGlyphThatIsNotLaidOutIsInNoTextContainer
{
    [self layOutFourLines];
    [layoutManager removeTextContainerAtIndex:1];
    [firstContainer setMaximumNumberOfLines:2];

    [self assertGlyphAtIndex:7 isInTextContainer:firstContainer withRange:@"{0, 8}" withoutAdditionalLayout:NO];
    [self assertNull:[layoutManager textContainerForGlyphAtIndex:8 effectiveRange:nil]];
    [self assertNull:[layoutManager textContainerForGlyphAtIndex:8 effectiveRange:nil withoutAdditionalLayout:YES]];

    [firstContainer setMaximumNumberOfLines:0];
    [self assertGlyphAtIndex:8 isInTextContainer:firstContainer withRange:@"{0, 18}" withoutAdditionalLayout:NO];
}

// MARK: - What is laid out

/*
    Verifies that a layout covers every invalidated line: the third takes its
    attachment's new height although the two above it keep theirs.
*/
- (void)testEveryInvalidatedLineIsLaidOut
{
    var view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 50.0)];

    [self layOutFourLinesWithView:view];

    var top = [self topOfLineAtIndex:10];

    [view setFrameSize:CGSizeMake(10.0, 80.0)];
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(0, 14) actualCharacterRange:nil];
    [self assert:top + 30.0 equals:[self topOfLineAtIndex:10]];

    // Two ranges, of which only the first needs a new layout.
    [view setFrameSize:CGSizeMake(10.0, 50.0)];
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(8, 1) actualCharacterRange:nil];
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(0, 1) actualCharacterRange:nil];
    [self assert:top equals:[self topOfLineAtIndex:10]];
}

/*
    The text changes on the first line, while the third waits for its new layout.
*/
- (void)testAChangeOfTheTextLaysOutTheInvalidatedLinesToo
{
    var view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 50.0)];

    [self layOutFourLinesWithView:view];

    var top = [self topOfLineAtIndex:10];

    [view setFrameSize:CGSizeMake(10.0, 80.0)];
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(8, 1) actualCharacterRange:nil];
    [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"x"];

    [self assert:top + 30.0 equals:[self topOfLineAtIndex:11]];
}

/*
    In a group of changes, the lines belong to the text as it was before the group.
*/
- (void)testNothingIsLaidOutDuringAGroupOfChanges
{
    [self layOutFourLines];
    [self makeTheLinesTaller];

    [textStorage beginEditing];
    [textStorage deleteCharactersInRange:CPMakeRange(0, 4)];
    [layoutManager ensureLayoutForTextContainer:firstContainer];
    [self assert:0 equals:[layoutManager firstUnlaidCharacterIndex]];
    [textStorage endEditing];

    [self assert:14 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assert:24.0 equals:[self topOfLineAtIndex:4]];
}

/*
    Calls aFunction and returns the glyph ranges of the lines that are laid out for its change.
*/
- (CPArray)linesLaidOutAfter:(Function)aFunction
{
    [layoutManager setLineFragmentFactory:[_CPLayoutManagerTestNotedLineFragment class]];
    CPLayoutManagerTestLaidOutLines = [];
    aFunction();
    [layoutManager ensureLayoutForTextContainer:firstContainer];

    return CPLayoutManagerTestLaidOutLines;
}

/*
    Verifies that a change lays out only its own paragraph, plus any neighbor
    whose boundary it touches, since such a change can join the two.
*/
- (void)testOnlyTheParagraphsAroundAChangeAreLaidOut
{
    var otherFont = [CPFont fontWithName:@"CPLayoutManagerTestOther" size:10.0],
        otherStyle = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        setAttribute = function(aName, aValue, aLocation, aLength)
        {
            [textStorage addAttribute:aName value:aValue range:CPMakeRange(aLocation, aLength)];
        },
        changes = {
            "a letter inside the paragraph": {
                make: function() { [textStorage replaceCharactersInRange:CPMakeRange(5, 1) withString:@"W"]; },
                lines: [@"{4, 4}"]
            },
            "the color of that letter": {
                make: function() { setAttribute(CPForegroundColorAttributeName, [CPColor redColor], 5, 1); },
                lines: [@"{4, 4}"]
            },
            "the first letter": {
                make: function() { [textStorage replaceCharactersInRange:CPMakeRange(4, 1) withString:@"T"]; },
                lines: [@"{0, 4}", @"{4, 4}"]
            },
            "the color of the word": {
                make: function() { setAttribute(CPForegroundColorAttributeName, [CPColor redColor], 4, 3); },
                lines: [@"{0, 4}", @"{4, 4}"]
            },
            "the line end": {
                make: function() { [textStorage replaceCharactersInRange:CPMakeRange(7, 1) withString:@"\r"]; },
                lines: [@"{4, 4}", @"{8, 6}"]
            },
            "the font": {
                make: function() { setAttribute(CPFontAttributeName, otherFont, 4, 4); },
                lines: [@"{0, 4}", @"{4, 4}", @"{8, 6}"]
            },
            "the baseline": {
                make: function() { setAttribute(CPBaselineOffsetAttributeName, 3.0, 4, 4); },
                lines: [@"{0, 4}", @"{4, 4}", @"{8, 6}"]
            },
            "the paragraph style": {
                make: function() { setAttribute(CPParagraphStyleAttributeName, otherStyle, 4, 4); },
                lines: [@"{0, 4}", @"{4, 4}", @"{8, 6}"]
            }
        };

    otherFont._ascender = 8.0;
    otherFont._descender = -2.0;
    otherFont._lineHeight = 12.0;
    [otherStyle setLineBreakMode:CPLineBreakByClipping];

    for (var name in changes)
    {
        [self layOutFourLines];
        [self assert:changes[name].lines equals:[self linesLaidOutAfter:changes[name].make] message:name];
        [self assert:12.0 equals:CGRectGetHeight([layoutManager lineFragmentRectForGlyphAtIndex:4 effectiveRange:nil]) message:name];
    }
}

/*
    Verifies that the line below a resized attachment moves by the change in
    height without being laid out again.
*/
- (void)testTheLineBelowAnAttachmentMovesWithItsHeight
{
    var view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 50.0)],
        heights = [50.0, 80.0, 20.0];

    [self layOutFourLinesWithView:view];

    var top = [self topOfLineAtIndex:10];

    for (var i = 0; i < heights.length; i++)
    {
        var lines = [self linesLaidOutAfter:function()
        {
            [view setFrameSize:CGSizeMake(10.0, heights[i])];
            [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(8, 1) actualCharacterRange:nil];
        }];

        [self assert:[@"{4, 4}", @"{8, 2}"] equals:lines message:@"height " + heights[i]];
        [self assert:top + heights[i] - 50.0 equals:[self topOfLineAtIndex:10] message:@"height " + heights[i]];
    }
}

- (void)testAnotherTypesetterLaysOutAllOfTheText
{
    var typesetter = [[CPSimpleTypesetter alloc] init],
        useTypesetter = function() { [layoutManager setTypesetter:typesetter]; };

    [self layOutFourLines];

    [self assert:[@"{0, 4}", @"{4, 4}", @"{8, 6}", @"{14, 4}"] equals:[self linesLaidOutAfter:useTypesetter]];
    [self assert:[] equals:[self linesLaidOutAfter:useTypesetter] message:@"the same typesetter"];
}

/*
    Returns the glyph range of each line, its rectangle, and the rectangle around its glyphs.
*/
- (CPArray)placesOfLines
{
    return layoutManager._lineFragments.map(function(aLine)
    {
        return [CPStringFromRange([aLine range]),
                CPStringFromRect([aLine fragmentRect]),
                CPStringFromRect([aLine rectOfGlyphsInRange:[aLine range]])].join(" ");
    });
}

/*
    Verifies which lines a change lays out, and that the reused ones stand where
    a layout of the whole text puts them.
*/
- (void)testTheLinesBelowAChangeStandWhereANewLayoutPutsThem
{
    var replace = function(aLocation, aLength, aString)
        {
            [textStorage replaceCharactersInRange:CPMakeRange(aLocation, aLength) withString:aString];
        },
        changes = {
            "a letter is added": {
                text: @"one\ntwo\nthree\nfour",
                make: function() { replace(5, 0, @"x"); },
                lines: [@"{4, 5}"]
            },
            "a line break is added after a line": {
                text: @"one\ntwo\nthree\nfour",
                make: function() { replace(3, 0, @"\n"); },
                lines: [@"{0, 4}", @"{4, 1}"]
            },
            "a line break is added before a line": {
                text: @"one\ntwo\nthree\nfour",
                make: function() { replace(4, 0, @"\n"); },
                lines: [@"{0, 4}", @"{4, 1}", @"{5, 4}"]
            },
            "a line break is removed before a line": {
                text: @"one\n\ntwo\nthree\nfour",
                make: function() { replace(4, 1, @""); },
                lines: [@"{0, 4}", @"{4, 4}"]
            },
            "a line break and a letter are added": {
                text: @"one\ntwo\nthree\nfour",
                make: function() { replace(4, 0, @"\nx"); },
                lines: [@"{0, 4}", @"{4, 1}", @"{5, 5}"]
            },
            "a line is removed": {
                text: @"one\ntwo\nthree\nfour",
                make: function() { replace(4, 4, @""); },
                lines: [@"{0, 4}", @"{4, 6}"]
            },
            "an empty line and a letter are replaced by a letter": {
                text: @"one\n\ntwo\nthree\nfour",
                make: function() { replace(4, 2, @"x"); },
                lines: [@"{0, 4}", @"{4, 4}"]
            },
            "an empty line is removed above two equal lines": {
                text: @"\na\na\n",
                make: function() { replace(0, 1, @""); },
                lines: [@"{0, 2}"]
            },
            "a letter is added, and two are removed further down": {
                text: @"one\ntwo\nthree\nfour",
                make: function()
                {
                    [textStorage beginEditing];
                    replace(0, 0, @"x");
                    replace(9, 2, @"");
                    [textStorage endEditing];
                },
                lines: [@"{0, 5}", @"{5, 4}", @"{9, 4}"]
            },
            "the first and the last line change": {
                text: @"one\ntwo\nthree\nfour",
                make: function()
                {
                    [textStorage beginEditing];
                    replace(0, 1, @"O");
                    replace(14, 1, @"F");
                    [textStorage endEditing];
                },
                lines: [@"{0, 4}", @"{4, 4}", @"{8, 6}", @"{14, 4}"]
            },
            "all of the text is removed": {
                text: @"one\ntwo\nthree\nfour",
                make: function() { replace(0, 18, @""); },
                lines: []
            }
        };

    for (var name in changes)
    {
        var change = changes[name];

        [self layOutText:change.text];
        [self assert:change.lines equals:[self linesLaidOutAfter:change.make] message:name];

        var places = [self placesOfLines];

        // Lays out the whole text.
        [layoutManager textContainerChangedGeometry:firstContainer];
        [self assert:[self placesOfLines] equals:places message:name];
    }
}

/*
    In a browser, a page element shows the letters of a line until a new line replaces it. The lines that are only moved
    keep their elements. Here objects stand in for the elements and for the page. Each has the text of its line as its
    name.
*/
- (void)testOnlyTheLinesThatAreReplacedLeaveThePage
{
    var removedLines = [],
        page = {removeChild: function(anElement) { removedLines.push(anElement.name); }};

    [self layOutFourLines];

    layoutManager._lineFragments.forEach(function(aLine)
    {
        var run = aLine._runs[0],
            element = [[_CPTextRunElement alloc] initWithRun:run];

        element._DOMElement = {name: [run string], parentNode: page, style: {top: CGRectGetMinY([aLine fragmentRect]) + "px"}};
        element._isInPage = YES;
        [run setElement:element];
    });

    // Replaces only the line of "one", by adding an empty line below it.
    [textStorage replaceCharactersInRange:CPMakeRange(3, 0) withString:@"\n"];

    var keptElements = layoutManager._lineFragments.slice(2).map(function(aLine) { return [aLine._runs[0] element]._DOMElement; });

    [self assert:[@"one\n"] equals:removedLines];
    [self assert:[@"two\n", @"three\n", @"four"] equals:keptElements.map(function(anElement) { return anElement.name; })];
    [self assert:[@"24px", @"36px", @"48px"] equals:keptElements.map(function(anElement) { return anElement.style.top; })];

    [textStorage replaceCharactersInRange:CPMakeRange(0, [textStorage length]) withString:@""];
    [self assert:[@"one\n", @"two\n", @"three\n", @"four"] equals:removedLines];
}

// MARK: - After an exception

/*
    The exception reaches whoever changed the text. It leaves no lines, and the methods that return a position
    do not try again. The next change and the next invalidation do.
*/
- (void)testTheTextIsLaidOutAgainAfterAnException
{
    var typesetter = [[_CPLayoutManagerTestTypesetter alloc] init],
        exceptionCount = 0;

    [self layOutFourLines];
    [layoutManager setTypesetter:typesetter];

    for (var i = 0; i < 2; i++)
    {
        [typesetter setFails:YES];

        try
        {
            [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"x"];
        }
        catch (anException)
        {
            exceptionCount++;
        }

        [self assert:i + 1 equals:exceptionCount];
        [self assert:CPNotFound equals:[layoutManager glyphRangeForTextContainer:firstContainer].location];
        [self assert:0 equals:[layoutManager firstUnlaidCharacterIndex]];

        [typesetter setFails:NO];

        if (i === 0)
            [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(0, 19) actualCharacterRange:nil];
        else
            [textStorage replaceCharactersInRange:CPMakeRange(0, 1) withString:@""];

        // One "x" is left both times.
        [self assert:@"{0, 19}" equals:CPStringFromRange([layoutManager glyphRangeForTextContainer:firstContainer])];
    }
}

// MARK: - During a layout

/*
    Verifies that an invalidation during a layout pass takes effect in the next
    one, which starts at the line above the resized attachment.
*/
- (void)testAnInvalidationDuringALayoutAppliesToTheNextOne
{
    var typesetter = [[_CPLayoutManagerTestTypesetter alloc] init],
        view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 50.0)];

    [self layOutFourLinesWithView:view];
    [layoutManager setTypesetter:typesetter];

    var top = [self topOfLineAtIndex:10];

    [typesetter setAction:function()
    {
        [view setFrameSize:CGSizeMake(10.0, 80.0)];
        [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(8, 1) actualCharacterRange:nil];
    }];
    [textStorage replaceCharactersInRange:CPMakeRange(14, 0) withString:@"x"];

    [self assert:4 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assert:top + 30.0 equals:[self topOfLineAtIndex:10]];
    [self assert:15 equals:[layoutManager firstUnlaidCharacterIndex]];
}

/*
    Verifies that resizing a text container during a layout pass invalidates the
    entire text for the next one.
*/
- (void)testAChangeOfATextContainerDuringALayoutAppliesToTheNextOne
{
    var typesetter = [[_CPLayoutManagerTestTypesetter alloc] init];

    [self layOutFourLines];
    [layoutManager setTypesetter:typesetter];
    [typesetter setAction:function() { [firstContainer setContainerSize:CGSizeMake(300.0, 20.0)]; }];
    [textStorage replaceCharactersInRange:CPMakeRange(14, 0) withString:@"x"];

    [self assert:0 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assert:@"{0, 8}" equals:CPStringFromRange([layoutManager glyphRangeForTextContainer:firstContainer])];
    [self assert:@"{8, 11}" equals:CPStringFromRange([layoutManager glyphRangeForTextContainer:secondContainer])];
}

/*
    Verifies that editing the text during its layout raises an exception, since
    the lines stored so far have the character ranges of the former text.
*/
- (void)testTheTextMustNotChangeDuringALayout
{
    var typesetter = [[_CPLayoutManagerTestTypesetter alloc] init];

    [self layOutFourLines];
    [layoutManager setTypesetter:typesetter];
    [typesetter setAction:function() { [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"x"]; }];

    [self assertThrows:function() { [layoutManager textContainerChangedGeometry:firstContainer]; }];
    [self assert:0 equals:[layoutManager firstUnlaidCharacterIndex]];

    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(0, 1) actualCharacterRange:nil];
    [self assert:@"{0, 19}" equals:CPStringFromRange([layoutManager glyphRangeForTextContainer:firstContainer])];
}

// MARK: - The glyph at a point

/*
    Lays out someText in one text container. The letters are 10 points wide, to which their kerning is added, and a
    line end has no width. The lines begin at 5 points, and are 12 points high.
*/
- (void)layOutAttributedString:(CPAttributedString)someText
{
    if (!measuringMethod)
        measuringMethod = class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), function(aReceiver, aSelector, aFont, aSpacing)
        {
            return (10.0 + (aSpacing && parseFloat(aSpacing.letterSpacing) || 0.0)) * aReceiver.replace(/\n/g, "").length;
        });

    textStorage = [[CPTextStorage alloc] initWithAttributedString:someText];
    layoutManager = [[CPLayoutManager alloc] init];
    firstContainer = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(300.0, 1e7)];

    [firstContainer setLineFragmentPadding:5.0];
    [textStorage addLayoutManager:layoutManager];
    [layoutManager addTextContainer:firstContainer];
}

- (CPAttributedString)attributedStringWithString:(CPString)aString lineSpacing:(float)aLineSpacing
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setLineSpacing:aLineSpacing];

    return [[CPAttributedString alloc] initWithString:aString
                                           attributes:@{CPFontAttributeName: font, CPParagraphStyleAttributeName: style}];
}

/*
    Every method that looks for a point has to give the same answer.
*/
- (void)assertGlyph:(unsigned)anIndex fraction:(float)aFraction atPoint:(CGPoint)aPoint inTextContainer:(CPTextContainer)aTextContainer
{
    var glyphFraction = [],
        characterFraction = [],
        message = @"at " + CPStringFromPoint(aPoint);

    [self assert:anIndex
          equals:[layoutManager glyphIndexForPoint:aPoint inTextContainer:aTextContainer fractionOfDistanceThroughGlyph:glyphFraction]
         message:message];
    [self assert:aFraction equals:glyphFraction[0] message:@"fraction " + message];

    [self assert:anIndex equals:[layoutManager glyphIndexForPoint:aPoint inTextContainer:aTextContainer] message:message];
    [self assert:aFraction
          equals:[layoutManager fractionOfDistanceThroughGlyphForPoint:aPoint inTextContainer:aTextContainer]
         message:@"fraction " + message];

    [self assert:anIndex
          equals:[layoutManager characterIndexForPoint:aPoint inTextContainer:aTextContainer fractionOfDistanceBetweenInsertionPoints:characterFraction]
         message:@"character " + message];
    [self assert:aFraction equals:characterFraction[0] message:@"character fraction " + message];
}

/*
    The line spacing of 10 points is a part of the line above it. The lines reach from 0 to 22, from 22 to 44 and from
    44 to 66 points.
*/
- (void)testAPointInTheLineSpacingBelongsToTheLineAboveIt
{
    var distances = [11.0, 13.0, 21.0, 23.0, 35.0, 43.0, 45.0, 65.0],
        expectedIndexes = [1, 1, 1, 5, 5, 5, 9, 9];

    [self layOutAttributedString:[self attributedStringWithString:@"abc\ndef\nghi" lineSpacing:10.0]];

    for (var i = 0; i < distances.length; i++)
        [self assertGlyph:expectedIndexes[i] fraction:0.1 atPoint:CGPointMake(16.0, distances[i]) inTextContainer:firstContainer];
}

/*
    Beside a line it is the glyph at that end of the line, above the text the first glyph, and below the text
    the last. A point to the right of a line is before the line end, and one below the text is after it.
*/
- (void)testAPointOutsideTheTextBelongsToTheNearestGlyph
{
    var left = 0.0,
        right = 200.0;

    [self layOutAttributedString:[self attributedStringWithString:@"abc\ndef" lineSpacing:0.0]];

    [self assertGlyph:0 fraction:0.0 atPoint:CGPointMake(left, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:4 fraction:0.0 atPoint:CGPointMake(left, 17.0) inTextContainer:firstContainer];
    [self assertGlyph:3 fraction:0.0 atPoint:CGPointMake(right, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:6 fraction:1.0 atPoint:CGPointMake(right, 17.0) inTextContainer:firstContainer];
    [self assertGlyph:0 fraction:0.0 atPoint:CGPointMake(right, -5.0) inTextContainer:firstContainer];
    [self assertGlyph:6 fraction:1.0 atPoint:CGPointMake(left, 100.0) inTextContainer:firstContainer];

    // The thumb with a skin tone takes up 2 to 5.
    [self layOutAttributedString:[self attributedStringWithString:@"ab\uD83D\uDC4D\uD83C\uDFFD" lineSpacing:0.0]];
    [self assertGlyph:2 fraction:1.0 atPoint:CGPointMake(right, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:2 fraction:1.0 atPoint:CGPointMake(left, 100.0) inTextContainer:firstContainer];

    [self layOutAttributedString:[self attributedStringWithString:@"abc\n" lineSpacing:0.0]];
    [self assertGlyph:3 fraction:0.0 atPoint:CGPointMake(right, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:3 fraction:1.0 atPoint:CGPointMake(left, 17.0) inTextContainer:firstContainer];

    [self layOutAttributedString:[self attributedStringWithString:@"" lineSpacing:0.0]];
    [self assertGlyph:0 fraction:0.0 atPoint:CGPointMake(right, 5.0) inTextContainer:firstContainer];
}

- (void)testAPointBesideALineIsBeforeItsCarriageReturn
{
    [self layOutAttributedString:[self attributedStringWithString:@"abc\rdef\r" lineSpacing:0.0]];

    [self assertGlyph:3 fraction:0.0 atPoint:CGPointMake(200.0, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:7 fraction:0.0 atPoint:CGPointMake(200.0, 17.0) inTextContainer:firstContainer];
}

- (void)testAPointBesideALineIsBeforeItsLineTerminator
{
    var terminators = [@"\r\n", @"\u000B", @"\u000C", @"\u0085", @"\u2028", @"\u2029"];

    for (var i = 0; i < terminators.length; i++)
    {
        [self layOutAttributedString:[self attributedStringWithString:@"abc" + terminators[i] + @"def" lineSpacing:0.0]];

        [self assertGlyph:3 fraction:0.0 atPoint:CGPointMake(200.0, 5.0) inTextContainer:firstContainer];
        [self assertGlyph:3 + terminators[i].length fraction:0.0 atPoint:CGPointMake(0.0, 17.0) inTextContainer:firstContainer];
    }
}

- (void)testAPointBesideALineWithATabOrAnAttachment
{
    [self layOutAttributedString:[self attributedStringWithString:@"one\ttwo" lineSpacing:0.0]];

    [self assertGlyph:0 fraction:0.0 atPoint:CGPointMake(0.0, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:6 fraction:1.0 atPoint:CGPointMake(200.0, 5.0) inTextContainer:firstContainer];

    // The view makes the line higher. The letters stand at the bottom of it, and the point is above them.
    var text = [self attributedStringWithString:@"one\t" lineSpacing:0.0],
        view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 40.0, 50.0)];

    [text appendAttributedString:[CPTextStorage attributedStringWithAttachment:view]];
    [self layOutAttributedString:text];

    [self assertGlyph:0 fraction:0.0 atPoint:CGPointMake(0.0, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:1 fraction:0.1 atPoint:CGPointMake(16.0, 5.0) inTextContainer:firstContainer];
}

/*
    A border between two lines belongs to the lower one, also with line spacing. A border between two letters belongs to
    the second one. The lower edge of the last line is below the text.
*/
- (void)testAPointOnABorder
{
    [self layOutAttributedString:[self attributedStringWithString:@"abc\ndef" lineSpacing:0.0]];

    [self assertGlyph:1 fraction:0.1 atPoint:CGPointMake(16.0, 0.0) inTextContainer:firstContainer];
    [self assertGlyph:5 fraction:0.1 atPoint:CGPointMake(16.0, 12.0) inTextContainer:firstContainer];
    [self assertGlyph:6 fraction:1.0 atPoint:CGPointMake(16.0, 24.0) inTextContainer:firstContainer];
    [self assertGlyph:0 fraction:0.0 atPoint:CGPointMake(5.0, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:1 fraction:0.0 atPoint:CGPointMake(15.0, 5.0) inTextContainer:firstContainer];

    // The lines reach from 0 to 22 and from 22 to 44 points.
    [self layOutAttributedString:[self attributedStringWithString:@"abc\ndef" lineSpacing:10.0]];
    [self assertGlyph:5 fraction:0.1 atPoint:CGPointMake(16.0, 22.0) inTextContainer:firstContainer];
    [self assertGlyph:6 fraction:1.0 atPoint:CGPointMake(16.0, 44.0) inTextContainer:firstContainer];
}

/*
    The line has room for 29 letters. An ellipsis stands for 7 of the 35. The first of them has its width, and the
    others have none. A point after the ellipsis belongs to the letter that is shown there.
*/
- (void)testAPointOnALineWithAnEllipsis
{
    var letters = @"abcdefghijklmnopqrstuvwxyzabcdefghi",
        layOut = function(aString, aLineBreakMode)
        {
            var text = [self attributedStringWithString:aString lineSpacing:0.0],
                style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

            [style setLineBreakMode:aLineBreakMode];
            [text addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, [aString length])];
            [self layOutAttributedString:text];
        };

    layOut(letters + @"\nb", CPLineBreakByTruncatingHead);
    [self assertGlyph:0 fraction:0.0 atPoint:CGPointMake(2.0, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:0 fraction:0.1 atPoint:CGPointMake(6.0, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:7 fraction:0.1 atPoint:CGPointMake(16.0, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:35 fraction:0.0 atPoint:CGPointMake(298.0, 5.0) inTextContainer:firstContainer];

    layOut(letters + @"\nb", CPLineBreakByTruncatingMiddle);
    [self assertGlyph:14 fraction:0.1 atPoint:CGPointMake(146.0, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:21 fraction:0.0 atPoint:CGPointMake(155.0, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:21 fraction:0.1 atPoint:CGPointMake(156.0, 5.0) inTextContainer:firstContainer];

    layOut(letters + @"\nb", CPLineBreakByTruncatingTail);
    [self assertGlyph:27 fraction:0.1 atPoint:CGPointMake(276.0, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:28 fraction:0.1 atPoint:CGPointMake(286.0, 5.0) inTextContainer:firstContainer];
    [self assertGlyph:35 fraction:0.0 atPoint:CGPointMake(298.0, 5.0) inTextContainer:firstContainer];

    // Without a line end, the last letter comes after the ellipsis.
    layOut(letters, CPLineBreakByTruncatingTail);
    [self assertGlyph:34 fraction:1.0 atPoint:CGPointMake(298.0, 5.0) inTextContainer:firstContainer];
}

/*
    A typesetter of an application can store a line and leave its glyphs without a place.
*/
- (void)testAPointOnALineWhoseGlyphsHaveNoPlace
{
    [self layOutAttributedString:[self attributedStringWithString:@"abc\ndef" lineSpacing:0.0]];
    [layoutManager._lineFragments[1] setAdvancements:[]];

    [self assertGlyph:4 fraction:0.0 atPoint:CGPointMake(16.0, 17.0) inTextContainer:firstContainer];
}

/*
    The lines are 24 points high. Three of them are in the first text container, and the last is in the second.
*/
- (void)testAPointOutsideTheTextStaysInItsTextContainer
{
    [self layOutFourLines];
    [self makeTheLinesTaller];

    [self assertGlyph:13 fraction:1.0 atPoint:CGPointMake(0.0, 500.0) inTextContainer:firstContainer];
    [self assertGlyph:14 fraction:0.0 atPoint:CGPointMake(0.0, -5.0) inTextContainer:secondContainer];
    [self assertGlyph:17 fraction:1.0 atPoint:CGPointMake(0.0, 500.0) inTextContainer:secondContainer];
}

// MARK: - The location of a glyph

- (void)assertLocations:(CPArray)someLocations
{
    for (var i = 0; i < someLocations.length; i++)
    {
        var location = [layoutManager locationForGlyphAtIndex:i];

        [self assert:someLocations[i] equals:[location.x, location.y] message:@"index " + i];
    }
}

/*
    The text of each line is centered in the 250 points between the indent and the margin. The padding of 5 points
    and the indent of 40 come before them. The first text is 30 points wide, and the second 20. The baseline is
    8 points down in each line.
*/
- (void)testTheLocationOfAGlyphIsRelativeToItsLineFragment
{
    var text = [self attributedStringWithString:@"abc\nde" lineSpacing:0.0],
        style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setFirstLineHeadIndent:40.0];
    [style setAlignment:CPCenterTextAlignment];
    [text addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 6)];
    [self layOutAttributedString:text];

    [self assertLocations:[[155.0, 8.0], [165.0, 8.0], [175.0, 8.0], [185.0, 8.0], [160.0, 8.0], [170.0, 8.0]]];
}

/*
    The raised letter makes the line higher, so the baseline of the others is 11 points down.
*/
- (void)testTheLocationOfARaisedGlyphIsHigher
{
    var text = [self attributedStringWithString:@"abc" lineSpacing:0.0];

    [text addAttribute:CPBaselineOffsetAttributeName value:3.0 range:CPMakeRange(1, 1)];
    [self layOutAttributedString:text];

    [self assertLocations:[[5.0, 11.0], [15.0, 8.0], [25.0, 11.0]]];
}

// MARK: - The rectangle around glyphs

/*
    The text has 7 characters. Its two lines are 30 points wide.
*/
- (void)testGlyphsPastTheEndOfTheTextHaveNoRectangle
{
    var ranges = [CPMakeRange(0, 7), CPMakeRange(0, 100), CPMakeRange(5, 100), CPMakeRange(7, 1), CPMakeRange(100, 5)],
        expectedRects = [CGRectMake(5.0, 0.0, 30.0, 24.0), CGRectMake(5.0, 0.0, 30.0, 24.0), CGRectMake(15.0, 12.0, 20.0, 12.0),
                         CGRectMakeZero(), CGRectMakeZero()];

    [self layOutAttributedString:[self attributedStringWithString:@"abc\ndef" lineSpacing:0.0]];

    for (var i = 0; i < ranges.length; i++)
        [self assert:CPStringFromRect(expectedRects[i])
              equals:CPStringFromRect([layoutManager boundingRectForGlyphRange:ranges[i] inTextContainer:firstContainer])
             message:CPStringFromRange(ranges[i])];
}

/*
    Three of the four lines are in the first text container, and the last one is in the second.
*/
- (void)testTheRectangleAroundGlyphsIsThatOfTheirPartInTheTextContainer
{
    var containers,
        firstGlyphs = [0, 14],
        expectedHeights = [72.0, 24.0];

    [self layOutFourLines];
    [self makeTheLinesTaller];
    containers = [firstContainer, secondContainer];

    for (var i = 0; i < containers.length; i++)
    {
        var rect = [layoutManager boundingRectForGlyphRange:CPMakeRange(0, 1000) inTextContainer:containers[i]];

        [self assert:[[self topOfLineAtIndex:firstGlyphs[i]], expectedHeights[i]]
              equals:[CGRectGetMinY(rect), CGRectGetHeight(rect)]
             message:@"text container " + i];
    }
}

// MARK: - The rectangles of a line

/*
    Asserts that both rectangles of the line with a glyph begin at aTop, and come with the range of the line. The
    ranges are {7, 7} before.
*/
- (void)assertLineOfGlyphAtIndex:(unsigned)anIndex hasRange:(CPString)aRange top:(float)aTop
{
    var range = CPMakeRange(7, 7),
        usedRange = CPMakeRange(7, 7),
        rect = [layoutManager lineFragmentRectForGlyphAtIndex:anIndex effectiveRange:range],
        usedRect = [layoutManager lineFragmentUsedRectForGlyphAtIndex:anIndex effectiveRange:usedRange];

    [self assert:[aRange, aRange] equals:[CPStringFromRange(range), CPStringFromRange(usedRange)] message:@"glyph " + anIndex];
    [self assert:[aTop, aTop] equals:[CGRectGetMinY(rect), CGRectGetMinY(usedRect)] message:@"glyph " + anIndex];
}

/*
    The text has 18 characters. A glyph after them is on no line, so its rectangles are empty and the ranges stay as
    they were.
*/
- (void)testTheRectanglesOfALineComeWithTheRangeOfItsGlyphs
{
    [self layOutFourLines];

    [self assertLineOfGlyphAtIndex:0 hasRange:@"{0, 4}" top:0.0];
    [self assertLineOfGlyphAtIndex:7 hasRange:@"{4, 4}" top:12.0];
    [self assertLineOfGlyphAtIndex:17 hasRange:@"{14, 4}" top:36.0];

    [self assertLineOfGlyphAtIndex:18 hasRange:@"{7, 7}" top:0.0];
    [self assertTrue:CGRectIsEmpty([layoutManager lineFragmentRectForGlyphAtIndex:18 effectiveRange:nil])];
    [self assertTrue:CGRectIsEmpty([layoutManager lineFragmentUsedRectForGlyphAtIndex:18 effectiveRange:nil])];
}

/*
    All four lines are in the first text container. When they are 24 points high, the last one is in the second.
*/
- (void)testTheUsedRectangleHoldsTheLinesInOneTextContainer
{
    [self layOutFourLines];
    [self assert:48.0 equals:CGRectGetHeight([layoutManager usedRectForTextContainer:firstContainer])];
    [self assertTrue:CGRectIsEmpty([layoutManager usedRectForTextContainer:secondContainer])];

    [self makeTheLinesTaller];
    [layoutManager ensureLayoutForTextContainer:firstContainer];
    [self assert:72.0 equals:CGRectGetHeight([layoutManager usedRectForTextContainer:firstContainer])];
    [self assert:24.0 equals:CGRectGetHeight([layoutManager usedRectForTextContainer:secondContainer])];
}

/*
    Each character has one glyph.
*/
- (void)testTheCharactersOfGlyphsHaveTheSameRange
{
    [self layOutFourLines];

    [self assert:@"{4, 3}" equals:CPStringFromRange([layoutManager characterRangeForGlyphRange:CPMakeRange(4, 3) actualGlyphRange:nil])];
    [self assert:@"{4, 0}" equals:CPStringFromRange([layoutManager characterRangeForGlyphRange:CPMakeRange(4, 0) actualGlyphRange:nil])];
}

// MARK: - Colors

/*
    Lays out three letters with a dynamic color. Without a browser a run has no element, so it gets a plain object
    with a style. The element is already in the text view.
*/
- (void)layOutTextWithDynamicColorInDarkTheme:(CPTheme)aTheme
{
    var text = [self attributedStringWithString:@"abc" lineSpacing:0.0],
        color = [[_CPLayoutManagerTestColor alloc] _initDynamicColor];

    [color setDarkTheme:aTheme];
    [text addAttribute:CPForegroundColorAttributeName value:color range:CPMakeRange(0, 3)];
    [self layOutAttributedString:text];
    [self showFirstRunWithElementOfClass:[_CPTextRunElement class]];
}

/*
    Draws the text as a text view with this appearance and this theme does, and returns the CSS color of its element.
*/
- (CPString)colorAfterDrawingInAppearanceNamed:(CPString)aName theme:(CPTheme)aTheme
{
    var previousAppearance = _CPAppearanceBeginDrawing([CPAppearance appearanceNamed:aName]),
        previousTheme = _CPThemeBeginDrawing(aTheme);

    try
    {
        [layoutManager drawGlyphsForGlyphRange:CPMakeRange(0, 3) atPoint:CGPointMakeZero()];
    }
    finally
    {
        _CPThemeEndDrawing(previousTheme);
        _CPAppearanceEndDrawing(previousAppearance);
    }

    return [self pageElementOfFirstRun].style.color;
}

- (void)testDrawnTextTakesTheColorOfAnotherAppearanceOrTheme
{
    var theme = [[CPTheme alloc] initWithName:@"CPLayoutManagerTest"],
        darkTheme = [[CPTheme alloc] initWithName:@"CPLayoutManagerTestDark"],
        names = [CPAppearanceNameAqua, CPAppearanceNameDarkAqua, CPAppearanceNameDarkAqua, CPAppearanceNameAqua],
        themes = [theme, theme, darkTheme, theme],
        expectedColors = [[CPColor blackColor], [CPColor whiteColor], [CPColor greenColor], [CPColor blackColor]];

    [self layOutTextWithDynamicColorInDarkTheme:darkTheme];

    for (var i = 0; i < names.length; i++)
        [self assert:[expectedColors[i] cssString]
              equals:[self colorAfterDrawingInAppearanceNamed:names[i] theme:themes[i]]
             message:names[i] + @", " + [themes[i] name]];
}

/*
    Text is drawn often, for example each time the insertion point blinks.
*/
- (void)testTheColorIsWrittenOnlyWhenTheAppearanceOrTheThemeChanges
{
    var theme = [[CPTheme alloc] initWithName:@"CPLayoutManagerTest"];

    [self layOutTextWithDynamicColorInDarkTheme:nil];
    [self colorAfterDrawingInAppearanceNamed:CPAppearanceNameAqua theme:theme];

    [self pageElementOfFirstRun].style = {color: @"unchanged"};

    [self assert:@"unchanged" equals:[self colorAfterDrawingInAppearanceNamed:CPAppearanceNameAqua theme:theme]];
}

// MARK: - Backgrounds

/*
    Returns a text view that shows "abc" and "def" on two lines, laid out by a layout manager of this class. The
    characters from "b" to "e" have this background.

    The first letter of each line begins at 5 points and is 10 points wide. The text container is 300 points wide.
*/
- (CPTextView)textViewWithBackgroundColor:(CPColor)aColor layoutManagerClass:(Class)aClass
{
    var text = [self attributedStringWithString:@"abc\ndef" lineSpacing:0.0];

    [text addAttribute:CPBackgroundColorAttributeName value:aColor range:CPMakeRange(1, 5)];

    return [self textViewWithAttributedString:text layoutManagerClass:aClass];
}

/*
    Returns a text view that shows someText, laid out by a layout manager of this class. It has room for two lines.
*/
- (CPTextView)textViewWithAttributedString:(CPAttributedString)someText layoutManagerClass:(Class)aClass
{
    [self layOutAttributedString:someText];

    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 24.0) textContainer:firstContainer];

    layoutManager = [[aClass alloc] init];
    [firstContainer replaceLayoutManager:layoutManager];

    return textView;
}

/*
    Checks the background that was filled at this place in the order.
*/
- (void)assertFillAtIndex:(unsigned)anIndex range:(CPRange)aRange rects:(CPArray)someRects color:(CPColor)aColor
{
    var fill = CPLayoutManagerTestFills[anIndex];

    [self assert:CPStringFromRange(aRange) equals:fill.range];
    [self assert:someRects.map(function(aRect) { return CPStringFromRect(aRect); }) equals:fill.rects];
    [self assert:[aColor cssString] equals:[fill.color cssString]];
}

/*
    There is a rectangle for each line, as wide as the characters. A line end has no width. The point is the origin
    of the text container.
*/
- (void)testTheBackgroundOfTextIsFilledOnEachLine
{
    [self textViewWithBackgroundColor:[CPColor greenColor] layoutManagerClass:[_CPLayoutManagerTestFillingLayoutManager class]];
    [layoutManager drawBackgroundForGlyphRange:CPMakeRange(0, 7) atPoint:CGPointMake(2.0, 3.0)];

    [self assert:1 equals:CPLayoutManagerTestFills.length];
    [self assertFillAtIndex:0
                      range:CPMakeRange(1, 5)
                      rects:[CGRectMake(17.0, 3.0, 20.0, 12.0), CGRectMake(7.0, 15.0, 20.0, 12.0)]
                      color:[CPColor greenColor]];
}

/*
    The selection goes on in the second line, so in the first one it reaches to the edge of the text container.
*/
- (void)testTheSelectionIsFilledAfterTheBackground
{
    var textView = [self textViewWithBackgroundColor:[CPColor greenColor] layoutManagerClass:[_CPLayoutManagerTestFillingLayoutManager class]];

    [textView setSelectedRange:CPMakeRange(2, 3)];
    [layoutManager drawBackgroundForGlyphRange:CPMakeRange(0, 7) atPoint:CGPointMakeZero()];

    [self assert:2 equals:CPLayoutManagerTestFills.length];
    [self assert:@"{1, 5}" equals:CPLayoutManagerTestFills[0].range];
    [self assertFillAtIndex:1
                      range:CPMakeRange(2, 3)
                      rects:[CGRectMake(25.0, 0.0, 275.0, 12.0), CGRectMake(5.0, 12.0, 10.0, 12.0)]
                      color:[CPColor _selectedTextBackgroundColorUnfocussed]];
}

/*
    All of the text is selected, and one line is drawn at a time.
*/
- (void)testOnlyTheGlyphsThatAreDrawnHaveABackground
{
    var textView = [self textViewWithBackgroundColor:[CPColor greenColor] layoutManagerClass:[_CPLayoutManagerTestFillingLayoutManager class]],
        selectionColor = [CPColor _selectedTextBackgroundColorUnfocussed];

    [textView setSelectedRange:CPMakeRange(0, 7)];
    [layoutManager drawBackgroundForGlyphRange:CPMakeRange(0, 4) atPoint:CGPointMakeZero()];
    [layoutManager drawBackgroundForGlyphRange:CPMakeRange(4, 3) atPoint:CGPointMakeZero()];

    [self assert:4 equals:CPLayoutManagerTestFills.length];
    [self assertFillAtIndex:0 range:CPMakeRange(1, 3) rects:[CGRectMake(15.0, 0.0, 20.0, 12.0)] color:[CPColor greenColor]];
    [self assertFillAtIndex:1 range:CPMakeRange(0, 4) rects:[CGRectMake(5.0, 0.0, 295.0, 12.0)] color:selectionColor];
    [self assertFillAtIndex:2 range:CPMakeRange(4, 2) rects:[CGRectMake(5.0, 12.0, 20.0, 12.0)] color:[CPColor greenColor]];
    [self assertFillAtIndex:3 range:CPMakeRange(4, 3) rects:[CGRectMake(5.0, 12.0, 30.0, 12.0)] color:selectionColor];
}

/*
    A subclass can fill a shape of its own without setting the color. Afterwards the graphics context has its former
    color again.
*/
- (void)testTheColorOfABackgroundIsSetInTheGraphicsContext
{
    var graphicsPort = {path: NULL, gState: CGGStateCreate(), gStateStack: []},
        formerFillStyle = graphicsPort.gState.fillStyle;

    [self textViewWithBackgroundColor:[CPColor greenColor] layoutManagerClass:[_CPLayoutManagerTestFillingLayoutManager class]];
    [CPGraphicsContext setCurrentContext:[CPGraphicsContext graphicsContextWithGraphicsPort:graphicsPort flipped:YES]];

    try
    {
        [layoutManager drawBackgroundForGlyphRange:CPMakeRange(0, 7) atPoint:CGPointMakeZero()];
    }
    finally
    {
        [CPGraphicsContext setCurrentContext:nil];
    }

    [self assert:[[CPColor greenColor] cssString] equals:CPLayoutManagerTestFills[0].fillStyle];
    [self assert:formerFillStyle equals:graphicsPort.gState.fillStyle];
}

/*
    The text view has a box for each rectangle. The next time it is drawn, the boxes are used again, and those that
    are left over are removed.
*/
- (void)testATextViewFillsBackgroundsWithBoxes
{
    var textView = [self textViewWithBackgroundColor:[CPColor greenColor] layoutManagerClass:[CPLayoutManager class]],
        origin = [textView textContainerOrigin],
        green = [[CPColor greenColor] cssString],
        gray = [[CPColor _selectedTextBackgroundColorUnfocussed] cssString];

    [textView setSelectedRange:CPMakeRange(2, 3)];
    [textView _drawTextInRect:[textView bounds]];

    var boxes = textView._backgroundBoxes.slice();

    [self assert:[green, green, gray, gray] equals:boxes.map(function(aBox) { return aBox._colorString; })];
    [self assert:CPStringFromRect(CGRectMake(15.0 + origin.x, origin.y, 20.0, 12.0)) equals:CPStringFromRect(boxes[0]._rect)];
    [self assert:CPStringFromRect(CGRectMake(5.0 + origin.x, 12.0 + origin.y, 10.0, 12.0)) equals:CPStringFromRect(boxes[3]._rect)];

    [textView setSelectedRange:CPMakeRange(0, 0)];
    [textView _drawTextInRect:[textView bounds]];

    [self assert:2 equals:textView._backgroundBoxes.length];
    [self assert:boxes[0] same:textView._backgroundBoxes[0]];
    [self assert:boxes[1] same:textView._backgroundBoxes[1]];
}

- (void)testTheBackgroundTakesTheColorOfAnotherAppearance
{
    var textView = [self textViewWithBackgroundColor:[[_CPLayoutManagerTestColor alloc] _initDynamicColor] layoutManagerClass:[CPLayoutManager class]],
        theme = [[CPTheme alloc] initWithName:@"CPLayoutManagerTest"],
        names = [CPAppearanceNameAqua, CPAppearanceNameDarkAqua],
        expectedColors = [[CPColor blackColor], [CPColor whiteColor]];

    for (var i = 0; i < names.length; i++)
    {
        var previousAppearance = _CPAppearanceBeginDrawing([CPAppearance appearanceNamed:names[i]]),
            previousTheme = _CPThemeBeginDrawing(theme);

        try
        {
            [textView _drawTextInRect:[textView bounds]];
        }
        finally
        {
            _CPThemeEndDrawing(previousTheme);
            _CPAppearanceEndDrawing(previousAppearance);
        }

        [self assert:[expectedColors[i] cssString] equals:textView._backgroundBoxes[0]._colorString message:names[i]];
    }
}

- (void)testATextViewDrawsTheBackgroundBeforeTheGlyphs
{
    var textView = [self textViewWithBackgroundColor:[CPColor greenColor] layoutManagerClass:[_CPLayoutManagerTestStepsLayoutManager class]];

    [textView _drawTextInRect:[textView bounds]];

    [self assert:[@"background {0, 7}", @"glyphs {0, 7}"] equals:CPLayoutManagerTestSteps];
}

/*
    The text view makes a graphics context only for a subclass that draws something itself.
*/
- (void)testOnlyASubclassThatDrawsNeedsAGraphicsContext
{
    [self assertFalse:[[[CPLayoutManager alloc] init] _hasCustomDrawing]];
    [self assertTrue:[[[_CPLayoutManagerTestFillingLayoutManager alloc] init] _hasCustomDrawing]];
    [self assertTrue:[[[_CPLayoutManagerTestStepsLayoutManager alloc] init] _hasCustomDrawing]];
    [self assertTrue:[[[_CPLayoutManagerTestLinesLayoutManager alloc] init] _hasCustomDrawing]];
    [self assertTrue:[[[_CPLayoutManagerTestLineRangesLayoutManager alloc] init] _hasCustomDrawing]];
}

/*
    The lines are 12 points high, and the second one is empty.
*/
- (void)testALineThatIsPartlyInViewIsDrawnAsAWhole
{
    var tops = [0.0, 13.0, 11.0, 40.0],
        expectedRanges = [@"{0, 4}", @"{4, 1}", @"{0, 5}", @"{0, 0}"];

    [self layOutAttributedString:[self attributedStringWithString:@"abc\n\ndef" lineSpacing:0.0]];

    for (var i = 0; i < tops.length; i++)
        [self assert:expectedRanges[i]
              equals:CPStringFromRange([layoutManager _rangeOfLinesInRect:CGRectMake(0.0, tops[i], 300.0, 10.0) inTextContainer:firstContainer])
             message:@"top " + tops[i]];
}

// MARK: - Underlines

/*
    Draws a text and returns the parts of its first line that have a line below them. The characters in aRange have
    the underline style.
*/
- (CPArray)underlinedPartsOfString:(CPString)aString range:(CPRange)aRange style:(CPUnderlineStyle)aStyle
{
    var text = [self attributedStringWithString:aString lineSpacing:0.0];

    [text addAttribute:CPUnderlineStyleAttributeName value:aStyle range:aRange];

    return [self underlinedPartsOfAttributedString:text];
}

- (CPArray)underlinedPartsOfAttributedString:(CPAttributedString)someText
{
    [self drawAttributedString:someText layoutManagerClass:[CPLayoutManager class]];

    var fragment = layoutManager._lineFragments[0],
        parts = [];

    for (var i = 0; i < fragment._runs.length; i++)
    {
        var run = fragment._runs[i],
            lines = [[self elementForRun:run] _decorationParts];

        for (var j = 0; j < lines.length; j++)
            for (var k = 0; k < lines[j].ranges.length; k++)
                parts.push([run string].substr(lines[j].ranges[k].location, lines[j].ranges[k].length));
    }

    return parts;
}

/*
    Draws a text with a layout manager of this class, and returns the text view.
*/
- (CPTextView)drawAttributedString:(CPAttributedString)someText layoutManagerClass:(Class)aClass
{
    var textView = [self textViewWithAttributedString:someText layoutManagerClass:aClass];

    [textView _drawTextInRect:[textView bounds]];

    return textView;
}

- (JSObject)CSSPropertiesOfUnderlineStyle:(CPUnderlineStyle)aStyle
{
    [self layOutFourLines];

    return [[self elementForRun:layoutManager._lineFragments[0]._runs[0]] _CSSPropertiesOfDecoration:[_CPTextDecoration underlineWithStyle:aStyle]];
}

/*
    A line, a pattern and by-word are combined in one number. The values are those of NSUnderlineStyle.
*/
- (void)testALineStyleAndAPatternCanBeCombined
{
    [self assert:[0x00, 0x01, 0x02, 0x09]
          equals:[CPUnderlineStyleNone, CPUnderlineStyleSingle, CPUnderlineStyleThick, CPUnderlineStyleDouble]];

    [self assert:[0x0000, 0x0100, 0x0200, 0x0300, 0x0400]
          equals:[CPUnderlineStylePatternSolid, CPUnderlineStylePatternDot, CPUnderlineStylePatternDash,
                  CPUnderlineStylePatternDashDot, CPUnderlineStylePatternDashDotDot]];

    [self assert:0x8000 equals:CPUnderlineStyleByWord];
}

/*
    White space at the start and at the end of a line has no underline. Between two words it has one, unless the
    style is by word.
*/
- (void)testWhiteSpaceAtTheEndsOfALineIsNotUnderlined
{
    var single = CPUnderlineStyleSingle,
        byWord = CPUnderlineStyleSingle | CPUnderlineStyleByWord,
        line = @"  one two  \nthree",
        texts = [line, line, line, line, line, @"one two  ", @"   "],
        ranges = [[0, 12], [0, 12], [2, 4], [2, 4], [5, 4], [0, 8], [0, 3]],
        styles = [single, byWord, single, byWord, single, single, single],
        expectedParts = [[@"one two"], [@"one", @"two"], [@"one "], [@"one"], [@" two"], [@"one two"], []];

    for (var i = 0; i < texts.length; i++)
        [self assert:expectedParts[i]
              equals:[self underlinedPartsOfString:texts[i] range:CPMakeRange(ranges[i][0], ranges[i][1]) style:styles[i]]
             message:@"text " + i];
}

/*
    A pattern and by-word say how a line is drawn, not that there is one.
*/
- (void)testAPatternWithoutALineStyleDrawsNoUnderline
{
    var styles = [CPUnderlineStyleNone, CPUnderlineStylePatternDot, CPUnderlineStyleByWord];

    for (var i = 0; i < styles.length; i++)
        [self assert:[] equals:[self underlinedPartsOfString:@"one" range:CPMakeRange(0, 3) style:styles[i]] message:@"style " + i];
}

/*
    The line has room for 29 letters. An ellipsis stands for the last three of the 31, and has their attributes.
*/
- (void)testTheEllipsisOfUnderlinedTextIsUnderlined
{
    var letters = "a".repeat(31),
        text = [self attributedStringWithString:letters lineSpacing:0.0],
        style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setLineBreakMode:CPLineBreakByTruncatingTail];
    [text addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 31)];
    [text addAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleSingle range:CPMakeRange(0, 31)];

    [self assert:[letters.substr(0, 28), @"…"] equals:[self underlinedPartsOfAttributedString:text]];
}

/*
    One message is for glyphs of one line with the same attributes. White space at the ends of the line is left out,
    or all of it if the style is by word. The style then says nothing about words any more. The bottom of the letters
    is 2 points below the baseline.
*/
- (void)testASubclassIsToldWhichGlyphsToUnderline
{
    var text = [self attributedStringWithString:@"one two\nthree" lineSpacing:0.0],
        doubleLine = CPUnderlineStyleDouble,
        singleLine = CPUnderlineStyleSingle,
        expectedMessages = [[@"{0, 3}", doubleLine, @"{0, 8}"],
                            [@"{4, 3}", doubleLine, @"{0, 8}"],
                            [@"{8, 2}", singleLine, @"{8, 5}"],
                            [@"{10, 3}", singleLine, @"{8, 5}"]];

    [text addAttribute:CPUnderlineStyleAttributeName value:doubleLine | CPUnderlineStyleByWord range:CPMakeRange(0, 8)];
    [text addAttribute:CPUnderlineStyleAttributeName value:singleLine range:CPMakeRange(8, 5)];
    [text addAttribute:CPForegroundColorAttributeName value:[CPColor redColor] range:CPMakeRange(10, 3)];

    var textView = [self drawAttributedString:text layoutManagerClass:[_CPLayoutManagerTestLinesLayoutManager class]],
        origin = CPStringFromPoint([textView textContainerOrigin]);

    [self assert:expectedMessages.length equals:CPLayoutManagerTestLineMessages.length];

    for (var i = 0; i < expectedMessages.length; i++)
    {
        var message = CPLayoutManagerTestLineMessages[i],
            lineRect = [layoutManager lineFragmentRectForGlyphAtIndex:CPRangeFromString(message.range).location effectiveRange:nil];

        [self assert:@"underline" equals:message.line message:@"message " + i];
        [self assert:expectedMessages[i] equals:[message.range, message.style, message.lineRange] message:@"message " + i];
        [self assert:[2.0, CPStringFromRect(lineRect), origin] equals:[message.baselineOffset, message.lineRect, message.origin] message:@"message " + i];
    }
}

/*
    The text is raised, and its lines with it. A strikethrough is a third of the ascender above the baseline, which is
    8 points here.
*/
- (void)testTheBaselineOffsetOfALineIsRelativeToTheTextItBelongsTo
{
    var text = [self attributedStringWithString:@"one" lineSpacing:0.0],
        range = CPMakeRange(0, 3);

    [text addAttribute:CPBaselineOffsetAttributeName value:5.0 range:range];
    [text addAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleSingle range:range];
    [text addAttribute:CPStrikethroughStyleAttributeName value:CPUnderlineStyleSingle range:range];
    [self drawAttributedString:text layoutManagerClass:[_CPLayoutManagerTestLinesLayoutManager class]];

    [self assert:[@"underline", 2.0, @"strikethrough", 8.0 / 3.0]
          equals:[CPLayoutManagerTestLineMessages[0].line, CPLayoutManagerTestLineMessages[0].baselineOffset,
                  CPLayoutManagerTestLineMessages[1].line, CPLayoutManagerTestLineMessages[1].baselineOffset]];
}

/*
    The method that leaves out the white space gets all glyphs with the attribute, also a tab.
*/
- (void)testASubclassIsToldWhichGlyphsHaveALineStyle
{
    var text = [self attributedStringWithString:@"a\tb c \nd" lineSpacing:0.0];

    [text addAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleSingle range:CPMakeRange(0, 7)];
    [text addAttribute:CPStrikethroughStyleAttributeName value:CPUnderlineStyleSingle range:CPMakeRange(4, 1)];
    [self drawAttributedString:text layoutManagerClass:[_CPLayoutManagerTestLineRangesLayoutManager class]];

    [self assert:[@"underline {0, 4}", @"underline {4, 1}", @"strikethrough {4, 1}", @"underline {5, 2}"]
          equals:CPLayoutManagerTestLineMessages];
}

/*
    A subclass can have styles of its own. The text system passes them on, and draws nothing for them.
*/
- (void)testAStyleOfASubclassIsPassedOn
{
    var style = 0x10,
        text = [self attributedStringWithString:@"one" lineSpacing:0.0];

    [text addAttribute:CPUnderlineStyleAttributeName value:style range:CPMakeRange(0, 3)];
    [self drawAttributedString:text layoutManagerClass:[_CPLayoutManagerTestLinesLayoutManager class]];

    [self assert:1 equals:CPLayoutManagerTestLineMessages.length];
    [self assert:style equals:CPLayoutManagerTestLineMessages[0].style];
    [self assert:[] equals:[self underlinedPartsOfAttributedString:text]];
}

/*
    The subclass draws no underline, and leaves the strikethrough to its superclass.
*/
- (void)testASubclassCanReplaceTheUnderline
{
    var text = [self attributedStringWithString:@"one" lineSpacing:0.0],
        range = CPMakeRange(0, 3);

    [text addAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleSingle range:range];
    [text addAttribute:CPStrikethroughStyleAttributeName value:CPUnderlineStyleSingle range:range];
    [self drawAttributedString:text layoutManagerClass:[_CPLayoutManagerTestLinesLayoutManager class]];

    var lines = [[self elementForRun:layoutManager._lineFragments[0]._runs[0]] _decorationParts];

    [self assert:[@"line-through"] equals:lines.map(function(aLine) { return aLine.properties.textDecorationLine; })];
}

/*
    A subclass can add a line after it has sent -drawGlyphsForGlyphRange:atPoint: to super. Each time the text is
    drawn, the lines are new ones.
*/
- (void)testASubclassCanAddALineAfterTheGlyphs
{
    var textView = [self drawAttributedString:[self attributedStringWithString:@"one two" lineSpacing:0.0]
                                  layoutManagerClass:[_CPLayoutManagerTestMarkingLayoutManager class]];

    [textView _drawTextInRect:[textView bounds]];

    var lines = [[self elementForRun:layoutManager._lineFragments[0]._runs[0]] _decorationParts];

    [self assert:1 equals:lines.length];
    [self assert:[@"{0, 7}"] equals:lines[0].ranges.map(CPStringFromRange)];
}

/*
    Text is drawn often, for example each time the insertion point blinks.
*/
- (void)testLinesAreWrittenOnlyWhenTheyHaveChanged
{
    var text = [self attributedStringWithString:@"one" lineSpacing:0.0],
        red = [CPColor redColor];

    [text addAttribute:CPStrikethroughStyleAttributeName value:CPUnderlineStyleSingle range:CPMakeRange(0, 3)];
    [text addAttribute:CPStrikethroughColorAttributeName value:red range:CPMakeRange(0, 3)];

    var textView = [self textViewWithAttributedString:text layoutManagerClass:[_CPLayoutManagerTestLinesLayoutManager class]];

    [self useAnElementThatNotesItsLines];
    [textView _drawTextInRect:[textView bounds]];
    [textView _drawTextInRect:[textView bounds]];

    [self assert:[[red cssString]] equals:CPLayoutManagerTestLineColors];

    [layoutManager setOmitsStrikethrough:YES];
    [textView _drawTextInRect:[textView bounds]];
    [textView _drawTextInRect:[textView bounds]];

    [self assert:[[red cssString], @""] equals:CPLayoutManagerTestLineColors];
}

/*
    Shows the first run with an element that notes the lines it writes.
*/
- (void)useAnElementThatNotesItsLines
{
    [layoutManager ensureLayoutForTextContainer:firstContainer];
    [self showFirstRunWithElementOfClass:[_CPLayoutManagerTestNotingElement class]];
}

/*
    The browser draws the lines that CSS has a style for. A thick line is twice as thick as a single one, which is
    1 point with a font of 10 points.
*/
- (void)testTheBrowserDrawsTheUnderlinesThatCSSHas
{
    var styles = [CPUnderlineStyleSingle,
                  CPUnderlineStyleThick,
                  CPUnderlineStyleDouble,
                  CPUnderlineStyleSingle | CPUnderlineStylePatternDot,
                  CPUnderlineStyleThick | CPUnderlineStylePatternDash],
        expectedProperties = [[@"solid", @"auto"], [@"solid", @"2px"], [@"double", @"auto"], [@"dotted", @"auto"], [@"dashed", @"2px"]];

    for (var i = 0; i < styles.length; i++)
    {
        var properties = [self CSSPropertiesOfUnderlineStyle:styles[i]];

        [self assert:@"underline" equals:properties.textDecorationLine message:@"style " + i];
        [self assert:expectedProperties[i] equals:[properties.textDecorationStyle, properties.textDecorationThickness] message:@"style " + i];
    }
}

/*
    CSS has no dashes with dots, and no double line with a pattern. These lines are a background that begins 1 point
    below the baseline, which is 8 points down.
*/
- (void)testTheOtherUnderlinesAreDrawnAsABackground
{
    var dashDot = @"repeating-linear-gradient(90deg, currentColor 0px 4px, transparent 4px 6px, currentColor 6px 7px, transparent 7px 9px)",
        dots = @"repeating-linear-gradient(90deg, currentColor 0px 1px, transparent 1px 2px)",
        properties = [self CSSPropertiesOfUnderlineStyle:CPUnderlineStyleSingle | CPUnderlineStylePatternDashDot];

    [self assert:[dashDot, @"0px 9px", @"100% 1px"]
          equals:[properties.backgroundImage, properties.backgroundPosition, properties.backgroundSize]];

    properties = [self CSSPropertiesOfUnderlineStyle:CPUnderlineStyleDouble | CPUnderlineStylePatternDot];

    [self assert:[dots + @", " + dots, @"0px 9px, 0px 11px", @"100% 1px"]
          equals:[properties.backgroundImage, properties.backgroundPosition, properties.backgroundSize]];
}

// MARK: - Strikethrough

/*
    The strikethrough comes second. Its element is inside the one of the underline.
*/
- (void)testTextCanHaveAnUnderlineAndAStrikethrough
{
    var text = [self attributedStringWithString:@"one two " lineSpacing:0.0],
        range = CPMakeRange(0, 8);

    [text addAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleDouble range:range];
    [text addAttribute:CPStrikethroughStyleAttributeName value:CPUnderlineStyleThick | CPUnderlineStyleByWord range:range];
    [text addAttribute:CPStrikethroughColorAttributeName value:[CPColor redColor] range:range];
    [self drawAttributedString:text layoutManagerClass:[CPLayoutManager class]];

    var lines = [[self elementForRun:layoutManager._lineFragments[0]._runs[0]] _decorationParts],
        expectedLines = [[@"underline", @"double", @"auto", @"currentColor"],
                         [@"line-through", @"solid", @"2px", [[CPColor redColor] cssString]]],
        expectedRanges = [@"{0, 7}", @"{0, 3} {4, 3}"];

    [self assert:2 equals:lines.length];

    for (var i = 0; i < lines.length; i++)
    {
        var properties = lines[i].properties;

        [self assert:expectedLines[i]
              equals:[properties.textDecorationLine, properties.textDecorationStyle, properties.textDecorationThickness, properties.textDecorationColor]];
        [self assert:expectedRanges[i] equals:lines[i].ranges.map(CPStringFromRange).join(" ")];
    }
}

- (void)testTextWithoutALineStyleHasNoLines
{
    var text = [self attributedStringWithString:@"one" lineSpacing:0.0];

    [text addAttribute:CPUnderlineColorAttributeName value:[CPColor redColor] range:CPMakeRange(0, 3)];
    [text addAttribute:CPStrikethroughStyleAttributeName value:CPUnderlineStylePatternDot range:CPMakeRange(0, 3)];
    [self drawAttributedString:text layoutManagerClass:[CPLayoutManager class]];

    [self assert:0 equals:[[self elementForRun:layoutManager._lineFragments[0]._runs[0]] _decorationParts].length];
}

/*
    The middle of the line is two thirds of the ascender down, which is 5.3 points here. A single line of 1 point
    begins 5 points down, and a double line of 3 points begins 4 points down.
*/
- (void)testAStrikethroughThatCSSDoesNotHaveIsDrawnThroughTheLetters
{
    [self layOutFourLines];

    var element = [self elementForRun:layoutManager._lineFragments[0]._runs[0]],
        offset = [_CPTextDecoration strikethroughOffsetForFont:font],
        singleDecoration = [_CPTextDecoration strikethroughWithStyle:CPUnderlineStyleSingle | CPUnderlineStylePatternDashDot offset:offset],
        doubleDecoration = [_CPTextDecoration strikethroughWithStyle:CPUnderlineStyleDouble | CPUnderlineStylePatternDot offset:offset];

    [doubleDecoration setColor:[CPColor redColor]];

    var singleLine = [element _CSSPropertiesOfDecoration:singleDecoration],
        doubleLine = [element _CSSPropertiesOfDecoration:doubleDecoration];

    [self assert:@"0px 5px" equals:singleLine.backgroundPosition];
    [self assert:@"0px 4px, 0px 6px" equals:doubleLine.backgroundPosition];
    [self assertTrue:doubleLine.backgroundImage.indexOf([[CPColor redColor] cssString]) !== -1];
}

/*
    A subclass can pass another baseline offset on, here 4 points. The baseline is 8 points down, so the middle of the
    line is 4 points down, and its top is 3 points down. CSS has no place for a strikethrough, so it is a background.
*/
- (void)testAStrikethroughIsDrawnAtTheBaselineOffset
{
    var textView = [self drawAttributedString:[self attributedStringWithString:@"one" lineSpacing:0.0] layoutManagerClass:[CPLayoutManager class]],
        element = [self elementForRun:layoutManager._lineFragments[0]._runs[0]],
        offsets = [8.0 / 3.0, 4.0],
        expectedProperties = [[@"solid", undefined], [undefined, @"0px 3px"]];

    for (var i = 0; i < offsets.length; i++)
    {
        [layoutManager _beginDrawingLinesInGlyphRange:CPMakeRange(0, 3)];
        [layoutManager drawStrikethroughForGlyphRange:CPMakeRange(0, 3)
                                    strikethroughType:CPUnderlineStyleThick
                                       baselineOffset:offsets[i]
                                     lineFragmentRect:[layoutManager lineFragmentRectForGlyphAtIndex:0 effectiveRange:nil]
                               lineFragmentGlyphRange:CPMakeRange(0, 3)
                                      containerOrigin:[textView textContainerOrigin]];

        var properties = [element _decorationParts][0].properties;

        [self assert:expectedProperties[i] equals:[properties.textDecorationStyle, properties.backgroundPosition] message:@"offset " + offsets[i]];
    }
}

/*
    A line with the color of the text follows it. One with a color of its own is drawn again.
*/
- (void)testALineWithAColorOfItsOwnIsDrawnAgainInAnotherAppearance
{
    var theme = [[CPTheme alloc] initWithName:@"CPLayoutManagerTest"],
        text = [self attributedStringWithString:@"abc" lineSpacing:0.0],
        color = [[_CPLayoutManagerTestColor alloc] _initDynamicColor],
        range = CPMakeRange(0, 3);

    [text addAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleSingle range:range];
    [text addAttribute:CPUnderlineColorAttributeName value:color range:range];

    var textView = [self textViewWithAttributedString:text layoutManagerClass:[CPLayoutManager class]],
        names = [CPAppearanceNameAqua, CPAppearanceNameDarkAqua, CPAppearanceNameDarkAqua];

    [self useAnElementThatNotesItsLines];

    for (var i = 0; i < names.length; i++)
    {
        var previousAppearance = _CPAppearanceBeginDrawing([CPAppearance appearanceNamed:names[i]]),
            previousTheme = _CPThemeBeginDrawing(theme);

        try
        {
            [textView _drawTextInRect:[textView bounds]];
        }
        finally
        {
            _CPThemeEndDrawing(previousTheme);
            _CPAppearanceEndDrawing(previousAppearance);
        }
    }

    [self assert:[[[CPColor blackColor] cssString], [[CPColor whiteColor] cssString]] equals:CPLayoutManagerTestLineColors];
}

// MARK: - Shadows

/*
    Lays out three letters with this attribute in a text view, which has not drawn them yet. The text counts as
    being in the text view already, because without a browser nothing can be added to it.
*/
- (void)layOutTextWithAttribute:(CPString)aName value:(id)aValue
{
    var text = [self attributedStringWithString:@"abc" lineSpacing:0.0];

    [text addAttribute:aName value:aValue range:CPMakeRange(0, 3)];
    [self layOutAttributedString:text];

    [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0) textContainer:firstContainer];
    [layoutManager ensureLayoutForTextContainer:firstContainer];

    var run = layoutManager._lineFragments[0]._runs[0],
        element = [[_CPLayoutManagerTestDrawnElement alloc] initWithRun:run];

    element._isInPage = YES;
    [run setElement:element];
}

/*
    Draws the text as a text view with this appearance does, and returns the CSS text shadow of its element.
*/
- (CPString)shadowAfterDrawingInAppearanceNamed:(CPString)aName
{
    [self colorAfterDrawingInAppearanceNamed:aName theme:nil];

    return [self pageElementOfFirstRun].style.textShadow;
}

/*
    A positive offset moves the shadow to the right and down, as in CSS. The color of the shadow follows the
    appearance.
*/
- (void)testTextIsDrawnWithItsShadow
{
    var color = [[_CPLayoutManagerTestColor alloc] _initDynamicColor],
        geometry = @" 1px 2.5px 3px";

    [color setDarkTheme:[[CPTheme alloc] initWithName:@"CPLayoutManagerTest"]];
    [self layOutTextWithAttribute:CPShadowAttributeName value:[CPShadow shadowWithOffset:CGSizeMake(1.0, 2.5) blurRadius:3.0 color:color]];

    [self assert:[[CPColor blackColor] cssString] + geometry equals:[self shadowAfterDrawingInAppearanceNamed:CPAppearanceNameAqua]];
    [self assert:[[CPColor whiteColor] cssString] + geometry equals:[self shadowAfterDrawingInAppearanceNamed:CPAppearanceNameDarkAqua]];
}

/*
    NSShadow has a default color. A shadow whose color was set to nil is not drawn.
*/
- (void)testAShadowWithoutAColorIsNotDrawn
{
    var shadow = [[CPShadow alloc] init];

    [shadow setShadowColor:nil];
    [self layOutTextWithAttribute:CPShadowAttributeName value:shadow];

    [self assert:@"none" equals:[self shadowAfterDrawingInAppearanceNamed:CPAppearanceNameAqua]];
}

// MARK: - Kerning and ligatures

/*
    Returns the CSS properties for the letter spacing, the kerning and the ligatures of a text, or nil if the text
    is spaced as its font says.
*/
- (CPArray)spacingWithKerning:(id)aKerning ligatures:(id)aLigatureStyle
{
    var attributes = @{};

    if (aKerning !== nil)
        [attributes setObject:aKerning forKey:CPKernAttributeName];

    if (aLigatureStyle !== nil)
        [attributes setObject:aLigatureStyle forKey:CPLigatureAttributeName];

    var spacing = [CPPlatformString _spacingForAttributes:attributes];

    return spacing && [spacing.letterSpacing, spacing.fontKerning, spacing.fontVariantLigatures];
}

/*
    Without the attribute, text has the kerning of its font. Another value than 0 is added to that kerning, and 0
    turns it off.
*/
- (void)testAKerningOfZeroTurnsTheKerningOfTheFontOff
{
    [self assertNull:[self spacingWithKerning:nil ligatures:nil]];
    [self assert:[@"0px", @"none", @"normal"] equals:[self spacingWithKerning:0 ligatures:nil]];
    [self assert:[@"2.5px", @"auto", @"normal"] equals:[self spacingWithKerning:2.5 ligatures:nil]];
    [self assert:[@"-1px", @"auto", @"normal"] equals:[self spacingWithKerning:-1.0 ligatures:nil]];
}

/*
    Some versions of Safari draw text that has only the CSS property font-kerning like the same text with kerning.
    The font feature has to be off as well.
*/
- (void)testAKerningOfZeroTurnsTheFontFeatureOff
{
    var off = [CPPlatformString _spacingForAttributes:@{CPKernAttributeName: 0}],
        wider = [CPPlatformString _spacingForAttributes:@{CPKernAttributeName: 2.5}],
        withoutLigatures = [CPPlatformString _spacingForAttributes:@{CPLigatureAttributeName: 0}];

    [self assert:@"\"kern\" 0" equals:off.fontFeatureSettings];
    [self assert:@"normal" equals:wider.fontFeatureSettings];
    [self assert:@"normal" equals:withoutLigatures.fontFeatureSettings];
}

/*
    0 is for no ligatures, 1 for the usual ones, which is the default, and 2 for all of them.
*/
- (void)testTheValueOfTheLigatureAttributeSelectsTheLigatures
{
    var all = @"common-ligatures discretionary-ligatures historical-ligatures";

    [self assert:[@"normal", @"auto", @"no-common-ligatures"] equals:[self spacingWithKerning:nil ligatures:0]];
    [self assertNull:[self spacingWithKerning:nil ligatures:1]];
    [self assert:[@"normal", @"auto", all] equals:[self spacingWithKerning:nil ligatures:2]];
    [self assert:[@"3px", @"auto", all] equals:[self spacingWithKerning:3.0 ligatures:2]];
}

- (void)testTextIsDrawnWithItsKerning
{
    [self layOutTextWithAttribute:CPKernAttributeName value:3.0];
    [self colorAfterDrawingInAppearanceNamed:CPAppearanceNameAqua theme:nil];

    [self assert:@"3px" equals:[self pageElementOfFirstRun].style.letterSpacing];
}

// MARK: - Temporary attributes

/*
    Lays out "one two six", with a temporary color on the word in the middle.
*/
- (void)layOutThreeWordsWithATemporaryColor
{
    [self layOutAttributedString:[self attributedStringWithString:@"one two six" lineSpacing:0.0]];
    [layoutManager addTemporaryAttribute:CPForegroundColorAttributeName value:[CPColor redColor] forCharacterRange:CPMakeRange(4, 3)];
}

/*
    Returns a letter for each character of the text: "x" if it has this temporary attribute, and "-" if it does not.
*/
- (CPString)charactersWithTemporaryAttribute:(CPString)aName
{
    var characters = @"";

    for (var i = 0; i < [textStorage length]; i++)
        characters += [layoutManager temporaryAttribute:aName atCharacterIndex:i effectiveRange:nil] ? @"x" : @"-";

    return characters;
}

/*
    Draws a text view, and returns the parts of its first line that are drawn with another color than the line was
    laid out with, each with its CSS color.
*/
- (CPArray)recoloredPartsOfTextView:(CPTextView)aTextView
{
    [aTextView _drawTextInRect:[aTextView bounds]];

    var fragment = layoutManager._lineFragments[0],
        parts = [];

    for (var i = 0; i < fragment._runs.length; i++)
    {
        var run = fragment._runs[i],
            colors = [[self elementForRun:run] _colorParts];

        for (var j = 0; j < colors.length; j++)
            parts.push([run string].substr(colors[j].ranges[0].location, colors[j].ranges[0].length) + @" " + colors[j].properties.color);
    }

    return parts;
}

/*
    Adding attributes keeps those that a character has, and setting attributes replaces them.
*/
- (void)testTemporaryAttributesAreAddedSetAndRemoved
{
    var color = CPForegroundColorAttributeName,
        style = CPUnderlineStyleAttributeName,
        red = [CPColor redColor];

    [self layOutAttributedString:[self attributedStringWithString:@"one two" lineSpacing:0.0]];

    [layoutManager setTemporaryAttributes:@{color: red} forCharacterRange:CPMakeRange(0, 5)];
    [layoutManager addTemporaryAttribute:style value:CPUnderlineStyleSingle forCharacterRange:CPMakeRange(3, 4)];
    [self assert:[@"xxxxx--", @"---xxxx"] equals:[[self charactersWithTemporaryAttribute:color], [self charactersWithTemporaryAttribute:style]]];

    [layoutManager setTemporaryAttributes:@{color: red} forCharacterRange:CPMakeRange(4, 1)];
    [self assert:[@"xxxxx--", @"---x-xx"] equals:[[self charactersWithTemporaryAttribute:color], [self charactersWithTemporaryAttribute:style]]];

    [layoutManager removeTemporaryAttribute:color forCharacterRange:CPMakeRange(0, 2)];
    [layoutManager addTemporaryAttributes:@{style: CPUnderlineStyleDouble} forCharacterRange:CPMakeRange(0, 4)];
    [self assert:[@"--xxx--", @"xxxx-xx"] equals:[[self charactersWithTemporaryAttribute:color], [self charactersWithTemporaryAttribute:style]]];
}

/*
    They belong to one layout manager and its text. The text storage does not have them, nor does another layout
    manager of the same text, and they do not go over to another text.
*/
- (void)testTemporaryAttributesAreOnlyInTheirLayoutManager
{
    [self layOutThreeWordsWithATemporaryColor];

    var otherManager = [[CPLayoutManager alloc] init];

    [textStorage addLayoutManager:otherManager];

    [self assert:@"----xxx----" equals:[self charactersWithTemporaryAttribute:CPForegroundColorAttributeName]];
    [self assertNull:[textStorage attribute:CPForegroundColorAttributeName atIndex:4 effectiveRange:nil]];
    [self assert:0 equals:[[otherManager temporaryAttributesAtCharacterIndex:4 effectiveRange:nil] count]];

    [layoutManager replaceTextStorage:[[CPTextStorage alloc] initWithString:@"one two six"]];
    [self assert:@"-----------" equals:[self charactersWithTemporaryAttribute:CPForegroundColorAttributeName]];
}

/*
    The effective range is that of all temporary attributes together. The longest one is that of the attribute, or of
    the text without it, as far as the limit allows.
*/
- (void)testTheRangeOfATemporaryAttribute
{
    var color = CPForegroundColorAttributeName,
        range = CPMakeRange(0, 0);

    [self layOutAttributedString:[self attributedStringWithString:@"one two" lineSpacing:0.0]];
    [layoutManager addTemporaryAttribute:color value:[CPColor redColor] forCharacterRange:CPMakeRange(0, 5)];
    [layoutManager addTemporaryAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleSingle forCharacterRange:CPMakeRange(3, 4)];

    [self assert:2 equals:[[layoutManager temporaryAttributesAtCharacterIndex:3 effectiveRange:range] count]];
    [self assert:@"{3, 2}" equals:CPStringFromRange(range)];

    [self assert:1 equals:[[layoutManager temporaryAttributesAtCharacterIndex:1 longestEffectiveRange:range inRange:CPMakeRange(1, 6)] count]];
    [self assert:@"{1, 2}" equals:CPStringFromRange(range)];

    [self assert:[CPColor redColor] equals:[layoutManager temporaryAttribute:color atCharacterIndex:4 effectiveRange:range]];
    [self assert:@"{3, 2}" equals:CPStringFromRange(range)];

    [self assert:[CPColor redColor] equals:[layoutManager temporaryAttribute:color atCharacterIndex:4 longestEffectiveRange:range inRange:CPMakeRange(0, 7)]];
    [self assert:@"{0, 5}" equals:CPStringFromRange(range)];

    [layoutManager temporaryAttribute:color atCharacterIndex:3 longestEffectiveRange:range inRange:CPMakeRange(2, 2)];
    [self assert:@"{2, 2}" equals:CPStringFromRange(range)];

    [self assertNull:[layoutManager temporaryAttribute:color atCharacterIndex:6 longestEffectiveRange:range inRange:CPMakeRange(0, 7)]];
    [self assert:@"{5, 2}" equals:CPStringFromRange(range)];
}

- (void)testATemporaryAttributeOutsideTheTextIsRefused
{
    var name = CPUnderlineStyleAttributeName,
        range = CPMakeRange(9, 3),
        changes = [
            function() { [layoutManager setTemporaryAttributes:@{name: CPUnderlineStyleSingle} forCharacterRange:range]; },
            function() { [layoutManager addTemporaryAttributes:@{name: CPUnderlineStyleSingle} forCharacterRange:range]; },
            function() { [layoutManager addTemporaryAttribute:name value:CPUnderlineStyleSingle forCharacterRange:range]; },
            function() { [layoutManager removeTemporaryAttribute:CPForegroundColorAttributeName forCharacterRange:CPMakeRange(4, 8)]; }];

    [self layOutThreeWordsWithATemporaryColor];

    for (var i = 0; i < changes.length; i++)
    {
        var exception = [self assertThrows:changes[i]];

        [self assert:CPRangeException equals:[exception name] message:@"change " + i];
    }

    [self assert:@"-----------" equals:[self charactersWithTemporaryAttribute:name]];
    [self assert:@"----xxx----" equals:[self charactersWithTemporaryAttribute:CPForegroundColorAttributeName]];
}

/*
    The characters of the second word keep their color wherever they go. New characters have none, also between
    colored ones.
*/
- (void)testTemporaryAttributesStayWithTheirCharacters
{
    var changes = [[CPMakeRange(0, 0), @"a", @"-----xxx----"],
                   [CPMakeRange(4, 0), @"a", @"-----xxx----"],
                   [CPMakeRange(5, 0), @"a", @"----x-xx----"],
                   [CPMakeRange(7, 0), @"a", @"----xxx-----"],
                   [CPMakeRange(5, 1), @"ab", @"----x--x----"],
                   [CPMakeRange(2, 3), @"", @"--xx----"],
                   [CPMakeRange(0, 11), @"new", @"---"]];

    for (var i = 0; i < changes.length; i++)
    {
        [self layOutThreeWordsWithATemporaryColor];
        [textStorage replaceCharactersInRange:changes[i][0] withString:changes[i][1]];

        [self assert:changes[i][2] equals:[self charactersWithTemporaryAttribute:CPForegroundColorAttributeName] message:[textStorage string]];
    }
}

/*
    A change of the attributes of the text replaces no characters, also in a group with a change of the characters.
    An application that colors a text while the user types makes such groups.
*/
- (void)testAChangeOfTheAttributesKeepsTheTemporaryOnes
{
    [self layOutThreeWordsWithATemporaryColor];

    [textStorage addAttribute:CPBackgroundColorAttributeName value:[CPColor greenColor] range:CPMakeRange(0, 11)];
    [self assert:@"----xxx----" equals:[self charactersWithTemporaryAttribute:CPForegroundColorAttributeName]];

    [textStorage beginEditing];
    [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"a"];
    [textStorage removeAttribute:CPBackgroundColorAttributeName range:CPMakeRange(0, 12)];
    [textStorage endEditing];
    [self assert:@"-----xxx----" equals:[self charactersWithTemporaryAttribute:CPForegroundColorAttributeName]];
}

/*
    The new layout manager begins with the text as it is during the group. When the group ends, it is told of the
    change that it has already.
*/
- (void)testALayoutManagerCanBeAddedDuringAGroupOfChanges
{
    [self layOutAttributedString:[self attributedStringWithString:@"one two" lineSpacing:0.0]];
    layoutManager = [[CPLayoutManager alloc] init];

    [textStorage beginEditing];
    [textStorage deleteCharactersInRange:CPMakeRange(3, 4)];
    [textStorage addLayoutManager:layoutManager];
    [textStorage endEditing];
    [layoutManager addTemporaryAttribute:CPForegroundColorAttributeName value:[CPColor redColor] forCharacterRange:CPMakeRange(1, 2)];

    [self assert:@"-xx" equals:[self charactersWithTemporaryAttribute:CPForegroundColorAttributeName]];
}

/*
    The text is not laid out again. The temporary color replaces the color of the text, and the shadow comes in
    addition to it.
*/
- (void)testTextIsDrawnWithItsTemporaryColorAndShadow
{
    var text = [self attributedStringWithString:@"one two" lineSpacing:0.0],
        shadow = [CPShadow shadowWithOffset:CGSizeMake(1.0, 2.0) blurRadius:3.0 color:[CPColor blackColor]],
        red = [[CPColor redColor] cssString];

    [text addAttribute:CPForegroundColorAttributeName value:[CPColor blueColor] range:CPMakeRange(0, 7)];

    var textView = [self textViewWithAttributedString:text layoutManagerClass:[CPLayoutManager class]],
        fragment = layoutManager._lineFragments[0];

    [self assert:[] equals:[self recoloredPartsOfTextView:textView]];

    [layoutManager addTemporaryAttribute:CPForegroundColorAttributeName value:[CPColor redColor] forCharacterRange:CPMakeRange(4, 3)];
    [self assert:[@"two " + red] equals:[self recoloredPartsOfTextView:textView]];
    [self assert:fragment same:layoutManager._lineFragments[0]];

    [layoutManager setTemporaryAttributes:@{CPShadowAttributeName: shadow} forCharacterRange:CPMakeRange(4, 3)];
    [textView _drawTextInRect:[textView bounds]];

    var properties = [[self elementForRun:fragment._runs[0]] _colorParts][0].properties;

    [self assert:[undefined, [shadow cssString]] equals:[properties.color, properties.textShadow]];

    [layoutManager removeTemporaryAttribute:CPShadowAttributeName forCharacterRange:CPMakeRange(0, 7)];
    [self assert:[] equals:[self recoloredPartsOfTextView:textView]];
}

/*
    The first word is underlined, and loses its line. The second one gets another line, with a color.
*/
- (void)testTextIsDrawnWithItsTemporaryUnderline
{
    var text = [self attributedStringWithString:@"one two" lineSpacing:0.0];

    [text addAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleSingle range:CPMakeRange(0, 3)];

    var textView = [self textViewWithAttributedString:text layoutManagerClass:[CPLayoutManager class]];

    [layoutManager addTemporaryAttribute:CPUnderlineStyleAttributeName value:0 forCharacterRange:CPMakeRange(0, 3)];
    [layoutManager addTemporaryAttributes:@{CPUnderlineStyleAttributeName: CPUnderlineStyleDouble, CPUnderlineColorAttributeName: [CPColor redColor]}
                        forCharacterRange:CPMakeRange(4, 3)];
    [textView _drawTextInRect:[textView bounds]];

    var lines = [];

    layoutManager._lineFragments[0]._runs.forEach(function(aRun)
    {
        [[self elementForRun:aRun] _decorationParts].forEach(function(aLine)
        {
            lines.push([[aRun string].substr(aLine.ranges[0].location, aLine.ranges[0].length),
                        aLine.properties.textDecorationStyle,
                        aLine.properties.textDecorationColor]);
        });
    });

    [self assert:[[@"two", @"double", [[CPColor redColor] cssString]]] equals:lines];
}

/*
    A line without a color of its own has that of the text, also a temporary one. In the browser it takes the color
    from the element around it, so the element of the line is inside that of the color.
*/
- (void)testAnUnderlineHasTheTemporaryColorOfTheText
{
    var text = [self attributedStringWithString:@"one two" lineSpacing:0.0];

    [text addAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleSingle range:CPMakeRange(0, 7)];

    var textView = [self textViewWithAttributedString:text layoutManagerClass:[CPLayoutManager class]];

    [layoutManager addTemporaryAttribute:CPForegroundColorAttributeName value:[CPColor redColor] forCharacterRange:CPMakeRange(4, 3)];
    [textView _drawTextInRect:[textView bounds]];

    var parts = [[self elementForRun:layoutManager._lineFragments[0]._runs[0]] _parts];

    [self assert:2 equals:parts.length];
    [self assert:[[CPColor redColor] cssString] equals:parts[0].properties.color];
    [self assert:[@"underline", @"currentColor"] equals:[parts[1].properties.textDecorationLine, parts[1].properties.textDecorationColor]];
}

- (void)testATemporaryBackgroundReplacesThatOfTheText
{
    [self textViewWithBackgroundColor:[CPColor greenColor] layoutManagerClass:[_CPLayoutManagerTestFillingLayoutManager class]];
    [layoutManager addTemporaryAttribute:CPBackgroundColorAttributeName value:[CPColor redColor] forCharacterRange:CPMakeRange(2, 1)];
    [layoutManager drawBackgroundForGlyphRange:CPMakeRange(0, 7) atPoint:CGPointMakeZero()];

    var green = [[CPColor greenColor] cssString],
        red = [[CPColor redColor] cssString];

    [self assert:[@"{1, 1}", @"{2, 1}", @"{3, 3}"] equals:CPLayoutManagerTestFills.map(function(aFill) { return aFill.range; })];
    [self assert:[green, red, green] equals:CPLayoutManagerTestFills.map(function(aFill) { return [aFill.color cssString]; })];
}

/*
    The line has room for 29 letters. An ellipsis stands for the last three of the 31, and has the attributes of the
    first of them.
*/
- (void)testTheEllipsisHasTheTemporaryColorOfTheFirstMissingCharacter
{
    var text = [self attributedStringWithString:"a".repeat(31) lineSpacing:0.0],
        style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        red = [CPColor redColor];

    [style setLineBreakMode:CPLineBreakByTruncatingTail];
    [text addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 31)];

    var textView = [self textViewWithAttributedString:text layoutManagerClass:[CPLayoutManager class]];

    [layoutManager addTemporaryAttribute:CPForegroundColorAttributeName value:red forCharacterRange:CPMakeRange(29, 1)];
    [self assert:[] equals:[self recoloredPartsOfTextView:textView]];

    [layoutManager addTemporaryAttribute:CPForegroundColorAttributeName value:red forCharacterRange:CPMakeRange(28, 1)];
    [self assert:[@"… " + [red cssString]] equals:[self recoloredPartsOfTextView:textView]];
}

/*
    A subclass can say which text has a temporary attribute, without setting it.
*/
- (void)testASubclassCanSupplyTemporaryAttributes
{
    var text = [self attributedStringWithString:@"one two" lineSpacing:0.0];

    [text addAttribute:@"CPLayoutManagerTestRule" value:YES range:CPMakeRange(4, 3)];

    var textView = [self textViewWithAttributedString:text layoutManagerClass:[_CPLayoutManagerTestRuleLayoutManager class]];

    [self assert:[@"two " + [[CPColor redColor] cssString]] equals:[self recoloredPartsOfTextView:textView]];
}

- (void)testTheTextViewIsDrawnAgainWhenATemporaryAttributeChanges
{
    var textView = [self textViewWithFourLines],
        name = CPUnderlineStyleAttributeName,
        range = CPMakeRange(8, 5),
        changes = [
            function() { [layoutManager setTemporaryAttributes:@{name: CPUnderlineStyleSingle} forCharacterRange:range]; },
            function() { [layoutManager addTemporaryAttributes:@{name: CPUnderlineStyleDouble} forCharacterRange:range]; },
            function() { [layoutManager addTemporaryAttribute:name value:CPUnderlineStyleThick forCharacterRange:range]; },
            function() { [layoutManager removeTemporaryAttribute:name forCharacterRange:range]; }],
        origin = [textView textContainerOrigin],
        lineRect = CGRectOffset([layoutManager lineFragmentRectForGlyphAtIndex:8 effectiveRange:nil], origin.x, origin.y);

    for (var i = 0; i < changes.length; i++)
    {
        textView._dirtyRect = nil;
        changes[i]();

        [self assertTrue:[textView needsDisplay] && CGRectContainsRect(textView._dirtyRect, lineRect) message:@"change " + i];
    }
}

// MARK: - The delegate

/*
    Gives the layout manager a delegate that keeps what it is told, and returns it.
*/
- (_CPLayoutManagerTestDelegate)delegateOfTheLayoutManager
{
    var delegate = [[_CPLayoutManagerTestDelegate alloc] init];

    [layoutManager setDelegate:delegate];

    return delegate;
}

/*
    Asserts what the delegate has been told since the last time.
*/
- (void)assertDelegate:(_CPLayoutManagerTestDelegate)aDelegate wasTold:(CPArray)someMessages message:(CPString)aMessage
{
    [self assert:someMessages equals:[aDelegate messages] message:aMessage];
    [aDelegate setMessages:[]];
}

/*
    The lines are in the first text container. The layout becomes invalid only once, until it is complete again.
*/
- (void)testTheDelegateIsToldWhenTheLayoutIsInvalidAndWhenItIsComplete
{
    [self layOutFourLines];

    var delegate = [self delegateOfTheLayoutManager];

    [self assert:delegate same:[layoutManager delegate]];
    [self assertDelegate:delegate wasTold:[] message:@"a new delegate"];

    [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"x"];
    [self assertDelegate:delegate wasTold:[@"invalid", @"complete 0 at end"] message:@"a change of the text"];

    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(5, 1) actualCharacterRange:nil];
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(0, 1) actualCharacterRange:nil];
    [self assertDelegate:delegate wasTold:[@"invalid"] message:@"two invalidations"];

    [layoutManager ensureLayoutForTextContainer:firstContainer];
    [layoutManager ensureLayoutForTextContainer:firstContainer];
    [self assertDelegate:delegate wasTold:[@"complete 0 at end"] message:@"the layout on demand"];

    [layoutManager setDelegate:nil];
    [textStorage replaceCharactersInRange:CPMakeRange(0, 1) withString:@""];
    [self assertDelegate:delegate wasTold:[] message:@"no delegate any more"];
}

/*
    With lines that are 24 points high, the first text container holds three, and the second has room for the others.
    The last change is on the last line, so the text in the first one is not laid out again.
*/
- (void)testTheDelegateIsToldOfEachTextContainerThatIsLaidOut
{
    [self layOutFourLines];
    [secondContainer setSize:CGSizeMake(300.0, 500.0)];
    [textStorage appendAttributedString:[[CPAttributedString alloc] initWithString:@"\nfive\nsix" attributes:@{CPFontAttributeName: font}]];

    var delegate = [self delegateOfTheLayoutManager];

    [self makeTheLinesTaller];
    [layoutManager ensureLayoutForTextContainer:firstContainer];
    [self assertDelegate:delegate wasTold:[@"invalid", @"complete 0", @"complete 1 at end"] message:@"all of the text"];

    [textStorage replaceCharactersInRange:CPMakeRange(25, 0) withString:@"x"];
    [self assertDelegate:delegate wasTold:[@"invalid", @"complete 1 at end"] message:@"the end of the text"];
}

/*
    An empty text is complete too. An application that adds text containers for pages then takes the others away.
*/
- (void)testTheDelegateIsToldOfAnEmptyText
{
    [self layOutFourLines];

    var delegate = [self delegateOfTheLayoutManager];

    [textStorage deleteCharactersInRange:CPMakeRange(0, 18)];
    [self assertDelegate:delegate wasTold:[@"invalid", @"complete 0 at end"] message:@"the text is deleted"];

    [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"a"];
    [self assertDelegate:delegate wasTold:[@"invalid", @"complete 0 at end"] message:@"the first letter"];
}

/*
    The message comes before the text is laid out for the new size. A change of the padding leaves the size as it is.
*/
- (void)testTheDelegateIsToldOfTheFormerSizeOfATextContainer
{
    [self layOutFourLines];

    var delegate = [self delegateOfTheLayoutManager];

    [firstContainer setSize:CGSizeMake(200.0, 30.0)];
    [self assertDelegate:delegate wasTold:[@"geometry 0 {300, 50}", @"invalid", @"complete 0", @"complete 1 at end"] message:@"the size"];

    [firstContainer setLineFragmentPadding:0.0];
    [self assertDelegate:delegate wasTold:[@"geometry 0 {200, 30}", @"invalid", @"complete 0", @"complete 1 at end"] message:@"the padding"];

    [secondContainer setSize:CGSizeMake(100.0, 100.0)];
    [self assertDelegate:delegate wasTold:[@"geometry 1 {300, 50}", @"invalid", @"complete 0", @"complete 1 at end"] message:@"the other text container"];
}

/*
    Another text, and a text container less.
*/
- (void)testTheDelegateIsToldWhenTheTextObjectsChange
{
    [self layOutFourLines];

    var delegate = [self delegateOfTheLayoutManager];

    [layoutManager removeTextContainerAtIndex:1];
    [self assertDelegate:delegate wasTold:[@"invalid", @"complete 0 at end"] message:@"the text container"];

    [layoutManager replaceTextStorage:[[CPTextStorage alloc] initWithString:@"one"]];
    [self assertDelegate:delegate wasTold:[@"invalid", @"complete 0 at end"] message:@"the text storage"];
}

/*
    Two lines are the maximum, and there are four. The rest is in no text container. The layout is then not complete,
    so it cannot become invalid.
*/
- (void)testTheDelegateIsToldOfTextThatFitsInNoTextContainer
{
    [self layOutFourLines];
    [layoutManager removeTextContainerAtIndex:1];

    var delegate = [self delegateOfTheLayoutManager];

    [firstContainer setMaximumNumberOfLines:2];
    [self assertDelegate:delegate wasTold:[@"geometry 0 {300, 50}", @"invalid", @"complete 0", @"complete none at end"] message:@"the maximum"];

    [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"x"];
    [self assertDelegate:delegate wasTold:[@"complete 0", @"complete none at end"] message:@"a change of the text"];
}

/*
    This is how an application makes pages. The new text container lays the text out again, and the delegate is told of
    that layout. What was left to say about the former one is out of date.
*/
- (void)testTheDelegateCanAddATextContainer
{
    [self layOutFourLines];
    [layoutManager removeTextContainerAtIndex:1];
    [secondContainer setMaximumNumberOfLines:2];

    var delegate = [self delegateOfTheLayoutManager];

    [delegate setChangeOnCompletion:function(aTextContainer, isAtEnd)
    {
        if (!isAtEnd && aTextContainer === [[layoutManager textContainers] lastObject])
            [layoutManager addTextContainer:secondContainer];
    }];

    [firstContainer setMaximumNumberOfLines:2];

    [self assertDelegate:delegate
                 wasTold:[@"geometry 0 {300, 50}", @"invalid", @"complete 0", @"complete 0", @"complete 1 at end"]
                 message:@"the maximum"];
    [self assert:@"{8, 10}" equals:CPStringFromRange([layoutManager glyphRangeForTextContainer:secondContainer])];
}

/*
    All of the text is in the first text container.
*/
- (void)testTheDelegateCanRemoveATextContainer
{
    [self layOutFourLines];

    var delegate = [self delegateOfTheLayoutManager];

    [delegate setChangeOnCompletion:function(aTextContainer, isAtEnd)
    {
        if (isAtEnd && aTextContainer !== [[layoutManager textContainers] lastObject])
            [layoutManager removeTextContainerAtIndex:1];
    }];

    [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"x"];

    [self assertDelegate:delegate wasTold:[@"invalid", @"complete 0 at end", @"invalid", @"complete 0 at end"] message:@"a change of the text"];
    [self assert:1 equals:[[layoutManager textContainers] count]];
    [self assert:@"{0, 19}" equals:CPStringFromRange([layoutManager glyphRangeForTextContainer:firstContainer])];
}

/*
    After an exception there are no lines, so the layout is not complete.
*/
- (void)testTheDelegateIsNotToldOfALayoutThatFails
{
    var typesetter = [[_CPLayoutManagerTestTypesetter alloc] init];

    [self layOutFourLines];
    [layoutManager setTypesetter:typesetter];
    [typesetter setFails:YES];

    var delegate = [self delegateOfTheLayoutManager];

    [self assertThrows:function() { [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"x"]; }];
    [self assertDelegate:delegate wasTold:[@"invalid"] message:@"the exception"];

    [typesetter setFails:NO];
    [textStorage replaceCharactersInRange:CPMakeRange(0, 1) withString:@""];
    [self assertDelegate:delegate wasTold:[@"complete 0 at end"] message:@"the next change"];
}

/*
    All methods of the delegate are optional.
*/
- (void)testADelegateMayHaveNoneOfTheMethods
{
    var textView = [self textViewWithAttributedString:[self attributedStringWithString:@"one two" lineSpacing:0.0]
                                   layoutManagerClass:[CPLayoutManager class]];

    [layoutManager setDelegate:[[CPObject alloc] init]];

    [layoutManager addTemporaryAttribute:CPForegroundColorAttributeName value:[CPColor redColor] forCharacterRange:CPMakeRange(4, 3)];
    [firstContainer setSize:CGSizeMake(200.0, 100.0)];
    [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"a"];

    [self assert:[@"two " + [[CPColor redColor] cssString]] equals:[self recoloredPartsOfTextView:textView]];
}

/*
    The delegate gets the temporary attributes and their range. What it returns is drawn, and nothing if it returns nil.
    The attributes themselves stay as they are.
*/
- (void)testTheDelegateDecidesAboutTheTemporaryAttributes
{
    var textView = [self textViewWithAttributedString:[self attributedStringWithString:@"one two" lineSpacing:0.0]
                                   layoutManagerClass:[CPLayoutManager class]],
        delegate = [[_CPLayoutManagerTestAttributesDelegate alloc] init],
        red = [[CPColor redColor] cssString],
        blue = [[CPColor blueColor] cssString],
        requests = [];

    [layoutManager setDelegate:delegate];
    [layoutManager addTemporaryAttribute:CPForegroundColorAttributeName value:[CPColor redColor] forCharacterRange:CPMakeRange(4, 3)];

    [delegate setAnswer:function(attributes, isOnScreen, anIndex, aRange)
    {
        requests.push([[attributes count], isOnScreen, anIndex, CPStringFromRange(aRange)]);

        return attributes;
    }];
    [self assert:[@"two " + red] equals:[self recoloredPartsOfTextView:textView]];
    [self assertTrue:requests.some(function(aRequest) { return [aRequest isEqual:[0, YES, 0, @"{0, 4}"]]; }) message:@"without attributes"];
    [self assertTrue:requests.some(function(aRequest) { return [aRequest isEqual:[1, YES, 4, @"{4, 3}"]]; }) message:@"with an attribute"];

    [delegate setAnswer:function() { return nil; }];
    [self assert:[] equals:[self recoloredPartsOfTextView:textView]];
    [self assert:@"----xxx" equals:[self charactersWithTemporaryAttribute:CPForegroundColorAttributeName]];

    // The delegate gives the first two letters another color.
    [delegate setAnswer:function(attributes, isOnScreen, anIndex, aRange)
    {
        aRange.location = anIndex < 2 ? 0 : 2;
        aRange.length = anIndex < 2 ? 2 : 5;

        return anIndex < 2 ? @{CPForegroundColorAttributeName: [CPColor blueColor]} : nil;
    }];
    [self assert:[@"on " + blue] equals:[self recoloredPartsOfTextView:textView]];
}

/*
    The delegate answers with an empty range. The text is drawn character by character then.
*/
- (void)testARangeWithoutTheCharacterDoesNotStopTheDrawing
{
    var textView = [self textViewWithAttributedString:[self attributedStringWithString:@"one" lineSpacing:0.0]
                                   layoutManagerClass:[CPLayoutManager class]],
        delegate = [[_CPLayoutManagerTestAttributesDelegate alloc] init],
        red = [[CPColor redColor] cssString];

    [layoutManager setDelegate:delegate];
    [delegate setAnswer:function(attributes, isOnScreen, anIndex, aRange)
    {
        aRange.location = 0;
        aRange.length = 0;

        return @{CPForegroundColorAttributeName: [CPColor redColor]};
    }];

    [self assert:[@"o " + red, @"n " + red, @"e " + red] equals:[self recoloredPartsOfTextView:textView]];
}

// MARK: - Drawing in a graphics context

/*
    Returns a graphics port that notes what is drawn into it: the texts with the point where their baseline begins,
    the font, the color and the shadow of each text, the rectangles that are filled, the images, and the rectangles
    that the drawing is clipped to. Without a browser there is no canvas, so it is a plain object.
*/
- (JSObject)graphicsPortThatNotesItsDrawing
{
    var graphicsPort = {path: NULL, gState: CGGStateCreate(), gStateStack: [], texts: [], textStyles: [], fills: [], images: [], clips: []};

    graphicsPort.fillText = function(aText, x, y)
    {
        var state = graphicsPort.gState,
            color = state.shadowColor;

        graphicsPort.texts.push(aText + @" " + CPStringFromPoint(CGPointMake(x, y)));
        graphicsPort.textStyles.push({
            font: graphicsPort.font,
            baseline: graphicsPort.textBaseline,
            color: state.fillStyle,
            shadow: color ? [[color cssString], state.shadowOffset.width, state.shadowOffset.height, state.shadowBlur] : nil
        });
    };

    return graphicsPort;
}

/*
    Draws with a function in a graphics context, as a view does in -drawRect:. The functions that need a canvas are
    replaced as long as it draws.
*/
- (void)drawInGraphicsContext:(CPGraphicsContext)aContext with:(Function)aFunction
{
    var names = ["CGContextFillRects", "CGContextClipToRect", "CGContextDrawImage"],
        formerFunctions = names.map(function(aName) { return global[aName]; });

    global.CGContextFillRects = function(aPort, rects, count)
    {
        for (var i = 0; i < count; i++)
            aPort.fills.push({rect: CPStringFromRect(rects[i]), color: aPort.gState.fillStyle});
    };

    global.CGContextClipToRect = function(aPort, aRect)
    {
        aPort.clips.push(aRect);
    };

    global.CGContextDrawImage = function(aPort, aRect, anImage)
    {
        aPort.images.push({rect: CPStringFromRect(aRect), image: anImage});
    };

    [CPGraphicsContext setCurrentContext:aContext];

    try
    {
        aFunction();
    }
    finally
    {
        [CPGraphicsContext setCurrentContext:nil];
        names.forEach(function(aName, anIndex) { global[aName] = formerFunctions[anIndex]; });
    }
}

/*
    Draws glyphs into a new graphics port, which is not that of a text view, and returns the port.
*/
- (JSObject)graphicsPortAfterDrawingGlyphRange:(CPRange)aRange atPoint:(CGPoint)aPoint
{
    var graphicsPort = [self graphicsPortThatNotesItsDrawing];

    [self drawInGraphicsContext:[CPGraphicsContext graphicsContextWithGraphicsPort:graphicsPort flipped:YES] with:function()
    {
        [layoutManager drawGlyphsForGlyphRange:aRange atPoint:aPoint];
    }];

    return graphicsPort;
}

/*
    The first letter begins at 5 points. The baseline is 8 points down in each line, which is 12 points high. Afterwards
    the graphics port is in its former state again.
*/
- (void)testTextIsDrawnWithoutATextView
{
    [self layOutAttributedString:[self attributedStringWithString:@"abc\nde" lineSpacing:0.0]];

    var graphicsPort = [self graphicsPortAfterDrawingGlyphRange:CPMakeRange(0, 6) atPoint:CGPointMake(2.0, 3.0)],
        style = graphicsPort.textStyles[0];

    [self assert:[@"abc {7, 11}", @"de {7, 23}"] equals:graphicsPort.texts];
    [self assert:[[font cssString], @"alphabetic", [[CPColor blackColor] cssString]] equals:[style.font, style.baseline, style.color]];
    [self assertNull:style.shadow];

    [self assert:0 equals:graphicsPort.clips.length];
    [self assert:0 equals:graphicsPort.gStateStack.length];
    [self assert:CGGStateCreate().fillStyle equals:graphicsPort.gState.fillStyle];
}

/*
    Without a text view there is no selection, only the background color of the text. The point is the origin of the
    text container.
*/
- (void)testABackgroundIsDrawnWithoutATextView
{
    var text = [self attributedStringWithString:@"abc\ndef" lineSpacing:0.0],
        graphicsPort = [self graphicsPortThatNotesItsDrawing];

    [text addAttribute:CPBackgroundColorAttributeName value:[CPColor greenColor] range:CPMakeRange(1, 5)];
    [self layOutAttributedString:text];

    [self drawInGraphicsContext:[CPGraphicsContext graphicsContextWithGraphicsPort:graphicsPort flipped:YES] with:function()
    {
        [layoutManager drawBackgroundForGlyphRange:CPMakeRange(0, 7) atPoint:CGPointMake(2.0, 3.0)];
    }];

    [self assert:[CPStringFromRect(CGRectMake(17.0, 3.0, 20.0, 12.0)), CPStringFromRect(CGRectMake(7.0, 15.0, 20.0, 12.0))]
          equals:graphicsPort.fills.map(function(aFill) { return aFill.rect; })];
    [self assert:[[CPColor greenColor] cssString] equals:graphicsPort.fills[0].color];
}

- (void)testOnlyTheRequestedGlyphsAreDrawn
{
    [self layOutAttributedString:[self attributedStringWithString:@"abc\nde" lineSpacing:0.0]];

    [self assert:[@"bc {15, 8}", @"d {5, 20}"]
          equals:[self graphicsPortAfterDrawingGlyphRange:CPMakeRange(1, 4) atPoint:CGPointMakeZero()].texts];
}

- (void)testTextIsDrawnWithItsTemporaryColor
{
    var black = [[CPColor blackColor] cssString],
        red = [[CPColor redColor] cssString];

    [self layOutThreeWordsWithATemporaryColor];

    var graphicsPort = [self graphicsPortAfterDrawingGlyphRange:CPMakeRange(0, 11) atPoint:CGPointMakeZero()];

    [self assert:[@"one  {5, 8}", @"two {45, 8}", @" six {75, 8}"] equals:graphicsPort.texts];
    [self assert:[black, red, black] equals:graphicsPort.textStyles.map(function(aStyle) { return aStyle.color; })];
}

/*
    The raised letter makes the line higher, so the baseline of the others is 11 points down.
*/
- (void)testARaisedLetterIsDrawnHigher
{
    var text = [self attributedStringWithString:@"abc" lineSpacing:0.0];

    [text addAttribute:CPBaselineOffsetAttributeName value:3.0 range:CPMakeRange(1, 1)];
    [self layOutAttributedString:text];

    [self assert:[@"a {5, 11}", @"b {15, 8}", @"c {25, 11}"]
          equals:[self graphicsPortAfterDrawingGlyphRange:CPMakeRange(0, 3) atPoint:CGPointMakeZero()].texts];
}

- (void)testTheTextAfterATabIsDrawnAtTheTabStop
{
    [self layOutAttributedString:[self attributedStringWithString:@"a\tb" lineSpacing:0.0]];

    [self assert:[@"a {5, 8}", @"b " + CPStringFromPoint([layoutManager locationForGlyphAtIndex:2])]
          equals:[self graphicsPortAfterDrawingGlyphRange:CPMakeRange(0, 3) atPoint:CGPointMakeZero()].texts];
}

/*
    There is room for 290 points. The first line has two words and a space inside, which take 210. The space gets the
    other 80 points.
*/
- (void)testTheWordsOfAJustifiedLineAreDrawnAtTheirPlaces
{
    var text = [self attributedStringWithString:@"aaaaaaaaaa bbbbbbbbbb cccccccccc" lineSpacing:0.0],
        style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setAlignment:CPJustifiedTextAlignment];
    [text addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 32)];
    [self layOutAttributedString:text];

    [self assert:[@"aaaaaaaaaa {5, 8}", @"bbbbbbbbbb {195, 8}", @"cccccccccc {5, 20}"]
          equals:[self graphicsPortAfterDrawingGlyphRange:CPMakeRange(0, 32) atPoint:CGPointMakeZero()].texts];
}

/*
    With a kerning, or without ligatures, each letter is drawn at its own place. A letter stays together with its
    accent. The letters are 10 points wide, and the accent counts as one here. The kerning adds 3 points to each.
*/
- (void)testTextWithItsOwnKerningIsDrawnLetterByLetter
{
    var attributes = [@{CPKernAttributeName: 3.0}, @{CPLigatureAttributeName: 0}, @{CPLigatureAttributeName: 2}],
        expectedTexts = [[@"a {5, 8}", @"e\u0301 {18, 8}", @"b {44, 8}"],
                         [@"a {5, 8}", @"e\u0301 {15, 8}", @"b {35, 8}"],
                         [@"ae\u0301b {5, 8}"]];

    for (var i = 0; i < attributes.length; i++)
    {
        var text = [self attributedStringWithString:@"ae\u0301b" lineSpacing:0.0];

        [text addAttributes:attributes[i] range:CPMakeRange(0, 4)];
        [self layOutAttributedString:text];

        [self assert:expectedTexts[i]
              equals:[self graphicsPortAfterDrawingGlyphRange:CPMakeRange(0, 4) atPoint:CGPointMakeZero()].texts
             message:@"attributes " + i];
    }
}

/*
    The scale of a canvas does not change a shadow. On a screen with two pixels for a point, the shadow would be half
    as large as the text needs it.
*/
- (void)testTextIsDrawnWithItsShadowAtTheScaleOfTheScreen
{
    var text = [self attributedStringWithString:@"abc" lineSpacing:0.0],
        red = [CPColor redColor],
        scales = [undefined, 1.0, 2.0],
        expectedSizes = [[1.0, 2.5, 3.0], [1.0, 2.5, 3.0], [2.0, 5.0, 6.0]];

    [text addAttribute:CPShadowAttributeName
                 value:[CPShadow shadowWithOffset:CGSizeMake(1.0, 2.5) blurRadius:3.0 color:red]
                 range:CPMakeRange(0, 3)];
    [self layOutAttributedString:text];

    for (var i = 0; i < scales.length; i++)
    {
        var graphicsPort = [self graphicsPortThatNotesItsDrawing];

        graphicsPort._baseScale = scales[i];

        [self drawInGraphicsContext:[CPGraphicsContext graphicsContextWithGraphicsPort:graphicsPort flipped:YES] with:function()
        {
            [layoutManager drawGlyphsForGlyphRange:CPMakeRange(0, 3) atPoint:CGPointMakeZero()];
        }];

        [self assert:[[red cssString]].concat(expectedSizes[i]) equals:graphicsPort.textStyles[0].shadow message:@"scale " + scales[i]];
    }
}

/*
    The line has 35 letters, and there is room for 29. The margin is at 295 points. Parts of a letter can stand outside
    of the line at the other sides. The underline is cut off where the letters are.
*/
- (void)testALineThatIsTooLongIsDrawnUpToTheMargin
{
    var line = new Array(36).join("a"),
        modes = [CPLineBreakByTruncatingTail, CPLineBreakByClipping],
        expectedTexts = [[new Array(29).join("a") + @" {5, 8}", @"\u2026 {285, 8}"], [line + @" {5, 8}"]],
        clips;

    for (var i = 0; i < modes.length; i++)
    {
        var text = [self attributedStringWithString:line lineSpacing:0.0],
            style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

        [style setLineBreakMode:modes[i]];
        [text addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 35)];
        [text addAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleSingle range:CPMakeRange(0, 35)];
        [self layOutAttributedString:text];

        var graphicsPort = [self graphicsPortAfterDrawingGlyphRange:CPMakeRange(0, 35) atPoint:CGPointMakeZero()];

        [self assert:expectedTexts[i] equals:graphicsPort.texts];
        [self assert:2 * i equals:graphicsPort.clips.length message:@"clips of the letters and the underline, mode " + i];

        clips = graphicsPort.clips;
    }

    [self assert:CPStringFromRect(clips[0]) equals:CPStringFromRect(clips[1])];
    [self assert:295.0 equals:CGRectGetMaxX(clips[0])];
    [self assertTrue:CGRectGetMinX(clips[0]) < 5.0 && CGRectGetMinY(clips[0]) < 0.0 && CGRectGetMaxY(clips[0]) > 12.0];
}

/*
    The line has 35 letters, and an ellipsis stands for the 7 from "o" to "u". The temporary color begins at "q". The
    ellipsis has the color of the "o", and the letters after it have their own. The drawing can also begin at a missing
    letter.
*/
- (void)testTheTextAfterAnEllipsisIsDrawnInItsOwnColor
{
    var text = [self attributedStringWithString:@"abcdefghijklmnopqrstuvwxyzabcdefghi" lineSpacing:0.0],
        style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        black = [[CPColor blackColor] cssString],
        red = [[CPColor redColor] cssString];

    [style setLineBreakMode:CPLineBreakByTruncatingMiddle];
    [text addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 35)];
    [self layOutAttributedString:text];
    [layoutManager addTemporaryAttribute:CPForegroundColorAttributeName value:[CPColor redColor] forCharacterRange:CPMakeRange(16, 10)];

    var graphicsPort = [self graphicsPortAfterDrawingGlyphRange:CPMakeRange(0, 35) atPoint:CGPointMakeZero()];

    [self assert:[@"abcdefghijklmn {5, 8}", @"\u2026 {145, 8}", @"vwxyz {155, 8}", @"abcdefghi {205, 8}"] equals:graphicsPort.texts];
    [self assert:[black, black, red, black] equals:graphicsPort.textStyles.map(function(aStyle) { return aStyle.color; })];

    [self assert:[] equals:[self graphicsPortAfterDrawingGlyphRange:CPMakeRange(16, 4) atPoint:CGPointMakeZero()].texts];
    [self assert:[@"vwxyz {155, 8}"]
          equals:[self graphicsPortAfterDrawingGlyphRange:CPMakeRange(16, 10) atPoint:CGPointMakeZero()].texts];
}

/*
    The text is 30 points wide. An underline begins 1 point below the baseline, which is 8 points down. The last dash
    is cut off where the text ends.
*/
- (void)testUnderlinesAreDrawnInTheGraphicsContext
{
    var styles = [CPUnderlineStyleSingle,
                  CPUnderlineStyleThick,
                  CPUnderlineStyleDouble,
                  CPUnderlineStyleSingle | CPUnderlineStylePatternDash,
                  CPUnderlineStyleSingle | CPUnderlineStylePatternDashDot],
        expectedRects = [[[5.0, 9.0, 30.0, 1.0]],
                         [[5.0, 9.0, 30.0, 2.0]],
                         [[5.0, 9.0, 30.0, 1.0], [5.0, 11.0, 30.0, 1.0]],
                         [[5.0, 9.0, 3.0, 1.0], [11.0, 9.0, 3.0, 1.0], [17.0, 9.0, 3.0, 1.0], [23.0, 9.0, 3.0, 1.0], [29.0, 9.0, 3.0, 1.0]],
                         [[5.0, 9.0, 4.0, 1.0], [11.0, 9.0, 1.0, 1.0], [14.0, 9.0, 4.0, 1.0], [20.0, 9.0, 1.0, 1.0], [23.0, 9.0, 4.0, 1.0],
                          [29.0, 9.0, 1.0, 1.0], [32.0, 9.0, 3.0, 1.0]]];

    for (var i = 0; i < styles.length; i++)
    {
        var text = [self attributedStringWithString:@"abc" lineSpacing:0.0];

        [text addAttribute:CPUnderlineStyleAttributeName value:styles[i] range:CPMakeRange(0, 3)];
        [self layOutAttributedString:text];

        var fills = [self graphicsPortAfterDrawingGlyphRange:CPMakeRange(0, 3) atPoint:CGPointMakeZero()].fills;

        [self assert:expectedRects[i].map(function(aRect) { return CPStringFromRect(CGRectMake(aRect[0], aRect[1], aRect[2], aRect[3])); })
              equals:fills.map(function(aFill) { return aFill.rect; })
             message:@"style " + i];
    }
}

/*
    The strikethrough begins 5 points down, see -testAStrikethroughThatCSSDoesNotHaveIsDrawnThroughTheLetters. It has
    the color of the text, and the underline has a color of its own.
*/
- (void)testALineIsDrawnInItsOwnColorOrInThatOfTheText
{
    var text = [self attributedStringWithString:@"abc" lineSpacing:0.0];

    [text addAttributes:@{
            CPForegroundColorAttributeName: [CPColor greenColor],
            CPUnderlineStyleAttributeName: CPUnderlineStyleSingle,
            CPUnderlineColorAttributeName: [CPColor redColor],
            CPStrikethroughStyleAttributeName: CPUnderlineStyleSingle
        } range:CPMakeRange(0, 3)];
    [self layOutAttributedString:text];

    var fills = [self graphicsPortAfterDrawingGlyphRange:CPMakeRange(0, 3) atPoint:CGPointMake(2.0, 3.0)].fills;

    [self assert:[CPStringFromRect(CGRectMake(7.0, 12.0, 30.0, 1.0)), CPStringFromRect(CGRectMake(7.0, 8.0, 30.0, 1.0))]
          equals:fills.map(function(aFill) { return aFill.rect; })];
    [self assert:[[[CPColor redColor] cssString], [[CPColor greenColor] cssString]]
          equals:fills.map(function(aFill) { return aFill.color; })];
}

/*
    The images are 20 points wide and 30 points high, and stand on the baseline. Only the first one has loaded. The
    third attachment is a view, which cannot be drawn into a graphics context.
*/
- (void)testAnImageInTheTextIsDrawn
{
    var text = [self attributedStringWithString:@"a" lineSpacing:0.0],
        statuses = [CPImageLoadStatusCompleted, CPImageLoadStatusLoading],
        images = [];

    for (var i = 0; i < statuses.length; i++)
    {
        var attachment = [[CPTextAttachment alloc] initWithData:nil ofType:@"image/png"];

        images[i] = [[CPImage alloc] initWithContentsOfFile:@"image" + i + @".png" size:CGSizeMake(20.0, 30.0)];
        images[i]._loadStatus = statuses[i];
        [attachment setBounds:CGRectMake(0.0, 0.0, 20.0, 30.0)];
        [attachment setImage:images[i]];
        [text appendAttributedString:[CPTextStorage attributedStringWithAttachment:attachment]];
    }

    [text appendAttributedString:[CPTextStorage attributedStringWithAttachment:[[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 10.0)]]];
    [text appendAttributedString:[self attributedStringWithString:@"b" lineSpacing:0.0]];
    [text addAttribute:CPFontAttributeName value:font range:CPMakeRange(0, 5)];
    [self layOutAttributedString:text];

    var graphicsPort = [self graphicsPortAfterDrawingGlyphRange:CPMakeRange(0, 5) atPoint:CGPointMakeZero()];

    [self assert:1 equals:graphicsPort.images.length];
    [self assert:images[0] same:graphicsPort.images[0].image];
    [self assert:CPStringFromRect(CGRectMake(15.0, 0.0, 20.0, 30.0)) equals:graphicsPort.images[0].rect];
    [self assert:[@"a {5, 30}", @"b {65, 30}"] equals:graphicsPort.texts];
}

/*
    The second line begins at 12 points, with 5 points of space before its paragraph. The baseline is 8 points below
    that space. The underline begins 1 point below the baseline. The image is 6 points high and stands on the baseline.
*/
- (void)testTheTextOfAParagraphIsDrawnBelowTheSpaceBeforeIt
{
    var text = [self attributedStringWithString:@"a\nb" lineSpacing:0.0],
        style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        attachment = [[CPTextAttachment alloc] initWithData:nil ofType:@"image/png"],
        image = [[CPImage alloc] initWithContentsOfFile:@"image.png" size:CGSizeMake(20.0, 6.0)];

    image._loadStatus = CPImageLoadStatusCompleted;
    [attachment setBounds:CGRectMake(0.0, 0.0, 20.0, 6.0)];
    [attachment setImage:image];
    [style setParagraphSpacingBefore:5.0];

    [text appendAttributedString:[CPTextStorage attributedStringWithAttachment:attachment]];
    [text addAttribute:CPFontAttributeName value:font range:CPMakeRange(0, 4)];
    [text addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 4)];
    [text addAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleSingle range:CPMakeRange(2, 1)];
    [self layOutAttributedString:text];

    var graphicsPort = [self graphicsPortAfterDrawingGlyphRange:CPMakeRange(0, 4) atPoint:CGPointMakeZero()];

    [self assert:[@"a {5, 8}", @"b {5, 25}"] equals:graphicsPort.texts];
    [self assert:[CPStringFromRect(CGRectMake(5.0, 26.0, 10.0, 1.0))] equals:graphicsPort.fills.map(function(aFill) { return aFill.rect; })];
    [self assert:[CPStringFromRect(CGRectMake(15.0, 19.0, 20.0, 6.0))] equals:graphicsPort.images.map(function(anImage) { return anImage.rect; })];
}

/*
    A text view shows its text with elements, also if it has a graphics context. If another view draws the same text,
    the text is drawn in the context of that view, and the text view does not change.
*/
- (void)testAnotherViewCanDrawTheTextOfATextView
{
    var text = [self attributedStringWithString:@"one" lineSpacing:0.0];

    [text addAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleSingle range:CPMakeRange(0, 3)];

    var textView = [self textViewWithAttributedString:text layoutManagerClass:[CPLayoutManager class]],
        otherPort = [self graphicsPortAfterDrawingGlyphRange:CPMakeRange(0, 3) atPoint:CGPointMakeZero()],
        ownPort = [self graphicsPortThatNotesItsDrawing],
        run = layoutManager._lineFragments[0]._runs[0];

    [self assert:[@"one {5, 8}"] equals:otherPort.texts];
    [self assert:1 equals:otherPort.fills.length];
    [self assert:0 equals:[run decorations].length];

    textView._graphicsContext = [CPGraphicsContext graphicsContextWithGraphicsPort:ownPort flipped:YES];
    [self drawInGraphicsContext:textView._graphicsContext with:function() { [textView _drawTextInRect:[textView bounds]]; }];

    [self assert:0 equals:ownPort.texts.length];
    [self assert:0 equals:ownPort.fills.length];
    [self assert:1 equals:[run decorations].length];
}

/*
    A view in the text is shown as soon as there is a text view.
*/
- (void)testNothingIsDrawnWithoutATextViewAndAGraphicsContext
{
    var view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 10.0)];

    [self layOutFourLinesWithView:view];

    var allGlyphs = CPMakeRange(0, [layoutManager numberOfGlyphs]);

    [layoutManager drawGlyphsForGlyphRange:allGlyphs atPoint:CGPointMakeZero()];
    [self assertNull:[view superview]];

    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 100.0) textContainer:firstContainer];

    [layoutManager drawGlyphsForGlyphRange:allGlyphs atPoint:CGPointMakeZero()];
    [self assert:textView same:[view superview]];
}

// MARK: - The text view

/*
    Invalidated text is laid out before its text view is drawn, or earlier if something asks for it. Both
    times the text view becomes higher with its lines, each of which grows by 12 points.
*/
- (void)testTheTextViewFitsTextThatIsLaidOutOnDemand
{
    var textView = [self textViewWithFourLines],
        height = [textView frameSize].height;

    [textView layoutIfNeeded];
    [self assertFalse:[textView needsLayout]];

    [self makeTheLinesTaller];
    [self assert:height equals:[textView frameSize].height];
    [self assertTrue:[textView needsLayout]];

    [textView layoutIfNeeded];
    [self assert:height + 48.0 equals:[textView frameSize].height];

    textView = [self textViewWithFourLines];
    [self makeTheLinesTaller];
    [layoutManager ensureLayoutForTextContainer:firstContainer];
    [self assert:height + 48.0 equals:[textView frameSize].height];
}

/*
    The first text container has room for five lines, which are 12 points high. The lines after them go into the
    second one.
*/
- (void)testEveryTextViewFitsTheTextInItsTextContainerAfterAnEdit
{
    [self layOutFourLines];

    var frame = CGRectMake(0.0, 0.0, 300.0, 10.0),
        firstView = [[CPTextView alloc] initWithFrame:frame textContainer:firstContainer],
        secondView = [[CPTextView alloc] initWithFrame:frame textContainer:secondContainer],
        height;

    [textStorage replaceCharactersInRange:CPMakeRange([textStorage length], 0) withString:@"\nfive\nsix"];
    height = [secondView frameSize].height;
    [textStorage replaceCharactersInRange:CPMakeRange([textStorage length], 0) withString:@"\nseven"];

    [self assert:[60.0, height + 12.0] equals:[[firstView frameSize].height, [secondView frameSize].height]];
}

/*
    The two text views share one layout manager. After an invalidation, both are laid out before they are drawn. Both
    show the text of a new text storage.
*/
- (void)testEveryTextViewIsToldOfAnInvalidLayoutAndOfANewTextStorage
{
    [self layOutFourLines];

    var frame = CGRectMake(0.0, 0.0, 300.0, 50.0),
        firstView = [[CPTextView alloc] initWithFrame:frame textContainer:firstContainer],
        secondView = [[CPTextView alloc] initWithFrame:frame textContainer:secondContainer],
        newStorage = [[CPTextStorage alloc] initWithString:@"five" attributes:@{CPFontAttributeName: font}];

    [firstView layoutIfNeeded];
    [secondView layoutIfNeeded];
    [self assertFalse:[firstView needsLayout]];
    [self assertFalse:[secondView needsLayout]];

    [self makeTheLinesTaller];
    [self assertTrue:[firstView needsLayout]];
    [self assertTrue:[secondView needsLayout]];

    [layoutManager replaceTextStorage:newStorage];
    [self assert:newStorage same:[firstView textStorage]];
    [self assert:newStorage same:[secondView textStorage]];
}

/*
    The third text view has a layout manager of its own.
*/
- (void)testALayoutManagerOwnsTheFirstResponderIfItIsOneOfItsTextViews
{
    [self layOutFourLines];

    var frame = CGRectMake(0.0, 0.0, 300.0, 50.0),
        theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 300.0, 150.0) styleMask:CPTitledWindowMask],
        firstView = [[CPTextView alloc] initWithFrame:frame textContainer:firstContainer],
        secondView = [[CPTextView alloc] initWithFrame:frame textContainer:secondContainer],
        otherView = [[CPTextView alloc] initWithFrame:frame];

    [[theWindow contentView] setSubviews:[firstView, secondView, otherView]];
    [self assertFalse:[layoutManager layoutManagerOwnsFirstResponderInWindow:theWindow] message:@"the window"];

    [theWindow makeFirstResponder:firstView];
    [self assertTrue:[layoutManager layoutManagerOwnsFirstResponderInWindow:theWindow] message:@"the first text view"];

    [theWindow makeFirstResponder:secondView];
    [self assertTrue:[layoutManager layoutManagerOwnsFirstResponderInWindow:theWindow] message:@"the second text view"];

    [theWindow makeFirstResponder:otherView];
    [self assertFalse:[layoutManager layoutManagerOwnsFirstResponderInWindow:theWindow] message:@"another text view"];

    [theWindow makeFirstResponder:nil];
}

/*
    The longer line has three letters of 10 points. The line fragment padding of 5 points and the text container
    inset of 2 points are at both ends.
*/
- (void)testATextViewThatIsResizedHorizontallyIsAsWideAsItsText
{
    [self layOutAttributedString:[self attributedStringWithString:@"ab\ncde" lineSpacing:0.0]];

    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 10.0) textContainer:firstContainer];

    [textView setMaxSize:CGSizeMake(1e7, 1e7)];
    [textView setHorizontallyResizable:YES];
    [textView sizeToFit];

    [self assert:44.0 equals:[textView frameSize].width];
}

/*
    With a kerning of 0.25 points, three letters are 30.75 points wide. The size of a view is in whole points.
*/
- (void)testTheWidthOfATextViewIsRaisedToAWholePoint
{
    var text = [self attributedStringWithString:@"ab\ncde" lineSpacing:0.0];

    [text addAttribute:CPKernAttributeName value:0.25 range:CPMakeRange(0, 6)];
    [self layOutAttributedString:text];

    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 10.0) textContainer:firstContainer];

    [textView setMaxSize:CGSizeMake(1e7, 1e7)];
    [textView setHorizontallyResizable:YES];
    [textView sizeToFit];

    [self assert:45.0 equals:[textView frameSize].width];
}

/*
    The arrow keys need to know where the text that is laid out ends. All of the text counts, also while its
    layout is invalid.
*/
- (void)testTheInsertionPointMovesInInvalidatedText
{
    var textView = [self textViewWithFourLines];

    [textView setSelectedRange:CPMakeRange(0, 0)];
    [self makeTheLinesTaller];
    [textView moveDown:nil];

    [self assert:@"{4, 0}" equals:CPStringFromRange([textView selectedRange])];
}

@end
