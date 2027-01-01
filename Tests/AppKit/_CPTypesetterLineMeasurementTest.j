/*
 *  _CPTypesetterLineMeasurementTest.j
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
@import <AppKit/CPFont.j>
@import <AppKit/CPParagraphStyle.j>
@import <AppKit/CPTextStorage.j>
@import <AppKit/CPTypesetter.j>
@import <AppKit/_CPControlCharacters.j>
@import <AppKit/_CPTypesetterLineMeasurement.j>
@import <AppKit/_CPTypesetterParagraph.j>

/*
    Enables tests of the measurement without a layout manager, by answering its
    questions with fixed values and recording the positions it asks for:
    attachments are 30 points wide, and so are vertical tabs, which have the
    action Whitespace here.
*/
@implementation _CPTypesetterLineMeasurementTestTypesetter : CPTypesetter
{
    CPString    _string;
    CPArray     _tabStops;
    CPArray     _positionsOfTabs        @accessors(readonly, property=positionsOfTabs);
    CPArray     _positionsOfGlyphs      @accessors(readonly, property=positionsOfGlyphs);
}

- (id)initWithString:(CPString)aString tabStops:(CPArray)someTabStops
{
    if (self = [super init])
    {
        _string = aString;
        _tabStops = someTabStops;
        _positionsOfTabs = [];
        _positionsOfGlyphs = [];
    }

    return self;
}

- (CPControlCharacterAction)actionForControlCharacterAtIndex:(unsigned)anIndex
{
    var charCode = _string.charCodeAt(anIndex);

    return charCode === 0x0B ? CPControlCharacterActionWhitespace : _CPDefaultActionForControlCharacter(charCode);
}

- (CPTextTab)textTabForGlyphLocation:(float)glyphLocation writingDirection:(CPWritingDirection)direction maxLocation:(float)maxLocation
{
    _positionsOfTabs.push(glyphLocation);

    for (var i = 0; i < _tabStops.length; i++)
        if ([_tabStops[i] location] > glyphLocation)
            return _tabStops[i];

    return nil;
}

- (CGRect)_boundsForGlyphAtIndex:(unsigned)anIndex atPosition:(float)aPosition
{
    _positionsOfGlyphs.push(aPosition);

    return CGRectMake(0.0, 0.0, 30.0, 40.0);
}

@end

/*
    The width of a string is its length multiplied by widthOfLetter. Kerning
    narrows the pair "AV" by 2 points. The trailing margin is at 200 points.
*/
@implementation _CPTypesetterLineMeasurementTest : OJTestCase
{
    _CPTypesetterLineMeasurementTestTypesetter  typesetter;
    _CPTypesetterLineMeasurement                measurement;
    float                                       widthOfLetter;
    JSObject                                    measuringMethod;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    widthOfLetter = 10.0;

    measuringMethod = class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), function(aReceiver, aSelector, aFont, aSpacing)
    {
        return widthOfLetter * aReceiver.length - 2.0 * (aReceiver.match(/AV/g) || []).length;
    });
}

- (void)tearDown
{
    class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), measuringMethod);
}

// MARK: Helpers

- (void)beginLineAtIndex:(unsigned)anIndex ofString:(CPString)aString tabStops:(CPArray)someTabStops leadingIndent:(float)anIndent
{
    typesetter = [[_CPTypesetterLineMeasurementTestTypesetter alloc] initWithString:aString tabStops:someTabStops];

    var textStorage = [[CPTextStorage alloc] initWithString:aString],
        paragraph = [[_CPTypesetterParagraph alloc] initWithTextStorage:textStorage location:0 typesetter:typesetter];

    measurement = [[_CPTypesetterLineMeasurement alloc] initWithParagraph:paragraph
                                                                lineStart:anIndex
                                                            leadingIndent:anIndent
                                                           trailingMargin:200.0
                                                               typesetter:typesetter];
}

/*
    Adds all characters of aString, and returns the end position of the line after
    each of them.
*/
- (CPArray)measureString:(CPString)aString tabStops:(CPArray)someTabStops leadingIndent:(float)anIndent
{
    [self beginLineAtIndex:0 ofString:aString tabStops:someTabStops leadingIndent:anIndent];

    var endPositions = [];

    while (CPMaxRange([measurement range]) < aString.length)
    {
        [measurement addCharacter];
        endPositions.push([measurement endPosition]);
    }

    return endPositions;
}

- (void)assertAdvancements:(CPArray)someAdvancements ofString:(CPString)aString tabStops:(CPArray)someTabStops
{
    [self measureString:aString tabStops:someTabStops leadingIndent:0.0];
    [self assert:someAdvancements equals:[measurement advancements]];
}

- (CPTextTab)tabStopWithType:(CPTabStopType)aType location:(float)aLocation
{
    return [[CPTextTab alloc] initWithType:aType location:aLocation];
}

// MARK: Text

- (void)testALineBeginsWithoutCharacters
{
    [self beginLineAtIndex:1 ofString:@"abc" tabStops:[] leadingIndent:20.0];

    [self assert:CPStringFromRange(CPMakeRange(1, 0)) equals:CPStringFromRange([measurement range])];
    [self assert:20 equals:[measurement endPosition]];
    [self assert:20 equals:[measurement visibleEndPosition]];
    [self assert:[] equals:[measurement advancements]];
}

- (void)testEachCharacterAdvancesTheEndPositionByItsWidth
{
    [self assert:[30, 38, 48] equals:[self measureString:@"AVa" tabStops:[] leadingIndent:20.0]];
    [self assert:[10, 8, 10] equals:[measurement advancements]];
}

- (void)testTheFirstCharacterOfALineIsNotKerned
{
    [self beginLineAtIndex:1 ofString:@"AVa" tabStops:[] leadingIndent:0.0];
    [measurement addCharacter];

    [self assert:[10] equals:[measurement advancements]];
}

- (void)testACharacterIsAddedAsAWhole
{
    [self assert:[20, 30, 30] equals:[self measureString:@"e\u0301x\r\n" tabStops:[] leadingIndent:0.0]];
    [self assert:[20, 0, 10, 0, 0] equals:[measurement advancements]];
}

- (void)testTheVisibleTextEndsBeforeWhiteSpaceAndALineEnd
{
    [self measureString:@"a b \t \r\n" tabStops:[[self tabStopWithType:CPLeftTabStopType location:100.0]] leadingIndent:0.0];

    [self assert:110 equals:[measurement endPosition]];
    [self assert:30 equals:[measurement visibleEndPosition]];
}

/*
    The space ends at the tab stop, and the letters end before the space.
*/
- (void)testTheVisibleTextEndsBeforeWhiteSpaceAtARightTabStop
{
    [self measureString:@"\tab " tabStops:[[self tabStopWithType:CPRightTabStopType location:100.0]] leadingIndent:0.0];

    [self assert:100 equals:[measurement endPosition]];
    [self assert:90 equals:[measurement visibleEndPosition]];
}

- (void)testANonBreakingSpaceIsVisible
{
    [self measureString:@"a\u00A0" tabStops:[] leadingIndent:0.0];

    [self assert:20 equals:[measurement visibleEndPosition]];
}

// MARK: Tabs

- (void)testTextBeginsAtALeftTabStop
{
    [self assertAdvancements:[10, 40, 10, 10] ofString:@"a\tbc" tabStops:[[self tabStopWithType:CPLeftTabStopType location:50.0]]];
}

- (void)testTextEndsAtARightTabStop
{
    [self assertAdvancements:[10, 20, 10, 10] ofString:@"a\tbc" tabStops:[[self tabStopWithType:CPRightTabStopType location:50.0]]];
}

/*
    The second tab begins exactly at the first tab stop, and advances to the
    second one.
*/
- (void)testTextEndsAtARightTabStopWithoutARoundingError
{
    var tabStops = [[self tabStopWithType:CPRightTabStopType location:10.1], [self tabStopWithType:CPRightTabStopType location:20.2]];

    widthOfLetter = 0.1;

    var endPositions = [self measureString:"\t" + "a".repeat(20) + "\t" tabStops:tabStops leadingIndent:0.0];

    [self assert:20.2 equals:endPositions.pop()];
    [self assert:[] equals:endPositions.filter(function(aPosition) { return aPosition !== 10.1; })];
    [self assert:[0, 10.1] equals:[typesetter positionsOfTabs]];
}

- (void)testACenterTabStopIsInTheMiddleOfItsText
{
    [self assertAdvancements:[10, 30, 10, 10] ofString:@"a\tbc" tabStops:[[self tabStopWithType:CPCenterTabStopType location:50.0]]];
}

- (void)testTheDecimalSeparatorBeginsAtADecimalTabStop
{
    var separator = (1.5).toLocaleString().charAt(1),
        tabStops = [[self tabStopWithType:CPDecimalTabStopType location:50.0]];

    [self assertAdvancements:[10, 20, 10, 10, 10, 10] ofString:@"a\t12" + separator + @"5" tabStops:tabStops];
    [self assertAdvancements:[10, 20, 10, 10] ofString:@"a\t12" tabStops:tabStops];
}

- (void)testTextAtARightTabStopReducesTheWidthOfTheTab
{
    var tabStops = [[self tabStopWithType:CPRightTabStopType location:20.0]];

    [self assert:[20, 20, 20, 30] equals:[self measureString:@"\tabc" tabStops:tabStops leadingIndent:0.0]];
    [self assert:[0, 10, 10, 10] equals:[measurement advancements]];
}

- (void)testTheNextTabEndsTheTextOfATab
{
    var tabStops = [[self tabStopWithType:CPRightTabStopType location:50.0], [self tabStopWithType:CPRightTabStopType location:100.0]];

    [self assertAdvancements:[40, 10, 30, 10, 10] ofString:@"\ta\tbc" tabStops:tabStops];
}

- (void)testTabStopsAreMeasuredFromTheLeadingMargin
{
    [self measureString:@"a\tb" tabStops:[[self tabStopWithType:CPLeftTabStopType location:50.0]] leadingIndent:20.0];

    [self assert:[30] equals:[typesetter positionsOfTabs]];
    [self assert:[10, 20, 10] equals:[measurement advancements]];
}

- (void)testATabWithoutATabStopExtendsToTheTrailingMargin
{
    [self measureString:@"a\tb" tabStops:[] leadingIndent:20.0];

    [self assert:[10, 170, 10] equals:[measurement advancements]];
}

- (void)testATabPastTheTrailingMarginHasNoWidth
{
    [self measureString:@"abc\t" tabStops:[] leadingIndent:180.0];

    [self assert:[10, 10, 10, 0] equals:[measurement advancements]];
}

// MARK: Attachments and control characters

- (void)testTheTypesetterDeterminesTheWidthOfAnAttachment
{
    [self measureString:@"a\uFFFCb" tabStops:[] leadingIndent:20.0];

    [self assert:[30] equals:[typesetter positionsOfGlyphs]];
    [self assert:[10, 30, 10] equals:[measurement advancements]];
}

- (void)testTheTypesetterDeterminesTheWidthOfAControlCharacterWithTheActionWhitespace
{
    [self measureString:@"a\u000Bb" tabStops:[] leadingIndent:20.0];

    [self assert:[30] equals:[typesetter positionsOfGlyphs]];
    [self assert:[10, 30, 10] equals:[measurement advancements]];
}

- (void)testAnAttachmentIsAlignedAtATabStop
{
    [self assertAdvancements:[60, 30, 10] ofString:@"\t\uFFFCa" tabStops:[[self tabStopWithType:CPRightTabStopType location:100.0]]];
}

@end
