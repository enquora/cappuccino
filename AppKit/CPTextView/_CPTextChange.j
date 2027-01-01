/*
 *  _CPTextChange.j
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
@import <Foundation/CPException.j>
@import <Foundation/CPObject.j>
@import <Foundation/CPRange.j>

@import "_CPTextChangeCompletion.j"

/*
    Represents an edit together with the paragraph styles and list markers that it
    implies, so that they can be refused, applied, and undone only as a whole.
    Immutable; includes the resulting selection and its own inverse. Each
    replacement is an object:

    range               The characters to replace, in the original text.
    text                The attributed string that takes their place.
    changesCharacters   NO if only attributes differ.
*/
@implementation _CPTextChange : CPObject
{
    CPArray         _replacements   @accessors(readonly, property=replacements);    // disjoint, in text order
    CPRange         _selectionRange @accessors(readonly, property=selectionRange);  // in the resulting text
    unsigned        _textLength;                                                    // of the original text
    _CPTextChange   _reverseChange  @accessors(readonly, property=reverseChange);
}

/*
    Completes the given replacements with the styles and markers implied by them,
    leaving aText unmodified.

    aSelectionRange     The present selection, which the inverse restores.
    someReplacements    Objects with a range in aText and the text replacing it.
                        Ranges are disjoint and ascending; insertions at the same
                        location are applied in the given order.
    aNewSelectionRange  The selection after someReplacements alone. It keeps its
                        characters as preceding markers grow or shrink.
    numbersTextLists    NO for plain text, in which markers are ordinary characters.
*/
- (id)initWithText:(CPAttributedString)aText
       selectionRange:(CPRange)aSelectionRange
         replacements:(CPArray)someReplacements
    newSelectionRange:(CPRange)aNewSelectionRange
     numbersTextLists:(BOOL)numbersTextLists
{
    var end = 0;

    for (var i = 0; i < someReplacements.length; i++)
    {
        var range = someReplacements[i].range;

        if (range.location < end || CPMaxRange(range) > [aText length])
            [CPException raise:CPInvalidArgumentException
                        reason:@"the range " + CPStringFromRange(range) + @" overlaps or precedes the one before it, or is not within the text"];

        end = CPMaxRange(range);
    }

    var replacements = someReplacements.filter(function(aReplacement)
        {
            return aReplacement.range.length || [aReplacement.text length];
        }),
        newSelectionRange = CPMakeRangeCopy(aNewSelectionRange);

    if (replacements.length)
    {
        var completion = [[_CPTextChangeCompletion alloc] initWithText:aText
                                                          replacements:replacements
                                                        selectionRange:newSelectionRange
                                                      numbersTextLists:numbersTextLists];

        replacements = [completion replacements];
        newSelectionRange = [completion selectionRange];
    }

    if (self = [self _initWithReplacements:replacements selectionRange:newSelectionRange textLength:[aText length]])
    {
        _reverseChange = [self _changeRestoringText:aText selectionRange:aSelectionRange];
        _reverseChange._reverseChange = self;
    }

    return self;
}

- (id)_initWithReplacements:(CPArray)someReplacements selectionRange:(CPRange)aSelectionRange textLength:(unsigned)aLength
{
    if (self = [super init])
    {
        _replacements = someReplacements;
        _selectionRange = aSelectionRange;
        _textLength = aLength;
    }

    return self;
}

/*
    Returns the inverse change restoring aText after this change is applied;
    each replacement's new text sits at its original location shifted by the
    cumulative length delta of preceding replacements.
*/
- (_CPTextChange)_changeRestoringText:(CPAttributedString)aText selectionRange:(CPRange)aSelectionRange
{
    var lengthChange = 0,
        replacements = _replacements.map(function(aReplacement)
        {
            var range = aReplacement.range,
                newRange = CPMakeRange(range.location + lengthChange, [aReplacement.text length]);

            lengthChange += newRange.length - range.length;

            return {
                range: newRange,
                text: [aText attributedSubstringFromRange:range],
                changesCharacters: aReplacement.changesCharacters
            };
        });

    return [[_CPTextChange alloc] _initWithReplacements:replacements
                                         selectionRange:CPMakeRangeCopy(aSelectionRange)
                                             textLength:_textLength + lengthChange];
}

/*
    Applies all replacements to aText as a single edit group. Raises an
    exception before any mutation if aText's length differs from the text the
    change targets, where its ranges would address wrong or out-of-bounds
    characters.
*/
- (void)makeInText:(CPAttributedString)aText
{
    if ([aText length] !== _textLength)
        [CPException raise:CPInvalidArgumentException
                    reason:@"a change of a text of " + _textLength + @" characters cannot be made in a text of " + [aText length]];

    [aText beginEditing];

    // Replace from the end, so that the earlier ranges stay valid.
    for (var i = _replacements.length - 1; i >= 0; i--)
    {
        var replacement = _replacements[i];

        if (replacement.changesCharacters)
            [aText replaceCharactersInRange:CPMakeRangeCopy(replacement.range) withAttributedString:replacement.text];
        else
            [self _setAttributesOfText:aText fromString:replacement.text atLocation:replacement.range.location];
    }

    [aText endEditing];
}

/*
    Changes attributes without replacing characters; replacing characters drops
    temporary attributes on the layout manager, such as spelling-error
    underlines.
*/
- (void)_setAttributesOfText:(CPAttributedString)aText fromString:(CPAttributedString)aString atLocation:(unsigned)aLocation
{
    var index = 0,
        length = [aString length];

    while (index < length)
    {
        var effectiveRange = CPMakeRange(index, 0),
            attributes = [aString attributesAtIndex:index effectiveRange:effectiveRange],
            end = CPMaxRange(effectiveRange);

        [aText setAttributes:attributes range:CPMakeRange(aLocation + index, end - index)];
        index = end;
    }
}

@end
