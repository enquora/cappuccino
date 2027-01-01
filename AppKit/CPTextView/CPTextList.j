/*
 *  CPTextList.j
 *  AppKit
 *
 *  Created by David Richardson on 24/10/2026.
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
@import <Foundation/CPAttributedString.j>

@import "CPParagraphStyle.j"

/*
    CPTextListOptions
*/
CPTextListPrependEnclosingMarker = 1 << 0;

/*
    CPTextListMarkerFormat
*/
CPTextListMarkerBox                     = @"{box}";
CPTextListMarkerCheck                   = @"{check}";
CPTextListMarkerCircle                  = @"{circle}";
CPTextListMarkerDiamond                 = @"{diamond}";
CPTextListMarkerDisc                    = @"{disc}";
CPTextListMarkerHyphen                  = @"{hyphen}";
CPTextListMarkerSquare                  = @"{square}";
CPTextListMarkerLowercaseHexadecimal    = @"{lower-hexadecimal}";
CPTextListMarkerUppercaseHexadecimal    = @"{upper-hexadecimal}";
CPTextListMarkerOctal                   = @"{octal}";
CPTextListMarkerLowercaseAlpha          = @"{lower-alpha}";
CPTextListMarkerUppercaseAlpha          = @"{upper-alpha}";
CPTextListMarkerLowercaseLatin          = @"{lower-latin}";
CPTextListMarkerUppercaseLatin          = @"{upper-latin}";
CPTextListMarkerLowercaseRoman          = @"{lower-roman}";
CPTextListMarkerUppercaseRoman          = @"{upper-roman}";
CPTextListMarkerDecimal                 = @"{decimal}";

/*
    The characters that the unordered marker formats stand for.
*/
var CPTextListBulletCharacters = {
        "box":      "□",
        "check":    "✓",
        "circle":   "◦",
        "diamond":  "◆",
        "disc":     "•",
        "hyphen":   "⁃",
        "square":   "▪"
    },
    CPTextListPlaceholderPattern = /\{([a-z-]+)\}/;

/*
    Returns anItemNumber as a letter sequence: 1 is "a", 26 is "z", 27 is "aa".
*/
var _CPTextListAlphaString = function(anItemNumber)
{
    var result = "";

    while (anItemNumber > 0)
    {
        anItemNumber--;
        result = String.fromCharCode(97 + anItemNumber % 26) + result;
        anItemNumber = Math.floor(anItemNumber / 26);
    }

    return result;
};

/*
    Returns anItemNumber as a lowercase Roman numeral.
*/
var _CPTextListRomanString = function(anItemNumber)
{
    var values = [1000, 900, 500, 400, 100, 90, 50, 40, 10, 9, 5, 4, 1],
        numerals = ["m", "cm", "d", "cd", "c", "xc", "l", "xl", "x", "ix", "v", "iv", "i"],
        result = "";

    for (var i = 0; i < values.length; i++)
    {
        while (anItemNumber >= values[i])
        {
            result += numerals[i];
            anItemNumber -= values[i];
        }
    }

    return result;
};

/*!
    @ingroup appkit
    @class CPTextList

    A CPTextList describes one list in rich text: the format of its markers, its options and the
    number of its first item. A paragraph belongs to the lists in its paragraph style's
    \c textLists, outermost first. As in Cocoa, the markers are ordinary text at the start of
    each item: a tab, the marker and another tab, placed by the paragraph style's indents and
    tab stops. A list is identified by the object itself, so the paragraphs of one list share
    the same CPTextList.
*/
@implementation CPTextList : CPObject
{
    CPString    _markerFormat;
    unsigned    _listOptions;
    int         _startingItemNumber;
}

/*!
    Initialises a list.
    @param aFormat the marker format: one of the CPTextListMarker constants, optionally with
    text around it, such as \c @"({decimal})"
    @param aMask the list options, such as CPTextListPrependEnclosingMarker
*/
- (id)initWithMarkerFormat:(CPString)aFormat options:(unsigned)aMask
{
    return [self initWithMarkerFormat:aFormat options:aMask startingItemNumber:1];
}

/*!
    Initialises a list whose first item has the number anItemNumber.
*/
- (id)initWithMarkerFormat:(CPString)aFormat options:(unsigned)aMask startingItemNumber:(int)anItemNumber
{
    if (self = [super init])
    {
        _markerFormat = aFormat || CPTextListMarkerDisc;
        _listOptions = aMask;
        _startingItemNumber = anItemNumber;
    }

    return self;
}

/*!
    Returns the marker format.
*/
- (CPString)markerFormat
{
    return _markerFormat;
}

/*!
    Returns the list options.
*/
- (unsigned)listOptions
{
    return _listOptions;
}

/*!
    Returns the number of the list's first item. The default is 1.
*/
- (int)startingItemNumber
{
    return _startingItemNumber;
}

/*!
    Sets the number of the list's first item.
*/
- (void)setStartingItemNumber:(int)anItemNumber
{
    _startingItemNumber = anItemNumber;
}

/* @ignore
    Returns YES if the list has the marker format aFormat and the options aMask. The starting number does not count.
*/
- (BOOL)_hasMarkerFormat:(CPString)aFormat options:(unsigned)aMask
{
    return _markerFormat === aFormat && _listOptions === aMask;
}

/*!
    Returns \c YES if the markers are numbers or letters, and \c NO if they are bullets.
*/
- (BOOL)isOrdered
{
    var match = _markerFormat.match(CPTextListPlaceholderPattern);

    return !!match && !CPTextListBulletCharacters.hasOwnProperty(match[1]);
}

/*!
    Returns the marker for the item with the number anItemNumber, without the tabs around it.
    The marker format's placeholder is replaced by the bullet or the formatted number, and the
    text around the placeholder is kept.
*/
- (CPString)markerForItemNumber:(int)anItemNumber
{
    var match = _markerFormat.match(CPTextListPlaceholderPattern);

    if (!match)
        return _markerFormat;

    var name = match[1],
        marker;

    if (CPTextListBulletCharacters.hasOwnProperty(name))
        marker = CPTextListBulletCharacters[name];
    else
    {
        switch (name)
        {
            case "lower-hexadecimal":
                marker = anItemNumber.toString(16);
                break;

            case "upper-hexadecimal":
                marker = anItemNumber.toString(16).toUpperCase();
                break;

            case "octal":
                marker = anItemNumber.toString(8);
                break;

            case "lower-alpha":
            case "lower-latin":
                marker = anItemNumber > 0 ? _CPTextListAlphaString(anItemNumber) : String(anItemNumber);
                break;

            case "upper-alpha":
            case "upper-latin":
                marker = anItemNumber > 0 ? _CPTextListAlphaString(anItemNumber).toUpperCase() : String(anItemNumber);
                break;

            case "lower-roman":
                marker = anItemNumber > 0 ? _CPTextListRomanString(anItemNumber) : String(anItemNumber);
                break;

            case "upper-roman":
                marker = anItemNumber > 0 ? _CPTextListRomanString(anItemNumber).toUpperCase() : String(anItemNumber);
                break;

            default:
                marker = String(anItemNumber);
        }
    }

    return _markerFormat.replace(CPTextListPlaceholderPattern, marker);
}

/*
    Returns a list item's marker without surrounding tabs. With
    CPTextListPrependEnclosingMarker, prepends the enclosing item's marker to
    the item's own, for example "2.1.".

    someLists           The item's lists, outermost first.
    itemNumbers         The number of the current item of each list, by the list's
                        UID; a list without an item so far has its starting number.
*/
+ (CPString)_markerForTextLists:(CPArray)someLists itemNumbers:(JSObject)itemNumbers
{
    var marker = @"";

    for (var level = 0; level < someLists.length; level++)
    {
        var list = someLists[level],
            identifier = [list UID],
            itemNumber = itemNumbers.hasOwnProperty(identifier) ? itemNumbers[identifier] : [list startingItemNumber],
            markerOfLevel = [list markerForItemNumber:itemNumber];

        marker = ([list listOptions] & CPTextListPrependEnclosingMarker) ? marker + markerOfLevel : markerOfLevel;
    }

    return marker;
}

- (CPString)description
{
    return [super description] + " markerFormat=" + _markerFormat + " startingItemNumber=" + _startingItemNumber;
}

@end

var CPTextListMarkerFormatKey       = @"CPTextListMarkerFormat",
    CPTextListOptionsKey            = @"CPTextListOptions",
    CPTextListStartingItemNumberKey = @"CPTextListStartingItemNumber";

@implementation CPTextList (CPCoding)

- (id)initWithCoder:(CPCoder)aCoder
{
    if (self = [super init])
    {
        _markerFormat = [aCoder decodeObjectForKey:CPTextListMarkerFormatKey] || CPTextListMarkerDisc;
        _listOptions = [aCoder decodeIntForKey:CPTextListOptionsKey];
        _startingItemNumber = [aCoder containsValueForKey:CPTextListStartingItemNumberKey] ? [aCoder decodeIntForKey:CPTextListStartingItemNumberKey] : 1;
    }

    return self;
}

- (void)encodeWithCoder:(CPCoder)aCoder
{
    [aCoder encodeObject:_markerFormat forKey:CPTextListMarkerFormatKey];
    [aCoder encodeInt:_listOptions forKey:CPTextListOptionsKey];
    [aCoder encodeInt:_startingItemNumber forKey:CPTextListStartingItemNumberKey];
}

@end

@implementation CPAttributedString (CPTextListAdditions)

/* @ignore
    Returns the text lists of the paragraph that starts at aParagraphStart, outermost first.
*/
- (CPArray)_textListsOfParagraphAtIndex:(unsigned)aParagraphStart
{
    if (aParagraphStart >= [self length])
        return [];

    var paragraphStyle = [self attribute:CPParagraphStyleAttributeName atIndex:aParagraphStart effectiveRange:nil];

    return [paragraphStyle textLists] || [];
}

/* @ignore
    Returns the text lists of the paragraph before the one that starts at aParagraphStart. There are none before the
    first paragraph.
*/
- (CPArray)_textListsOfParagraphBeforeIndex:(unsigned)aParagraphStart
{
    if (aParagraphStart <= 0)
        return [];

    return [self _textListsOfParagraphAtIndex:[self _paragraphRangeForIndex:aParagraphStart - 1].location];
}

/*!
    Returns the range of the paragraphs that belong to aList, around anIndex. The paragraphs
    are contiguous: the range ends at the first paragraph on either side that does not belong
    to the list, at any level. Returns a range with the location CPNotFound if the paragraph
    at anIndex does not belong to aList.
*/
- (CPRange)rangeOfTextList:(CPTextList)aList atIndex:(unsigned)anIndex
{
    var paragraphRange = [self _paragraphRangeForIndex:anIndex];

    if (![[self _textListsOfParagraphAtIndex:paragraphRange.location] containsObjectIdenticalTo:aList])
        return CPMakeRange(CPNotFound, 0);

    var start = paragraphRange.location,
        end = CPMaxRange(paragraphRange),
        length = [self length];

    while (start > 0)
    {
        var previousRange = [self _paragraphRangeForIndex:start - 1];

        if (![[self _textListsOfParagraphAtIndex:previousRange.location] containsObjectIdenticalTo:aList])
            break;

        start = previousRange.location;
    }

    while (end < length)
    {
        var nextRange = [self _paragraphRangeForIndex:end];

        if (![[self _textListsOfParagraphAtIndex:nextRange.location] containsObjectIdenticalTo:aList])
            break;

        end = CPMaxRange(nextRange);
    }

    return CPMakeRange(start, end - start);
}

/*!
    Returns the number of the item of aList at anIndex. The items of a list are the paragraphs
    whose innermost list it is; paragraphs of lists nested in it do not count. For a paragraph
    of a nested list, the result is the number of the enclosing item. Returns 0 if the
    paragraph at anIndex does not belong to aList.
*/
- (int)itemNumberInTextList:(CPTextList)aList atIndex:(unsigned)anIndex
{
    var listRange = [self rangeOfTextList:aList atIndex:anIndex];

    if (listRange.location === CPNotFound)
        return 0;

    var end = CPMaxRange([self _paragraphRangeForIndex:anIndex]),
        paragraphRanges = [self _paragraphRangesInRange:CPMakeRange(listRange.location, end - listRange.location)],
        itemNumber = [aList startingItemNumber] - 1;

    for (var i = 0; i < paragraphRanges.length; i++)
        if ([[self _textListsOfParagraphAtIndex:paragraphRanges[i].location] lastObject] === aList)
            itemNumber++;

    return MAX(itemNumber, [aList startingItemNumber]);
}

/*
    Expands aParagraphsRange to the enclosing paragraph boundaries outside
    any list; list item numbering depends on all preceding items and governs
    all following items.
*/
- (CPRange)_rangeByAddingAdjacentTextListsToRange:(CPRange)aParagraphsRange
{
    var start = aParagraphsRange.location,
        end = CPMaxRange(aParagraphsRange),
        length = [self length];

    while (start > 0 && [self _textListsOfParagraphAtIndex:start].length)
        start = [self _paragraphRangeForIndex:start - 1].location;

    while (end < length && [self _textListsOfParagraphAtIndex:end].length)
        end = CPMaxRange([self _paragraphRangeForIndex:end]);

    return CPMakeRange(start, end - start);
}

/*
    Computes the required marker for each item in aParagraphsRange to preserve
    contiguous list numbering. Returns an entry for each existing marker with
    its range and replacement string, including both tabs. Counts items without
    a marker without returning entries. Starts counting at the first paragraph,
    which must be outside any list or the first item of its list.
*/
- (CPArray)_textListMarkersInRange:(CPRange)aParagraphsRange
{
    var paragraphRanges = [self _paragraphRangesInRange:aParagraphsRange],
        markers = [],
        outermostList = nil,
        itemNumbers = {};

    for (var i = 0; i < paragraphRanges.length; i++)
    {
        var lists = [self _textListsOfParagraphAtIndex:paragraphRanges[i].location];

        // Nested lists continue their count across the items of the outermost list, but not beyond it.
        if (![lists containsObjectIdenticalTo:outermostList])
        {
            outermostList = lists[0];
            itemNumbers = {};
        }

        if (!lists.length)
            continue;

        var list = lists[lists.length - 1],
            identifier = [list UID];

        itemNumbers[identifier] = itemNumbers.hasOwnProperty(identifier) ? itemNumbers[identifier] + 1 : [list startingItemNumber];

        var markerRange = [self _textListMarkerRangeInParagraphRange:paragraphRanges[i]];

        if (markerRange)
            markers.push({
                    range: markerRange,
                    marker: "\t" + [CPTextList _markerForTextLists:lists itemNumbers:itemNumbers] + "\t"
                });
    }

    return markers;
}

/*
    Returns the range of an item's marker from its leading tab through its
    trailing tab, or nil for items without a marker and for paragraphs outside
    any list, whose leading tabs are literal text.
*/
- (CPRange)_textListMarkerRangeInParagraphRange:(CPRange)aParagraphRange
{
    var string = [self string],
        start = aParagraphRange.location;

    if (![self _textListsOfParagraphAtIndex:start].length || string.charAt(start) !== "\t")
        return nil;

    for (var i = start + 1; i < CPMaxRange(aParagraphRange); i++)
        if (string.charAt(i) === "\t")
            return CPMakeRange(start, i - start + 1);

    return nil;
}

/*
    Advances past an item's marker to the start of its text, returning the
    location after the marker or the paragraph start if no marker is present.
*/
- (unsigned)_startOfTextInParagraphRange:(CPRange)aParagraphRange
{
    var markerRange = [self _textListMarkerRangeInParagraphRange:aParagraphRange];

    return markerRange ? CPMaxRange(markerRange) : aParagraphRange.location;
}

@end
