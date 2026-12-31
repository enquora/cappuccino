/*
 *  _CPTypesetterParagraphTest.j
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
@import <AppKit/CPColor.j>
@import <AppKit/CPFont.j>
@import <AppKit/CPTextStorage.j>
@import <AppKit/CPTypesetter.j>
@import <AppKit/_CPControlCharacters.j>
@import <AppKit/_CPTypesetterParagraph.j>

/*
    Returns the default action of a control character, unless actions contains
    another one for its index. Records the index of each request.
*/
@implementation _CPTypesetterParagraphTestTypesetter : CPTypesetter
{
    CPString    _string;
    JSObject    _actions            @accessors(property=actions);
    CPArray     _requestedIndexes   @accessors(readonly, property=requestedIndexes);
}

- (id)initWithString:(CPString)aString
{
    if (self = [super init])
    {
        _string = aString;
        _actions = {};
        _requestedIndexes = [];
    }

    return self;
}

- (CPControlCharacterAction)actionForControlCharacterAtIndex:(unsigned)anIndex
{
    _requestedIndexes.push(anIndex);

    return _actions[anIndex] || _CPDefaultActionForControlCharacter(_string.charCodeAt(anIndex));
}

@end

/*
    The width of a string is its length multiplied by the size of its font, 10
    points by default. Kerning narrows the pairs "AV" and " T" by 2 points.
*/
@implementation _CPTypesetterParagraphTest : OJTestCase
{
    CPTextStorage                           textStorage;
    _CPTypesetterParagraphTestTypesetter    typesetter;
    JSObject                                measuringMethod;
    unsigned                                longestMeasuredLength;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    longestMeasuredLength = 0;

    measuringMethod = class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), function(aReceiver, aSelector, aFont, aSpacing)
    {
        longestMeasuredLength = MAX(longestMeasuredLength, aReceiver.length);

        return [aFont size] * aReceiver.length - 2.0 * (aReceiver.match(/AV| T/g) || []).length;
    });
}

- (void)tearDown
{
    class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), measuringMethod);
}

// MARK: Helpers

- (void)useString:(CPString)aString
{
    textStorage = [[CPTextStorage alloc] initWithString:aString];
    [textStorage setFont:[CPFont systemFontOfSize:10.0]];

    typesetter = [[_CPTypesetterParagraphTestTypesetter alloc] initWithString:aString];
}

- (_CPTypesetterParagraph)paragraphAtLocation:(unsigned)aLocation
{
    return [[_CPTypesetterParagraph alloc] initWithTextStorage:textStorage location:aLocation typesetter:typesetter];
}

- (_CPTypesetterParagraph)paragraphWithString:(CPString)aString
{
    [self useString:aString];

    return [self paragraphAtLocation:0];
}

- (void)assertRange:(CPRange)aRange separatorRange:(CPRange)aSeparatorRange ofParagraphAtLocation:(unsigned)aLocation
{
    var paragraph = [self paragraphAtLocation:aLocation];

    [self assert:CPStringFromRange(aRange) equals:CPStringFromRange([paragraph range])];
    [self assert:CPStringFromRange(aSeparatorRange) equals:CPStringFromRange([paragraph separatorRange])];
}

/*
    Returns the result of aFunction for each index of the paragraph.
*/
- (CPArray)valuesInParagraph:(_CPTypesetterParagraph)aParagraph function:(Function)aFunction
{
    var range = [aParagraph range],
        values = [];

    for (var index = range.location; index < CPMaxRange(range); index++)
        values.push(aFunction(index));

    return values;
}

- (CPArray)advancementsInParagraph:(_CPTypesetterParagraph)aParagraph lineStart:(unsigned)aLineStart
{
    return [self valuesInParagraph:aParagraph function:function(anIndex)
    {
        return anIndex < aLineStart ? nil : [aParagraph advancementAtIndex:anIndex inLineStartingAtIndex:aLineStart];
    }];
}

- (CPArray)breakOpportunitiesInParagraph:(_CPTypesetterParagraph)aParagraph
{
    return [self valuesInParagraph:aParagraph function:function(anIndex)
    {
        return [aParagraph isBreakOpportunityAtIndex:anIndex] ? anIndex : nil;
    }].filter(function(anIndex) { return anIndex !== nil; });
}

// MARK: Control characters

- (void)testControlCharacters
{
    var controlCharacters = [0x00, 0x09, 0x0A, 0x1F, 0x7F, 0x85, 0x9F, 0x2028, 0x2029],
        otherCharacters = [0x20, 0x7E, 0xA0, 0xAD, 0x2027, 0x202A, 0xFFFC, NaN];

    [self assert:controlCharacters equals:controlCharacters.filter(_CPIsControlCharacter)];
    [self assert:[] equals:otherCharacters.filter(_CPIsControlCharacter)];
}

- (void)testDefaultActionsOfControlCharacters
{
    [self assert:CPControlCharacterActionZeroAdvancement equals:_CPDefaultActionForControlCharacter(0x01)];
    [self assert:CPControlCharacterActionHorizontalTab equals:_CPDefaultActionForControlCharacter(0x09)];
    [self assert:CPControlCharacterActionParagraphBreak equals:_CPDefaultActionForControlCharacter(0x0A)];
    [self assert:CPControlCharacterActionLineBreak equals:_CPDefaultActionForControlCharacter(0x0B)];
    [self assert:CPControlCharacterActionContainerBreak equals:_CPDefaultActionForControlCharacter(0x0C)];
    [self assert:CPControlCharacterActionParagraphBreak equals:_CPDefaultActionForControlCharacter(0x0D)];
    [self assert:CPControlCharacterActionLineBreak equals:_CPDefaultActionForControlCharacter(0x85)];
    [self assert:CPControlCharacterActionLineBreak equals:_CPDefaultActionForControlCharacter(0x2028)];
    [self assert:CPControlCharacterActionParagraphBreak equals:_CPDefaultActionForControlCharacter(0x2029)];
}

// MARK: Range of a paragraph

- (void)testAParagraphEndsAfterItsSeparator
{
    var separators = ["\n", "\r", "\r\n", "\u2029"];

    separators.forEach(function(aSeparator)
    {
        var length = aSeparator.length;

        [self useString:"one" + aSeparator + "two"];

        [self assertRange:CPMakeRange(0, 3 + length) separatorRange:CPMakeRange(3, length) ofParagraphAtLocation:0];
        [self assertRange:CPMakeRange(3 + length, 3) separatorRange:CPMakeRange(6 + length, 0) ofParagraphAtLocation:3 + length];
    });
}

- (void)testAParagraphContinuesAfterOtherLineEnds
{
    var lineEnds = ["\u000B", "\u000C", "\u0085", "\u2028"];

    lineEnds.forEach(function(aLineEnd)
    {
        [self useString:"one" + aLineEnd + "two"];

        [self assertRange:CPMakeRange(0, 7) separatorRange:CPMakeRange(7, 0) ofParagraphAtLocation:0];
    });
}

- (void)testAParagraphCanBeEmpty
{
    [self useString:"\n"];

    [self assertRange:CPMakeRange(0, 1) separatorRange:CPMakeRange(0, 1) ofParagraphAtLocation:0];
    [self assertRange:CPMakeRange(1, 0) separatorRange:CPMakeRange(1, 0) ofParagraphAtLocation:1];
}

- (void)testTheTypesetterDeterminesTheActionOfEachControlCharacter
{
    [self useString:"a\nb\r\nc"];

    var actions = {};

    actions[1] = CPControlCharacterActionLineBreak;
    [typesetter setActions:actions];

    var paragraph = [self paragraphAtLocation:0];

    [self assert:CPStringFromRange(CPMakeRange(0, 5)) equals:CPStringFromRange([paragraph range])];
    [self assert:[0, CPControlCharacterActionLineBreak, 0, CPControlCharacterActionParagraphBreak, CPControlCharacterActionParagraphBreak]
          equals:[self valuesInParagraph:paragraph function:function(anIndex) { return [paragraph actionAtIndex:anIndex]; }]];
    [self assert:[1, 3] equals:[typesetter requestedIndexes]];
}

- (void)testStartOfAParagraph
{
    var indexes = [0, 1, 2, 3, 4, 5, 6];

    var startsOfParagraphs = function()
    {
        return indexes.map(function(anIndex)
        {
            return [_CPTypesetterParagraph startOfParagraphAtIndex:anIndex inTextStorage:textStorage typesetter:typesetter];
        });
    };

    [self useString:"a\r\nb\nc"];

    [self assert:[0, 0, 0, 3, 3, 5, 5] equals:startsOfParagraphs()];

    var actions = {};

    actions[1] = CPControlCharacterActionLineBreak;
    [typesetter setActions:actions];

    [self assert:[0, 0, 0, 0, 0, 5, 5] equals:startsOfParagraphs()];
}

// MARK: Characters

/*
    The text consists of "e" with an accent, an emoji, an attachment, an accent,
    and a line end.
*/
- (void)testRangesOfCharacters
{
    var paragraph = [self paragraphWithString:"e\u0301\uD83D\uDE00\uFFFC\u0301\r\n"],
        ranges = [self valuesInParagraph:paragraph function:function(anIndex)
        {
            return CPStringFromRange([paragraph rangeOfCharacterAtIndex:anIndex]);
        }];

    [self assert:["{0, 2}", "{0, 2}", "{2, 2}", "{2, 2}", "{4, 1}", "{5, 1}", "{6, 2}", "{6, 2}"] equals:ranges];
}

/*
    U+0600, an Arabic sign written around the digits that follow it, joins the
    character after it.
*/
- (void)testAnAttachmentDoesNotJoinThePrecedingCharacter
{
    var paragraph = [self paragraphWithString:"\u0600\uFFFC"];

    [self assert:"{0, 1}" equals:CPStringFromRange([paragraph rangeOfCharacterAtIndex:0])];
    [self assert:"{1, 1}" equals:CPStringFromRange([paragraph rangeOfCharacterAtIndex:1])];
    [self assertTrue:[paragraph isAttachmentAtIndex:1]];
}

- (void)testACharacterCanHaveAnyNumberOfAccents
{
    var paragraph = [self paragraphWithString:"e" + "\u0301".repeat(100) + "x"];

    [self assert:"{0, 101}" equals:CPStringFromRange([paragraph rangeOfCharacterAtIndex:0])];
    [self assert:"{101, 1}" equals:CPStringFromRange([paragraph rangeOfCharacterAtIndex:101])];
}

- (void)testWhiteSpace
{
    var paragraph = [self paragraphWithString:" \t\u3000\u00A0\u2007a \u0301"];

    [self assert:[YES, YES, YES, NO, NO, NO, NO, NO]
          equals:[self valuesInParagraph:paragraph function:function(anIndex) { return [paragraph isWhiteSpaceAtIndex:anIndex]; }]];
}

- (void)testAttachments
{
    var paragraph = [self paragraphWithString:"a\uFFFC"];

    [self assertFalse:[paragraph isAttachmentAtIndex:0]];
    [self assertTrue:[paragraph isAttachmentAtIndex:1]];
}

- (void)testCharactersThatEndALine
{
    var paragraph = [self paragraphWithString:"a\t\u0001\u000B\u000C\u0085\u2028\r\n"];

    [self assert:[NO, NO, NO, YES, YES, YES, YES, YES, YES]
          equals:[self valuesInParagraph:paragraph function:function(anIndex) { return [paragraph endsLineAtIndex:anIndex]; }]];
}

- (void)testStringsOfCharacters
{
    [self useString:"\ne\u0301x"];

    var paragraph = [self paragraphAtLocation:1];

    [self assert:["e\u0301", "e\u0301", "x"]
          equals:[self valuesInParagraph:paragraph function:function(anIndex) { return [paragraph stringForCharacterAtIndex:anIndex]; }]];
}

/*
    The second paragraph consists of a Hebrew letter.
*/
- (void)testEachParagraphHasAWritingDirection
{
    [self useString:"a\n\u05D0"];

    [self assert:CPWritingDirectionLeftToRight equals:[[self paragraphAtLocation:0] writingDirection]];
    [self assert:CPWritingDirectionRightToLeft equals:[[self paragraphAtLocation:2] writingDirection]];
}

// MARK: Advancements

- (void)testAdvancementsIncludeKerning
{
    var paragraph = [self paragraphWithString:"AV To"];

    [self assert:[10, 8, 10, 8, 10] equals:[self advancementsInParagraph:paragraph lineStart:0]];
}

- (void)testALineIsNotKernedWithThePrecedingLine
{
    var paragraph = [self paragraphWithString:"AV To"];

    [self assert:[nil, 10, 10, 8, 10] equals:[self advancementsInParagraph:paragraph lineStart:1]];
    [self assert:[nil, nil, nil, 10, 10] equals:[self advancementsInParagraph:paragraph lineStart:3]];
}

- (void)testTextWithDifferentAttributesIsNotKerned
{
    [self useString:"AVAV"];
    [textStorage addAttribute:CPForegroundColorAttributeName value:[CPColor redColor] range:CPMakeRange(1, 1)];
    [textStorage addAttribute:CPFontAttributeName value:[CPFont systemFontOfSize:20.0] range:CPMakeRange(3, 1)];

    [self assert:[10, 10, 10, 20] equals:[self advancementsInParagraph:[self paragraphAtLocation:0] lineStart:0]];
}

- (void)testTheFirstIndexOfACharacterHasItsEntireAdvancement
{
    var paragraph = [self paragraphWithString:"xe\u0301x"];

    [self assert:[10, 20, 0, 10] equals:[self advancementsInParagraph:paragraph lineStart:0]];
}

- (void)testControlCharactersHaveNoAdvancement
{
    var paragraph = [self paragraphWithString:"A\u0001V\u2028a\r\n"];

    [self assert:[10, 0, 10, 0, 10, 0, 0] equals:[self advancementsInParagraph:paragraph lineStart:0]];
}

/*
    The kerned pair at the indexes 63 and 64 belongs to two segments.
*/
- (void)testLongTextIsMeasuredInSegments
{
    var string = "x" + "AV".repeat(65),
        advancements = [self advancementsInParagraph:[self paragraphWithString:string] lineStart:0];

    [self assert:65 equals:longestMeasuredLength];
    [self assert:8 equals:advancements[64]];
    [self assert:1180 equals:advancements.reduce(function(aSum, anAdvancement) { return aSum + anAdvancement; }, 0)];
}

// MARK: Break opportunities

- (void)testBreakOpportunitiesInTheSecondParagraph
{
    [self useString:"a b\none two\n"];

    [self assert:[8] equals:[self breakOpportunitiesInParagraph:[self paragraphAtLocation:4]]];
}

- (void)testALineDoesNotEndAfterASoftHyphen
{
    var string = "co\u00ADop x";

    [self assert:[3, 6, 7] equals:_CPLineBreakOpportunities(string, new Set())];
    [self assert:[6] equals:[self breakOpportunitiesInParagraph:[self paragraphWithString:string]]];
}

- (void)testALineDoesNotDivideASpaceWithAnAccent
{
    var string = "a \u0301b";

    [self assert:[2, 4] equals:_CPLineBreakOpportunities(string, new Set())];
    [self assert:[] equals:[self breakOpportunitiesInParagraph:[self paragraphWithString:string]]];
}

- (void)testThaiTextBreaksBetweenWords
{
    var string = "ฉันรักภาษาไทย",
        wordStarts = Array.from(_CPLineBreakWordStarts(string)).slice(1);

    [self assertTrue:wordStarts.length > 0];
    [self assert:wordStarts equals:[self breakOpportunitiesInParagraph:[self paragraphWithString:string]]];
}

@end
