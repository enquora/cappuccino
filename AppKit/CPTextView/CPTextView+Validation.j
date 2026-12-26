/*
 *  CPTextView+Validation.j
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

@import "CPControl.j"
@import "CPPasteboard.j"
@import "CPTextViewCore.j"

/*
    Says which commands apply to the text and the selection, and shows in a menu item what the command finds there.
*/
@implementation CPTextView (Validation)

/*!
    Validates the Undo and Redo items as the window does: they are enabled only when the undo
    manager has a change to undo or redo, and a menu item's title names the change.
    \c -copy: is enabled when text is selected, and \c -cut: and \c -delete: when text is selected
    and editable. The paste, alignment and underline actions and \c -changeFont: are enabled in
    editable text.
    For \c -toggleRuler:, the item's title becomes "Hide Ruler" or "Show Ruler" to reflect the
    ruler's visibility, and the item is enabled only when the text view uses a ruler and lies
    in a scroll view. \c -copyRuler: is enabled in rich text, and \c -pasteRuler: in editable
    rich text when the ruler pasteboard holds a ruler. \c -changeTextList: is enabled in editable
    rich text, and its item is checked when it shows the list style at the selection.
    \c -bold: and \c -italic: are enabled in editable rich text. Their items and that of
    \c -underline: are checked when the text at the start of the selection has the style.
    \c -insertImage: is enabled in editable rich text.
    \c -copyFont: is enabled in rich text, and
    \c -pasteFont: in editable rich text when the font pasteboard holds a style. The superscript,
    subscript and baseline actions are enabled in editable rich text. Every other item is enabled.
    @param anItem the item to validate
    @return \c YES if the item should be enabled
*/
- (BOOL)validateUserInterfaceItem:(id /*<CPValidatedUserInterfaceItem>*/)anItem
{
    var action = [anItem action];

    /*
        2026-11-25: The window validates the Undo and Redo items, so their titles name the
        change here too. This method enabled them but left the titles "Undo" and "Redo".
    */
    if (action === @selector(undo:) || action === @selector(redo:))
        return [[self window] validateUserInterfaceItem:anItem];

    [self _updateStateOfItem:anItem];

    return [self _canPerformAction:action];
}

/* @ignore
    Returns whether an action applies to the text and the selection. An action that is not named here always does.

    2026-12-23: Cut, Paste, Delete, the alignments and Underline were enabled in text that
    cannot be edited, and Cut, Copy and Delete without a selection. The method did not name
    these actions.
*/
- (BOOL)_canPerformAction:(SEL)anAction
{
    var isEditableRichText = [self isEditable] && [self isRichText];

    switch (anAction)
    {
        case @selector(copy:):
            return _selectionRange.length > 0;

        case @selector(cut:):
        case @selector(delete:):
            return [self isEditable] && _selectionRange.length > 0;

        /*
            AppKit also disables Paste when the pasteboard holds nothing that the text view can read.
            A web page cannot look at the system clipboard while a menu opens, so Paste is enabled in
            all editable text. The font manager asks about -changeFont: to validate the Font menu's
            items.
        */
        case @selector(paste:):
        case @selector(pasteAsPlainText:):
        case @selector(changeFont:):
        case @selector(underline:):
        case @selector(alignLeft:):
        case @selector(alignCenter:):
        case @selector(alignRight:):
        case @selector(alignJustified:):
            return [self isEditable];

        case @selector(bold:):
        case @selector(italic:):
        case @selector(superscript:):
        case @selector(subscript:):
        case @selector(unscript:):
        case @selector(raiseBaseline:):
        case @selector(lowerBaseline:):
        case @selector(changeTextList:):
        case @selector(insertImage:):
            return isEditableRichText;

        // As in Cocoa, rulers and styles can be copied and pasted only in rich text.
        case @selector(copyRuler:):
        case @selector(copyFont:):
            return [self isRichText];

        case @selector(pasteRuler:):
            return isEditableRichText && [self _pasteboardWithName:CPRulerPboard hasType:CPRulerPboardType];

        case @selector(pasteFont:):
            return isEditableRichText && [self _pasteboardWithName:CPFontPboard hasType:CPFontPboardType];

        case @selector(toggleRuler:):
            return _usesRuler && !![self enclosingScrollView];
    }

    return YES;
}

- (BOOL)_pasteboardWithName:(CPString)aName hasType:(CPString)aType
{
    return !![[CPPasteboard pasteboardWithName:aName] availableTypeFromArray:[aType]];
}

/* @ignore
    Checks the item of a style that the text at the start of the selection has, and names the ruler's item after
    what it will do. An object that is no menu item may have no state and no title.
*/
- (void)_updateStateOfItem:(id)anItem
{
    var action = [anItem action],
        isChecked = NO;

    if (action === @selector(toggleRuler:) && [anItem respondsToSelector:@selector(setTitle:)])
        [anItem setTitle:[self isRulerVisible] ? @"Hide Ruler" : @"Show Ruler"];

    if (![anItem respondsToSelector:@selector(setState:)])
        return;

    switch (action)
    {
        /*
            2026-12-26: Problem: the Underline item was not checked for underlined text. Cause:
            -validateUserInterfaceItem: enabled the item without setting its state.
        */
        case @selector(underline:):
            isChecked = [self _isUnderlinedAtSelectionStart];
            break;

        case @selector(bold:):
            isChecked = [[self _fontAtSelectionStart] isBold];
            break;

        case @selector(italic:):
            isChecked = [[self _fontAtSelectionStart] isItalic];
            break;

        case @selector(changeTextList:):
            isChecked = [self _textListStyleMatchesItem:anItem];
            break;

        default:
            return;
    }

    [anItem setState:isChecked ? CPOnState : CPOffState];
}

@end
