/*
 *  CPTextView+Clipboard.j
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

@import "CPPasteboard.j"
@import "CPPlatformPasteboard.j"
@import "CPTextStorage.j"
@import "CPTextViewCore.j"
@import "_CPRTFParser.j"
@import "_CPRTFProducer.j"

/*
    This category implements the Copy, Cut and Paste commands of a text view, including the spaces that are inserted or
    removed around a pasted word. Dragging uses a separate pasteboard and is implemented in CPTextView+Dragging.j.

    CPPlatformPasteboard synchronizes the general pasteboard with the system clipboard. paste: behaves the same whether
    it is sent by a menu item, a key equivalent, a button or the application.

    When the user copies or cuts with a key, the browser sends a clipboard event, and CPPlatformPasteboard sends copy:
    and, for Cut, deleteBackward: to the first responder. A menu item or a button causes no clipboard event, so copy:
    and cut: do all of the work themselves.
*/
@implementation CPTextView (Clipboard)

// MARK: -
// MARK: Copy and Cut

/*!
    Copies the selected text to the general pasteboard. Rich text is copied with its attributes, and as plain text for
    other applications.
    @param sender the object requesting this
*/
- (void)copy:(id)sender
{
    var text = [_textStorage attributedSubstringFromRange:CPMakeRangeCopy(_selectionRange)],
        pasteboard = [CPPasteboard generalPasteboard];

    // FIXME: If nothing is selected, the contents of the general pasteboard are replaced with an empty string.
    [self _writeText:text toPasteboard:pasteboard];

    if (_selectionRange.length)
        [CPPlatformPasteboard _copyStringToSystemClipboard:[pasteboard stringForType:CPStringPboardType]
                                         forActionOfSender:sender];
}

/*!
    Copies the selected text to the general pasteboard, and deletes it.
    @param sender the object requesting this
*/
- (void)cut:(id)sender
{
    if ([CPPlatformPasteboard _browserSendsEventForActionOfSender:sender] || !_selectionRange.length)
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
    Pastes the contents of the clipboard at the insertion point, or in place of the selection. A rich text view keeps the
    attributes of the pasted text and also accepts images.
    @param sender the object requesting this
*/
- (void)paste:(id)sender
{
    [CPPlatformPasteboard _updateGeneralPasteboardAndPerform:function(someImages)
    {
        if (![self isRichText])
            [self _pasteString:[self _plainStringForPasting]];
        else if ([someImages count])
            [self _insertImagesFromItemProviders:someImages];
        else
            [self _pasteString:[self _stringForPasting]];
    }];
}

/*!
    Pastes the contents of the clipboard without its attributes.
    @param sender the object requesting this
*/
- (void)pasteAsPlainText:(id)sender
{
    [CPPlatformPasteboard _updateGeneralPasteboardAndPerform:function()
    {
        [self _pasteString:[self _plainStringForPasting]];
    }];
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
