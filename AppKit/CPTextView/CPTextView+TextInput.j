/*
 *  CPTextView+TextInput.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-30.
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

@import "CPLayoutManager.j"
@import "CPTextInputClient.j"
@import "CPTextInputContext.j"
@import "CPTextViewCore.j"

/*
    Marked text is the provisional text of a composition. It is stored in the text
    storage, and is therefore laid out and drawn with the rest of the text. Its
    underline is a temporary attribute, and is neither copied nor archived.

    Changes of marked text register no undo. The reverse of the entire composition
    is stored in _reverseOfMarkedText, and registered as one undo step when the
    composition is complete.
*/
@implementation CPTextView (TextInput) <CPTextInputClient>

// MARK: -
// MARK: Input context

/*!
    Returns the input context, or nil if the text cannot be edited.
*/
- (CPTextInputContext)inputContext
{
    return [self isEditable] && _textStorage ? [super inputContext] : nil;
}

// MARK: -
// MARK: Inserting text

- (void)insertText:(id)aString replacementRange:(CPRange)aReplacementRange
{
    if (aReplacementRange.location !== CPNotFound || [self hasMarkedText])
    {
        [self _replaceRange:aReplacementRange withMarkedText:aString selectedRange:CPMakeRange([aString length], 0)];
        [self unmarkText];
    }
    else if ([aString length] || _selectionRange.length)
        [self insertText:aString];
}

// MARK: -
// MARK: Marked text

- (void)setMarkedText:(id)aString selectedRange:(CPRange)aSelectedRange replacementRange:(CPRange)aReplacementRange
{
    var string = [aString isKindOfClass:CPAttributedString] ? [aString string] : aString;

    if (![self _replaceRange:aReplacementRange withMarkedText:string selectedRange:aSelectedRange])
        return;

    if (string.length)
        [self didChangeText];
    else
        [self unmarkText];
}

- (void)unmarkText
{
    if (![self hasMarkedText])
        return;

    var range = CPMakeRangeCopy(_markedRange);

    [self _acceptMarkedText];
    [self _updateTextListMarkersAroundRange:range];
    [self didChangeText];
}

- (CPRange)markedRange
{
    return CPMakeRangeCopy(_markedRange);
}

- (BOOL)hasMarkedText
{
    return _markedRange.location !== CPNotFound;
}

/*!
    Returns an empty array: marked text is always drawn with \c -markedTextAttributes.
*/
- (CPArray)validAttributesForMarkedText
{
    return [];
}

/*!
    Sets the attributes with which marked text is drawn. The default is a single underline.
    @param someAttributes attributes that do not affect the layout, see
           -[CPLayoutManager setTemporaryAttributes:forCharacterRange:]
*/
- (void)setMarkedTextAttributes:(CPDictionary)someAttributes
{
    if ([self hasMarkedText])
        [self _removeMarkedTextAttributesInRange:_markedRange];

    _markedTextAttributes = [someAttributes copy];

    if ([self hasMarkedText])
        [_layoutManager addTemporaryAttributes:_markedTextAttributes forCharacterRange:_markedRange];
}

/* @ignore
    Replaces the text in aRange with marked text. The location CPNotFound denotes
    the existing marked text or, if there is none, the selection. Returns whether
    the text has changed.

    The caller must send didChangeText or unmarkText afterwards.
*/
- (BOOL)_replaceRange:(CPRange)aRange withMarkedText:(id)aString selectedRange:(CPRange)aSelectedRange
{
    var hasRange = aRange.location !== CPNotFound,
        continuesComposition = !hasRange && [self hasMarkedText],
        range = CPMakeRangeCopy(hasRange ? aRange : continuesComposition ? _markedRange : _selectionRange),
        string = [aString isKindOfClass:CPAttributedString] ? [aString string] : aString;

    if (!string.length && !range.length)
        return NO;

    if (![self _didBeginEditing] || ![self shouldChangeTextInRange:CPMakeRangeCopy(range) replacementString:string])
        return NO;

    if (!continuesComposition)
        [self _acceptMarkedText];

    if (hasRange)
        [self setTypingAttributes:[self _typingAttributesForSelectionRange:range]];

    var text = [self _attributedStringForInsertingText:aString];

    if (!continuesComposition)
        _reverseOfMarkedText = [self _reverseOfReplacingRange:range
                                         withAttributedString:text
                                               selectionRange:_selectionRange];

    /* Stores the range of the previous text. The change of the text storage adjusts it to the new text. */
    _markedRange = CPMakeRangeCopy(range);
    [self _replaceTextInRange:range withAttributedString:text];

    /* Checks for marked text again. An observer of the change can have ended the composition. */
    if ([self hasMarkedText] && _markedRange.length)
        [_layoutManager addTemporaryAttributes:_markedTextAttributes forCharacterRange:_markedRange];

    [self _setSelectedRange:CPMakeRange(range.location + aSelectedRange.location, aSelectedRange.length)
                   affinity:0
             stillSelecting:NO
  overwriteTypingAttributes:NO];
    [self sizeToFit];
    [self scrollRangeToVisible:_selectionRange];

    return YES;
}

/* @ignore
    Converts the marked text to ordinary text and registers the composition as one
    undo step. The characters are unchanged, so all ranges remain valid.
*/
- (void)_acceptMarkedText
{
    if (![self hasMarkedText])
        return;

    var range = _markedRange,
        reverse = _reverseOfMarkedText;

    [self _endComposition];
    [self _removeMarkedTextAttributesInRange:range];

    if (range.length || [reverse.text length])
        [self _registerReverse:reverse ofTextInRange:range];
}

/* @ignore
    Restores the text that the composition has replaced. The undo manager requires
    this step before it reverses a change: the registered ranges refer to the
    restored text.
*/
- (void)_removeMarkedText
{
    if (![self hasMarkedText])
        return;

    var reverse = _reverseOfMarkedText,
        range = CPMakeRange(_markedRange.location, _markedRange.length + reverse.restyledLength);

    [self _endComposition];
    [_textStorage replaceCharactersInRange:range withAttributedString:reverse.text];
    [self setSelectedRange:reverse.selectionRange];
}

/* @ignore
    Resets the state of the composition. The text is unchanged.
*/
- (void)_endComposition
{
    _markedRange = CPMakeRange(CPNotFound, 0);
    _reverseOfMarkedText = nil;
}

- (void)_removeMarkedTextAttributesInRange:(CPRange)aRange
{
    if (!aRange.length)
        return;

    [[_markedTextAttributes allKeys] enumerateObjectsUsingBlock:function(aName)
    {
        [_layoutManager removeTemporaryAttribute:aName forCharacterRange:aRange];
    }];
}

/* @ignore
    Adjusts the marked range to a change of the text storage. The application can
    change the text storage during a composition, without a message to the text view.

    A change that extends beyond the marked text ends the composition without an
    undo step.
    @param aRange the range of the new characters
    @param aChange the change of the length of the text
*/
- (void)_textStorageDidReplaceCharactersInRange:(CPRange)aRange changeInLength:(int)aChange
{
    if (![self hasMarkedText])
        return;

    var start = _markedRange.location,
        end = CPMaxRange(_markedRange),
        changeStart = aRange.location,
        changeEnd = CPMaxRange(aRange) - aChange;

    if (changeStart >= start && changeEnd <= end)
        _markedRange.length += aChange;
    else if (changeEnd <= start)
        _markedRange.location += aChange;
    else if (changeStart < end)
    {
        var affectedRange = _MakeRangeFromAbs(MIN(start, changeStart), MAX(end, changeEnd) + aChange);

        [self _endComposition];
        [self _removeMarkedTextAttributesInRange:affectedRange];
    }
}

// MARK: -
// MARK: Reading the text

/*!
    Returns the text storage.
*/
- (CPAttributedString)attributedString
{
    return _textStorage;
}

- (CPAttributedString)attributedSubstringForProposedRange:(CPRange)aRange actualRange:(CPRangePointer)anActualRange
{
    var range = CPIntersectionRange(aRange, CPMakeRange(0, [_textStorage length]));

    if (!range.length)
        return nil;

    range = [self _rangeOfWholeCharactersInRange:range];

    if (anActualRange)
    {
        anActualRange.location = range.location;
        anActualRange.length = range.length;
    }

    return [_textStorage attributedSubstringFromRange:range];
}

// MARK: -
// MARK: Coordinates

- (CGRect)firstRectForCharacterRange:(CPRange)aRange actualRange:(CPRangePointer)anActualRange
{
    var range = CPMakeRange(aRange.location, 0),
        rect;

    if (![_textStorage length])
        rect = [self _caretRect];
    else
    {
        if (aRange.length && aRange.location < [self _endOfLaidOutText])
        {
            var lineRange = CPMakeRange(0, 0);

            [_layoutManager lineFragmentRectForGlyphAtIndex:aRange.location effectiveRange:lineRange];
            range = CPIntersectionRange(aRange, lineRange);
            rect = [_layoutManager boundingRectForGlyphRange:range inTextContainer:_textContainer];
        }
        else
            rect = [self _insertionPointRectAtLocation:aRange.location];

        rect = CGRectOffset(rect, _textContainerOrigin.x, _textContainerOrigin.y);
    }

    if (!range.length)
        rect.size.width = 0.0;

    if (anActualRange)
    {
        anActualRange.location = range.location;
        anActualRange.length = range.length;
    }

    rect = [self convertRect:rect toView:nil];
    rect.origin = [[self window] convertBaseToScreen:rect.origin];

    return rect;
}

- (unsigned)characterIndexForPoint:(CGPoint)aPoint
{
    var point = [self convertPoint:[[self window] convertScreenToBase:aPoint] fromView:nil];

    point.x -= _textContainerOrigin.x;
    point.y -= _textContainerOrigin.y;

    return [_layoutManager characterIndexForPoint:point
                                  inTextContainer:_textContainer
         fractionOfDistanceBetweenInsertionPoints:nil];
}

@end
