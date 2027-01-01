/*
 *  CPTypesetterHooksTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2027-01-01.
 *  Copyright David Richardson 2027.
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
    Enables tests of the delegate's spacing methods, by recording their arguments
    and returning 1 point of line spacing, 2 points of space before a paragraph,
    and 4 points after it: the sum identifies which of them a line includes.
*/
@implementation _CPTypesetterHooksTestSpacingDelegate : CPObject <CPLayoutManagerDelegate>
{
    CPArray _messages @accessors(property=messages);
}

- (id)init
{
    if (self = [super init])
        _messages = [];

    return self;
}

- (float)layoutManager:(CPLayoutManager)aLayoutManager lineSpacingAfterGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect
{
    _messages.push(@"line " + glyphIndex + @" " + CPStringFromRect(rect));

    return 1.0;
}

- (float)layoutManager:(CPLayoutManager)aLayoutManager paragraphSpacingBeforeGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect
{
    _messages.push(@"before " + glyphIndex + @" " + CPStringFromRect(rect));

    return 2.0;
}

- (float)layoutManager:(CPLayoutManager)aLayoutManager paragraphSpacingAfterGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect
{
    _messages.push(@"after " + glyphIndex + @" " + CPStringFromRect(rect));

    return 4.0;
}

@end

/*
    Enables tests of the delegate's control character methods, by recording their
    arguments and assigning one action to every control character, and a width of
    30 points to those with the action Whitespace.
*/
@implementation _CPTypesetterHooksTestControlDelegate : CPObject <CPLayoutManagerDelegate>
{
    CPControlCharacterAction    _action             @accessors(property=action);
    CPControlCharacterAction    _proposedAction     @accessors(readonly, property=proposedAction);
    CPArray                     _lastArguments      @accessors(readonly, property=lastArguments);
}

- (CPControlCharacterAction)layoutManager:(CPLayoutManager)aLayoutManager shouldUseAction:(CPControlCharacterAction)anAction forControlCharacterAtIndex:(unsigned)charIndex
{
    _proposedAction = anAction;

    return _action;
}

- (CGRect)layoutManager:(CPLayoutManager)aLayoutManager boundingBoxForControlGlyphAtIndex:(unsigned)glyphIndex forTextContainer:(CPTextContainer)textContainer proposedLineFragment:(CGRect)proposedRect glyphPosition:(CGPoint)glyphPosition characterIndex:(unsigned)charIndex
{
    _lastArguments = [glyphIndex, [[aLayoutManager textContainers] indexOfObjectIdenticalTo:textContainer], CPStringFromRect(proposedRect), CPStringFromPoint(glyphPosition), charIndex];

    return CGRectMake(0.0, 0.0, 30.0, 50.0);
}

@end

/*
    Enables tests of the order in which the typesetter offers break opportunities,
    by recording each one and rejecting those at the given indexes.
*/
@implementation _CPTypesetterHooksTestBreakDelegate : CPObject <CPLayoutManagerDelegate>
{
    CPArray _rejectedIndexes    @accessors(property=rejectedIndexes);
    CPArray _requestedIndexes   @accessors(property=requestedIndexes);
}

- (BOOL)layoutManager:(CPLayoutManager)aLayoutManager shouldBreakLineByWordBeforeCharacterAtIndex:(unsigned)charIndex
{
    _requestedIndexes.push(charIndex);

    return _rejectedIndexes.indexOf(charIndex) === CPNotFound;
}

@end

/*
    Enables tests of accepted and rejected changes to a line's rectangles, by
    always changing them (30 points high, with the used rectangle 5 points lower
    and the baseline at 20), but returning the answer set by the test.
*/
@implementation _CPTypesetterHooksTestRectDelegate : CPObject <CPLayoutManagerDelegate>
{
    BOOL _acceptsChange @accessors(property=acceptsChange);
}

- (BOOL)layoutManager:(CPLayoutManager)aLayoutManager shouldSetLineFragmentRect:(CGRect)lineFragmentRect lineFragmentUsedRect:(CGRect)lineFragmentUsedRect baselineOffset:(FloatReference)baselineOffset inTextContainer:(CPTextContainer)textContainer forGlyphRange:(CPRange)glyphRange
{
    lineFragmentRect.size.height = 30.0;
    lineFragmentUsedRect.origin.y += 5.0;
    @deref(baselineOffset) = 20.0;

    return _acceptsChange;
}

@end

/*
    Enables tests of a subclass that includes the delegate's answer, by doubling
    the inherited line spacing.
*/
@implementation _CPTypesetterHooksTestDoublingTypesetter : CPSimpleTypesetter

- (float)lineSpacingAfterGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect
{
    return 2.0 * [super lineSpacingAfterGlyphAtIndex:glyphIndex withProposedLineFragmentRect:rect];
}

@end

/*
    Enables tests of what a subclass can observe during a layout, by recording the
    messages that place and store each line, and the paragraph's ranges, which are
    empty after the layout.
*/
@implementation _CPTypesetterHooksTestRecordingTypesetter : CPSimpleTypesetter
{
    CPArray _messages           @accessors(readonly, property=messages);
    CPArray _paragraphRanges    @accessors(readonly, property=paragraphRanges);
}

- (id)init
{
    if (self = [super init])
    {
        _messages = [];
        _paragraphRanges = [];
    }

    return self;
}

- (void)endParagraph
{
    _paragraphRanges.push([CPStringFromRange([self paragraphGlyphRange]), CPStringFromRange([self paragraphSeparatorGlyphRange])].join(" "));

    [super endParagraph];
}

- (void)getLineFragmentRect:(CGRect)lineFragmentRect usedRect:(CGRect)lineFragmentUsedRect forParagraphSeparatorGlyphRange:(CPRange)paragraphSeparatorGlyphRange atProposedOrigin:(CGPoint)lineOrigin
{
    _messages.push(@"blank " + CPStringFromRange(paragraphSeparatorGlyphRange) + @" " + CPStringFromPoint(lineOrigin));

    [super getLineFragmentRect:lineFragmentRect usedRect:lineFragmentUsedRect forParagraphSeparatorGlyphRange:paragraphSeparatorGlyphRange atProposedOrigin:lineOrigin];
}

- (void)willSetLineFragmentRect:(CGRect)lineRect forGlyphRange:(CPRange)glyphRange usedRect:(CGRect)usedRect baselineOffset:(FloatReference)baselineOffset
{
    _messages.push(@"willSet " + CPStringFromRange(glyphRange) + @" " + @deref(baselineOffset));

    [super willSetLineFragmentRect:lineRect forGlyphRange:glyphRange usedRect:usedRect baselineOffset:baselineOffset];
}

- (void)setLineFragmentRect:(CGRect)fragmentRect forGlyphRange:(CPRange)glyphRange usedRect:(CGRect)usedRect baselineOffset:(float)baselineOffset
{
    _messages.push(@"rect " + CPStringFromRange(glyphRange) + @" " + baselineOffset);

    [super setLineFragmentRect:fragmentRect forGlyphRange:glyphRange usedRect:usedRect baselineOffset:baselineOffset];
}

- (void)setLocation:(CGPoint)location withAdvancements:(CPArray)advancements forStartOfGlyphRange:(CPRange)glyphRange
{
    _messages.push(@"location " + CPStringFromPoint(location) + @" " + advancements.join(","));

    [super setLocation:location withAdvancements:advancements forStartOfGlyphRange:glyphRange];
}

- (void)setNotShownAttribute:(BOOL)flag forGlyphRange:(CPRange)glyphRange
{
    _messages.push(@"notShown " + CPStringFromRange(glyphRange));

    [super setNotShownAttribute:flag forGlyphRange:glyphRange];
}

@end

/*
    Enables tests of a subclass that changes the values of super, by making every
    blank line 30 points high, and every glyph twice as wide.
*/
@implementation _CPTypesetterHooksTestStretchingTypesetter : CPSimpleTypesetter

- (void)getLineFragmentRect:(CGRect)lineFragmentRect usedRect:(CGRect)lineFragmentUsedRect forParagraphSeparatorGlyphRange:(CPRange)paragraphSeparatorGlyphRange atProposedOrigin:(CGPoint)lineOrigin
{
    [super getLineFragmentRect:lineFragmentRect usedRect:lineFragmentUsedRect forParagraphSeparatorGlyphRange:paragraphSeparatorGlyphRange atProposedOrigin:lineOrigin];

    lineFragmentRect.size.height = 30.0;
    lineFragmentUsedRect.size.height = 30.0;
}

- (void)setLocation:(CGPoint)location withAdvancements:(CPArray)advancements forStartOfGlyphRange:(CPRange)glyphRange
{
    [super setLocation:location
          withAdvancements:advancements.map(function(aWidth) { return 2.0 * aWidth; })
      forStartOfGlyphRange:glyphRange];
}

@end

/*
    Makes expected positions calculable without a browser, by giving all characters
    a width of 10 points, and lines a height of 11 points with the baseline 8
    points below the top edge. The text container is 110 points wide with 5 points
    of line fragment padding: an unindented line starts at 5 points and holds 10
    characters.
*/
@implementation CPTypesetterHooksTest : OJTestCase
{
    CPFont          font;
    id              delegate;
    CPLayoutManager layoutManager;
    CPTextStorage   textStorage;
    CPTypesetter    typesetter;
    JSObject        measuringMethod;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    // Fonts are shared, so a unique name keeps these metrics from leaking into other tests.
    font = [CPFont fontWithName:@"CPTypesetterHooksTest" size:10.0];
    font._ascender = 8.0;
    font._descender = -2.0;
    font._lineHeight = 11.0;

    delegate = nil;
    typesetter = [[CPSimpleTypesetter alloc] init];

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

- (void)layOutString:(CPString)aString style:(CPParagraphStyle)aStyle
{
    var textContainer = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(110.0, 1e7)];

    [textContainer setLineFragmentPadding:5.0];

    layoutManager = [[CPLayoutManager alloc] init];
    [layoutManager setTypesetter:typesetter];
    [layoutManager setDelegate:delegate];
    [layoutManager addTextContainer:textContainer];

    textStorage = [[CPTextStorage alloc] initWithString:aString attributes:@{CPFontAttributeName: font, CPParagraphStyleAttributeName: aStyle}];
    [textStorage addLayoutManager:layoutManager];
}

- (void)layOutString:(CPString)aString
{
    [self layOutString:aString style:[CPParagraphStyle defaultParagraphStyle]];
}

/*
    Lets one assertion compare all lines, by describing each one by its range, and
    its line fragment rectangle's top and height.
*/
- (CPArray)descriptionsOfLines
{
    var range = CPMakeRange(0, 0),
        descriptions = [];

    for (var index = 0; index < [textStorage length]; index = CPMaxRange(range))
    {
        var rect = [layoutManager lineFragmentRectForGlyphAtIndex:index effectiveRange:range];

        descriptions.push([CPStringFromRange(range), CGRectGetMinY(rect), CGRectGetHeight(rect)].join(" "));
    }

    return descriptions;
}

- (CPArray)positionsOfCharacters
{
    var textContainer = [[layoutManager textContainers] firstObject],
        positions = [];

    for (var i = 0; i < [textStorage length]; i++)
        positions.push(CGRectGetMinX([layoutManager boundingRectForGlyphRange:CPMakeRange(i, 1) inTextContainer:textContainer]));

    return positions;
}

/*
    Shows where the first line is divided for the browser, by returning the string
    of each run, or nil for a run without text.
*/
- (CPArray)stringsOfRuns
{
    return layoutManager._lineFragments[0]._runs.map(function(aRun) { return [aRun string]; });
}

// MARK: Spacing

/*
    Verifies that the delegate's spacing replaces the paragraph style's, and that
    the delegate receives each line's rectangle without spacing. The text
    container's first line has no space before it, and the unterminated last line
    none after it.
*/
- (void)testTheDelegateDeterminesTheSpacing
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setLineSpacing:50.0];
    [style setParagraphSpacing:50.0];
    [style setParagraphSpacingBefore:50.0];

    delegate = [[_CPTypesetterHooksTestSpacingDelegate alloc] init];
    [self layOutString:@"a\nb" style:style];

    [self assert:[@"{0, 2} 0 16", @"{2, 1} 16 14"] equals:[self descriptionsOfLines]];
    [self assert:[@"line 1 " + CPStringFromRect(CGRectMake(0.0, 0.0, 110.0, 11.0)),
                  @"after 1 " + CPStringFromRect(CGRectMake(0.0, 0.0, 110.0, 11.0)),
                  @"line 2 " + CPStringFromRect(CGRectMake(0.0, 16.0, 110.0, 11.0)),
                  @"before 2 " + CPStringFromRect(CGRectMake(0.0, 16.0, 110.0, 11.0))]
          equals:[delegate messages]];
}

/*
    Verifies that the delegate determines the spacing of the extra line fragment,
    receiving the number of glyphs as its index.
*/
- (void)testTheDelegateDeterminesTheSpacingOfTheExtraLineFragment
{
    var expectedRect = CPStringFromRect(CGRectMake(0.0, 16.0, 110.0, 11.0));

    delegate = [[_CPTypesetterHooksTestSpacingDelegate alloc] init];
    [self layOutString:@"a\n"];

    [self assert:CPStringFromRect(CGRectMake(0.0, 16.0, 110.0, 14.0)) equals:CPStringFromRect([layoutManager extraLineFragmentRect])];
    [self assert:[@"line 2 " + expectedRect, @"before 2 " + expectedRect] equals:[delegate messages].slice(-2)];
}

/*
    Verifies that a subclass includes the delegate's answer by sending the message
    to super: twice the delegate's 1 point of line spacing makes a line 13 points high.
*/
- (void)testASubclassCanChangeTheAnswerOfTheDelegate
{
    delegate = [[_CPTypesetterHooksTestSpacingDelegate alloc] init];
    typesetter = [[_CPTypesetterHooksTestDoublingTypesetter alloc] init];
    [self layOutString:@"a"];

    [self assert:[@"{0, 1} 0 13"] equals:[self descriptionsOfLines]];
}

/*
    Verifies that setting or removing a delegate that determines the spacing lays
    out existing text again, since an edit alone would update only its paragraph.
*/
- (void)testANewDelegateChangesTheLinesOfExistingText
{
    [self layOutString:@"a\nb"];
    [self assert:[@"{0, 2} 0 11", @"{2, 1} 11 11"] equals:[self descriptionsOfLines]];

    [layoutManager setDelegate:[[_CPTypesetterHooksTestSpacingDelegate alloc] init]];
    [self assert:[@"{0, 2} 0 16", @"{2, 1} 16 14"] equals:[self descriptionsOfLines]];

    [layoutManager setDelegate:nil];
    [self assert:[@"{0, 2} 0 11", @"{2, 1} 11 11"] equals:[self descriptionsOfLines]];
}

// MARK: Control characters

/*
    Verifies that the delegate can turn a vertical tab (U+000B), which continues
    its paragraph on the next line, into a paragraph separator: the next line then
    has the first line's indent of 20 points instead of the head indent of 40.
*/
- (void)testTheDelegateDeterminesTheActionOfAControlCharacter
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setFirstLineHeadIndent:20.0];
    [style setHeadIndent:40.0];

    [self layOutString:@"a\u000Bb" style:style];
    [self assert:45.0 equals:[self positionsOfCharacters][2]];

    delegate = [[_CPTypesetterHooksTestControlDelegate alloc] init];
    [delegate setAction:CPControlCharacterActionParagraphBreak];

    [self layOutString:@"a\u000Bb" style:style];
    [self assert:25.0 equals:[self positionsOfCharacters][2]];
    [self assert:CPControlCharacterActionLineBreak equals:[delegate proposedAction]];
}

/*
    Verifies that the delegate determines the width of a control character with
    the action Whitespace, and that the text after it is a run of its own, which
    the browser draws at its position. The height of 50 points has no effect.
*/
- (void)testTheDelegateDeterminesTheWidthOfAControlCharacter
{
    delegate = [[_CPTypesetterHooksTestControlDelegate alloc] init];
    [delegate setAction:CPControlCharacterActionWhitespace];
    [self layOutString:@"a\u0001b"];

    [self assert:[5.0, 15.0, 45.0] equals:[self positionsOfCharacters]];
    [self assert:[@"a", nil, @"b"] equals:[self stringsOfRuns]];
    [self assert:[@"{0, 3} 0 11"] equals:[self descriptionsOfLines]];

    [self assert:[1, 0, CPStringFromRect(CGRectMake(0.0, 0.0, 110.0, 11.0)), CPStringFromPoint(CGPointMake(15.0, 8.0)), 1]
          equals:[delegate lastArguments]];
}

/*
    Verifies that a control character without a width of its own can act as a tab,
    which extends to the first default tab stop, 28 points from the margin.
*/
- (void)testAControlCharacterCanActAsATab
{
    delegate = [[_CPTypesetterHooksTestControlDelegate alloc] init];
    [delegate setAction:CPControlCharacterActionHorizontalTab];
    [self layOutString:@"a\u0001b"];

    [self assert:[5.0, 15.0, 33.0] equals:[self positionsOfCharacters]];
    [self assert:[@"a", nil, @"b"] equals:[self stringsOfRuns]];
}

// MARK: Line breaks

/*
    Verifies that the typesetter offers break opportunities from the last to the
    first, until the delegate accepts one, and otherwise ends the line after the
    last character that fits. Words begin at indexes 3, 6, and 9.
*/
- (void)testTheDelegateCanRejectALineBreak
{
    var rejectedIndexes = [[], [9], [3, 6, 9]],
        requestedIndexes = [[9], [9, 6], [9, 6, 3]],
        firstLines = [@"{0, 9} 0 11", @"{0, 6} 0 11", @"{0, 10} 0 11"];

    delegate = [[_CPTypesetterHooksTestBreakDelegate alloc] init];

    for (var i = 0; i < rejectedIndexes.length; i++)
    {
        [delegate setRejectedIndexes:rejectedIndexes[i]];
        [delegate setRequestedIndexes:[]];
        [self layOutString:@"aa bb cc dd"];

        [self assert:firstLines[i] equals:[self descriptionsOfLines][0]];
        [self assert:requestedIndexes[i] equals:[delegate requestedIndexes]];
    }
}

// MARK: Rectangles

/*
    Verifies that the delegate's rectangles and baseline offset replace those of
    the typesetter, also after an edit, and move the following lines.
*/
- (void)testTheDelegateCanChangeTheRectanglesOfALine
{
    delegate = [[_CPTypesetterHooksTestRectDelegate alloc] init];
    [delegate setAcceptsChange:YES];
    [self layOutString:@"a\nb\nc"];

    [self assert:[@"{0, 2} 0 30", @"{2, 2} 30 30", @"{4, 1} 60 30"] equals:[self descriptionsOfLines]];
    [self assert:CPStringFromPoint(CGPointMake(5.0, 20.0)) equals:CPStringFromPoint([layoutManager locationForGlyphAtIndex:2])];
    [self assert:35.0 equals:CGRectGetMinY([layoutManager lineFragmentUsedRectForGlyphAtIndex:2 effectiveRange:nil])];

    [textStorage replaceCharactersInRange:CPMakeRange(2, 1) withString:@"b\nb"];
    [self assert:[@"{0, 2} 0 30", @"{2, 2} 30 30", @"{4, 2} 60 30", @"{6, 1} 90 30"] equals:[self descriptionsOfLines]];
}

/*
    Verifies that a delegate that changes the rectangles but returns NO leaves the
    line unchanged.
*/
- (void)testARejectedChangeOfTheRectanglesHasNoEffect
{
    delegate = [[_CPTypesetterHooksTestRectDelegate alloc] init];
    [delegate setAcceptsChange:NO];
    [self layOutString:@"a\nb"];

    [self assert:[@"{0, 2} 0 11", @"{2, 1} 11 11"] equals:[self descriptionsOfLines]];
    [self assert:CPStringFromPoint(CGPointMake(5.0, 8.0)) equals:CPStringFromPoint([layoutManager locationForGlyphAtIndex:2])];
    [self assert:11.0 equals:CGRectGetMinY([layoutManager lineFragmentUsedRectForGlyphAtIndex:2 effectiveRange:nil])];
}

// MARK: Overriding

/*
    Verifies the order of the messages that place and store a line, including a
    blank line and the extra line fragment, which has no glyphs to store. The tab
    extends to the tab stop at 28 points and is therefore 18 points wide.
*/
- (void)testASubclassReceivesEachStepOfPlacingALine
{
    typesetter = [[_CPTypesetterHooksTestRecordingTypesetter alloc] init];
    [self layOutString:@"a\tb\n\n"];

    var location = @"location " + CPStringFromPoint(CGPointMake(5.0, 8.0));

    [self assert:[@"willSet {0, 4} 8", @"rect {0, 4} 8", location + @" 10,18,10,0", @"notShown {1, 1}",
                  @"blank {4, 1} " + CPStringFromPoint(CGPointMake(0.0, 11.0)), @"willSet {4, 1} 8", @"rect {4, 1} 8", location + @" 0",
                  @"blank {5, 0} " + CPStringFromPoint(CGPointMake(0.0, 22.0))]
          equals:[typesetter messages]];
}

- (void)testASubclassDeterminesTheHeightOfABlankLine
{
    typesetter = [[_CPTypesetterHooksTestStretchingTypesetter alloc] init];
    [self layOutString:@"a\n\nb\n"];

    [self assert:[@"{0, 2} 0 11", @"{2, 1} 11 30", @"{3, 2} 41 11"] equals:[self descriptionsOfLines]];
    [self assert:CPStringFromRect(CGRectMake(0.0, 52.0, 110.0, 30.0)) equals:CPStringFromRect([layoutManager extraLineFragmentRect])];
}

- (void)testASubclassDeterminesTheWidthsOfTheGlyphs
{
    typesetter = [[_CPTypesetterHooksTestStretchingTypesetter alloc] init];
    [self layOutString:@"abc"];

    [self assert:[5.0, 25.0, 45.0] equals:[self positionsOfCharacters]];
}

/*
    Verifies that the paragraph's range excludes its separator, and that both are
    empty outside a layout.
*/
- (void)testTheParagraphRangesAreThoseOfTheLayoutInProgress
{
    typesetter = [[_CPTypesetterHooksTestRecordingTypesetter alloc] init];
    [self layOutString:@"ab\r\n\nc"];

    [self assert:[@"{0, 2} {2, 2}", @"{4, 0} {4, 1}", @"{5, 1} {6, 0}"] equals:[typesetter paragraphRanges]];
    [self assert:@"{0, 0}" equals:CPStringFromRange([typesetter paragraphCharacterRange])];
    [self assert:@"{0, 0}" equals:CPStringFromRange([typesetter paragraphSeparatorCharacterRange])];
    [self assertNull:[typesetter attributedString]];
    [self assertNull:[typesetter currentParagraphStyle]];
}

// MARK: Font leading

/*
    Verifies that turning off font leading lays out existing text again with lines
    as high as their letters, including the extra line fragment. The font has 1
    point of leading: its line height is 11 points, and its letters extend from 8
    points above the baseline to 2 points below it.
*/
- (void)testALineWithoutFontLeadingIsAsHighAsItsLetters
{
    [self layOutString:@"a\nb\n"];
    [self assertTrue:[layoutManager usesFontLeading]];
    [self assert:[@"{0, 2} 0 11", @"{2, 2} 11 11"] equals:[self descriptionsOfLines]];

    [layoutManager setUsesFontLeading:NO];
    [self assert:[@"{0, 2} 0 10", @"{2, 2} 10 10"] equals:[self descriptionsOfLines]];
    [self assert:CPStringFromRect(CGRectMake(0.0, 20.0, 110.0, 10.0)) equals:CPStringFromRect([layoutManager extraLineFragmentRect])];
    [self assert:8.0 equals:[typesetter baselineOffsetInLayoutManager:layoutManager glyphIndex:2]];
}

@end
