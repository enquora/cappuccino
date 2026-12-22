/*
 * CPSecureTextField.j
 * AppKit
 *
 * Created by Francisco Tolmasky.
 * Copyright 2008, 280 North, Inc.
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

@import "CPTextField.j"
@import "CPSecureTextFieldCell.j"


/*!
    @ingroup appkit
    @class CPSecureTextField

    A text field that hides the typed text, for a password or any other
    text that must be kept secret. As in canonical AppKit, it is a class of
    its own, and its cell, CPSecureTextFieldCell, hides the text.
*/
/*
    2026-12-21: CPTextField had a -setSecure: that turned any text field
    into a password field. Problem: once text fields were edited in the
    window's field editor, such a field showed its password while it was
    typed. Cause: there were two ways to make a password field, and each had
    to be kept secure on its own. Canonical AppKit's NSTextField has no such
    method, and nothing in the browser requires one, so it is removed: this
    class is the only way. For a "Show Password" button, an application puts
    a CPSecureTextField and a CPTextField in the same place and shows one of
    them.

    The cell edits the text in a field editor of its own, as canonical
    AppKit's does; see _CPSecureFieldEditor.j. That editor uses the browser's
    own <input type="password">, not a plain input that only looks like one.
    Bullets hide the text on the screen; the element's type also tells the
    browser that the text is secret:

    - The browser itself obscures the value, as the HTML standard asks, so
      that people other than the user cannot see it.
    - On macOS, Safari and Chrome turn on secure event input while a
      password input has the focus, which keeps other programs from reading
      the keys that are typed.
    - Password managers recognise the field and can fill it.

    It does not hide the text from the page. A script that runs in the page
    can read the value of a password input as easily as that of any other,
    and this field holds its text as a plain string. An application that
    lets a hostile script into its page has lost the password, whatever the
    field does.

    Sources: Apple's NSSecureTextField and NSSecureTextFieldCell
    documentation; the HTML standard, "Password state (type=password)";
    updateSecureInputState in WebKit's WebViewImpl.mm and
    ui/base/cocoa/secure_password_input.mm in Chromium.

    TODO: Audit the security of secure text entry as a whole, in each
    supported browser: every place that reads, copies, keeps or passes on
    the text of a secure field. That includes the input element and what
    remains in it after editing, the pasteboard and dragging, menus, undo,
    archiving, bindings, notifications, logging, accessibility and autofill.
*/
@implementation CPSecureTextField : CPTextField
{
}

/*!
    Returns the class of the cell that a new secure text field uses:
    CPSecureTextFieldCell.
*/
+ (Class)cellClass
{
    return [CPSecureTextFieldCell class];
}

/*
    2026-12-21: The user can neither copy nor cut the text of a secure
    field, whether or not it is being edited. While it is edited, the
    secure field editor sees to that. CPTextField also answers -copy: and
    -cut: itself, which NSTextField does not: from its context menu, and for
    a field that can be selected but not edited, which has no field editor.
    The field therefore refuses them too.
*/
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

@end
