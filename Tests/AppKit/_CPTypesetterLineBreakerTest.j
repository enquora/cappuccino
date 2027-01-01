/*
 *  _CPTypesetterLineBreakerTest.j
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
@import <AppKit/CPControl.j>
@import <AppKit/CPParagraphStyle.j>
@import <AppKit/CPTextStorage.j>
@import <AppKit/CPTypesetter.j>
@import <AppKit/_CPControlCharacters.j>
@import <AppKit/_CPTypesetterLineBreaker.j>
@import <AppKit/_CPTypesetterParagraph.j>

/*
    Enables tests of the line breaker without a layout manager, by answering its
    questions with fixed values: left tab stops are 25 points apart, and
    attachments are 30 points wide.
*/
@implementation _CPTypesetterLineBreakerTestTypesetter : CPTypesetter
{
    CPString _string;
}

- (id)initWithString:(CPString)aString
{
    if (self = [super init])
        _string = aString;

    return self;
}

- (CPControlCharacterAction)actionForControlCharacterAtIndex:(unsigned)anIndex
{
    return _CPDefaultActionForControlCharacter(_string.charCodeAt(anIndex));
}

- (CPTextTab)textTabForGlyphLocation:(float)glyphLocation writingDirection:(CPWritingDirection)direction maxLocation:(float)maxLocation
{
    return [[CPTextTab alloc] initWithType:CPLeftTabStopType location:(FLOOR(glyphLocation / 25.0) + 1) * 25.0];
}

- (CGRect)_boundsForGlyphAtIndex:(unsigned)anIndex atPosition:(float)aPosition
{
    return CGRectMake(0.0, 0.0, 30.0, 40.0);
}

@end

/*
    The width of a string is its length multiplied by widthOfLetter.
*/
@implementation _CPTypesetterLineBreakerTest : OJTestCase
{
    float       widthOfLetter;
    JSObject    measuringMethod;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    widthOfLetter = 10.0;

    measuringMethod = class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), function(aReceiver, aSelector, aFont, aSpacing)
    {
        return widthOfLetter * aReceiver.length;
    });
}

- (void)tearDown
{
    class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), measuringMethod);
}

// MARK: Helpers

- (CPArray)paragraphsOfString:(CPString)aString typesetter:(CPTypesetter)aTypesetter
{
    var textStorage = [[CPTextStorage alloc] initWithString:aString],
        paragraphs = [];

    for (var location = 0; location < aString.length; location = CPMaxRange([paragraphs[paragraphs.length - 1] range]))
        paragraphs.push([[_CPTypesetterParagraph alloc] initWithTextStorage:textStorage location:location typesetter:aTypesetter]);

    return paragraphs;
}

/*
    Returns the text of each line.
*/
- (CPArray)linesOfString:(CPString)aString paragraphs:(CPArray)someParagraphs typesetter:(CPTypesetter)aTypesetter room:(float)aRoom mode:(CPLineBreakMode)aMode
{
    var lines = [];

    someParagraphs.forEach(function(aParagraph)
    {
        var breaker = [[_CPTypesetterLineBreaker alloc] initWithParagraph:aParagraph typesetter:aTypesetter],
            range = CPMakeRange([aParagraph range].location, 0);

        while (CPMaxRange(range) < CPMaxRange([aParagraph range]))
        {
            range = [breaker rangeOfLineStartingAtIndex:CPMaxRange(range) leadingIndent:0.0 trailingMargin:aRoom lineBreakMode:aMode];
            lines.push(aString.substr(range.location, range.length));
        }
    });

    return lines;
}

- (void)assertLines:(CPArray)someLines ofString:(CPString)aString room:(float)aRoom mode:(CPLineBreakMode)aMode
{
    var typesetter = [[_CPTypesetterLineBreakerTestTypesetter alloc] initWithString:aString],
        paragraphs = [self paragraphsOfString:aString typesetter:typesetter];

    [self assert:someLines equals:[self linesOfString:aString paragraphs:paragraphs typesetter:typesetter room:aRoom mode:aMode]];
}

- (void)assertLines:(CPArray)someLines ofString:(CPString)aString room:(float)aRoom
{
    [self assertLines:someLines ofString:aString room:aRoom mode:CPLineBreakByWordWrapping];
}

// MARK: Word wrapping

- (void)testALineEndsAfterTheLastWordThatFits
{
    [self assertLines:[@"one two ", @"three\n"] ofString:@"one two three\n" room:90.0];
}

- (void)testAWordCanFillALineEntirely
{
    [self assertLines:[@"one two ", @"three"] ofString:@"one two three" room:70.0];
    [self assertLines:[@"one ", @"two ", @"thre", @"e"] ofString:@"one two three" room:40.0];
}

- (void)testWhiteSpaceAndALineEndNeverBeginALine
{
    [self assertLines:[@"abc \t  ", @"d"] ofString:@"abc \t  d" room:30.0];
    [self assertLines:[@"abc  \r\n", @"d"] ofString:@"abc  \r\nd" room:30.0];
}

- (void)testALineEndsAfterAHyphen
{
    [self assertLines:[@"well-", @"known"] ofString:@"well-known" room:60.0];
}

- (void)testAWordLongerThanALineIsDivided
{
    [self assertLines:[@"abc", @"def", @"g ", @"hi"] ofString:@"abcdefg hi" room:30.0];
}

- (void)testAWordLongerThanALineBeginsOnALineOfItsOwn
{
    [self assertLines:[@"ab ", @"cde", @"fg"] ofString:@"ab cdefg" room:30.0];
    [self assertLines:[@"\t", @"abcdef", @"gh"] ofString:@"\tabcdefgh" room:60.0];
}

- (void)testAnAttachmentWiderThanALineHasALineOfItsOwn
{
    [self assertLines:[@"a", @"\uFFFC", @"b"] ofString:@"a\uFFFCb" room:20.0];
    [self assertLines:[@"\uFFFC \n", @"b"] ofString:@"\uFFFC \nb" room:20.0];
}

- (void)testALineWithoutRoomContainsOneCharacter
{
    [self assertLines:[@"a", @"b ", @"c\n"] ofString:@"ab c\n" room:0.0];
    [self assertLines:[@"a", @"b ", @"c\n"] ofString:@"ab c\n" room:-20.0];
}

/*
    In JavaScript, 0.1 + 0.1 + 0.1 is greater than 0.3.
*/
- (void)testARoundingErrorDoesNotEndALine
{
    widthOfLetter = 0.1;

    [self assertLines:[@"abc"] ofString:@"abc" room:0.3];
    [self assertLines:[@"abc"] ofString:@"abc" room:0.3 mode:CPLineBreakByCharWrapping];
}

// MARK: Character wrapping

- (void)testALineEndsAfterTheLastCharacterThatFits
{
    [self assertLines:[@"a b", @"cd"] ofString:@"a bcd" room:30.0 mode:CPLineBreakByCharWrapping];
}

- (void)testASpaceCanBeginALine
{
    [self assertLines:[@"abc", @" d"] ofString:@"abc d" room:30.0 mode:CPLineBreakByCharWrapping];
}

- (void)testALineEndNeedsNoRoom
{
    [self assertLines:[@"abc\r\n", @"\uFFFC\n"] ofString:@"abc\r\n\uFFFC\n" room:30.0 mode:CPLineBreakByCharWrapping];
    [self assertLines:[@"\uFFFC\n"] ofString:@"\uFFFC\n" room:20.0 mode:CPLineBreakByCharWrapping];
}

- (void)testALineContainsOnlyEntireCharacters
{
    [self assertLines:[@"a", @"e\u0301", @"b"] ofString:@"ae\u0301b" room:20.0 mode:CPLineBreakByCharWrapping];
}

// MARK: Lines that do not wrap

- (void)testTheOtherModesEndALineOnlyAtALineEnd
{
    var modes = [CPLineBreakByClipping, CPLineBreakByTruncatingHead, CPLineBreakByTruncatingTail, CPLineBreakByTruncatingMiddle];

    modes.forEach(function(aMode)
    {
        [self assertLines:[@"one two\u2028", @"three\n", @"four"] ofString:@"one two\u2028three\nfour" room:30.0 mode:aMode];
    });
}

- (void)testEachLineEndEndsALine
{
    var lines = [@"a\n", @"b\r", @"c\r\n", @"d\u000B", @"e\u000C", @"f\u0085", @"g\u2028", @"h\u2029", @"\n", @"i"];

    [self assertLines:lines ofString:lines.join("") room:100.0];
}

// MARK: Laws

/*
    Returns every string of one to aLength characters from anAlphabet.
*/
- (CPArray)stringsWithMaximumLength:(unsigned)aLength alphabet:(CPString)anAlphabet
{
    var characters = anAlphabet.split(""),
        strings = [],
        longestStrings = [""];

    for (var i = 0; i < aLength; i++)
    {
        var extendedStrings = [];

        longestStrings.forEach(function(aString)
        {
            characters.forEach(function(aCharacter) { extendedStrings.push(aString + aCharacter); });
        });

        longestStrings = extendedStrings;
        strings = strings.concat(longestStrings);
    }

    return strings;
}

- (float)widthOfLine:(CPString)aLine mode:(CPLineBreakMode)aMode
{
    var text = aMode === CPLineBreakByWordWrapping ? aLine.replace(/[ \t\r\n]+$/, "") : aLine,
        width = 0.0;

    for (var i = 0; i < text.length; i++)
    {
        switch (text.charAt(i))
        {
            case "\r":
            case "\n":
                break;

            case "\t":
                width = (FLOOR(width / 25.0) + 1) * 25.0;
                break;

            case "\uFFFC":
                width += 30.0;
                break;

            default:
                width += 10.0;
        }
    }

    return width;
}

/*
    Returns whether the lines are a correct division of aString:

    1. They contain the entire text in its order, and none is empty.
    2. A carriage return and a line feed after it are on the same line.
    3. A line terminator is the last character of its line.
    4. Each line fits into the room, or into the width of its first character.
    5. A wrapped line has no room for the next word, or for the next character if
       it ends inside a word. Under word wrapping, only a line without a break
       opportunity ends inside a word.
*/
- (BOOL)areLines:(CPArray)someLines correctForString:(CPString)aString room:(float)aRoom mode:(CPLineBreakMode)aMode
{
    var opportunities = aMode === CPLineBreakByWordWrapping ? _CPLineBreakOpportunities(aString, new Set()) : [],
        start = 0;

    if (someLines.join("") !== aString)
        return NO;

    return someLines.every(function(aLine)
    {
        var end = start + aLine.length,
            limit = MAX(aRoom, [self widthOfLine:aLine.charAt(0) mode:aMode]),
            isComplete = end === aString.length || /[\r\n]$/.test(aLine),
            isDividedLineEnd = /\r$/.test(aLine) && aString.charAt(end) === "\n",
            hasLineEndInside = /[\r\n]/.test(aLine.replace(/(\r\n|\r|\n)$/, "")),
            fits = [self widthOfLine:aLine mode:aMode] <= limit,
            opportunitiesInLine = opportunities.filter(function(anIndex) { return anIndex > start && anIndex <= end; }),
            isDividedWord = !isComplete && opportunitiesInLine.length > 0 && opportunitiesInLine.indexOf(end) === -1,
            nextEnd = end + 1;

        if (opportunitiesInLine.length)
            nextEnd = opportunities.filter(function(anIndex) { return anIndex > end; })[0];

        var hasRoom = !isComplete && [self widthOfLine:aString.substring(start, nextEnd) mode:aMode] <= limit;

        start = end;

        return aLine.length > 0 && !isDividedLineEnd && !hasLineEndInside && fits && !isDividedWord && !hasRoom;
    });
}

- (void)testAllShortTextsAreDividedCorrectly
{
    var strings = [self stringsWithMaximumLength:4 alphabet:@"a \t-\uFFFC\n\r"],
        rooms = [0.0, 10.0, 20.0, 30.0, 40.0],
        modes = [CPLineBreakByWordWrapping, CPLineBreakByCharWrapping],
        failures = [];

    strings.forEach(function(aString)
    {
        var typesetter = [[_CPTypesetterLineBreakerTestTypesetter alloc] initWithString:aString],
            paragraphs = [self paragraphsOfString:aString typesetter:typesetter];

        rooms.forEach(function(aRoom)
        {
            modes.forEach(function(aMode)
            {
                var lines = [self linesOfString:aString paragraphs:paragraphs typesetter:typesetter room:aRoom mode:aMode];

                if (![self areLines:lines correctForString:aString room:aRoom mode:aMode])
                    failures.push(JSON.stringify([aString, aRoom, aMode, lines]));
            });
        });
    });

    [self assert:[] equals:failures];
}

@end
