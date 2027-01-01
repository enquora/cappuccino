/*
 *  CPTextView+Selection.j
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
    The selected text, or the insertion point if no text is selected. Every change of the selection goes through
    -_setSelectedRange:affinity:stillSelecting:overwriteTypingAttributes:.
*/
@implementation CPTextView (Selection)

// MARK: -
// MARK: Setting the selection

/*!
    Selects all of the text, if it can be selected.
    @param sender the object that sends the message
*/
- (void)selectAll:(id)sender
{
    if ([self isSelectable])
    {
        [_caret stopBlinking];
        [self setSelectedRange:CPMakeRange(0, [_layoutManager numberOfCharacters])];
    }
}

/*!
    Selects a range of characters.
    @param range the characters to select. An empty range moves the insertion point.
*/
- (void)setSelectedRange:(CPRange)range
{
    [self setSelectedRange:range affinity:0 stillSelecting:NO];
}

/*!
    Selects a range of characters.
    @param range the characters to select. An empty range moves the insertion point.
    @param affinity has no effect. See \c -selectionAffinity.
    @param selecting \c YES while the user is still dragging the pointer. The delegate is then neither asked nor
           told, and the typing attributes stay as they are. The last message of a drag has \c NO.
*/
- (void)setSelectedRange:(CPRange)range affinity:(CPSelectionAffinity)affinity stillSelecting:(BOOL)selecting
{
    [self _setSelectedRange:range affinity:affinity stillSelecting:selecting overwriteTypingAttributes:YES];
}

/* @ignore
    Selects aRange. Updates the typing attributes only if
    overwritesTypingAttributes is YES.

    Ends a composition if the marked text does not contain aRange, for example when
    the user clicks elsewhere in the text. The marked text becomes ordinary text.
*/
- (void)_setSelectedRange:(CPRange)aRange affinity:(CPSelectionAffinity)anAffinity stillSelecting:(BOOL)isStillSelecting overwriteTypingAttributes:(BOOL)overwritesTypingAttributes
{
    if ([self hasMarkedText] && !CPEqualRanges(CPUnionRange(_markedRange, aRange), _markedRange))
        [self unmarkText];

    var newRange = [self _selectionRangeForRange:aRange stillSelecting:isStillSelecting],
        formerRange = _selectionRange;

    if (!CPEqualRanges(newRange, formerRange))
        _selectionRange = newRange;

    // Whoever extends the selection says afterwards which end moved.
    _selectionDirection = 0;

    /*
        2026-12-25: Problem: after a selection set in code, Up and Down went to the column of an earlier selection.
        Cause: each command that moves the insertion point stored the column itself, and a selection made in
        another way did not. Now every selection clears it, and only Up and Down put it back. WebKit does the same,
        see FrameSelection::setSelectionWithoutUpdatingAppearance and FrameSelection::modify.
    */
    _stickyXLocation = nil;

    [self _displaySelectionAfterRange:formerRange];

    if (!isStillSelecting)
        [self _didSelectRange:newRange afterRange:formerRange overwriteTypingAttributes:overwritesTypingAttributes];

    [[self inputContext] invalidateCharacterCoordinates];
}

/* @ignore
    Returns what is selected if aRange is to be: a part of the text, as the delegate wants it. If the delegate has no
    say, or while the pointer is down, that is aRange in whole characters, words or paragraphs.
*/
- (CPRange)_selectionRangeForRange:(CPRange)aRange stillSelecting:(BOOL)isStillSelecting
{
    var range = CPIntersectionRange(CPMakeRange(0, [_layoutManager numberOfCharacters]), aRange);

    if (!isStillSelecting && [self _delegateRespondsToWillChangeSelectionFromCharacterRangeToCharacterRange])
        return [self _sendDelegateWillChangeSelectionFromCharacterRange:_selectionRange
                                                       toCharacterRange:[self _rangeOfWholeCharactersInRange:range]];

    return [self selectionRangeForProposedRange:range granularity:[self selectionGranularity]];
}

/* @ignore
    Has the selection drawn, after formerRange was selected before.
*/
- (void)_displaySelectionAfterRange:(CPRange)formerRange
{
    if (!_selectionRange.length)
    {
        [self setNeedsDisplay:YES];
        return;
    }

    if (CPEqualRanges(_selectionRange, formerRange))
        return;

    // In a graphics context, the old highlight stays where nothing is drawn again.
    [_layoutManager invalidateDisplayForGlyphRange:formerRange];
    [_layoutManager invalidateDisplayForGlyphRange:_selectionRange];
}

/*
    Synchronizes the insertion point, typing attributes, ruler, panels, and extra
    line fragment with the new selection, and posts the notification of its
    change.
*/
- (void)_didSelectRange:(CPRange)aRange afterRange:(CPRange)formerRange overwriteTypingAttributes:(BOOL)overwritesTypingAttributes
{
    // Recognizes a selection made by dragging, since dragging changes formerRange before the mouse is released.
    var isNewSelection = !CPEqualRanges(aRange, formerRange) || (_mouseDownOldSelection && !CPEqualRanges(aRange, _mouseDownOldSelection));

    if ([self _isFirstResponder])
        [self updateInsertionPointStateAndRestartTimer:!aRange.length && ![_caret isBlinking]];

    if (isNewSelection)
    {
        if (overwritesTypingAttributes && _placeholderString == nil)
            [self setTypingAttributes:[self _typingAttributesForSelectionRange:aRange]];

        [self updateRuler];
        [self updateFontPanel];
    }

    // Updates the extra line fragment, whose attributes change when the insertion point reaches or leaves it.
    [_layoutManager _attributesForExtraLineFragmentDidChange:[self _attributesForExtraLineFragment]];

    if ([_textStorage length])
        [self _updateColorPanelWithColor:[self _textColorAtLocation:_selectionRange.location]];

    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextViewDidChangeSelectionNotification object:self];
}

/*!
    Returns the selected ranges. There is always one.
*/
- (CPArray)selectedRanges
{
    return [_selectionRange];
}

/*!
    Returns 0. In AppKit the affinity says whether the insertion point stands at the end of a wrapped line or at the
    start of the next one.
*/
- (CPSelectionAffinity)selectionAffinity
{
    return 0;
}

// MARK: -
// MARK: Characters, words and paragraphs

/*!
    Returns the range that is selected if the user selects \c proposedRange by characters, words or paragraphs.
    @param proposedRange a range of characters. The part of it outside the text does not count.
    @param granularity \c CPSelectByCharacter, \c CPSelectByWord or \c CPSelectByParagraph
*/
- (CPRange)selectionRangeForProposedRange:(CPRange)proposedRange granularity:(CPSelectionGranularity)granularity
{
    var textStorageLength = [_layoutManager numberOfCharacters];

    // The text is empty, or there is none.
    if (!textStorageLength)
        return CPMakeRange(0, 0);

    if (proposedRange.location >= textStorageLength)
        proposedRange = CPMakeRange(textStorageLength, 0);

    if (CPMaxRange(proposedRange) > textStorageLength)
        proposedRange.length = textStorageLength - proposedRange.location;

    switch (granularity)
    {
        case CPSelectByWord:
            return [_textStorage _rangeOfWordsInRange:proposedRange];

        case CPSelectByParagraph:
            /*
                The paragraphs at both ends and all between them. If the range ends at the start of a paragraph, that
                paragraph belongs to it.

                2026-12-26: Problem: a triple-click behind a last paragraph of one letter selected nothing. In a
                text with Windows line ends, the line feed was left out. Cause: the paragraph was found with a
                regular expression on three characters at a time.
            */
            return CPUnionRange([_textStorage _paragraphRangeForIndex:proposedRange.location],
                                [_textStorage _paragraphRangeForIndex:CPMaxRange(proposedRange)]);

        default:
            return [self _rangeOfWholeCharactersInRange:proposedRange];
    }
}

/* @ignore
    Returns aRange extended to whole characters. An insertion point inside a character moves to its start.
*/
- (CPRange)_rangeOfWholeCharactersInRange:(CPRange)aRange
{
    // At the end of the text, or without a text, there is no character to look at.
    if (aRange.location >= [_layoutManager numberOfCharacters])
        return CPMakeRange(aRange.location, 0);

    var range = [[_textStorage string] rangeOfComposedCharacterSequencesForRange:aRange];

    return aRange.length ? range : CPMakeRange(range.location, 0);
}

// MARK: -
// MARK: Extending the selection

- (void)_performSelectionFixupForRange:(CPRange)aSel
{
    aSel.location = MAX(0, aSel.location);

    if (CPMaxRange(aSel) > [_layoutManager numberOfCharacters])
        aSel = CPMakeRange([_layoutManager numberOfCharacters], 0);

    [self setSelectedRange:aSel];
}

/* @ignore
    Returns the end of the selection that stays while a Shift command moves the other end.

    A selection made with the pointer, with Select All or in code has no such end yet. The first
    command then keeps the end away from aDirection, which is 1 for forward and -1 for backward.
    WebKit has the same rule for the Mac, see FrameSelection::willBeModified and bug 25451.

    2026-12-23: Problem: Shift commands extended the selection from an unrelated place, and after
    Undo the command that deletes a word deleted other text. Cause: the end that stays was stored
    as a place in the text, and only some of the methods that change the selection updated it.
    Now each new selection starts without a direction.
*/
- (int)_fixedSelectionEndForDirection:(int)aDirection
{
    return (_selectionDirection || aDirection) > 0 ? _selectionRange.location : CPMaxRange(_selectionRange);
}

/* @ignore
    Returns the end of the selection that a Shift command moves, see
    -_fixedSelectionEndForDirection:.
*/
- (int)_movingSelectionEndForDirection:(int)aDirection
{
    return (_selectionDirection || aDirection) > 0 ? CPMaxRange(_selectionRange) : _selectionRange.location;
}

/* @ignore
    Selects the text between two locations. Shift commands then move the second one.
*/
- (void)_selectFromFixedEnd:(int)aFixedEnd toMovingEnd:(int)aMovingEnd
{
    var movingEnd = MIN(MAX(0, aMovingEnd), [_layoutManager numberOfCharacters]);

    [self _performSelectionFixupForRange:_MakeRangeFromAbs(aFixedEnd, movingEnd)];

    if (movingEnd !== aFixedEnd)
        _selectionDirection = movingEnd > aFixedEnd ? 1 : -1;
}

/* @ignore
    Extends the selection to aLocation, the start or end of a line, of a paragraph or of the
    text. As in NSTextView, the selection only grows, whichever end stayed before. Shift commands
    then move the end in aDirection. The method does nothing if the text cannot be selected.
*/
- (void)_growSelectionToLocation:(int)aLocation direction:(int)aDirection
{
    if (![self isSelectable])
        return;

    [self _performSelectionFixupForRange:CPUnionRange(CPMakeRange(aLocation, 0), _selectionRange)];
    _selectionDirection = aDirection;
}

@end
