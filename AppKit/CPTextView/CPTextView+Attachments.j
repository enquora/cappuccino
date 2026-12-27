/*
 *  CPTextView+Attachments.j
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
@import <Foundation/CPNotificationCenter.j>

@import "CPOpenPanel.j"
@import "CPTextAttachment.j"
@import "CPTextStorage.j"
@import "CPTextViewCore.j"

/*
    Images in rich text. An image is a CPTextAttachment, and one character of the text stands for it. The user inserts
    images with -insertImage:, or pastes them.

    The other parts of the work are not here. CPTextAttachment loads the data of the images. CPAttributedString finds the
    attachments in a text and gives them their views, see -_addTextAttachmentViews. CPTypesetter lays out the view as the
    character, at most as wide as the room between the indents of its paragraph.
*/
@implementation CPTextView (Attachments)

// MARK: -
// MARK: Inserting images

/*!
    Lets the user choose image files with an open panel, and inserts them as attachments at the
    insertion point, or in place of the selection, in the order chosen.
    @param aSender the object requesting this
*/
- (@action)insertImage:(id)aSender
{
    if (![self isRichText] || ![self isEditable])
        return;

    var openPanel = [CPOpenPanel openPanel];

    [openPanel setAllowedFileTypes:[@"image/*"]];
    [openPanel setAllowsMultipleSelection:YES];
    [openPanel beginWithCompletionHandler:function(aResponse)
    {
        if (aResponse === CPOKButton)
            [self _insertImagesFromItemProviders:[openPanel itemProviders]];
    }];
}

/* @ignore
    Loads the images among some items, such as chosen or pasted files, and inserts them together once all of them have
    loaded.
*/
- (void)_insertImagesFromItemProviders:(CPArray)someItemProviders
{
    [CPTextAttachment _loadTextAttachmentsFromItemProviders:someItemProviders completionHandler:function(someAttachments)
    {
        [self _insertTextAttachments:someAttachments];
    }];
}

/* @ignore
    Inserts attachments in place of the selection. Their characters have the attributes that typed text would have.
    Without an attachment, the selected text stays.
*/
- (void)_insertTextAttachments:(CPArray)someAttachments
{
    if (!someAttachments.length)
        return;

    var string = [[CPAttributedString alloc] initWithString:@""];

    someAttachments.forEach(function(anAttachment)
    {
        var attachmentString = [CPAttributedString attributedStringWithAttachment:anAttachment],
            attributes = [_typingAttributes mutableCopy];

        [attributes addEntriesFromDictionary:[attachmentString attributesAtIndex:0 effectiveRange:nil]];
        [attachmentString setAttributes:attributes range:CPMakeRange(0, 1)];
        [string appendAttributedString:attachmentString];
    });

    [self insertText:string];
}

// MARK: -
// MARK: The size of an image

/* @ignore
    The size at which an attachment is shown has changed, for example because its image has loaded. If the attachment is
    in this text, the text is laid out again from it on. Every text view is told of every attachment.

    2026-12-26: Problem: an exception was raised when an image had loaded, if there was a text view without a text
    container. Cause: that text view looked for the attachment in its text, although it had none.
*/
- (void)_textAttachmentDidChangeSize:(CPNotification)aNotification
{
    if (!_textStorage)
        return;

    var index = [_textStorage _indexOfTextAttachment:[aNotification object]];

    if (index === CPNotFound)
        return;

    [_layoutManager invalidateLayoutForCharacterRange:CPMakeRange(index, 1) actualCharacterRange:nil];
    [self sizeToFit];
    [self setNeedsDisplay:YES];
}

@end
