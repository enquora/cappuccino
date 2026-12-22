/*
 *  _CPSecureFieldEditor.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-21.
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

@import "_CPFieldEditor.j"

/*
    The character that a browser shows for each character of a password
    input: U+2022 BULLET.
*/
var _CPSecureFieldEditorBullet = @"\u2022";

/*
    2026-12-21: The field editor of a secure text field. Apple documents
    that NSSecureTextFieldCell "overrides the general cell use of the field
    editor to provide its own field editor, which doesn't display text or
    allow the user to cut or copy its value". This is that editor;
    CPSecureTextFieldCell returns it from -fieldEditorForView:. A window
    keeps one, apart from its ordinary field editor, for all its secure
    fields.

    It edits in an <input type="password">, for the reasons given in
    CPSecureTextField.j. It differs from the ordinary field editor in these
    ways:

    - Copy and Cut do nothing, and menus do not offer them. Problem: the
      password in a secure field could be copied, and from the context menu
      it went to the system clipboard, which other programs can read. Cause:
      a browser refuses both commands in a password input, but Cappuccino
      copies from its own text and not from the element, so the refusal
      protected nothing. Paste stays, because people paste passwords from a
      password manager.
    - Once editing ends, or the editor leaves its field, the element is
      emptied and given up, and the next session gets a new one. Neither the
      text nor the browser's undo history of it stays behind.
    - The text is always one line, since a password input has no second.
*/
@implementation _CPSecureFieldEditor : _CPFieldEditor
{
    BOOL    _echosBullets;
}

- (id)initWithFrame:(CGRect)aFrame
{
    self = [super initWithFrame:aFrame];

    if (self)
        _echosBullets = YES;

    return self;
}

// MARK: - Echoing bullets

/*
    Returns YES if a bullet shows for each character of the text, and NO if
    only the insertion point shows.

    2026-12-21: A browser always draws bullets in a password input. To show
    none, the editor makes them transparent and leaves the insertion point
    its colour. The insertion point still moves by the width of a bullet for
    each character; Apple's documentation does not say whether it moves in
    canonical AppKit.
*/
- (BOOL)echosBullets
{
    return _echosBullets;
}

- (void)setEchosBullets:(BOOL)flag
{
    _echosBullets = !!flag;
    [self _updateInputElementStyle];
}

/*
    The element holds bullets, drawn or transparent, so a press is measured
    against them.
*/
- (CPString)_shownString
{
    return Array([self string].length + 1).join(_CPSecureFieldEditorBullet);
}

// MARK: - One line

- (void)_setWrapsLines:(BOOL)shouldWrap
{
}

/*
    2026-12-21: A password input drops a line break, so the break would be
    in the field's value without the user seeing it.
*/
- (void)insertNewlineIgnoringFieldEditor:(id)sender
{
}

// MARK: - Pasteboard and menus

- (void)copy:(id)sender
{
}

- (void)cut:(id)sender
{
}

- (BOOL)validateUserInterfaceItem:(id /*<CPValidatedUserInterfaceItem>*/)anItem
{
    var action = [anItem action];

    if (action === @selector(copy:) || action === @selector(cut:))
        return NO;

    return [super validateUserInterfaceItem:anItem];
}

// MARK: - Input element

- (CPString)_inputElementType
{
    return @"password";
}

/*
    2026-12-22: Only an <input> hides what is typed, so a password is edited
    in one whatever the delegate says about AutoFill.
*/
- (CPString)_inputElementTagName
{
    return @"input";
}

- (void)_updateInputElementStyle
{
    [super _updateInputElementStyle];

    if (!_DOMInputElement)
        return;

    var style = _DOMInputElement.style;

    style.caretColor = style.color;

    if (!_echosBullets)
        style.color = @"transparent";
}

/*
    Empties the input element and gives it up, so that nothing of the text
    stays in it. The text of an unfinished composition goes too.
*/
- (void)_detachInputElement
{
    [super _detachInputElement];

    _stringBeforeComposition = nil;
    _selectedRangeBeforeComposition = nil;

    if (!_DOMInputElement)
        return;

    _DOMInputElement.value = @"";
    _DOMInputElement = nil;
}

@end
