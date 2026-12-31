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

@import "CPLayoutManagerCore.j"

@global CPTextStorageEditedCharacters

@class CPTextContainer

/*
    When the text is laid out, and which lines are kept.

    A change makes its line invalid, the line above it, and all lines below. If the change reverses the writing
    direction of its paragraph, all lines of the paragraph become invalid. The next layout begins with the first
    invalid line. It ends with the text, or as soon as the rest of the text looks as it did before. The old lines of
    that rest are moved to their new place and kept.

    The invalid lines are therefore always the last ones. They stay among the lines until the typesetter stores the
    first new one, because the typesetter takes from them where the layout begins.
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
    if (!_hasInvalidLayout || _isValidatingLayoutAndGlyphs || ![_textContainers count] || [_textStorage _isEditing])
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
    var count = [self _numberOfLaidOutLineFragments];

    return count ? MIN(CPMaxRange([_lineFragments[count - 1] range]), [self numberOfCharacters]) : 0;
}

/* @ignore
    Returns how many line fragments are laid out. Those whose layout is invalid stay in place until the next
    layout, at the end of the list, and do not count.
*/
- (unsigned)_numberOfLaidOutLineFragments
{
    var count = _lineFragments.length;

    if (_hasInvalidLayout)
    {
        while (count > 0 && [_lineFragments[count - 1] isInvalid])
            count--;
    }

    return count;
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
    /*
        A layout ends at the first line that looks as it did before, and the lines below it are moved. That is
        not enough inside an invalid range, where a line further down can have changed as well.
    */
    _invalidCharacterRange = _hasInvalidLayout ? CPUnionRange(_invalidCharacterRange, aRange) : CPMakeRangeCopy(aRange);
    _hasInvalidLayout = YES;

    [[self _textViews] makeObjectsPerformSelector:@selector(setNeedsLayout)];

    var range = [self _invalidateLineFragmentsFromLocation:aRange.location];

    // Without lines, all of the text up to the end of the range has no layout.
    if (!range)
        range = CPMakeRange(0, aRange.length);

    else if (CPMaxRange(range) < CPMaxRange(aRange))
        range = CPUnionRange(range, aRange);

    _CPReturnRangeByReference(range, actualCharRange);

    [self _sendDelegateDidInvalidateLayout];
}

/* @ignore
    Marks the line with the character at aLocation as invalid, the line above it, because a word can move up there, and
    all lines below. If the character has no line, only the last line becomes invalid.

    If the paragraph is now written in the other direction, the lines from its first one on become invalid.
    @return the range of these lines, or \c nil if there are no lines
*/
- (CPRange)_invalidateLineFragmentsFromLocation:(unsigned)aLocation
{
    // Without lines, there may be no text storage either.
    if (!_lineFragments.length)
        return nil;

    var index = [_lineFragments _indexOfObjectWithGlyphAtIndex:aLocation],
        firstIndex = index === CPNotFound ? _lineFragments.length - 1 : index - 1,
        // The text before aLocation has not changed, so the paragraph still begins with the same line.
        paragraphIndex = [_lineFragments _indexOfObjectWithGlyphAtIndex:[_textStorage _paragraphRangeForIndex:aLocation].location];

    if (paragraphIndex !== CPNotFound &&
        [_lineFragments[paragraphIndex] writingDirection] !== [_textStorage _writingDirectionOfParagraphAtIndex:aLocation])
        firstIndex = MIN(firstIndex, paragraphIndex);

    var invalidLineFragments = _lineFragments.slice(MAX(0, firstIndex));

    [invalidLineFragments makeObjectsPerformSelector:@selector(invalidate)];

    return [self _rangeOfLineFragments:invalidLineFragments];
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
    var actualRange = CPMakeRange(CPNotFound, 0);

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

    // Lines whose layout was already invalid are laid out as well. Their characters can have other indexes now,
    // so the whole text is taken.
    if (_hasInvalidLayout)
        invalidatedRange = CPMakeRange(0, [_textStorage length]);

    // Lines after this range are moved and not laid out again. The characters whose attributes were
    // fixed are only in the second range.
    [self invalidateLayoutForCharacterRange:invalidatedRange actualCharacterRange:actualRange];
    [self invalidateDisplayForGlyphRange:actualRange];
    [self _validateLayoutAndGlyphs];

    /*
        2026-12-25: Problem: after a change of a text with several text views, all but the first one kept their
        height, and could be too short for their text. Cause: only the first text view was fitted to its text.
    */
    [[self _textViews] makeObjectsPerformSelector:@selector(sizeToFit)];

    /*
        2026-12-24: Problem: a line added through the text storage was laid out but not drawn, if the
        text view kept its size and its selection. Cause: only the lines that stood there before the
        change were marked for drawing. The lines that the change has made are now marked as well.
    */
    [self invalidateDisplayForGlyphRange:CPMakeRange(actualRange.location, MAX(0, [_textStorage length] - actualRange.location))];
}

/* @ignore
    Removes all lines, also from the text views. The next layout then begins with the first character,
    and keeps no line of the old layout. The sender lays the text out again once the text objects are
    connected, so nothing is laid out on demand until then.
*/
- (void)_removeAllLineFragments
{
    [_lineFragments makeObjectsPerformSelector:@selector(removeFromTextView)];

    _lineFragments = [[CPMutableArray alloc] init];
    _oldLineFragments = nil;
    _extraLineFragment = nil;
    _invalidCharacterRange = nil;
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

/* @ignore
    Lays out all text that is not laid out, and tells the delegate.
*/
- (void)_validateLayoutAndGlyphs
{
    // Without a text container there is no place for the text.
    if (_isValidatingLayoutAndGlyphs || ![_textContainers count])
        return;

    var startIndex = [self _indexOfFirstGlyphToLayOut];

    if (startIndex === CPNotFound)
    {
        _hasInvalidLayout = NO;
        return;
    }

    // The typesetter lays out nothing in an empty text.
    if (![_textStorage length])
        [self setExtraLineFragmentRect:CGRectMakeZero() usedRect:CGRectMakeZero() textContainer:nil];

    [self _layOutTextFromGlyphAtIndex:startIndex];
    [self _sendDelegateDidCompleteLayoutFromCharacterAtIndex:startIndex];
}

/* @ignore
    Returns where the next layout begins: with the first invalid line, or after the last line if the text goes on
    there. Returns \c CPNotFound if all of the text is laid out. A text without lines is laid out from its start, also
    if it is empty.
*/
- (int)_indexOfFirstGlyphToLayOut
{
    var count = [self _numberOfLaidOutLineFragments];

    if (count < _lineFragments.length)
        return [_lineFragments[count] range].location;

    var end = count ? CPMaxRange([_lineFragments[count - 1] range]) : 0;

    return (!count || end < [_textStorage length]) ? end : CPNotFound;
}

/* @ignore
    Has the typesetter lay out the text from the start of a line on.
    @param anIndex the index of the first glyph of the line

    2026-12-25: Problem: after an exception during a layout, for example in a typesetter of the application, the text
    was never laid out again. Cause: the layout manager went on taking that layout for one still under way. Its lines
    are now removed, because some of them can be incomplete, and the next change lays out the whole text.
*/
- (void)_layOutTextFromGlyphAtIndex:(unsigned)anIndex
{
    var isComplete = NO;

    _isValidatingLayoutAndGlyphs = YES;
    _numberOfLayouts++;
    _oldLineFragments = _lineFragments;

    try
    {
        [_typesetter layoutGlyphsInLayoutManager:self startingAtGlyphIndex:anIndex maxNumberOfLineFragments:-1 nextGlyphIndex:nil];

        // A layout can end without a new line, for example if all of the text was removed.
        [self _takeOutInvalidLineFragments];
        [self _removeReplacedLineFragmentsFromTextView];

        isComplete = YES;
    }
    finally
    {
        _isValidatingLayoutAndGlyphs = NO;
        _hasInvalidLayout = NO;

        if (!isComplete)
        {
            [_oldLineFragments makeObjectsPerformSelector:@selector(removeFromTextView)];
            [self _removeAllLineFragments];
        }

        _oldLineFragments = nil;

        // Text can have no room in the text containers.
        _hasCompleteLayout = isComplete && [self firstUnlaidCharacterIndex] === [self numberOfCharacters];
    }
}

// MARK: -
// MARK: The old lines during a layout

/* @ignore
    Takes the invalid lines out of the list, unless that has happened already in this layout. This message is sent
    before each new line is stored.
*/
- (void)_takeOutInvalidLineFragments
{
    if (_lineFragments === _oldLineFragments)
        _lineFragments = _oldLineFragments.slice(0, [self _numberOfLaidOutLineFragments]);
}

/* @ignore
    Removes the old lines that new ones have replaced from the text view. Those that were kept are valid again.
*/
- (void)_removeReplacedLineFragmentsFromTextView
{
    for (var i = 0, count = [_oldLineFragments count]; i < count; i++)
    {
        if ([_oldLineFragments[i] isInvalid])
            [_oldLineFragments[i] removeFromTextView];
    }
}

/* @ignore
    Keeps the old lines of the text below the line that was stored last, if that text looks as it did before. They are
    moved to their new place. The typesetter sends this message after each line.
    @return YES if the old lines were kept. The layout then ends here.
*/
- (BOOL)_keepOldLineFragmentsBelowLastLine
{
    var match = [self _canKeepOldLineFragments] ? [self _matchOfLastLineFragment] : nil;

    if (!match)
        return NO;

    var glyphOffset = CPMaxRange([match.newLine range]) - CPMaxRange([match.oldLine range]),
        verticalOffset = CGRectGetMaxY([match.newLine fragmentRect]) - CGRectGetMaxY([match.oldLine fragmentRect]),
        firstLineBelow = _oldLineFragments[match.indexBelow];

    // If the text has become longer or shorter by another number of characters, it has also changed further down.
    if (ABS(glyphOffset) !== ABS([self _changeInLength]))
        return NO;

    // Every line in the invalid range can have changed.
    if (firstLineBelow && [firstLineBelow range].location + glyphOffset < CPMaxRange(_invalidCharacterRange))
        return NO;

    for (var i = match.indexBelow; i < _oldLineFragments.length; i++)
    {
        [_oldLineFragments[i] validate];
        [_oldLineFragments[i] moveByGlyphs:glyphOffset downBy:verticalOffset];
        _lineFragments.push(_oldLineFragments[i]);
    }

    /*
        2026-12-24: Problem: after a change in the first or second line of a text that ends with an empty
        line, the insertion point on the empty line stood in the upper left corner. After a change further
        down that added or removed a line, it stood at its old height. The text view was too short or too
        high. Cause: the rectangle of the empty line is stored at the end of a complete layout. This layout
        ends here, and the rectangle was removed before it began, or was not moved with the lines.
    */
    if (_extraLineFragment)
    {
        _extraLineFragment.fragmentRect.origin.y += verticalOffset;
        _extraLineFragment.usedRect.origin.y += verticalOffset;
    }

    return YES;
}

/* @ignore
    Returns whether old lines can be kept below the line that was stored last.
*/
- (BOOL)_canKeepOldLineFragments
{
    var index = _lineFragments.length - 1;

    // For example, a new text has no old lines.
    if (!_oldLineFragments || !_oldLineFragments[index])
        return NO;

    // The layout begins one line above the change. Its first line can look as before although the next one has changed.
    if (!index || ![_oldLineFragments[index - 1] isInvalid])
        return NO;

    // A line added or removed above the old lines changes how many of them have room, if there is a maximum.
    return !_textContainers.some(function(aContainer) { return [aContainer maximumNumberOfLines]; });
}

/* @ignore
    Compares the line that was stored last with the old line at the same place in the list, to find out which old lines
    show the text below it.

    2026-12-28: Problem: a wrapped line that became the first line of a paragraph could keep the indent of a wrapped
    line. Cause: if the added line break had a line of its own, the old line below it was kept. The first line of a
    paragraph has an indent of its own, and includes the space before the paragraph.
    @return an object, or \c nil if there are no such lines. \c newLine and \c oldLine are a new and an old line that
    end at the same place in the text, and \c indexBelow is the index of the first old line below them.
*/
- (JSObject)_matchOfLastLineFragment
{
    var index = _lineFragments.length - 1,
        newLine = _lineFragments[index],
        oldLine = _oldLineFragments[index];

    if ([oldLine isVisuallyIdenticalToFragment:newLine])
        return {newLine: newLine, oldLine: oldLine, indexBelow: index + 1};

    var newRange = [newLine range],
        oldRange = [oldLine range],
        changeInLength = [self _changeInLength];

    // The line break has to begin a paragraph. The text after it then begins one too, both before and after the change.
    if (newRange.location !== oldRange.location || ![_textStorage _isLineEndAtIndex:newRange.location - 1])
        return nil;

    // A line break was added at the start of the old line. It has a line of its own, and the old line is below it.
    if (changeInLength > 0 && newRange.length === 1 && oldRange.length > 1)
        return {newLine: newLine, oldLine: _oldLineFragments[index - 1], indexBelow: index};

    // A line break that had a line of its own was removed. The new line takes the place of the old one below it.
    if (changeInLength < 0 && newRange.length > 1 && oldRange.length === 1)
        return {newLine: _lineFragments[index - 1], oldLine: oldLine, indexBelow: index + 2};

    return nil;
}

/* @ignore
    Returns by how many characters the text has become longer since the old lines were laid out. The number is below 0
    if it has become shorter.
*/
- (int)_changeInLength
{
    return [_textStorage length] - CPMaxRange([[_oldLineFragments lastObject] range]);
}

@end
