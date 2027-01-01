/*
 *  _CPTextChangeCompletion.j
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

@import <Foundation/CPAttributedString.j>
@import <Foundation/CPObject.j>
@import <Foundation/CPRange.j>

@import "CPParagraphStyle.j"
@import "CPTextList.j"
@import "CPTextStorage.j"

/*
    Adds edits implied by the given replacements: the paragraph style of
    characters that join another paragraph, and the markers of renumbered list
    items. Operates on a copy of the affected paragraphs so the result is known
    before mutating the text.
*/
@implementation _CPTextChangeCompletion : CPObject
{
    unsigned            _location;          // of the copied paragraphs in the text
    CPAttributedString  _formerText;        // the copied paragraphs, unmodified
    CPAttributedString  _text;              // the copied paragraphs with all edits applied

    /*
        The differences between _formerText and _text, in ascending order. Each edit
        is an object:

        formerRange         The characters of _formerText that are replaced.
        newRange            The characters of _text that take their place.
        changesCharacters   NO if only attributes differ.

        Characters and attributes outside every edit are identical in both.
    */
    CPArray             _edits;

    CPRange             _selectionRange;    // in _text; may lie outside it
}

/*
    Computes all edits of aText that the given replacements require, including the
    implied ones.

    someReplacements    Objects with a range in aText and the text replacing it. At
                        least one is required; ranges are disjoint and ascending.
    aSelectionRange     The selection after someReplacements alone.
    numbersTextLists    NO for plain text, in which markers are ordinary characters.
*/
- (id)initWithText:(CPAttributedString)aText replacements:(CPArray)someReplacements selectionRange:(CPRange)aSelectionRange numbersTextLists:(BOOL)numbersTextLists
{
    if (self = [super init])
    {
        var copiedRange = [self _rangeAffectedByReplacements:someReplacements inText:aText],
            lengthChange = 0;

        _location = copiedRange.location;
        _formerText = [aText attributedSubstringFromRange:copiedRange];
        _text = [_formerText copy];
        _edits = [];
        _selectionRange = CPMakeRange(aSelectionRange.location - _location, aSelectionRange.length);

        for (var i = 0; i < someReplacements.length; i++)
        {
            var range = someReplacements[i].range,
                newText = someReplacements[i].text;

            [self _replaceCharactersInRange:CPMakeRange(range.location - _location + lengthChange, range.length) withAttributedString:newText];
            lengthChange += [newText length] - range.length;
        }

        [self _unifyParagraphStyles];

        if (numbersTextLists)
            [self _numberTextLists];
    }

    return self;
}

/*
    Returns the given and the implied replacements in ascending order, merged where
    they overlap. Their ranges refer to the text passed to the initializer.
*/
- (CPArray)replacements
{
    return _edits.map(function(anEdit)
    {
        return {
            range: CPMakeRange(_location + anEdit.formerRange.location, anEdit.formerRange.length),
            text: [_text attributedSubstringFromRange:anEdit.newRange],
            changesCharacters: anEdit.changesCharacters
        };
    });
}

/*
    Returns the selection passed to the initializer, adjusted for the implied edits
    so that it still encloses the same characters.
*/
- (CPRange)selectionRange
{
    return CPMakeRange(_location + _selectionRange.location, _selectionRange.length);
}

// MARK: -
// MARK: Editing the Copy

/*
    Returns a single character range covering all paragraphs whose style or marker
    the given replacements can affect. The range includes the paragraph preceding
    the first replacement; that paragraph's list may continue in the new text.
*/
- (CPRange)_rangeAffectedByReplacements:(CPArray)someReplacements inText:(CPAttributedString)aText
{
    var firstRange = someReplacements[0].range,
        lastRange = someReplacements[someReplacements.length - 1].range,
        start = [aText _paragraphRangeForIndex:firstRange.location].location,
        end = CPMaxRange([aText _paragraphRangeForIndex:CPMaxRange(lastRange)]);

    if (start > 0)
        start = [aText _paragraphRangeForIndex:start - 1].location;

    return [aText _rangeByAddingAdjacentTextListsToRange:CPMakeRange(start, end - start)];
}

/*
    Keeps the recorded edits disjoint, merging those that aRange overlaps; a
    replacement can name only characters of _formerText, not those inserted by
    another. aRange refers to _text.
*/
- (void)_replaceCharactersInRange:(CPRange)aRange withAttributedString:(CPAttributedString)aString
{
    var start = aRange.location,
        end = CPMaxRange(aRange),
        lengthChange = [aString length] - aRange.length,
        first = [self _numberOfEditsBeforeLocation:start],
        next = first;

    while (next < _edits.length && _edits[next].newRange.location < end)
        next++;

    if (first < next)
    {
        start = MIN(start, _edits[first].newRange.location);
        end = MAX(end, CPMaxRange(_edits[next - 1].newRange));
    }

    var formerStart = start - [self _lengthChangeOfEdits:first],
        formerEnd = end - [self _lengthChangeOfEdits:next],
        edit = {
            formerRange: CPMakeRange(formerStart, formerEnd - formerStart),
            newRange: CPMakeRange(start, end + lengthChange - start)
        };

    [_text replaceCharactersInRange:aRange withAttributedString:aString];
    edit.changesCharacters = [[_text string] substringWithRange:edit.newRange] !== [[_formerText string] substringWithRange:edit.formerRange];

    for (var i = next; i < _edits.length; i++)
        _edits[i].newRange.location += lengthChange;

    _edits.splice(first, next - first, edit);
}

/*
    Treats an edit ending at aLocation in _text as preceding it, preventing a
    replacement starting there from coalescing with it.
*/
- (unsigned)_numberOfEditsBeforeLocation:(unsigned)aLocation
{
    var count = 0;

    while (count < _edits.length && CPMaxRange(_edits[count].newRange) <= aLocation)
        count++;

    return count;
}

/*
    Returns the character length difference between _formerText and _text after
    the first aCount edits and before the next, supporting location translation
    between the two buffers.
*/
- (int)_lengthChangeOfEdits:(unsigned)aCount
{
    if (!aCount)
        return 0;

    var lastEdit = _edits[aCount - 1];

    return CPMaxRange(lastEdit.newRange) - CPMaxRange(lastEdit.formerRange);
}

/*
    Maps the character at anIndex in _text back to its index in _formerText, or
    returns CPNotFound if inserted by a prior edit.
*/
- (int)_formerIndexOfCharacterAtIndex:(unsigned)anIndex
{
    var count = [self _numberOfEditsBeforeLocation:anIndex],
        nextEdit = _edits[count];

    if (nextEdit && nextEdit.changesCharacters && nextEdit.newRange.location <= anIndex)
        return CPNotFound;

    return anIndex - [self _lengthChangeOfEdits:count];
}

// MARK: -
// MARK: Implied Edits

/*
    Records the replacement paragraph style as an edit for characters joining
    another paragraph so the inverse can restore the original; attribute fixing in
    text storage would otherwise assign the style without recording an edit.
*/
- (void)_unifyParagraphStyles
{
    [_text fixParagraphStyleAttributeInRange:CPMakeRange(0, [_text length])];

    // Iterate backward from the last edit; inserting edits shifts indices of later entries.
    for (var i = _edits.length - 1; i >= 0; i--)
    {
        var start = CPMaxRange(_edits[i].newRange),
            end = i + 1 < _edits.length ? _edits[i + 1].newRange.location : [_text length];

        if (start === end)
            continue;

        var style = [_text attribute:CPParagraphStyleAttributeName atIndex:start effectiveRange:nil],
            formerStyle = [_formerText attribute:CPParagraphStyleAttributeName atIndex:CPMaxRange(_edits[i].formerRange) effectiveRange:nil];

        if (style === formerStyle || [style isEqual:formerStyle])
            continue;

        var range = CPMakeRange(start, MIN(end, CPMaxRange([_text _paragraphRangeForIndex:start])) - start);

        [self _replaceCharactersInRange:range withAttributedString:[_text attributedSubstringFromRange:range]];
    }
}

/*
    Replaces markers inserted by the command and any subsequent markers whose
    ordinals shift, preserving contiguous list numbering.
*/
- (void)_numberTextLists
{
    var string = [_text string],
        markers = [_text _textListMarkersInRange:CPMakeRange(0, string.length)].filter(function(aMarker)
        {
            return string.substr(aMarker.range.location, aMarker.range.length) !== aMarker.marker;
        });

    if (!markers.length)
        return;

    // Maps the index of each character that is part of a correct marker to this marker.
    var formerString = [_formerText string],
        formerMarkers = {};

    [_formerText _textListMarkersInRange:CPMakeRange(0, formerString.length)].forEach(function(aMarker)
    {
        if (formerString.substr(aMarker.range.location, aMarker.range.length) !== aMarker.marker)
            return;

        for (var i = aMarker.range.location; i < CPMaxRange(aMarker.range); i++)
            formerMarkers[i] = aMarker.marker;
    });

    // Replace from the end, so that the earlier ranges stay valid.
    for (var i = markers.length - 1; i >= 0; i--)
    {
        var range = markers[i].range,
            marker = markers[i].marker;

        if (![self _canReplaceCharactersInRange:range byMarker:marker formerMarkers:formerMarkers])
            continue;

        var attributes = [_text attributesAtIndex:range.location effectiveRange:nil],
            selectionStart = _CPLocationAfterReplacement(_selectionRange.location, range, marker.length),
            selectionEnd = _CPLocationAfterReplacement(CPMaxRange(_selectionRange), range, marker.length);

        [self _replaceCharactersInRange:range withAttributedString:[[CPAttributedString alloc] initWithString:marker attributes:attributes]];
        _selectionRange = CPMakeRange(selectionStart, selectionEnd - selectionStart);
    }
}

/*
    Guards user text (such as a tab-delimited word at the head of an item or a
    typed number) from being overwritten as a marker. Reports whether aMarker
    may replace aRange: each character must be new or belong to a previously
    valid marker, and unless all are new, at least one such marker must differ
    from aMarker.
*/
- (BOOL)_canReplaceCharactersInRange:(CPRange)aRange byMarker:(CPString)aMarker formerMarkers:(JSObject)formerMarkers
{
    var isNew = YES,
        changesNumber = NO;

    for (var i = aRange.location; i < CPMaxRange(aRange); i++)
    {
        var formerIndex = [self _formerIndexOfCharacterAtIndex:i];

        if (formerIndex === CPNotFound)
            continue;

        if (!formerMarkers.hasOwnProperty(formerIndex))
            return NO;

        isNew = NO;
        changesNumber = changesNumber || formerMarkers[formerIndex] !== aMarker;
    }

    return isNew || changesNumber;
}

@end
