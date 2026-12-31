/*
 *  CPTextView+Pasteboard.j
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

@import <Foundation/CPAttributedString.j>

@import "_CPInputManager.j"
@import "_CPRTFParser.j"
@import "_CPRTFProducer.j"
@import "CPPasteboard.j"
@import "CPTextStorage.j"
@import "CPTextViewCore.j"

/*
    Implements Copy, Cut, and Paste. Copy and Cut write to the general pasteboard.
    Paste reads from it, and adjusts the spaces around a pasted word.

    Dragging uses a separate pasteboard, and is implemented in
    CPTextView+Dragging.j.
*/
@implementation CPTextView (Pasteboard)

// MARK: -
// MARK: Copy and Cut

/*!
    Copies the selected text to the general pasteboard. Rich text is copied with its attributes, and as plain text for
    other applications. Without a selection, the pasteboard is unchanged.
    @param sender the object requesting this
*/
- (void)copy:(id)sender
{
    if (!_selectionRange.length)
        return;

    [self _writeText:[_textStorage attributedSubstringFromRange:CPMakeRangeCopy(_selectionRange)]
        toPasteboard:[CPPasteboard generalPasteboard]];
}

/*!
    Moves the selected text to the general pasteboard. Without a selection, or if the text cannot be edited, the
    pasteboard is unchanged.
    @param sender the object requesting this
*/
- (void)cut:(id)sender
{
    if (![self isEditable] || !_selectionRange.length)
        return;

    [self copy:sender];
    [self deleteBackward:sender handleSmart:_previousSelectionGranularity];
}

/* @ignore
    Writes aText to aPasteboard in every format that the text view supports. The archive preserves content that the RTF
    producer does not support yet, such as images.
*/
- (void)_writeText:(CPAttributedString)aText toPasteboard:(CPPasteboard)aPasteboard
{
    var string = [aText string];

    if ([self isRichText])
    {
        string = [string stringByReplacingOccurrencesOfString:_CPAttachmentCharacterAsString withString:@""];

        [aPasteboard declareTypes:[CPStringPboardType, CPRTFPboardType, _CPSmartPboardType, _CPASPboardType] owner:nil];
        [aPasteboard setString:[_CPRTFProducer produceRTF:aText documentAttributes:@{}] forType:CPRTFPboardType];
        [aPasteboard _setArchiveOfObject:[aText _attributedStringForArchiving] forType:_CPASPboardType];
    }
    else
        [aPasteboard declareTypes:[CPStringPboardType, _CPSmartPboardType] owner:nil];

    [aPasteboard setString:string forType:CPStringPboardType];

    // The selection granularity determines whether spaces are adjusted around the text when it is pasted.
    [aPasteboard setString:_previousSelectionGranularity + "" forType:_CPSmartPboardType];
}

// MARK: -
// MARK: Paste

/*!
    Pastes the contents of the general pasteboard at the insertion point, or in place of the selection. A rich text view
    retains the attributes of the pasted text, and accepts images if the pasteboard holds no text.
    @param sender the object requesting this
*/
- (void)paste:(id)sender
{
    if (![self isRichText])
        return [self pasteAsPlainText:sender];

    var string = [self _stringForPasting],
        images = [[CPPasteboard generalPasteboard] dataForType:_CPItemProvidersPboardType];

    /*
        Text and an image on the pasteboard can represent the same content. For
        example, a spreadsheet copies cells as text and also as an image of these
        cells. Only the text is inserted, so that the content appears once and
        remains editable.
    */
    if ([string length])
        [self _pasteString:string];
    else if (images)
        [self _insertImagesFromItemProviders:images];
}

/*!
    Pastes the text on the general pasteboard without its attributes.
    @param sender the object requesting this
*/
- (void)pasteAsPlainText:(id)sender
{
    [self _pasteString:[self _plainStringForPasting]];
}

// MARK: -
// MARK: Pasting text

/* @ignore
    Inserts a string or an attributed string in place of the selection. If the text was selected by word when it was
    copied, spaces are added or removed so that it is separated from the neighboring words.
*/
- (void)_pasteString:(id)aString
{
    if (!aString)
        return;

    var text = aString,
        adjustsSpaces = [self _shouldUseSmartPasting];

    if (![text isKindOfClass:[CPAttributedString class]])
        text = [[CPAttributedString alloc] initWithString:aString attributes:nil];

    if (adjustsSpaces)
        [self _adjustSpaceBeforePastingText:text];

    [self insertText:text];

    if (adjustsSpaces)
        [self _insertSpaceAfterPastedText];
}

/* @ignore
    Ensures that aText, which is about to be pasted, is separated from the preceding word. If neither side has a space, one
    is inserted into the text view. If both have one, the leading space of aText is removed, unless the insertion point
    is at the end of the document. At the start of the document, aText needs no leading space, so any is removed.
*/
- (void)_adjustSpaceBeforePastingText:(CPAttributedString)aText
{
    var location = _selectionRange.location,
        followsSpace = location > 0 && [_textStorage _isSpaceOrLineEndAtIndex:location - 1];

    if ([aText _isSpaceOrLineEndAtIndex:0])
    {
        if (location === 0 || followsSpace && location !== [_layoutManager numberOfCharacters])
            [aText deleteCharactersInRange:CPMakeRange(0, 1)];
    }
    else if (location > 0 && !followsSpace)
        [self insertText:@" "];
}

/* @ignore
    Inserts a space between the pasted text and the word that follows it. No space is inserted if one is already present,
    if the pasted text ends with a line break, or if the insertion point is at the end of the document.
*/
- (void)_insertSpaceAfterPastedText
{
    var location = _selectionRange.location;

    if (![_textStorage _isSpaceOrLineEndAtIndex:CPMaxRange(_selectionRange)] &&
        ![_textStorage _isLineEndAtIndex:MAX(0, location - 1)] &&
        location !== [_layoutManager numberOfCharacters])
        [self insertText:@" "];
}

@end
