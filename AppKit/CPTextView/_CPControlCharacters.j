/*
 *  _CPControlCharacters.j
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

/*
    A control character has no shape of its own. Its action determines its layout.
    ASCII has 33 control characters, among them the tab, the line feed, and the
    carriage return. Unicode adds 32 more, and two separators. The less familiar
    ones that end a line:

    U+000B  vertical tab            continues the paragraph on the next line
    U+000C  form feed               continues the paragraph in the next text
                                    container, if any, as the character advanced
                                    a printer to the next page
    U+0085  next line               continues the paragraph on the next line
    U+2028  line separator          continues the paragraph on the next line
    U+2029  paragraph separator     ends the paragraph
*/

@typedef CPControlCharacterAction
CPControlCharacterActionZeroAdvancement = 1 << 0;
CPControlCharacterActionWhitespace      = 1 << 1;
CPControlCharacterActionHorizontalTab   = 1 << 2;
CPControlCharacterActionLineBreak       = 1 << 3;
CPControlCharacterActionParagraphBreak  = 1 << 4;
CPControlCharacterActionContainerBreak  = 1 << 5;

function _CPIsControlCharacter(aCharCode)
{
    return aCharCode <= 0x1F ||
           (aCharCode >= 0x7F && aCharCode <= 0x9F) ||
           aCharCode === 0x2028 ||
           aCharCode === 0x2029;
}

function _CPDefaultActionForControlCharacter(aCharCode)
{
    switch (aCharCode)
    {
        case 0x09:      // tab
            return CPControlCharacterActionHorizontalTab;

        case 0x0A:      // line feed
        case 0x0D:      // carriage return
        case 0x2029:    // paragraph separator
            return CPControlCharacterActionParagraphBreak;

        case 0x0B:      // vertical tab
        case 0x85:      // next line
        case 0x2028:    // line separator
            return CPControlCharacterActionLineBreak;

        case 0x0C:      // form feed
            return CPControlCharacterActionContainerBreak;

        default:
            return CPControlCharacterActionZeroAdvancement;
    }
}

function _CPIsLineEndAction(anAction)
{
    return anAction === CPControlCharacterActionLineBreak ||
           anAction === CPControlCharacterActionParagraphBreak ||
           anAction === CPControlCharacterActionContainerBreak;
}

/*
    Reports whether a character's default action terminates its line.
*/
function _CPIsLineEndCharacter(aCharCode)
{
    return _CPIsLineEndAction(_CPDefaultActionForControlCharacter(aCharCode));
}

/*
    Reports whether a character's default action terminates its paragraph.
*/
function _CPIsParagraphEndCharacter(aCharCode)
{
    return _CPDefaultActionForControlCharacter(aCharCode) === CPControlCharacterActionParagraphBreak;
}

/*
    Returns the text a browser renders for aString, stripping control
    characters so CSS control-glyph rendering does not leak into the output.
*/
function _CPStringWithoutControlCharacters(aString)
{
    return aString.replace(/[\u0000-\u001F\u007F-\u009F\u2028\u2029]/g, "");
}

/*
    Returns whether anIndex lies between a carriage return and a line feed, which
    together are one line end.
*/
function _CPIsIndexInsideLineEnd(aString, anIndex)
{
    return aString.charCodeAt(anIndex - 1) === 0x0D && aString.charCodeAt(anIndex) === 0x0A;
}
