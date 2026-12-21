/*
 *  CPActionCell.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-08.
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

@import "CPCell.j"

/*!
    @ingroup appkit
    @class CPActionCell

    A cell that displays text or an image, supplies the target and action
    that its control uses, and tracks the pointer: it highlights its area
    and sends its action to its target as the pointer moves.

    The control view of an action cell is the view in which the cell was
    last drawn or tracked. It is not a fixed owner: one cell can be drawn in
    more than one view.

    While the cell is in a control view, a change to its value or to an
    attribute that changes its look sends -updateCell: to the view, and a
    read of its value first sends -validateEditing to the view, so that
    text the user is editing is taken in. Each message is sent only if the
    view responds to it.
*/
@implementation CPActionCell : CPCell
{
    id          _target;
    SEL         _action;
    CPInteger   _tag;
    CPView      _controlView;
}

/*
    Sets the values that each initializer shares.
*/
- (void)_initCellDefaults
{
    [super _initCellDefaults];

    _target = nil;
    _action = nil;
    _tag = 0;
    _controlView = nil;
}

// MARK: - Target, action and tag

/*!
    Returns the object that receives the action of the cell.
*/
- (id)target
{
    return _target;
}

/*!
    Sets the object that receives the action of the cell. nil sends the
    action along the responder chain.
*/
- (void)setTarget:(id)aTarget
{
    _target = aTarget;
}

/*!
    Returns the action of the cell.
*/
- (SEL)action
{
    return _action;
}

/*!
    Sets the action of the cell. nil stops the cell from sending an action.
*/
- (void)setAction:(SEL)anAction
{
    _action = anAction;
}

/*!
    Returns the tag of the cell. The default is 0.
*/
- (CPInteger)tag
{
    return _tag;
}

/*!
    Sets the tag of the cell.
*/
- (void)setTag:(CPInteger)aTag
{
    _tag = aTag;
}

// MARK: - Control view

/*!
    Returns the view in which the cell was last drawn or tracked.
*/
- (CPView)controlView
{
    return _controlView;
}

/*!
    Sets the view in which the cell is drawn or tracked.
*/
- (void)setControlView:(CPView)aView
{
    _controlView = aView;
}

/*
    Tells the control view that the cell changed.

    2026-12-08: Earlier AppKit documentation states that NSActionCell sends
    -updateCell: to its control view after a change to its value or to an
    attribute that changes its look, and -validateEditing before a read of
    its value. GNUstep does the same. Current documentation omits these
    overrides. The messages are sent only if the view responds: CPControl
    implements -validateEditing but not -updateCell:, and a
    view that is not a control implements neither.
*/
- (void)_updateControlView
{
    if (!_controlView)
        return;

    /*
        2026-12-08: A view without -updateCell: lays out again, because a
        control draws its cells in layout (see CPCell+Drawing.j).
    */
    if ([_controlView respondsToSelector:@selector(updateCell:)])
        [_controlView updateCell:self];
    else
        [_controlView setNeedsLayout];
}

/*
    Asks the control view to take in text that the user is editing.
*/
- (void)_validateControlViewEditing
{
    if (_controlView && [_controlView respondsToSelector:@selector(validateEditing)])
        [_controlView validateEditing];
}

// MARK: - Value

- (id)objectValue
{
    [self _validateControlViewEditing];
    return [super objectValue];
}

- (void)setObjectValue:(id)anObject
{
    [super setObjectValue:anObject];
    [self _updateControlView];
}

- (CPString)stringValue
{
    [self _validateControlViewEditing];
    return [super stringValue];
}

- (void)setStringValue:(CPString)aString
{
    [super setStringValue:aString];
    [self _updateControlView];
}

- (CPAttributedString)attributedStringValue
{
    [self _validateControlViewEditing];
    return [super attributedStringValue];
}

- (void)setAttributedStringValue:(CPAttributedString)anAttributedString
{
    [super setAttributedStringValue:anAttributedString];
    [self _updateControlView];
}

- (double)doubleValue
{
    [self _validateControlViewEditing];
    return [super doubleValue];
}

- (float)floatValue
{
    [self _validateControlViewEditing];
    return [super floatValue];
}

- (CPInteger)integerValue
{
    [self _validateControlViewEditing];
    return [super integerValue];
}

- (int)intValue
{
    [self _validateControlViewEditing];
    return [super intValue];
}

// MARK: - Attributes that change the look of the cell

- (void)setEnabled:(BOOL)shouldBeEnabled
{
    [super setEnabled:shouldBeEnabled];
    [self _updateControlView];
}

- (void)setBordered:(BOOL)shouldBeBordered
{
    [super setBordered:shouldBeBordered];
    [self _updateControlView];
}

- (void)setBezeled:(BOOL)shouldBeBezeled
{
    [super setBezeled:shouldBeBezeled];
    [self _updateControlView];
}

- (void)setAlignment:(CPTextAlignment)anAlignment
{
    [super setAlignment:anAlignment];
    [self _updateControlView];
}

- (void)setFont:(CPFont)aFont
{
    [super setFont:aFont];
    [self _updateControlView];
}

- (void)setImage:(CPImage)anImage
{
    [super setImage:anImage];
    [self _updateControlView];
}

@end

var CPActionCellTargetKey       = @"CPActionCellTargetKey",
    CPActionCellActionKey       = @"CPActionCellActionKey",
    CPActionCellTagKey          = @"CPActionCellTagKey",
    CPActionCellControlViewKey  = @"CPActionCellControlViewKey";

@implementation CPActionCell (CPCoding)

/*
    The target and the control view are archived as conditional objects:
    they are kept only if another object in the archive refers to them.
*/
- (id)initWithCoder:(CPCoder)aCoder
{
    self = [super initWithCoder:aCoder];

    if (self)
    {
        _target = [aCoder decodeObjectForKey:CPActionCellTargetKey];
        _action = [aCoder decodeObjectForKey:CPActionCellActionKey];
        _tag = [aCoder containsValueForKey:CPActionCellTagKey] ? [aCoder decodeIntForKey:CPActionCellTagKey] : 0;
        _controlView = [aCoder decodeObjectForKey:CPActionCellControlViewKey];
    }

    return self;
}

- (void)encodeWithCoder:(CPCoder)aCoder
{
    [super encodeWithCoder:aCoder];

    if (_target)
        [aCoder encodeConditionalObject:_target forKey:CPActionCellTargetKey];

    if (_action)
        [aCoder encodeObject:_action forKey:CPActionCellActionKey];

    [aCoder encodeInt:_tag forKey:CPActionCellTagKey];

    if (_controlView)
        [aCoder encodeConditionalObject:_controlView forKey:CPActionCellControlViewKey];
}

@end
