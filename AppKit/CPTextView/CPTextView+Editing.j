/*
 *  CPTextView+Editing.j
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

@import <Foundation/CPNotificationCenter.j>

@import "CPTextStorage.j"
@import "CPTextViewCore.j"

/*
    Inserting and deleting text. Both take the same steps:

    1. -_shouldBeginChangingTextInRange:replacementString: asks the delegate.
    2. -_changeTextInRange:toAttributedString:selectionRangeAfterUndo: registers Undo and changes the text.
    3. The insertion point moves to its new place.
    4. -_finishChangeOfTextInRange: numbers the lists, tells the delegate and scrolls.

    Only the third step differs. Inserted text leaves the typing attributes as they are, for the text typed after
    it. After a deletion they are those of the text at the insertion point.
*/
@implementation CPTextView (Editing)

// MARK: -
// MARK: The steps of a change

/* @ignore
    Returns whether the text in aRange may change. Asks the delegate for permission
    to begin editing, if necessary, and to make this change.

    Accepts any marked text before a permitted change. The composition then
    precedes this change on the undo stack.
    @param aString the new text, or nil if only attributes change
*/
- (BOOL)_shouldBeginChangingTextInRange:(CPRange)aRange replacementString:(CPString)aString
{
    if (![self _didBeginEditing] || ![self shouldChangeTextInRange:CPMakeRangeCopy(aRange) replacementString:aString])
        return NO;

    [self _acceptMarkedText];

    return YES;
}

- (BOOL)_didBeginEditing
{
    if (!_firstResponderButNotEditingYet)
        return YES;

    if (![self isEditable] || ![self _sendDelegateTextShouldBeginEditing])
        return NO;

    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextDidBeginEditingNotification object:self];
    _firstResponderButNotEditingYet = NO;

    return YES;
}

- (BOOL)shouldChangeTextInRange:(CPRange)aRange replacementString:(CPString)aString
{
    // Without a text storage there is no text to change.
    if (![self isEditable] || !_textStorage)
        return NO;

    return [self _sendDelegateShouldChangeTextInRange:aRange replacementString:aString];
}

/* @ignore
    Replaces the characters in aRange, and registers the reverse. Undo selects aSelectionRange.
*/
- (void)_changeTextInRange:(CPRange)aRange toAttributedString:(CPAttributedString)aString selectionRangeAfterUndo:(CPRange)aSelectionRange
{
    [self _registerUndoOfReplacingRange:aRange withAttributedString:aString selectionRange:aSelectionRange];
    [self _replaceTextInRange:aRange withAttributedString:aString];
}

/* @ignore
    Replaces the characters in aRange, and notifies the observers and the binding of objectValue.
*/
- (void)_replaceTextInRange:(CPRange)aRange withAttributedString:(CPAttributedString)aString
{
    [self willChangeValueForKey:@"objectValue"];
    [_textStorage replaceCharactersInRange:CPMakeRangeCopy(aRange) withAttributedString:aString];
    [self didChangeValueForKey:@"objectValue"];
    [self _continuouslyReverseSetBinding];
}

/* @ignore
    Follows a change, when the new text is in aRange and the new selection is made. The markers of the lists
    around the text are filled in, and the insertion point keeps its place among the letters.
*/
- (void)_finishChangeOfTextInRange:(CPRange)aRange
{
    [self _updateTextListMarkersAroundRange:aRange];
    [self didChangeText];
    [self sizeToFit];
    [self scrollRangeToVisible:_selectionRange];
}

- (void)didChangeText
{
    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextDidChangeNotification object:self];
}

- (void)replaceCharactersInRange:(CPRange)aRange withString:(CPString)aString
{
    [_textStorage replaceCharactersInRange:aRange withString:aString];
}

// MARK: -
// MARK: Inserting

- (void)insertText:(CPString)aString
{
    var string = [aString isKindOfClass:CPAttributedString] ? [aString string] : aString;

    if (![self _shouldBeginChangingTextInRange:_selectionRange replacementString:string])
        return;

    var text = [self _attributedStringForInsertingText:aString];

    [self _insertAttributedString:text inRange:CPMakeRangeCopy(_selectionRange) insertionPoint:_selectionRange.location + [text length]];
}

/* @ignore
    Returns aString, a string or an attributed string, with the attributes that it will have in the text. Only rich
    text takes those of an attributed string. All other text has the typing attributes.
*/
- (CPAttributedString)_attributedStringForInsertingText:(id)aString
{
    var isAttributed = [aString isKindOfClass:CPAttributedString];

    if (!isAttributed || ![self isRichText])
        return [[CPAttributedString alloc] initWithString:isAttributed ? [aString string] : aString attributes:_typingAttributes];

    [aString _addTextAttachmentViews];

    return aString;
}

/* @ignore
    Replaces aRange with aString, after the delegate has allowed the change, and moves the insertion
    point to aLocation, a place in the changed text.
*/
- (void)_insertAttributedString:(CPAttributedString)aString inRange:(CPRange)aRange insertionPoint:(unsigned)aLocation
{
    [[self _registeringUndoManager] setActionName:@"Replace/insert text"];

    [self _changeTextInRange:aRange toAttributedString:aString selectionRangeAfterUndo:_selectionRange];
    [self _setSelectedRange:CPMakeRange(aLocation, 0) affinity:0 stillSelecting:NO overwriteTypingAttributes:NO];
    [self _finishChangeOfTextInRange:CPMakeRange(aRange.location, [aString length])];
}

- (void)insertLineBreak:(id)sender
{
    [self insertText:@"\n"];
    // make sure that the return key is "swallowed" and the default button not triggered as is the case in cocoa
    [[self window] _temporarilyDisableKeyEquivalentForDefaultButton];
}

- (void)insertNewline:(id)sender
{
    if ([self _insertNewlineInTextList])
    {
        [[self window] _temporarilyDisableKeyEquivalentForDefaultButton];
        return;
    }

    [self insertLineBreak:sender];
}

- (void)insertNewlineIgnoringFieldEditor:(id)sender
{
    [self insertLineBreak:sender];
}

- (void)insertTab:(id)sender
{
    if ([self _insertTabInTextList])
        return;

    [self insertText:@"\t"];
}

- (void)insertTabIgnoringFieldEditor:(id)sender
{
    [self insertTab:sender];
}

/*!
    Shift-Tab in a list item returns the item to the enclosing list. Elsewhere it moves to the
    previous key view.
    @param sender the object requesting this
*/
- (void)insertBacktab:(id)sender
{
    if ([self _insertBacktabInTextList])
        return;

    [[self window] selectPreviousKeyView:self];
}

/*
    @ignore
    As in Cocoa, an editable text view takes the Tab key and inserts a tab character.
    Control-Tab still moves to the next key view.
*/
- (BOOL)_wantsTabKey
{
    return [self isEditable];
}

// MARK: -
// MARK: Deleting

- (void)_deleteForRange:(CPRange)aRange
{
    [self _deleteForRange:aRange selectionRangeAfterUndo:_selectionRange];
}

- (void)_deleteForRange:(CPRange)aRange selectionRangeAfterUndo:(CPRange)aSelectionRange
{
    /*
        2026-12-23: Problem: Backspace at the start of the text, or forward delete at its end,
        cleared what could be redone. Cause: a deletion of nothing was registered for undo and
        announced as a change.
    */
    if (!aRange.length)
        return;

    if (![self _shouldBeginChangingTextInRange:aRange replacementString:@""])
        return;

    var range = CPIntersectionRange(CPMakeRange(0, [_layoutManager numberOfCharacters]), aRange),
        insertionPoint = CPMakeRange(range.location, 0);

    [self _changeTextInRange:range toAttributedString:[[CPAttributedString alloc] initWithString:@""] selectionRangeAfterUndo:aSelectionRange];
    [self setSelectedRange:insertionPoint];
    [self _finishChangeOfTextInRange:insertionPoint];
}

- (void)delete:(id)sender
{
    [self deleteBackward:sender];
}

- (void)deleteBackward:(id)sender
{
    if ([self _deleteBackwardInTextList])
        return;

    [self deleteBackward:self handleSmart:[self _shouldUseSmartPasting] && _selectionRange.length > 0];
}

- (void)deleteBackward:(id)sender handleSmart:(BOOL)handleSmart
{
    var range = CPMakeRangeCopy(_selectionRange);

    if (!range.length && range.location > 0)
        range = _MakeRangeFromAbs([self _startOfDeletionBeforeLocation:range.location], range.location);

    /*
        A deleted word takes the space behind it along, so that one space stays between the words around it.

        2026-12-26: Problem: if the delegate refused to delete a selected word, or if the text could not be
        edited, the space behind the word was selected as well. Cause: the space was added to the selection
        itself, not to a copy of it.
    */
    if (handleSmart && range.location > 0 && [_textStorage _isSpaceOrLineEndAtIndex:_selectionRange.location - 1] &&
        [_textStorage _isSpaceOrLineEndAtIndex:CPMaxRange(range)])
        range.length++;

    // Undo selects all of the text that it brings back, or puts the insertion point where it was.
    [self _deleteForRange:range selectionRangeAfterUndo:_selectionRange.length ? range : _selectionRange];
}

/* @ignore
    Returns where the Delete key begins to delete from aLocation. That is the start of the character before it.
    In the scripts from Armenian to Limbu, among them Hebrew, Arabic, Hindi and Thai, a character is typed mark
    by mark, and Delete removes only the last mark. Korean letters are in this range, but make up one syllable.
    Apple has these rules in CFString.c, under kCFStringBackwardDeletionCluster, and WebKit uses them.
*/
- (int)_startOfDeletionBeforeLocation:(int)aLocation
{
    var string = [_textStorage string],
        characterStart = [_textStorage _locationOfCharacterFromLocation:aLocation direction:-1];

    for (var location = aLocation - 1; location > characterStart; location--)
    {
        var code = string.charCodeAt(location);

        if (code >= 0x0530 && code < 0x1950 && !(code >= 0x1100 && code < 0x1200))
            return location;
    }

    return characterStart;
}

- (void)deleteForward:(id)sender
{
    var range = _selectionRange;

    if (!range.length)
        range = _MakeRangeFromAbs(range.location, [_textStorage _locationOfCharacterFromLocation:range.location direction:1]);

    [self _deleteForRange:range];
}

- (void)deleteWordBackward:(id)sender
{
    [self _deleteToLocation:[_textStorage _locationOfWordFromLocation:_selectionRange.location direction:-1]];
}

- (void)deleteWordForward:(id)sender
{
    [self _deleteToLocation:[_textStorage _locationOfWordFromLocation:_selectionRange.location direction:1]];
}

- (void)deleteToBeginningOfLine:(id)sender
{
    [self _deleteToLocation:[self _startOfLineAtLocation:_selectionRange.location]];
}

- (void)deleteToEndOfLine:(id)sender
{
    [self _deleteToEnd:[self _endOfLineAtLocation:_selectionRange.location]];
}

- (void)deleteToBeginningOfParagraph:(id)sender
{
    [self _deleteToLocation:[_textStorage _paragraphRangeForIndex:_selectionRange.location].location];
}

- (void)deleteToEndOfParagraph:(id)sender
{
    [self _deleteToEnd:[_textStorage _endOfParagraphAtLocation:_selectionRange.location]];
}

/* @ignore
    Deletes the text up to anEnd, the end of the line or paragraph, or the line break if the
    insertion point is already there. WebKit describes this in EditorCommand.cpp.
*/
- (void)_deleteToEnd:(int)anEnd
{
    var isAtEnd = anEnd === _selectionRange.location && anEnd < [_layoutManager numberOfCharacters];

    [self _deleteToLocation:isAtEnd ? anEnd + 1 : anEnd];
}

/* @ignore
    Deletes the text between the insertion point and aLocation. If text is selected, only that is
    deleted, as NSTextSelectionNavigation.h describes for deletions.

    2026-12-23: Problem: the commands that delete a word, or up to the end of a line or paragraph,
    deleted other text than they should: the character before the insertion point at the end of
    the text, or the space next to a selected word. Cause: they extended the selection and then
    sent Backspace, which deletes one character when nothing is selected. The delegate was also
    told of that selection, and it stayed if the delegate refused the deletion.
*/
- (void)_deleteToLocation:(int)aLocation
{
    if (![self isSelectable] || ![self isEditable])
        return;

    if (_selectionRange.length)
    {
        [self deleteBackward:self];
        return;
    }

    var range = [self _rangeOfWholeCharactersInRange:_MakeRangeFromAbs(_selectionRange.location, aLocation)];

    // Undo selects the text that it brings back.
    [self _deleteForRange:range selectionRangeAfterUndo:range];
}

// MARK: -
// MARK: The attributes of the text typed next

- (void)setTypingAttributes:(CPDictionary)attributes
{
    if (!attributes)
        attributes = [CPDictionary dictionary];

    if ([self _delegateRespondsToShouldChangeTypingAttributesToAttributes])
    {
        /*
            2026-12-23: Problem: with a delegate that returns the attributes it is given, changing
            the typing attributes could change text elsewhere. Cause: the attributes at the
            selection are the text's own dictionary, and it was kept. In canonical AppKit the
            typing attributes are a copy, see NSTextView.h.
        */
        _typingAttributes = [[self _sendDelegateShouldChangeTypingAttributes:_typingAttributes toAttributes:[attributes copy]] copy];
    }
    else
    {
        _typingAttributes = [attributes copy];

        [self _enrichEssentialTypingAttributes:_typingAttributes];
    }

    // The ruler, the font panel and the color panel show the attributes of the text typed next.
    [self updateRuler];
    [self updateFontPanel];
    [self _updateColorPanelWithColor:[_typingAttributes objectForKey:CPForegroundColorAttributeName]];

    [self _didChangeTypingAttributes];

    // We always clear the saved selection range from the last mouse down event here.
    // This is normally done in mouseUp: but this is if that event was never sent.
    _mouseDownOldSelection = nil;
}

/*
    Returns the attributes for text typed on the empty line in an empty document
    or after a trailing line terminator: the typing attributes when the insertion
    point sits at the end of the text, otherwise those of the final character.
*/
- (CPDictionary)_attributesForExtraLineFragment
{
    var length = [_textStorage length];

    if (!length || (!_selectionRange.length && _selectionRange.location >= length))
        return _typingAttributes;

    return [_textStorage attributesAtIndex:length - 1 effectiveRange:nil];
}

/*
    Applies the typing attributes to the extra line fragment, and posts the
    notification of their change.
*/
- (void)_didChangeTypingAttributes
{
    [_layoutManager _attributesForExtraLineFragmentDidChange:[self _attributesForExtraLineFragment]];
    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextViewDidChangeTypingAttributesNotification object:self];
}

/* @ignore
    Returns the typing attributes for a selection, as in Cocoa: those of the first character of
    a selection, or of the character before an insertion point. At the start of a paragraph the
    insertion point takes the attributes of the paragraph's first character, so that it keeps
    the paragraph's own style. At the end of the text it takes those of the last character.
*/
- (CPDictionary)_typingAttributesForSelectionRange:(CPRange)aRange
{
    var length = [_textStorage length],
        index = aRange.location;

    if (!length)
        return [_typingAttributes copy];

    if (!aRange.length && index > 0)
    {
        var isParagraphStart = [_textStorage _paragraphRangeForIndex:index].location === index;

        if (!isParagraphStart || index >= length)
            index--;
    }

    return [_textStorage attributesAtIndex:MIN(index, length - 1) effectiveRange:nil];
}

/* @ignore
    Adds the font and the text color of the text view if the attributes have none.
*/
- (void)_enrichEssentialTypingAttributes:(CPDictionary)attributes
{
    if (![attributes containsKey:CPFontAttributeName])
        [attributes setObject:[self font] forKey:CPFontAttributeName];

    if (![attributes containsKey:CPForegroundColorAttributeName])
        [attributes setObject:[self textColor] forKey:CPForegroundColorAttributeName];
}

- (CPDictionary)_attributesForFontPanel
{
    // The font panel shows the font that typing would use: that of the first selected character,
    // or of the character before the insertion point.
    var attributes = [[self _typingAttributesForSelectionRange:_selectionRange] mutableCopy];

    [self _enrichEssentialTypingAttributes:attributes];

    return attributes;
}

@end
