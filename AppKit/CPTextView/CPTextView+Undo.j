/*
 *  CPTextView+Undo.j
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

@import <Foundation/CPUndoManager.j>

@import "CPTextStorage.j"
@import "CPTextViewCore.j"

/*
    Undo and Redo. Before the text changes, its reverse is registered: the text that will be replaced, with its
    attributes, and the selection. Undo puts that text back and registers the reverse again, for Redo.
*/
@implementation CPTextView (Undo)

// MARK: -
// MARK: The commands

- (void)undo:(id)sender
{
    if (!_allowsUndo)
        return;

    /* Completes the composition, if any, and registers it as the most recent undo step. */
    [self unmarkText];
    [[[self window] undoManager] undo];
}

- (void)redo:(id)sender
{
    if (!_allowsUndo)
        return;

    /* Completes the composition, if any. Its registration clears the redo stack. */
    [self unmarkText];
    [[[self window] undoManager] redo];
}

/*!
    A text view that does not allow undo does not respond to \c -undo: or \c -redo:, so those
    actions continue along the responder chain to the window, as in Cocoa.
*/
- (BOOL)respondsToSelector:(SEL)aSelector
{
    if (!_allowsUndo && (aSelector === @selector(undo:) || aSelector === @selector(redo:)))
        return NO;

    return [super respondsToSelector:aSelector];
}

// MARK: -
// MARK: Registering a change

/*
    @ignore
    Returns the undo manager that records the text view's changes, or nil when allowsUndo is NO,
    so that a text view that does not allow undo registers nothing.
*/
- (CPUndoManager)_registeringUndoManager
{
    return _allowsUndo ? [[self window] undoManager] : nil;
}

/* @ignore
    Registers the reverse of a change that will replace the characters in aRange
    with aString. aSelectionRange is the selection to restore.
*/
- (void)_registerUndoOfReplacingRange:(CPRange)aRange withAttributedString:(CPAttributedString)aString selectionRange:(CPRange)aSelectionRange
{
    [self _registerReverse:[self _reverseOfReplacingRange:aRange withAttributedString:aString selectionRange:aSelectionRange]
             ofTextInRange:CPMakeRange(aRange.location, [aString length])];
}

/* @ignore
    Returns the reverse of a change that will replace the characters in aRange with
    aString:

    text                The characters in aRange, and those after it whose
                        paragraph style will change.
    restyledLength      The number of characters after aRange in text.
    selectionRange      The selection to restore.

    All characters of a paragraph have the paragraph style of its first character.
    A change that joins the end of a paragraph to another paragraph can therefore
    change the style of characters after aRange. The reverse includes these
    characters to restore their style.
*/
- (JSObject)_reverseOfReplacingRange:(CPRange)aRange withAttributedString:(CPAttributedString)aString selectionRange:(CPRange)aSelectionRange
{
    var restyledLength = [self _restyledLengthAfterReplacingRange:aRange withAttributedString:aString];

    return {
        text: [_textStorage attributedSubstringFromRange:CPMakeRange(aRange.location, aRange.length + restyledLength)],
        restyledLength: restyledLength,
        selectionRange: CPMakeRangeCopy(aSelectionRange)
    };
}

/* @ignore
    Registers aReverse with the undo manager. aRange is the range of the new text.
*/
- (void)_registerReverse:(JSObject)aReverse ofTextInRange:(CPRange)aRange
{
    [[[self _registeringUndoManager] prepareWithInvocationTarget:self]
                _replaceCharactersInRange:CPMakeRange(aRange.location, aRange.length + aReverse.restyledLength)
                     withAttributedString:aReverse.text
                           selectionRange:aReverse.selectionRange];
}

/* @ignore
    Registers the reverse of a change that is about to give the characters in aRange other attributes. Undo gives
    them back the attributes that they have now, and restores the present selection.
*/
- (void)_registerUndoOfAttributesInRange:(CPRange)aRange
{
    [[[self _registeringUndoManager] prepareWithInvocationTarget:self]
                _replaceCharactersInRange:CPMakeRangeCopy(aRange)
                     withAttributedString:[_textStorage attributedSubstringFromRange:CPMakeRangeCopy(aRange)]
                           selectionRange:CPMakeRangeCopy(_selectionRange)];
}

/* @ignore
    Returns how many characters after aRange get another paragraph style if aString replaces the
    characters in aRange: all of them up to the end of their paragraph, or 0.
*/
- (unsigned)_restyledLengthAfterReplacingRange:(CPRange)aRange withAttributedString:(CPAttributedString)aString
{
    var end = CPMaxRange(aRange);

    if (end >= [_textStorage length])
        return 0;

    // Find the first character of the paragraph that the characters after aRange will belong to.
    var text = aString,
        start = [aString _paragraphRangeForIndex:[aString length]].location;

    if (start === 0)
    {
        var paragraphStart = [_textStorage _paragraphRangeForIndex:aRange.location].location;

        if (paragraphStart < aRange.location)
        {
            text = _textStorage;
            start = paragraphStart;
        }
    }

    // They begin a paragraph themselves, and keep their style.
    if (text === aString && start === [aString length])
        return 0;

    var newStyle = [text attribute:CPParagraphStyleAttributeName atIndex:start effectiveRange:nil],
        oldStyle = [_textStorage attribute:CPParagraphStyleAttributeName atIndex:end effectiveRange:nil];

    if (newStyle == oldStyle || [newStyle isEqual:oldStyle])
        return 0;

    return CPMaxRange([_textStorage _paragraphRangeForIndex:end]) - end;
}

// MARK: -
// MARK: Carrying out Undo and Redo

/* @ignore
    Replaces text and registers the reverse, so that undoing it registers redo. The markers of the
    lists around the text are a step of their own, see -_replaceTextListMarkers:.
*/
- (void)_replaceCharactersInRange:(CPRange)aRange withAttributedString:(CPAttributedString)aString selectionRange:(CPRange)aSelectionRange
{
    [self _removeMarkedText];

    [self _registerUndoOfReplacingRange:aRange withAttributedString:aString selectionRange:_selectionRange];
    [_textStorage replaceCharactersInRange:aRange withAttributedString:aString];

    var formerSelectionRange = CPMakeRangeCopy(_selectionRange);

    [self setSelectedRange:aSelectionRange];
    [self sizeToFit];
    [self scrollRangeToVisible:_selectionRange];
    [self setNeedsDisplay:YES];

    /*
        An undone or redone change may alter the attributes even when the selection stays the same.

        2026-12-23: Problem: the text typed after Undo had the undone alignment. Cause: the typing
        attributes follow the selection only when it changes.
    */
    if (_placeholderString == nil && CPEqualRanges(formerSelectionRange, _selectionRange))
        [self setTypingAttributes:[self _typingAttributesForSelectionRange:_selectionRange]];

    [self updateRuler];
}

@end
