/*
 *  CPTextView+Clipboard.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-26.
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

@import <Foundation/CPAttributedString.j>

@import "CPPasteboard.j"
@import "CPPlatformPasteboard.j"
@import "CPTextStorage.j"
@import "CPTextViewCore.j"
@import "_CPRTFParser.j"
@import "_CPRTFProducer.j"

@global CPApp

/*
    Copy, Cut and Paste: what a text view puts on a pasteboard, what it takes from it, and the spaces around a pasted
    word. Dragged text has a pasteboard of its own, see CPTextView+Dragging.j.

    CPPlatformPasteboard connects the general pasteboard with the system clipboard. For a key such as Command-V, the
    browser sends a clipboard event, and CPPlatformPasteboard then asks the first responder to copy, to delete or to
    paste. For a menu item or a button there is no such event, and the commands here do the work.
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

    // FIXME: Without a selection, an empty text takes the place of what was copied before.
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
    Writes aText to a pasteboard in every form that the text view supports. The archive keeps what RTF does not yet
    carry, such as images.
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

    // Whether the text was selected by words decides about the spaces around it when it is pasted.
    [aPasteboard setString:_previousSelectionGranularity + "" forType:_CPSmartPboardType];
}

// MARK: -
// MARK: Paste

/*!
    Pastes the contents of the clipboard at the insertion point or over the selection. A rich text view pastes rich
    text with its attributes.
    @param sender the object requesting this
*/
- (void)paste:(id)sender
{
    [CPPlatformPasteboard _pasteForActionOfSender:sender usingFunction:function()
    {
        [self _pasteString:[self _stringForPasting]];
    }];
}

/*!
    Pastes the contents of the clipboard without its attributes.
    @param sender the object requesting this
*/
- (void)pasteAsPlainText:(id)sender
{
    [CPPlatformPasteboard _pasteForActionOfSender:sender usingFunction:function()
    {
        [self _pasteString:[self _plainStringForPasting]];
    }];
}

/* @ignore
    Pastes after a paste event of the browser. The general pasteboard is already up to date with the system clipboard,
    and anRTFString is the RTF on the system clipboard, or an empty string. With Shift or Option, the text is pasted
    without its attributes.
*/
- (void)_pasteFromGeneralPasteboardWithRTF:(CPString)anRTFString
{
    var richText = [self isRichText] ? [self _richTextFromGeneralPasteboardWithRTF:anRTFString] : nil;

    if (richText)
    {
        var withoutAttributes = [[CPApp currentEvent] modifierFlags] & (CPShiftKeyMask | CPAlternateKeyMask);

        [self _pasteString:withoutAttributes && [richText length] ? [richText string] : richText];
        return;
    }

    // The delay prevents flickering.
    setTimeout(function()
    {
        [self _pasteString:[self _plainStringForPasting]];
    }, 20);
}

/* @ignore
    Returns the text with attributes that a paste event brings, or nil if it brings only plain text.

    RTF that differs from the RTF on the general pasteboard was copied elsewhere. Otherwise the text was copied in the
    application, and the archive on the general pasteboard is the better source.
*/
- (CPAttributedString)_richTextFromGeneralPasteboardWithRTF:(CPString)anRTFString
{
    var pasteboard = [CPPasteboard generalPasteboard],
        text = nil;

    if (!anRTFString || anRTFString === [pasteboard stringForType:CPRTFPboardType])
        text = [pasteboard _objectFromArchiveForType:_CPASPboardType];

    if (!text && anRTFString)
        text = [[_CPRTFParser new] parseRTF:anRTFString];

    return text;
}

// MARK: -
// MARK: Pasting text

/* @ignore
    Inserts a string or an attributed string in place of the selection. If the text was selected by words when it was
    copied, it gets the spaces that separate it from the words around it.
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
    Separates the text that is about to be pasted from the word in front of it. If there is no space between them, one
    is inserted. If there are two, the one at the start of aText is removed, but not at the end of the text. At the very
    start of the text, no space is needed.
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
    Separates the text that was pasted from the word behind it. No space is needed if there already is one, if the
    pasted text ends its line, or at the end of the text.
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
