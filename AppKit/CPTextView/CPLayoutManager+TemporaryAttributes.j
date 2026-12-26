/*
 *  CPLayoutManager+TemporaryAttributes.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-26.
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

@import <Foundation/CPAttributedString.j>

@import "CPLayoutManagerCore.j"

/*
    Attributes that change how the text is drawn, but not the text. They are kept in an attributed string with the
    characters of the text storage, which moves them when the text changes. CPLayoutManager+Drawing.j draws them.
*/
@implementation CPLayoutManager (TemporaryAttributes)

/*!
    Gives characters temporary attributes, in place of those that they have.

    Temporary attributes change how the text is drawn, but not the text: the text storage does not have them, they are
    not copied or saved, and there is nothing to undo. An application uses them to underline misspelled words, to color
    the keywords of a programming language or to show the results of a search. If a character has an attribute with the
    same name in the text storage, the temporary one is drawn.

    Only attributes that do not affect the layout are drawn: \c CPForegroundColorAttributeName,
    \c CPBackgroundColorAttributeName, \c CPShadowAttributeName, and the styles and colors of underlines and
    strikethrough. Others are kept, for a subclass that draws them itself.

    Characters keep their temporary attributes when text before or after them changes. New characters have none, also
    between others that have some. If characters are changed in several places between \c -beginEditing and
    \c -endEditing of the text storage, all text from the first of these places to the last counts as new.

    They belong to this layout manager. Another one with the same text storage can have others.
    @param attrs the names and the values of the attributes
    @param charRange the range of the characters
    @exception CPRangeException if a part of the range is outside the text

    2026-12-25: Problem: temporary attributes had no effect. Cause: this method, the other ones that change them and
    \c -temporaryAttributesAtCharacterIndex:effectiveRange: were empty. The remaining methods were missing.
*/
- (void)setTemporaryAttributes:(CPDictionary)attrs forCharacterRange:(CPRange)charRange
{
    [_temporaryAttributes setAttributes:attrs range:charRange];
    [self invalidateDisplayForGlyphRange:charRange];
}

/*!
    Adds temporary attributes to those that characters have, see \c -setTemporaryAttributes:forCharacterRange:.
    @param attrs the names and the values of the attributes
    @param charRange the range of the characters
    @exception CPRangeException if a part of the range is outside the text
*/
- (void)addTemporaryAttributes:(CPDictionary)attrs forCharacterRange:(CPRange)charRange
{
    [_temporaryAttributes addAttributes:attrs range:charRange];
    [self invalidateDisplayForGlyphRange:charRange];
}

/*!
    Adds a temporary attribute to those that characters have, see \c -setTemporaryAttributes:forCharacterRange:.
    @param attrName the name of the attribute
    @param value its value
    @param charRange the range of the characters
    @exception CPRangeException if a part of the range is outside the text
*/
- (void)addTemporaryAttribute:(CPString)attrName value:(id)value forCharacterRange:(CPRange)charRange
{
    [self addTemporaryAttributes:@{attrName: value} forCharacterRange:charRange];
}

/*!
    Removes a temporary attribute from characters. They are then drawn with the attribute of the text storage again.
    @param attrName the name of the attribute
    @param charRange the range of the characters
    @exception CPRangeException if a part of the range is outside the text
*/
- (void)removeTemporaryAttribute:(CPString)attrName forCharacterRange:(CPRange)charRange
{
    [_temporaryAttributes removeAttribute:attrName range:charRange];
    [self invalidateDisplayForGlyphRange:charRange];
}

/*!
    Returns the temporary attributes of a character. Without any, the dictionary is empty.

    The layout manager reads the temporary attributes with this method when it draws the text. A subclass can override
    it to supply others.
    @param charIndex the index of the character
    @param effectiveCharRange returns a range of characters with the same temporary attributes. It is not always the
    longest one. May be \c nil.
*/
- (CPDictionary)temporaryAttributesAtCharacterIndex:(unsigned)charIndex effectiveRange:(CPRangePointer)effectiveCharRange
{
    return [_temporaryAttributes attributesAtIndex:charIndex effectiveRange:effectiveCharRange];
}

/*!
    Returns the temporary attributes of a character, and the longest range of characters that have the same ones.
    @param location the index of the character
    @param range returns the range. May be \c nil.
    @param rangeLimit the range to search. The one that is returned does not go beyond it.
*/
- (CPDictionary)temporaryAttributesAtCharacterIndex:(unsigned)location longestEffectiveRange:(CPRangePointer)range inRange:(CPRange)rangeLimit
{
    return [_temporaryAttributes attributesAtIndex:location longestEffectiveRange:range inRange:rangeLimit];
}

/*!
    Returns the value of a temporary attribute of a character, or \c nil if it does not have the attribute.
    @param attrName the name of the attribute
    @param location the index of the character
    @param range returns a range of characters with the same value, or without the attribute. It is not always the
    longest one. May be \c nil.
*/
- (id)temporaryAttribute:(CPString)attrName atCharacterIndex:(unsigned)location effectiveRange:(CPRangePointer)range
{
    return [[self temporaryAttributesAtCharacterIndex:location effectiveRange:range] objectForKey:attrName];
}

/*!
    Returns the value of a temporary attribute of a character, or \c nil if it does not have the attribute, and the
    longest range of characters with the same value, or without the attribute.
    @param attrName the name of the attribute
    @param location the index of the character
    @param range returns the range. May be \c nil.
    @param rangeLimit the range to search. The one that is returned does not go beyond it.
*/
- (id)temporaryAttribute:(CPString)attrName atCharacterIndex:(unsigned)location longestEffectiveRange:(CPRangePointer)range inRange:(CPRange)rangeLimit
{
    return [_temporaryAttributes attribute:attrName atIndex:location longestEffectiveRange:range inRange:rangeLimit];
}

// MARK: -
// MARK: Following the text

/* @ignore
    Removes all temporary attributes, for example because the layout manager gets another text.
*/
- (void)_removeAllTemporaryAttributes
{
    _temporaryAttributes = [[CPAttributedString alloc] initWithString:_textStorage ? [_textStorage string] : @""];
}

/* @ignore
    Makes the change of the text storage in the characters that hold the temporary attributes.
    @param aRange the range of the new characters
    @param aChange the number of characters that the change has added to the text
*/
- (void)_replaceCharactersOfTemporaryAttributesInRange:(CPRange)aRange changeInLength:(int)aChange
{
    var string = [_textStorage string];

    // A layout manager that was added during a group of changes began with the changed text.
    if (!string.length || [_temporaryAttributes length] + aChange !== string.length)
        [self _removeAllTemporaryAttributes];
    else
        [_temporaryAttributes replaceCharactersInRange:CPMakeRange(aRange.location, aRange.length - aChange)
                                  withAttributedString:[[CPAttributedString alloc] initWithString:[string substringWithRange:aRange]]];
}

@end
