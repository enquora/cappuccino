/*
 *  _CPTypesetterParagraph.j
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

@import <Foundation/CPObject.j>
@import <Foundation/CPRange.j>
@import <Foundation/CPString.j>

@import "CPParagraphStyle.j"
@import "CPPlatformString.j"
@import "CPStringDrawing.j"
@import "CPText.j"
@import "CPTextStorage.j"
@import "_CPControlCharacters.j"
@import "_CPLineBreakClasses.js"
@import "_CPLineBreakRules.js"
@import "_CPTextRun.j"

@class CPTypesetter

var MaximumSegmentLength = 64,
    SoftHyphen = 0xAD;

/*
    Returns whether a character is a space at which a line can end. Three other
    spaces, U+00A0, U+2007, and U+202F, join the words on both sides.
*/
var isBreakingSpace = function(aCharCode)
{
    return aCharCode === 0x20 ||
           aCharCode === 0x1680 ||
           (aCharCode >= 0x2000 && aCharCode <= 0x200A && aCharCode !== 0x2007) ||
           aCharCode === 0x205F ||
           aCharCode === 0x3000;
};

/*
    Returns the number of UTF-16 code units, the 16-bit values of a JavaScript
    string, that encode the character at anIndex: one for most letters, two or
    more for most emoji. The browser copies every string it searches. To limit
    this cost, the function searches a part of 32 code units, and doubles the part
    until it contains the character.
*/
var lengthOfCharacterAtIndex = function(aString, anIndex)
{
    var partLength = 16,
        part,
        length;

    do
    {
        partLength *= 2;
        part = aString.substr(anIndex, partLength);
        length = [part rangeOfComposedCharacterSequenceAtIndex:0].length;
    }
    // The part can end between the two code units of an emoji.
    while (length >= partLength - 1 && part.length === partLength);

    // An attachment joins neither the preceding character nor an accent after it.
    var attachmentIndex = part.substr(0, length).indexOf(_CPAttachmentCharacterAsString);

    return attachmentIndex === -1 ? length : MAX(attachmentIndex, 1);
};

/*
    Describes one character of a paragraph.

    range           Range of the character in the text storage.
    action          Control action, or 0 if it is not a control character.
    isAttachment    Whether it stands for an attachment.
    isWhiteSpace    Whether it is a tab or a space at which a line can end.
    canBeginLine    Whether the preceding line can end before it.
    segment         Segment that contains it, or nil for a control character and
                    an attachment.
    advancement     Distance to the next character in a line that begins before
                    the segment.
*/
var Character = function(aCharCode, aRange, anAction)
{
    this.range = aRange;
    this.action = anAction;
    this.isAttachment = aCharCode === CPAttachmentCharacter;
    this.isWhiteSpace = anAction === CPControlCharacterActionHorizontalTab ||
                        (aRange.length === 1 && isBreakingSpace(aCharCode));
    this.canBeginLine = NO;
    this.segment = nil;
    this.advancement = 0.0;
};

/*
    Describes text that the paragraph measures as one string.

    location            Index of the first character.
    measuringLocation   Index of the preceding character if it is text with the
                        same attributes, otherwise the location.
    font                Font of the text.
    spacing             CSS properties for kerning and ligatures, or nil.
*/
var Segment = function(aLocation, aMeasuringLocation, aFont, aSpacing)
{
    this.location = aLocation;
    this.measuringLocation = aMeasuringLocation;
    this.font = aFont;
    this.spacing = aSpacing;
};

/*
    Contains the properties of a paragraph on which its division into lines
    depends: the characters, their widths, and the indexes at which a line can
    end. It does not change after its initialization.

    What a reader sees as one character can consist of several code units. A string
    can store "é" as "e" followed by U+0301, which draws an accent over the
    preceding letter. A line contains only entire characters.

    Kerning, the adjustment of the distance between certain pairs of letters, such
    as "AV", makes the width of a text differ from the sum of the widths of its
    letters. The width of a character is therefore the difference between two
    measurements: the text up to and including the character, and the text before
    it.
*/
@implementation _CPTypesetterParagraph : CPObject
{
    CPRange             _range;
    CPRange             _separatorRange;
    CPWritingDirection  _writingDirection   @accessors(readonly, property=writingDirection);    // never natural
    CPString            _string;            // text of the paragraph
    CPArray             _characters;        // for each code unit of _string, the Character that contains it
}

/*
    Returns the index at which the paragraph that contains anIndex begins. The end
    of the text belongs to the last paragraph, which is empty after a separator.
*/
+ (unsigned)startOfParagraphAtIndex:(unsigned)anIndex inTextStorage:(CPTextStorage)aTextStorage typesetter:(CPTypesetter)aTypesetter
{
    var string = [aTextStorage string],
        start = _CPIsIndexInsideLineEnd(string, anIndex) ? anIndex - 1 : anIndex;

    while (start > 0)
    {
        var previous = _CPIsIndexInsideLineEnd(string, start - 1) ? start - 2 : start - 1;

        if (_CPIsControlCharacter(string.charCodeAt(previous)) &&
            [aTypesetter actionForControlCharacterAtIndex:previous] === CPControlCharacterActionParagraphBreak)
            break;

        start = previous;
    }

    return start;
}

/*
    Initializes the paragraph that begins at aLocation. The typesetter determines
    the action of each control character, and thereby the end of the paragraph.
*/
- (id)initWithTextStorage:(CPTextStorage)aTextStorage location:(unsigned)aLocation typesetter:(CPTypesetter)aTypesetter
{
    if (self = [super init])
    {
        _writingDirection = [aTextStorage _writingDirectionOfParagraphAtIndex:aLocation];

        [self _readCharactersOfString:[aTextStorage string] fromIndex:aLocation typesetter:aTypesetter];
        [self _measureTextWithAttributesOfTextStorage:aTextStorage];
        [self _findBreakOpportunities];
    }

    return self;
}

/*
    Initializes a paragraph without any characters, not even a separator, which
    exists only at the end of the text: in an empty document or after a trailing
    paragraph separator. Resolves a natural writing direction to left-to-right,
    since no letter determines it.
*/
- (id)initEmptyParagraphAtLocation:(unsigned)aLocation style:(CPParagraphStyle)aParagraphStyle
{
    if (self = [super init])
    {
        var isRightToLeft = [aParagraphStyle baseWritingDirection] === CPWritingDirectionRightToLeft;

        _range = CPMakeRange(aLocation, 0);
        _separatorRange = CPMakeRange(aLocation, 0);
        _writingDirection = isRightToLeft ? CPWritingDirectionRightToLeft : CPWritingDirectionLeftToRight;
        _string = @"";
        _characters = [];
    }

    return self;
}

// MARK: -
// MARK: Range

/*
    Returns the range of the paragraph with its separator.
*/
- (CPRange)range
{
    return CPMakeRangeCopy(_range);
}

/*
    Returns the range of the control character that ends the paragraph. It is
    empty in a last paragraph without a separator.
*/
- (CPRange)separatorRange
{
    return CPMakeRangeCopy(_separatorRange);
}

// MARK: -
// MARK: Characters

- (CPRange)rangeOfCharacterAtIndex:(unsigned)anIndex
{
    return CPMakeRangeCopy([self _characterAtIndex:anIndex].range);
}

- (CPString)stringForCharacterAtIndex:(unsigned)anIndex
{
    var range = [self _characterAtIndex:anIndex].range;

    return _string.substr(range.location - _range.location, range.length);
}

/*
    Returns the action of a control character, or 0 for any other character.
*/
- (CPControlCharacterAction)actionAtIndex:(unsigned)anIndex
{
    return [self _characterAtIndex:anIndex].action;
}

- (BOOL)isAttachmentAtIndex:(unsigned)anIndex
{
    return [self _characterAtIndex:anIndex].isAttachment;
}

- (BOOL)isWhiteSpaceAtIndex:(unsigned)anIndex
{
    return [self _characterAtIndex:anIndex].isWhiteSpace;
}

// MARK: -
// MARK: Lines

/*
    Reports whether the character at anIndex is a line terminator, as determined by
    the typesetter's action for it.
*/
- (BOOL)endsLineAtIndex:(unsigned)anIndex
{
    return _CPIsLineEndAction([self actionAtIndex:anIndex]);
}

/*
    Returns whether a line can end before the character that begins at anIndex.
*/
- (BOOL)isBreakOpportunityAtIndex:(unsigned)anIndex
{
    var character = [self _characterAtIndex:anIndex];

    return !!character && character.canBeginLine && character.range.location === anIndex;
}

/*
    Returns the width for the character that begins at anIndex in a line that
    begins at aLineStart. Returns 0 for an index inside a character, a control
    character, and an attachment. The position in the line determines the width of
    a tab or an attachment.
*/
- (float)advancementAtIndex:(unsigned)anIndex inLineStartingAtIndex:(unsigned)aLineStart
{
    var character = [self _characterAtIndex:anIndex],
        segment = character.segment;

    if (!segment || anIndex !== character.range.location)
        return 0.0;

    // The browser draws each line separately, without kerning between two lines.
    if (aLineStart >= segment.location)
        return [self _advancementOfCharacter:character measuredFromIndex:aLineStart];

    return character.advancement;
}

// MARK: -
// MARK: Analysis

- (void)_readCharactersOfString:(CPString)aString fromIndex:(unsigned)aLocation typesetter:(CPTypesetter)aTypesetter
{
    var end = aLocation,
        separatorLength = 0;

    _characters = [];

    while (end < aString.length && !separatorLength)
    {
        var charCode = aString.charCodeAt(end),
            action = 0,
            length;

        if (_CPIsControlCharacter(charCode))
        {
            action = [aTypesetter actionForControlCharacterAtIndex:end];
            length = _CPIsIndexInsideLineEnd(aString, end + 1) ? 2 : 1;
        }
        else
            length = lengthOfCharacterAtIndex(aString, end);

        var character = new Character(charCode, CPMakeRange(end, length), action);

        for (var i = 0; i < length; i++)
            _characters.push(character);

        if (action === CPControlCharacterActionParagraphBreak)
            separatorLength = length;

        end += length;
    }

    _range = CPMakeRange(aLocation, end - aLocation);
    _separatorRange = CPMakeRange(end - separatorLength, separatorLength);
    _string = aString.substring(aLocation, end);
}

/*
    Divides the text into segments and measures its characters. A control
    character, an attachment, and a change of attributes end a segment, since the
    browser draws the text on both sides separately. Each space also ends a
    segment: CPString caches measured widths, and reuses them for a repeated word.
    A maximum of 64 characters limits the length of measured strings.
*/
- (void)_measureTextWithAttributesOfTextStorage:(CPTextStorage)aTextStorage
{
    var end = CPMaxRange(_range),
        attributesRange = CPMakeRange(0, 0),
        character,
        previousCharacter = nil,
        segment,
        segmentLength,
        font,
        spacing;

    for (var index = _range.location; index < end; index = CPMaxRange(character.range))
    {
        character = [self _characterAtIndex:index];

        if (character.action || character.isAttachment)
        {
            previousCharacter = nil;
            continue;
        }

        if (!CPLocationInRange(index, attributesRange))
        {
            var attributes = [aTextStorage attributesAtIndex:index effectiveRange:attributesRange];

            font = [_CPTextRun fontAndBaselineOffsetForAttributes:attributes textStorage:aTextStorage].font;
            spacing = [CPPlatformString _spacingForAttributes:attributes];
            previousCharacter = nil;
        }

        if (!previousCharacter || previousCharacter.isWhiteSpace || segmentLength === MaximumSegmentLength)
        {
            segment = new Segment(index, previousCharacter ? previousCharacter.range.location : index, font, spacing);
            segmentLength = 0;
        }

        character.segment = segment;
        character.advancement = [self _advancementOfCharacter:character measuredFromIndex:segment.measuringLocation];

        segmentLength++;
        previousCharacter = character;
    }
}

/*
    Marks the characters before which a line can end. Excludes two opportunities
    that the line break rules permit: after a soft hyphen, an invisible mark for
    hyphenation, since the typesetter inserts no visible hyphen, and between a
    space and an accent drawn over it, since both are one character.
*/
- (void)_findBreakOpportunities
{
    var opportunities = _CPLineBreakOpportunities(_string, _CPLineBreakWordStarts(_string));

    for (var i = 0; i < opportunities.length; i++)
    {
        var offset = opportunities[i],
            index = _range.location + offset,
            character = [self _characterAtIndex:index];

        if (character && character.range.location === index && _string.charCodeAt(offset - 1) !== SoftHyphen)
            character.canBeginLine = YES;
    }
}

/*
    Returns the Character that contains anIndex, or undefined at the end of the
    paragraph.
*/
- (JSObject)_characterAtIndex:(unsigned)anIndex
{
    return _characters[anIndex - _range.location];
}

/*
    Returns the width that a character adds to the text between anIndex and the
    character. The text must have the attributes of the character.
*/
- (float)_advancementOfCharacter:(JSObject)aCharacter measuredFromIndex:(unsigned)anIndex
{
    var segment = aCharacter.segment,
        start = anIndex - _range.location,
        precedingText = _string.substring(start, aCharacter.range.location - _range.location),
        text = _string.substring(start, CPMaxRange(aCharacter.range) - _range.location);

    return [text _widthWithFont:segment.font spacing:segment.spacing] -
           [precedingText _widthWithFont:segment.font spacing:segment.spacing];
}

@end
