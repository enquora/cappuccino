/*
 *  CPSecureTextFieldCell.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-17.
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

@import "CPTextFieldCell.j"

/*
    The character drawn in place of each character of the text.

    2026-12-17: CPSecureTextField draws U+2022 BULLET; the cell draws the
    same, so that a secure field looks the same when it moves to the cell.
*/
var CPSecureTextFieldCellBullet = "•";

/*!
    @ingroup appkit
    @class CPSecureTextFieldCell

    A text field cell that hides its text, as canonical AppKit's
    NSSecureTextFieldCell does: it draws a bullet for each character, or
    no characters at all, while its value stays the text itself.
*/
/*
    2026-12-17: The cell draws and measures the bullets in place of the
    text, so its size follows the bullets that it shows. The placeholder
    shows while the cell is empty, as in any text field cell.

    2026-12-21: The text is edited in a field editor of the cell's own, as
    in canonical AppKit; see _CPSecureFieldEditor.j.
*/
@implementation CPSecureTextFieldCell : CPTextFieldCell
{
    BOOL    _echosBullets;
}

/*
    Sets the values that each initializer shares.
*/
- (void)_initCellDefaults
{
    [super _initCellDefaults];

    _echosBullets = YES;
}

/*!
    Returns YES if the cell draws a bullet for each character of its text,
    and NO if it draws no characters. The default is YES.
*/
- (BOOL)echosBullets
{
    return _echosBullets;
}

- (void)setEchosBullets:(BOOL)flag
{
    _echosBullets = !!flag;

    [self _applyEchosBulletsToFieldEditor:_fieldEditor];
    [self _updateControlView];
}

- (void)_applyEchosBulletsToFieldEditor:(CPText)textObject
{
    if ([textObject respondsToSelector:@selector(setEchosBullets:)])
        [textObject setEchosBullets:_echosBullets];
}

/*!
    Returns the secure field editor of the view's window, which does not
    show the text and does not let the user cut or copy it.
*/
- (CPText)fieldEditorForView:(CPView)aView
{
    return [[aView window] _secureFieldEditor];
}

/*!
    Sets up the field editor from the cell, as CPTextFieldCell does, and has
    it echo bullets as the cell does.
    @param textObject the field editor
    @return textObject
*/
- (CPText)setUpFieldEditorAttributes:(CPText)textObject
{
    textObject = [super setUpFieldEditorAttributes:textObject];

    [self _applyEchosBulletsToFieldEditor:textObject];

    return textObject;
}

/*
    Returns the frame of the bullets in aFrame, which are always one line.

    2026-12-21: The field editor shows one line, since a browser's password
    input has no second. The cell of a field several lines high would
    otherwise draw its bullets at the top and edit them in the middle.
*/
- (CGRect)_titleTextFrameInRect:(CGRect)aFrame inView:(CPView)aView string:(CPString)aString lineHeight:(float)aLineHeight wraps:(BOOL)shouldWrap
{
    return [super _titleTextFrameInRect:aFrame inView:aView string:aString lineHeight:aLineHeight wraps:NO];
}

/*
    The title is the placeholder while the cell is empty, and otherwise a
    bullet for each character of the text, or nothing.
*/
- (CPString)_titleString
{
    if ([self _showsPlaceholder])
        return [super _titleString];

    if (!_echosBullets)
        return @"";

    var length = ([self stringValue] || @"").length;

    return Array(length + 1).join(CPSecureTextFieldCellBullet);
}

@end

var CPSecureTextFieldCellEchosBulletsKey = @"CPSecureTextFieldCellEchosBulletsKey";

@implementation CPSecureTextFieldCell (CPCoding)

- (id)initWithCoder:(CPCoder)aCoder
{
    self = [super initWithCoder:aCoder];

    if (self)
        _echosBullets = [aCoder containsValueForKey:CPSecureTextFieldCellEchosBulletsKey] ? [aCoder decodeBoolForKey:CPSecureTextFieldCellEchosBulletsKey] : YES;

    return self;
}

- (void)encodeWithCoder:(CPCoder)aCoder
{
    [super encodeWithCoder:aCoder];

    [aCoder encodeBool:_echosBullets forKey:CPSecureTextFieldCellEchosBulletsKey];
}

@end
