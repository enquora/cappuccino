/*
 *  CPLayoutManager+Layout.j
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

@import <Foundation/CPException.j>

@import "CPLayoutManagerCore.j"

@global CPTextStorageEditedCharacters

@class CPTextContainer

/*
    Confines each layout to the paragraphs that contain or adjoin a change, and
    reuses the other lines of the preceding layout.

    Accumulates changes until the next layout without adjusting any line, keeping
    only the lengths of the unchanged text before and after them. Until then,
    only the lines within the unchanged prefix count as valid, since later ones
    have ranges in the former text.
*/
@implementation CPLayoutManager (Layout)

// MARK: -
// MARK: Layout on demand

/*!
    Lays out the text of a range, if its layout is invalid. The other methods whose names begin with
    \c ensureLayout do the same for a range of glyphs, a text container and an area.

    Each of them lays out all text whose layout is invalid. The methods that return a position or a range do
    this on their own, unless their documentation says otherwise.

    Nothing is laid out between \c -beginEditing and \c -endEditing of the text storage. Until then, the
    layout is that of the text before the changes.
    @param aRange the range of the characters
*/
- (void)ensureLayoutForCharacterRange:(CPRange)aRange
{
    [self _ensureLayout];
}

/*!
    Lays out the text of a range of glyphs, if its layout is invalid. See \c -ensureLayoutForCharacterRange:.
    @param aRange the range of the glyphs
*/
- (void)ensureLayoutForGlyphRange:(CPRange)aRange
{
    [self _ensureLayout];
}

/*!
    Lays out the text in a text container, if its layout is invalid. See \c -ensureLayoutForCharacterRange:.
    @param aContainer the text container
*/
- (void)ensureLayoutForTextContainer:(CPTextContainer)aContainer
{
    [self _ensureLayout];
}

/*!
    Lays out the text in an area of a text container, if its layout is invalid. See
    \c -ensureLayoutForCharacterRange:.
    @param aRect the area, in the coordinate system of the text container
    @param aContainer the text container
*/
- (void)ensureLayoutForBoundingRect:(CGRect)aRect inTextContainer:(CPTextContainer)aContainer
{
    [self _ensureLayout];
}

/* @ignore
    Lays the text out if its layout has been invalidated. A method that needs the lines sends this message
    first. The typesetter uses the same methods, and gets the lines as they are during its layout.

    After an exception, nothing is laid out here until the next change or invalidation. The text view asks for
    positions whenever it is drawn, and an exception that is raised again each time would stop the drawing of
    all windows.
*/
- (void)_ensureLayout
{
    if (!_hasInvalidLayout || _isValidatingLayoutAndGlyphs || !_textStorage || ![_textContainers count] || [_textStorage _isEditing])
        return;

    [self _layOutAllText];
}

/*!
    Returns the index of the first character that is not laid out, or the number of characters if all of them
    are. Text is not laid out if it comes after the maximum number of lines of the last text container, or if
    its layout has been invalidated. This method does not lay it out.
*/
- (unsigned)firstUnlaidCharacterIndex
{
    return MIN([self _endOfValidLineFragments], [self numberOfCharacters]);
}

/*
    Returns the end of the last valid line: after an invalidation, the start of
    the paragraph that contains the last character of the unchanged prefix,
    since a line feed inserted after a carriage return joins its separator.
*/
- (unsigned)_endOfValidLineFragments
{
    var end = _lineFragments.length ? CPMaxRange([[_lineFragments lastObject] range]) : 0;

    if (!_hasInvalidLayout || !end)
        return end;

    return [_textStorage _paragraphRangeForIndex:MAX(0, MIN(_unchangedPrefixLength, end) - 1)].location;
}

// MARK: -
// MARK: Invalid layout

/*!
    Does the same as \c -invalidateLayoutForCharacterRange:actualCharacterRange:, whatever \c flag is.
    Deprecated in Cocoa.
*/
- (void)invalidateLayoutForCharacterRange:(CPRange)aRange isSoft:(BOOL)flag actualCharacterRange:(CPRangePointer)actualCharRange
{
    [self invalidateLayoutForCharacterRange:aRange actualCharacterRange:actualCharRange];
}

/*!
    Marks the layout of a range of characters as invalid. This is needed after a change that the text storage
    does not know of, such as a new size of a view in the text.

    The text is not laid out here. That happens when a method needs the layout, and at the latest before the
    text views are drawn.
    @param aRange the range of the characters
    @param actualCharRange returns the range that has become invalid. It goes on to the end of the text. May be
    \c nil.
*/
- (void)invalidateLayoutForCharacterRange:(CPRange)aRange actualCharacterRange:(CPRangePointer)actualCharRange
{
    var length = [self numberOfCharacters];

    _unchangedPrefixLength = MIN(_unchangedPrefixLength, MAX(0, aRange.location));
    _unchangedSuffixLength = MIN(_unchangedSuffixLength, MAX(0, length - CPMaxRange(aRange)));
    _hasInvalidLayout = YES;

    [[self _textViews] makeObjectsPerformSelector:@selector(setNeedsLayout)];

    var start = [self firstUnlaidCharacterIndex];

    _CPReturnRangeByReference(CPMakeRange(start, length - start), actualCharRange);

    [self _sendDelegateDidInvalidateLayout];
}

/*
    Keeps the extra line fragment's layout current with someAttributes, the
    attributes for text typed on it. Must be sent whenever these may have changed,
    since the line has no characters whose edits would invalidate its layout.
    Equal attributes leave the layout valid, sparing a layout pass each time the
    insertion point moves.
*/
- (void)_attributesForExtraLineFragmentDidChange:(CPDictionary)someAttributes
{
    var attributes = _extraLineFragment ? _extraLineFragment.attributes : nil;

    if (attributes && ![attributes isEqualToDictionary:someAttributes])
        [self invalidateLayoutForCharacterRange:CPMakeRange([self numberOfCharacters], 0) actualCharacterRange:nil];
}

- (void)invalidateDisplayForGlyphRange:(CPRange)range
{
    [_lineFragments _objectsAroundGlyphRange:range].forEach(function(aFragment)
    {
        var textView = [[aFragment textContainer] textView],
            origin = [textView textContainerOrigin];

        if (textView)
            [textView setNeedsDisplayInRect:CGRectOffset([aFragment fragmentRect], origin.x, origin.y)];
    });
}

- (void)textStorage:(CPTextStorage)textStorage edited:(unsigned)mask range:(CPRange)charRange changeInLength:(int)delta invalidatedRange:(CPRange)invalidatedRange
{
    // Prevents lines already stored from keeping the character ranges of the former text.
    if (_isValidatingLayoutAndGlyphs)
        [CPException raise:CPInternalInconsistencyException reason:@"The text must not change during its layout."];

    // charRange can also hold characters of which only the attributes have changed.
    if (mask & CPTextStorageEditedCharacters)
    {
        var editedRange = [textStorage _rangeOfEditedCharacters];

        [self _replaceCharactersOfTemporaryAttributesInRange:editedRange changeInLength:delta];

        [self _textViews].forEach(function(aTextView)
        {
            [aTextView _textStorageDidReplaceCharactersInRange:editedRange changeInLength:delta];
        });
    }

    // Includes characters of which only the attributes were fixed, which charRange omits.
    [self invalidateLayoutForCharacterRange:invalidatedRange actualCharacterRange:nil];

    // Covers the former text as well, which can be longer than the present one.
    var start = [self firstUnlaidCharacterIndex],
        end = MAX(_laidOutTextLength, [_textStorage length]);

    // Redraws the area of the old lines too, invalidating it before the layout discards their rectangles.
    [self invalidateDisplayForGlyphRange:CPMakeRange(start, end - start)];
    start = MIN(start, [self _validateLayoutAndGlyphs]);

    [[self _textViews] makeObjectsPerformSelector:@selector(sizeToFit)];
    [self invalidateDisplayForGlyphRange:CPMakeRange(start, end - start)];
}

/*
    Discards all lines, also from the text views, and lays out nothing on demand
    until the sender, having connected the text objects, lays out the text.
    During a layout, invalidates the entire text for the next one instead, since
    the typesetter continues after the lines it has stored.
*/
- (void)_removeAllLineFragments
{
    if (_isValidatingLayoutAndGlyphs)
    {
        [self invalidateLayoutForCharacterRange:CPMakeRange(0, [self numberOfCharacters]) actualCharacterRange:nil];
        return;
    }

    [_lineFragments makeObjectsPerformSelector:@selector(removeFromTextView)];

    _lineFragments = [[CPMutableArray alloc] init];
    _extraLineFragment = nil;
    _laidOutTextLength = 0;
    _unchangedPrefixLength = 0;
    _unchangedSuffixLength = 0;
    _hasInvalidLayout = NO;
}

// MARK: -
// MARK: Layout

/* @ignore
    Lays out all text that is not laid out, and fits the text views to it.
*/
- (void)_layOutAllText
{
    [self _sendDelegateDidInvalidateLayout];
    [self _validateLayoutAndGlyphs];

    [self _textViews].forEach(function(aTextView)
    {
        [aTextView sizeToFit];
        [aTextView setNeedsDisplay:YES];
    });
}

/*
    Lays out all text without a valid layout, and tells the delegate. Returns
    the index of the first character laid out, or the length of the text if
    nothing was laid out.
*/
- (unsigned)_validateLayoutAndGlyphs
{
    if (_isValidatingLayoutAndGlyphs || !_textStorage || ![_textContainers count] || (_lineFragments.length && !_hasInvalidLayout))
        return [self numberOfCharacters];

    var start = [self _layOutInvalidText];

    // Leaves the notification to the next layout if this one was invalidated while in flight.
    if (!_hasInvalidLayout)
        [self _sendDelegateDidCompleteLayoutFromCharacterAtIndex:start];

    return start;
}

/*
    Lays out the paragraphs that contain or adjoin a change, then reuses the
    lines after them or lays out the remaining text. Returns the index at which
    the typesetter began.

    Discards all lines after an exception, since the last ones can be
    incomplete; the next change or invalidation then lays out the entire text.
*/
- (unsigned)_layOutInvalidText
{
    var length = [_textStorage length],
        changeInLength = length - _laidOutTextLength,
        start = [self _endOfValidLineFragments],
        // Catches a line feed that a new carriage return joins, by including one character of the unchanged suffix.
        end = MIN(length, length - _unchangedSuffixLength + 1),
        laidOutRange = nil,
        isComplete = NO;

    _isValidatingLayoutAndGlyphs = YES;
    _numberOfLayouts++;

    // Defers an invalidation during this layout to the next one, by resetting before the typesetter starts.
    _hasInvalidLayout = NO;
    _laidOutTextLength = length;
    _unchangedPrefixLength = length;
    _unchangedSuffixLength = length;

    try
    {
        // Discards the old lines of an emptied text, which no new line would replace.
        if (!length)
            [self _takeOutLineFragmentsFromGlyphAtIndex:0];

        laidOutRange = [_typesetter layoutCharactersInRange:CPMakeRange(start, end - start) forLayoutManager:self maximumNumberOfLineFragments:-1];

        var nextIndex = CPMaxRange(laidOutRange);

        // Completes the layout unless the typesetter stopped early, having filled the text containers.
        if (nextIndex >= end && nextIndex < length && ![self _reuseLineFragmentsFromGlyphAtIndex:nextIndex changeInLength:changeInLength])
            [_typesetter layoutCharactersInRange:CPMakeRange(nextIndex, length - nextIndex) forLayoutManager:self maximumNumberOfLineFragments:-1];

        isComplete = YES;
    }
    finally
    {
        _isValidatingLayoutAndGlyphs = NO;
        [_oldLineFragments makeObjectsPerformSelector:@selector(removeFromTextView)];

        if (!isComplete)
            [self _removeAllLineFragments];

        _oldLineFragments = nil;
        _oldExtraLineFragment = nil;

        // Counts a layout as incomplete if some text has no room in the text containers.
        _hasCompleteLayout = isComplete && [self firstUnlaidCharacterIndex] === [self numberOfCharacters];
    }

    return laidOutRange.location;
}

// MARK: -
// MARK: The old lines during a layout

/*
    Removes the trailing empty line and every line ending after anIndex, setting
    aside the first lines removed in a layout pass for reuse, since only those
    belong to the preceding layout.
*/
- (void)_takeOutLineFragmentsFromGlyphAtIndex:(unsigned)anIndex
{
    var count = _lineFragments.length;

    while (count && CPMaxRange([_lineFragments[count - 1] range]) > anIndex)
        count--;

    var lineFragments = _lineFragments.splice(count);

    if (_isValidatingLayoutAndGlyphs && !_oldLineFragments)
    {
        _oldLineFragments = lineFragments;
        _oldExtraLineFragment = _extraLineFragment;
    }
    else
        [lineFragments makeObjectsPerformSelector:@selector(removeFromTextView)];

    _extraLineFragment = nil;
}

/*
    Completes the layout by moving the trailing old lines starting at anIndex
    into place. Returns NO, leaving the lines unchanged, if no old line starts
    there or a line might belong in another text container.
*/
- (BOOL)_reuseLineFragmentsFromGlyphAtIndex:(unsigned)anIndex changeInLength:(int)aChange
{
    var oldIndex = anIndex - aChange,
        index = [_oldLineFragments _indexOfObjectWithGlyphAtIndex:oldIndex];

    // Rules out text without an old line, which had no room in the text containers before.
    if (index < 1 || [_oldLineFragments[index] range].location !== oldIndex)
        return NO;

    var newLine = [_lineFragments lastObject],
        replacedLine = _oldLineFragments[index - 1],
        textContainer = [newLine textContainer],
        offset = CGRectGetMaxY([newLine fragmentRect]) - CGRectGetMaxY([replacedLine fragmentRect]);

    if ([replacedLine textContainer] !== textContainer || [_oldLineFragments[index] textContainer] !== textContainer)
        return NO;

    if ((offset || [self _changeInNumberOfLinesInTextContainer:textContainer beforeOldLineAtIndex:index]) &&
        ![self _canMoveOldLineFragmentsDownBy:offset inTextContainer:textContainer])
        return NO;

    _oldLineFragments.splice(index).forEach(function(aLine)
    {
        [aLine moveByGlyphs:aChange downBy:offset];
        _lineFragments.push(aLine);
    });

    _extraLineFragment = _oldExtraLineFragment;

    if (_extraLineFragment)
    {
        _extraLineFragment.fragmentRect.origin.y += offset;
        _extraLineFragment.usedRect.origin.y += offset;
    }

    return YES;
}

- (int)_changeInNumberOfLinesInTextContainer:(CPTextContainer)aTextContainer beforeOldLineAtIndex:(unsigned)anIndex
{
    var isInTextContainer = function(aLine) { return [aLine textContainer] === aTextContainer; },
        firstNewIndex = [_lineFragments _indexOfObjectWithGlyphAtIndex:[_oldLineFragments[0] range].location];

    return _lineFragments.slice(firstNewIndex).filter(isInTextContainer).length -
           _oldLineFragments.slice(0, anIndex).filter(isInTextContainer).length;
}

/*
    Reports whether the remaining old lines, and the trailing empty line,
    stay in aTextContainer when moved down by anOffset below any number of new
    lines, which a maximum number of lines rules out. A line starting below a
    container's bottom edge belongs in the next container, so only the last line
    is checked; the last container takes all remaining lines.
*/
- (BOOL)_canMoveOldLineFragmentsDownBy:(float)anOffset inTextContainer:(CPTextContainer)aTextContainer
{
    if ([aTextContainer maximumNumberOfLines])
        return NO;

    if (aTextContainer === [_textContainers lastObject])
        return YES;

    var lastLine = [_oldLineFragments lastObject],
        rect = [lastLine fragmentRect],
        // Accounts for the empty line after terminated text.
        lastTop = [_textStorage _isLineEndAtIndex:[_textStorage length] - 1] ? CGRectGetMaxY(rect) : CGRectGetMinY(rect);

    return [lastLine textContainer] === aTextContainer &&
           (!_oldExtraLineFragment || _oldExtraLineFragment.textContainer === aTextContainer) &&
           lastTop + anOffset <= [aTextContainer _layoutSize].height;
}

@end
