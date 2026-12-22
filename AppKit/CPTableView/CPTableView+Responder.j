/*
 * CPTableView+Responder.j
 * AppKit
 *
 * Created by Francisco Tolmasky.
 * Copyright 2009, 280 North, Inc.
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

@import "CPTableViewCore.j"


@class CPButton
@class CPClipView
@class CPUserDefaults
@class CPTableHeaderView
@class CPTableView
@class _CPTableColumnHeaderView
@class CPClipView
@class CPButton
@class _CPDropOperationDrawingView


@implementation CPTableView (Responder)


/*!
    @ignore
*/
- (void)becomeKeyWindow
{
    [self _notifyViewDidBecomeFirstResponder];
    [self setNeedsDisplay:YES];
}

/*!
    @ignore
*/
- (void)resignKeyWindow
{
    [self _notifyViewDidResignFirstResponder];
    [self setNeedsDisplay:YES];
}

/*!
    @ignore
*/
- (BOOL)acceptsFirstResponder
{
    /*
        2026-12-07: A disabled table view became first responder and took arrow keys. Only
        mouseDown: checked the enabled state (CPControl). As in AppKit, a disabled table view
        refuses first responder.
    */
    return [self isEnabled];
}

/*!
    @ignore
*/
- (BOOL)needsPanelToBecomeKey
{
    return YES;
}

/*!
    @ignore
*/
- (CPView)hitTest:(CGPoint)aPoint
{
    var hit = [super hitTest:aPoint];

    if ([[CPApp currentEvent] type] !== CPLeftMouseDown)
        return hit;

    /*
        2026-12-22: A control cell, such as a checkbox, takes the press itself, so an edit in
        another cell must end here. If it may not, the control does not take the press. Storing the
        value can reload the table view, which gives the rows other views, so the press is looked
        up again.
    */
    if (_editingSession && [self _isControlCellView:hit])
    {
        if (![self _endEditingIfAllowed])
            return self;

        [self layoutIfNeeded];
        hit = [super hitTest:aPoint];
    }

    return [self _hitTest:hit];
}

/*
    Returns YES if aView is a control that shows a cell and takes a press itself. A text field does
    not: the table view edits it.
*/
- (BOOL)_isControlCellView:(CPView)aView
{
    if (_isViewBased || ![aView isKindOfClass:[CPControl class]] || [aView isKindOfClass:[CPTextField class]])
        return NO;

    var column;

    [self getColumn:@ref(column) row:nil forView:aView];

    return column !== -1 && [_tableColumns[column] isEditable];
}

/*!
    @ignore
    A press ends the edit of a cell and stores its value before anything else happens, so that a
    changed selection or an action finds the new value. If the edit may not end, the press does
    nothing. A press in the field editor does not arrive here.
*/
- (void)mouseDown:(CPEvent)anEvent
{
    [self _cancelPendingEdit];

    if ([self _endEditingIfAllowed])
        [super mouseDown:anEvent];
}

- (id)_hitTest:(CPView)aView
{
    var column,
        row;

    /*
        2026-12-22: The field editor covers the text of the edited cell. A press beside it, in the
        same cell, is a press in the table view. The field that shows the cell would take it and
        edit for itself.
    */
    if (_editingSession && aView === _editingSession.dataView)
        return self;

    if ([aView acceptsFirstResponder])
    {
        [self getColumn:@ref(column) row:@ref(row) forView:aView];

        if (![self isRowSelected:row])
        {
            if (_selectionHighlightStyle == CPTableViewSelectionHighlightStyleNone)
                return aView;

            return self;
        }
    }
    else if (!_isViewBased && [aView isKindOfClass:[CPControl class]] && ![aView isKindOfClass:[CPTextField class]])
    {
        /*
            2026-11-25: a click on a checkbox in a column that is not editable changed the value.
            This branch sent every mouse-down on a control cell, such as a checkbox, to the
            control and committed its new value, and it did not check the column. As in AppKit,
            a control cell in a column that is not editable now does not take the click; the
            table view takes it and selects the row.
        */
        [self getColumn:@ref(column) row:@ref(row) forView:aView];

        if (column === -1 || ![_tableColumns[column] isEditable])
            return self;

        [aView addObserver:self forKeyPath:@"objectValue" options:CPKeyValueObservingOptionOld | CPKeyValueObservingOptionNew context:"editing"];
    }

    return aView;
}

- (void)_removeObservers
{
    if (!_isObserving)
        return;

    [self _stopObservingClipView];
    [super _removeObservers];
}

- (void)_addObservers
{
    if (_isObserving)
        return;

    [self _startObservingClipView];
    [super _addObservers];
}

/*!
    Called when the receiver is about to be moved to a new window.
    @param aWindow the window to which the receiver will be moved.
*/
- (void)viewWillMoveToWindow:(CPWindow)aWindow
{
    [super viewWillMoveToWindow:aWindow];

    [self _stopObservingFirstResponderForWindow:[self window]];

    if (aWindow)
        [self _startObservingFirstResponderForWindow:aWindow];
}

- (void)_startObservingClipView
{
    if (!_observedClipView)
        return;

    var defaultCenter = [CPNotificationCenter defaultCenter];

    [_observedClipView setPostsFrameChangedNotifications:YES];
    [_observedClipView setPostsBoundsChangedNotifications:YES];

    [defaultCenter addObserver:self
                          selector:@selector(superviewFrameChanged:)
                              name:CPViewFrameDidChangeNotification
                            object:_observedClipView];

    [defaultCenter addObserver:self
                      selector:@selector(superviewBoundsChanged:)
                          name:CPViewBoundsDidChangeNotification
                        object:_observedClipView];
}

- (void)_stopObservingClipView
{
    if (!_observedClipView)
        return;

    var defaultCenter = [CPNotificationCenter defaultCenter];

    [defaultCenter removeObserver:self
                             name:CPViewFrameDidChangeNotification
                           object:_observedClipView];

    [defaultCenter removeObserver:self
                          name:CPViewBoundsDidChangeNotification
                        object:_observedClipView];
}

- (void)_startObservingFirstResponderForWindow:(CPWindow)aWindow
{
    [[CPNotificationCenter defaultCenter] addObserver:self selector:@selector(_firstResponderDidChange:) name:_CPWindowDidChangeFirstResponderNotification object:aWindow];
}

- (void)_stopObservingFirstResponderForWindow:(CPWindow)aWindow
{
    [[CPNotificationCenter defaultCenter] removeObserver:self name:_CPWindowDidChangeFirstResponderNotification object:aWindow];
}

/*
    Returns the view that aResponder stands for: the control a field editor
    is editing, or aResponder itself.

    2026-12-21: While a text field is edited, the window's field editor is
    the first responder, as in canonical AppKit, and its delegate is the
    text field. That is so for a field in a view-based table view. In a
    cell-based one the delegate is the table view; see
    CPTableView+Editing.j.
*/
- (id)_editedViewForResponder:(CPResponder)aResponder
{
    if ([aResponder isKindOfClass:[CPText class]] && [aResponder isFieldEditor] && [[aResponder delegate] isKindOfClass:[CPView class]])
        return [aResponder delegate];

    return aResponder;
}

- (void)_firstResponderDidChange:(CPNotification)aNotification
{
    /* The table view knows which cell it edits itself. */
    if (_editingSession)
    {
        [self _notifyViewDidBecomeFirstResponder];
        [self setNeedsDisplay:YES];

        return;
    }

    if ([[self window] firstResponder] !== self)
        [self _cancelPendingEdit];

    var responder = [self _editedViewForResponder:[[self window] firstResponder]],
        column,
        row;

    [self getColumn:@ref(column) row:@ref(row) forView:responder];

    _editingRow = row;
    _editingColumn = column;

    // We want to keep the 'First Responder' theme state for the table view as a whole, even when a subview is being edited.
    // This makes sure the theming effects of a focused table remain in effect even as cells are being edited in it.
    // Check if the firstResponder is outside the tableview:
    if (responder !== self && _editingRow == CPNotFound && _editingColumn == CPNotFound)
        [self _notifyViewDidResignFirstResponder];
    else
        [self _notifyViewDidBecomeFirstResponder];

    // The start and the end of editing change the focus of the table view.
    [self setNeedsDisplay:YES];

    // This is for cell-based tables only. In view-based mode, we do not change the textfield apprearence during an edit.
    if (!_isViewBased && _editingRow !== CPNotFound && [responder isKindOfClass:[CPTextField class]] && [responder isEditable] && [responder superview] == self)
    {
        [responder setBezeled:YES];
        [self _registerForEndEditingNote:responder];
    }
}

/*
    2026-12-21: The first responder changes twice as an edit starts, to the
    text field and on to its field editor, so the table is registered once.
*/
- (void)_registerForEndEditingNote:(CPView)aTextField
{
    [self _unregisterForEndEditingNote:aTextField];
    [[CPNotificationCenter defaultCenter] addObserver:self selector:@selector(_textFieldEditingDidEnd:) name:CPControlTextDidEndEditingNotification object:aTextField];
}

- (void)_unregisterForEndEditingNote:(CPView)aTextField
{
    [[CPNotificationCenter defaultCenter] removeObserver:self name:CPControlTextDidEndEditingNotification object:aTextField];
}

- (void)_textFieldEditingDidEnd:(CPNotification)aNote
{
    // FIXME: When you edit a text field and hit enter without any text modification, the CPControlTextDidEndEditingNotification
    // is NOT sent. This is a bug in CPTextField or CPControl according to cocoa.
    var textField = [aNote object];

    [self _unregisterForEndEditingNote:textField];

    if (!_isViewBased)
    {
        [self _setEditingState:NO forView:textField];
        [self _commitDataViewObjectValue:textField forColumn:_editingColumn andRow:_editingRow];
    }
    else
        [textField setBezeled:NO];

    [self _resignFirstResponderWithoutSendingAction:textField];
}

/*
    The row views and the column selection follow the focus through the signal of
    -setNeedsDisplay:, which a change of key window, first responder or editing sends. These
    methods update the data views.
*/
- (void)_notifyViewDidBecomeFirstResponder
{
    [self _updateDataViewsFocusState];
}

- (void)_notifyViewDidResignFirstResponder
{
    [self _updateDataViewsFocusState];
}

@end
