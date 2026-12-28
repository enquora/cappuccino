/*
 *  CPTextView+Movement.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-26.
 *  Copyright David Richardson 2026.
 *  Based on original work by
 *  Daniel Boehringer on 27/12/2013.
 *  Copyright Daniel Boehringer 2013.
 *  Extensive code formatting and review by Andrew Hankinson
 *  Emmanuel Maillard on 27/02/2010.
 *  Copyright Emmanuel Maillard 2010.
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

@import "CPTextViewCore.j"

/*
    The commands that move the insertion point, or an end of the selection, from the keyboard. A command names a place,
    or a unit and a direction: 1 for forward or down, -1 for backward or up. One of these methods does the rest:

                                                Moves                           Extends the selection
        to a place                              -_moveToLocation:               -_growSelectionToLocation:direction:
        by a character, word or paragraph       -_moveByUnit:inDirection:       -_extendSelectionByUnit:inDirection:
        by a line                               -_moveByLineInDirection:        -_extendSelectionByLineInDirection:

    They do nothing if the text cannot be selected. The text storage knows where characters, words and paragraphs begin
    and end, and the layout manager knows it for lines.
*/
@implementation CPTextView (Movement)

// MARK: -
// MARK: By character

- (void)moveLeft:(id)sender
{
    [self _moveByUnit:CPSelectByCharacter inDirection:-1];
}

- (void)moveLeftAndModifySelection:(id)sender
{
    [self _extendSelectionByUnit:CPSelectByCharacter inDirection:-1];
}

- (void)moveRight:(id)sender
{
    [self _moveByUnit:CPSelectByCharacter inDirection:1];
}

- (void)moveRightAndModifySelection:(id)sender
{
    [self _extendSelectionByUnit:CPSelectByCharacter inDirection:1];
}

- (void)moveBackward:(id)sender
{
    [self moveLeft:sender];
}

- (void)moveBackwardAndModifySelection:(id)sender
{
    [self moveLeftAndModifySelection:sender];
}

// MARK: -
// MARK: By word

- (void)moveWordLeft:(id)sender
{
    [self _moveByUnit:CPSelectByWord inDirection:-1];
}

- (void)moveWordLeftAndModifySelection:(id)sender
{
    [self _extendSelectionByUnit:CPSelectByWord inDirection:-1];
}

- (void)moveWordRight:(id)sender
{
    [self _moveByUnit:CPSelectByWord inDirection:1];
}

- (void)moveWordRightAndModifySelection:(id)sender
{
    [self _extendSelectionByUnit:CPSelectByWord inDirection:1];
}

- (void)moveWordBackward:(id)sender
{
    [self moveWordLeft:sender];
}

- (void)moveWordBackwardAndModifySelection:(id)sender
{
    [self moveWordLeftAndModifySelection:sender];
}

- (void)moveWordForward:(id)sender
{
    [self moveWordRight:sender];
}

- (void)moveWordForwardAndModifySelection:(id)sender
{
    [self moveWordRightAndModifySelection:sender];
}

// MARK: -
// MARK: By line

- (void)moveUp:(id)sender
{
    [self _moveByLineInDirection:-1];
}

- (void)moveUpAndModifySelection:(id)sender
{
    [self _extendSelectionByLineInDirection:-1];
}

- (void)moveDown:(id)sender
{
    [self _moveByLineInDirection:1];
}

- (void)moveDownAndModifySelection:(id)sender
{
    [self _extendSelectionByLineInDirection:1];
}

// MARK: -
// MARK: By paragraph

- (void)moveParagraphBackward:(id)sender
{
    [self _moveByUnit:CPSelectByParagraph inDirection:-1];
}

- (void)moveParagraphBackwardAndModifySelection:(id)sender
{
    [self _extendSelectionByUnit:CPSelectByParagraph inDirection:-1];
}

- (void)moveParagraphForward:(id)sender
{
    [self _moveByUnit:CPSelectByParagraph inDirection:1];
}

- (void)moveParagraphForwardAndModifySelection:(id)sender
{
    [self _extendSelectionByUnit:CPSelectByParagraph inDirection:1];
}

// MARK: -
// MARK: To the ends of the line

/*
    The end of the selection that moved before also moves after a command for the left or right end of the line. After
    the commands for the ends of a paragraph or of the text, it is the end that the command moved.
*/

- (void)moveToLeftEndOfLine:(id)sender
{
    [self _moveToLocation:[self _startOfLineAtLocation:_selectionRange.location]];
}

- (void)moveToLeftEndOfLineAndModifySelection:(id)sender
{
    [self _growSelectionToLocation:[self _startOfLineAtLocation:_selectionRange.location] direction:_selectionDirection || -1];
}

- (void)moveToRightEndOfLine:(id)sender
{
    [self _moveToLocation:[self _rightEndOfLineAtLocation:_selectionRange.location]];
}

- (void)moveToRightEndOfLineAndModifySelection:(id)sender
{
    [self _growSelectionToLocation:[self _rightEndOfLineAtLocation:CPMaxRange(_selectionRange)] direction:_selectionDirection || 1];
}

// MARK: -
// MARK: To the ends of the paragraph

- (void)moveToBeginningOfParagraph:(id)sender
{
    [self _moveToLocation:[_textStorage _paragraphRangeForIndex:_selectionRange.location].location];
}

- (void)moveToBeginningOfParagraphAndModifySelection:(id)sender
{
    [self _growSelectionToLocation:[_textStorage _paragraphRangeForIndex:_selectionRange.location].location direction:-1];
}

/*
    2026-12-26: Problem: on an empty line, this command went to the end of the line above. Cause: it went to the start of
    the next paragraph and one character back, and on an empty line it only went back.
*/
- (void)moveToEndOfParagraph:(id)sender
{
    [self _moveToLocation:[_textStorage _endOfParagraphAtLocation:CPMaxRange(_selectionRange)]];
}

- (void)moveToEndOfParagraphAndModifySelection:(id)sender
{
    [self _growSelectionToLocation:[_textStorage _endOfParagraphAtLocation:CPMaxRange(_selectionRange)] direction:1];
}

// MARK: -
// MARK: To the ends of the text

- (void)moveToBeginningOfDocument:(id)sender
{
    [self _moveToLocation:0];
}

- (void)moveToBeginningOfDocumentAndModifySelection:(id)sender
{
    [self _growSelectionToLocation:0 direction:-1];
}

- (void)moveToEndOfDocument:(id)sender
{
    [self _moveToLocation:[_layoutManager numberOfCharacters]];
}

- (void)moveToEndOfDocumentAndModifySelection:(id)sender
{
    [self _growSelectionToLocation:[_layoutManager numberOfCharacters] direction:1];
}

// MARK: -
// MARK: What the commands have in common

/* @ignore
    Moves the insertion point to aLocation. Selected text is no longer selected.
*/
- (void)_moveToLocation:(int)aLocation
{
    if ([self isSelectable])
        [self _performSelectionFixupForRange:CPMakeRange(aLocation, 0)];
}

/* @ignore
    Moves the insertion point by a character, word or paragraph. If text is selected, it starts at the end of the
    selection in aDirection, and a move by a character only goes to that end.
*/
- (void)_moveByUnit:(CPSelectionGranularity)aUnit inDirection:(int)aDirection
{
    if (![self isSelectable])
        return;

    var location = aDirection > 0 ? CPMaxRange(_selectionRange) : _selectionRange.location;

    if (!_selectionRange.length || aUnit !== CPSelectByCharacter)
        location = [self _locationFromLocation:location byUnit:aUnit inDirection:aDirection];

    [self _moveToLocation:location];

    // FIXME: After the other commands, the insertion point can be out of sight. They have to scroll to it as well.
    if (aUnit === CPSelectByCharacter)
        [self scrollRangeToVisible:_selectionRange];
}

/* @ignore
    Moves one end of the selection by a character, word or paragraph. See -_fixedSelectionEndForDirection: for the
    choice of that end.
*/
- (void)_extendSelectionByUnit:(CPSelectionGranularity)aUnit inDirection:(int)aDirection
{
    if (![self isSelectable])
        return;

    var fixedEnd = [self _fixedSelectionEndForDirection:aDirection],
        movingEnd = [self _movingSelectionEndForDirection:aDirection],
        newEnd = [self _locationFromLocation:movingEnd byUnit:aUnit inDirection:aDirection];

    // As on the Mac, a word or paragraph that reaches past the fixed end stops there, see FrameSelection::modify in WebKit.
    if ((movingEnd < fixedEnd && newEnd > fixedEnd) || (movingEnd > fixedEnd && newEnd < fixedEnd))
        newEnd = fixedEnd;

    [self _selectFromFixedEnd:fixedEnd toMovingEnd:newEnd];

    // FIXME: The other commands have to scroll as well, see -_moveByUnit:inDirection:.
    if (aUnit === CPSelectByCharacter && aDirection < 0)
        [self scrollRangeToVisible:_selectionRange];
}

/* @ignore
    Moves the insertion point to the line above the start of the selection, or below its end, in the same column.
*/
- (void)_moveByLineInDirection:(int)aDirection
{
    if (![self isSelectable])
        return;

    var column = [self _columnForMovingFromLocation:_selectionRange.location],
        start = aDirection > 0 ? CPMaxRange(_selectionRange) : _selectionRange.location,
        location = [self _locationFromLocation:start byLineInDirection:aDirection atColumn:column];

    if (location === CPNotFound)
        return;

    [self _moveToLocation:location];
    _stickyXLocation = column;
    [self scrollRangeToVisible:CPMakeRange(location, 0)];
}

/* @ignore
    Moves one end of the selection to the line above or below it, in the same column.
*/
- (void)_extendSelectionByLineInDirection:(int)aDirection
{
    if (![self isSelectable])
        return;

    var fixedEnd = [self _fixedSelectionEndForDirection:aDirection],
        movingEnd = [self _movingSelectionEndForDirection:aDirection],
        column = [self _columnForMovingFromLocation:movingEnd],
        location = [self _locationFromLocation:movingEnd byLineInDirection:aDirection atColumn:column];

    if (location === CPNotFound)
        return;

    [self _selectFromFixedEnd:fixedEnd toMovingEnd:location];
    _stickyXLocation = column;
    [self scrollRangeToVisible:CPMakeRange(location, 0)];
}

// MARK: -
// MARK: Where the commands go

/* @ignore
    Returns the location that is one character, word or paragraph away from aLocation.
*/
- (int)_locationFromLocation:(int)aLocation byUnit:(CPSelectionGranularity)aUnit inDirection:(int)aDirection
{
    switch (aUnit)
    {
        case CPSelectByWord:
            return [_textStorage _locationOfWordFromLocation:aLocation direction:aDirection];

        case CPSelectByParagraph:
            return [_textStorage _locationOfParagraphFromLocation:aLocation direction:aDirection];

        default:
            return [_textStorage _locationOfCharacterFromLocation:aLocation direction:aDirection];
    }
}

/* @ignore
    Returns the location on the line above or below aLocation that is nearest to aColumn. If there is no line below, that
    is the end of the text that is laid out, and if there is no line above, \c CPNotFound.
*/
- (int)_locationFromLocation:(int)aLocation byLineInDirection:(int)aDirection atColumn:(float)aColumn
{
    if (aDirection < 0)
    {
        var lineStart = [self _startOfLineAtLocation:aLocation];

        return lineStart > 0 ? [self _locationAtColumn:aColumn onLineOfCharacterAtIndex:lineStart - 1] : CPNotFound;
    }

    var textEnd = [self _endOfLaidOutText];

    if (aLocation >= textEnd)
        return aLocation;

    var nextLine = CPMaxRange([[_layoutManager _lineFragmentForLocation:aLocation] range]);

    return nextLine < textEnd ? [self _locationAtColumn:aColumn onLineOfCharacterAtIndex:nextLine] : textEnd;
}

/* @ignore
    Returns the location on the line of the character at anIndex that is nearest to aColumn.

    2026-12-25: Problem: in text with line spacing, the Down arrow key went to the end of the text. Cause: the
    next line was expected 2 points below the line. The layout manager knows where each line is.

    2026-12-25: Problem: if the line above was wrapped and shorter, the Up arrow key went to the start of the
    line that it came from, and stayed there. Down passed over such a line. Cause: the place after a wrapped
    line is shown at the start of the next line. The insertion point now stays before the last character of the
    line, as it does with the command for the right end of the line.

    2026-12-25: Problem: Up and Down did not return to the left edge of a text container without line fragment
    padding. Cause: column 0 counted as no column.
*/
- (int)_locationAtColumn:(float)aColumn onLineOfCharacterAtIndex:(int)anIndex
{
    var fraction = [],
        lineRect = [_layoutManager lineFragmentRectForGlyphAtIndex:anIndex effectiveRange:nil],
        point = CGPointMake(aColumn, CGRectGetMinY(lineRect)),
        container = [_layoutManager textContainerForGlyphAtIndex:anIndex effectiveRange:nil],
        location = [_layoutManager glyphIndexForPoint:point inTextContainer:container fractionOfDistanceThroughGlyph:fraction];

    if (fraction[0] <= 0.5)
        return location;

    var locationAfter = [_textStorage _locationOfCharacterFromLocation:location direction:1],
        lineEnd = CPMaxRange([[_layoutManager _lineFragmentForLocation:anIndex] range]);

    return locationAfter === lineEnd && lineEnd < [self _endOfLaidOutText] ? location : locationAfter;
}

/* @ignore
    Returns the column that Up or Down goes to: a distance from the left edge of the text container. Successive commands
    keep the column of the first one, also with Shift. The first one takes the place of the insertion point at aLocation.

    2026-12-25: Problem: from the start of a line that was indented and centered or right-aligned, Up and Down
    went to another column. From the end of the text they went one letter too far to the left, and from the empty
    last line Up went to the end of the line above. After typing in a text view with a text container inset, they
    went too far to the right. Cause: the column was the location of a character, which is relative to its line
    for some characters and to the text container for others, or it was taken from the insertion point, which
    includes the inset. At the end of the text the insertion point stands after the character that was used.
*/
- (float)_columnForMovingFromLocation:(int)aLocation
{
    return _stickyXLocation === nil ? CGRectGetMinX([self _insertionPointRectAtLocation:aLocation]) : _stickyXLocation;
}

/* @ignore
    Returns the start of the line at aLocation. In text that is not laid out, that is the start of the last
    line, where the insertion point is shown.
*/
- (int)_startOfLineAtLocation:(int)aLocation
{
    if ([self _isOnEmptyLastLineAtLocation:aLocation])
        return [_layoutManager numberOfCharacters];

    var fragment = [_layoutManager _lineFragmentForLocation:[self _indexOfLaidOutCharacterAtLocation:aLocation]];

    return fragment ? [fragment range].location : aLocation;
}

/* @ignore
    Returns the end of the line at aLocation, before its line break if it has one. In text that is not laid
    out, that is aLocation.

    2026-12-24: Problem: in text after the maximum number of lines, the command that deletes to the end of the
    line deleted the text before the insertion point. Cause: the end of the last line was returned, which is
    before aLocation.
*/
- (int)_endOfLineAtLocation:(int)aLocation
{
    if (aLocation >= [self _endOfLaidOutText])
        return MIN(aLocation, [_layoutManager numberOfCharacters]);

    var fragment = [_layoutManager _lineFragmentForLocation:aLocation],
        end = fragment ? CPMaxRange([fragment range]) : aLocation;

    return end > aLocation && [_textStorage _isLineEndAtIndex:end - 1] ? end - 1 : end;
}

/* @ignore
    Returns where the insertion point is shown at the right end of the line at aLocation.

    FIXME: The place after a line that is wrapped is shown at the start of the next line, so stay before its last character.
*/
- (int)_rightEndOfLineAtLocation:(int)aLocation
{
    var end = [self _endOfLineAtLocation:aLocation];

    return [self _startOfLineAtLocation:end] > aLocation ? end - 1 : end;
}

@end
