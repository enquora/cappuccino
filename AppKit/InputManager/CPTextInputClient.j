/*
 *  CPTextInputClient.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-29.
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

@class CPAttributedString

/*!
    @ingroup appkit
    @protocol CPTextInputClient

    A view that draws and edits its own text must adopt this protocol. Other views
    receive key presses, but no text: text composed from several key presses, such
    as a Japanese word or an accent typed with two keys, and text entered without
    a key press do not reach them. A view that responds only to individual keys,
    such as the arrow keys, need not adopt the protocol.

    The messages are sent by the input context of the view, which
    -[CPView inputContext] returns. In addition to implementing the required
    methods, the view must:

    - pass each key press that it receives in \c keyDown: to its input context,
      with -[CPTextInputContext handleEvent:]
    - report each change of its text, its selection, or the position of its
      characters, with -[CPTextInputContext invalidateCharacterCoordinates]
    - draw marked text, the provisional text of a composition, as part of its own
      text

    Unless stated otherwise, ranges refer to the text of the view, including the
    marked text.
*/
@protocol CPTextInputClient <CPObject>

@required

/*!
    Inserts text and ends the composition, if any.
    @param aString a CPString or CPAttributedString
    @param replacementRange the text to replace. With the location CPNotFound,
           the marked text or, if there is none, the selection.
*/
- (void)insertText:(id)aString replacementRange:(CPRange)replacementRange;

/*!
    Performs a command, such as \c deleteBackward:.
    @param aSelector the action method of the command
*/
- (void)doCommandBySelector:(SEL)aSelector;

/*!
    Inserts marked text, or replaces the existing marked text.
    @param aString a CPString or CPAttributedString. An empty string removes the
           marked text.
    @param selectedRange the new selection, relative to the beginning of
           \c aString
    @param replacementRange the text to replace. With the location CPNotFound,
           the marked text or, if there is none, the selection.
*/
- (void)setMarkedText:(id)aString selectedRange:(CPRange)selectedRange replacementRange:(CPRange)replacementRange;

/*!
    Converts the marked text, if any, to ordinary text.
*/
- (void)unmarkText;

/*!
    Returns the selection. An empty range is the insertion point. The location
    is CPNotFound if there is neither.
*/
- (CPRange)selectedRange;

/*!
    Returns the range of the marked text. The location is CPNotFound if there is
    none.
*/
- (CPRange)markedRange;

/*!
    Returns whether the view has marked text.
*/
- (BOOL)hasMarkedText;

/*!
    Returns a part of the text, or nil if it is unavailable.
    @param aRange the requested range
    @param actualRange if not nil, receives the range of the returned text, which
           can differ from the requested range
*/
- (CPAttributedString)attributedSubstringForProposedRange:(CPRange)aRange actualRange:(CPRangePointer)actualRange;

/*!
    Returns the names of the attributes that the view supports in marked text.
*/
- (CPArray)validAttributesForMarkedText;

/*!
    Returns the rectangle that encloses the first line of a range, in screen
    coordinates. The width of the rectangle is 0 for an empty range.
    @param aRange the range
    @param actualRange if not nil, receives the range of the characters within
           the rectangle
*/
- (CGRect)firstRectForCharacterRange:(CPRange)aRange actualRange:(CPRangePointer)actualRange;

/*!
    Returns the index of the character nearest to a point.
    @param aPoint a point in screen coordinates
*/
- (unsigned)characterIndexForPoint:(CGPoint)aPoint;

@optional

/*!
    Returns the entire text. Implemented by a view that returns it in constant
    time; the input context then reads the text more efficiently.
*/
- (CPAttributedString)attributedString;

@end
