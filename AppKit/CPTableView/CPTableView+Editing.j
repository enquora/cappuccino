/*
 * CPTableView+Editing.j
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


@implementation CPTableView (Editing)


- (void)_resignFirstResponderWithoutSendingAction:(CPView)aView
{
    var action = [self _disableActionIfExists:aView];

    [[self window] makeFirstResponder:self];

    if (action)
        [aView setAction:action];
}

- (void)_resignEditedView
{
    var view = [self _editedViewForResponder:[[self window] firstResponder]];

    if ([view respondsToSelector:@selector(selectText:)])
        [view selectText:nil];

    if (!_isViewBased)
    {
        [self _unregisterForEndEditingNote:view];
        [self _setEditingState:NO forView:view];
    }

    [self _resignFirstResponderWithoutSendingAction:view];
}

- (SEL)_disableActionIfExists:(CPView)aView
{
    // TODO: We disable action to prevent it from beeing sent twice when we resign the FR inside a textEndEditing notification.
    // Check if this is due to a bug in CPTextField.
    var action = nil;
    if ([aView respondsToSelector:@selector(action)] && (action = [aView action]))
        [aView setAction:nil];

    return action;
}

/*!
    @ignore
    The action for any dataview that supports editing. This will only be called when the value was changed.
    The table view becomes the first responder after user is done editing a dataview.
*/
- (void)_commitDataViewObjectValue:(id)aDataView forColumn:(CPInteger)column andRow:(CPInteger)row
{
    var editingTableColumn = _tableColumns[column];

    if (_implementedDataSourceMethods & CPTableViewDataSource_tableView_setObjectValue_forTableColumn_row_)
        [_dataSource tableView:self setObjectValue:[aDataView objectValue] forTableColumn:editingTableColumn row:row];

    // Allow the column binding to do a reverse set. Note that we do this even if the data source method above
    // is implemented.
    [editingTableColumn _reverseSetDataView:aDataView forRow:row];

    if (row !== CPNotFound && column !== CPNotFound)
        [self _reloadDataForRowIndexes:[CPIndexSet indexSetWithIndex:row] columnIndexes:[CPIndexSet indexSetWithIndex:column]];
}

- (void)_setEditingState:(BOOL)editingState forView:(CPView)aView
{
    if ([aView respondsToSelector:@selector(setEditable:)])
        [aView setEditable:editingState];

    if ([aView respondsToSelector:@selector(setSelectable:)])
        [aView setSelectable:editingState];

    if ([aView isKindOfClass:[CPTextField class]])
        [aView setBezeled:editingState];
}

/*!
    Edits the dataview at a given row and column, and scrolls it into view. This method is usually invoked automatically and should
    rarely be invoked directly. The row at supplied rowIndex must be selected otherwise an exception is thrown.

    In a cell-based table view the window's field editor edits the text, and the table view is its delegate. An edit that is going
    on in another cell ends first. If it may not end, it goes on and the new one does not start.

    @param columnIndex the index of the column to edit
    @param rowIndex the index of the row to edit
    @param theEvent the mouse event which triggers the edit, you can pass nil
    @param flag YES if the dataview text should be selected, otherwise NO: the insertion point then goes where theEvent, a press, is
*/
- (void)editColumn:(CPInteger)columnIndex row:(CPInteger)rowIndex withEvent:(CPEvent)theEvent select:(BOOL)flag
{
    if (![self isRowSelected:rowIndex])
        [[CPException exceptionWithName:@"Error" reason:@"Attempt to edit row " + rowIndex + " when not selected." userInfo:nil] raise];

    [self _cancelPendingEdit];

    if (_editingSession)
    {
        if (![self _endEditingIfAllowed])
            return;

        /*
            The delegate can start this edit when it hears of the end of the last one, whose
            value is stored by then.
        */
        [self _finishEditingSessionReloadingValue:YES];

        /* Storing the value can change the rows and the selection. */
        if (![self isRowSelected:rowIndex])
            return;
    }

    [self _reloadDataViewsSynchronously];
    [self scrollRowToVisible:rowIndex];
    [self scrollColumnToVisible:columnIndex];

    // Force layout to update exposed rows/views after scrolling
    // This prevents the view from being unloaded/reloaded during the makeFirstResponder call
    [self layoutIfNeeded];

    var dataView = [self _loadedDataViewAtColumn:columnIndex row:rowIndex];

    if (!_isViewBased && [self _editsTextOfDataView:dataView])
        return [self _editTextOfDataView:dataView atColumn:columnIndex row:rowIndex withEvent:theEvent select:flag];

    _editingRow = rowIndex;
    _editingColumn = columnIndex;

    [self _setEditingState:YES forView:dataView];
    [[self window] makeFirstResponder:dataView];
}

// MARK: Editing text

/*
    2026-12-22: In a cell-based table view the table view itself edits the text of a cell: it
    gives the cell the window's field editor and is the editor's delegate. It asks its own
    delegate the questions of CPControl's text editing, posts the notifications, and stores the
    value when the edit ends. Apple documents this for -editColumn:row:withEvent:select:.

    Before, the table view made the text field that shows the cell the first responder, and the
    field edited for itself. The table view's delegate was asked nothing and told nothing, Tab
    left the table view, and Escape stored the text instead of discarding it.

    The table view shows a view for each cell, not one shared cell, so it edits the cell of that
    view. _editingSession describes the edit:

        dataView            the view of the edited cell
        tableColumn         its column, which can move during the edit
        isEnding            YES from the moment the edit is over until the editor has gone:
                            the value is being stored and the end is being announced
        staysThroughReload  YES while a reload replaces views and values, but not this cell's
        isDetached          YES while a reload has taken the view out of its row and has not
                            put it back
        refusedString       the text with which the edit was last not allowed to end, and
        refusingEvent       the event that asked for the end

    _editingRow and _editingColumn are the place of the cell. They are also set without a
    session, for a view that edits for itself: every view of a view-based table view, and a
    text control that does not draw with a cell yet.
*/

/*
    Returns the data view that is loaded at the given place, or nil.
*/
- (CPView)_loadedDataViewAtColumn:(CPInteger)aColumn row:(CPInteger)aRow
{
    var dataViewsForRow = _dataViewsForRows[aRow],
        tableColumn = _tableColumns[aColumn];

    return (dataViewsForRow && tableColumn && dataViewsForRow[[tableColumn UID]]) || nil;
}

/*
    Returns YES if aDataView shows text that the table view edits itself.
*/
- (BOOL)_editsTextOfDataView:(CPView)aDataView
{
    return [aDataView respondsToSelector:@selector(_isEditedByTableView)] && [aDataView _isEditedByTableView];
}

/*
    Returns YES if a value edited in aDataView, which belongs to aTableColumn, goes anywhere: the
    data source sets it, or the column is bound.

    2026-12-22: Problem: a double-click started no edit in a column that was bound before it was
    added to the table view, and it started one in a text column that was not bound, if another
    column was. Cause: only a content binding of the table view was looked for, which a column
    makes when it is bound. The content binding still counts for a view that is no text field: it
    shows the row's object itself, and can change it.
*/
- (BOOL)_storesValueOfDataView:(CPView)aDataView inTableColumn:(CPTableColumn)aTableColumn
{
    if ([self _dataSourceRespondsToSetObjectValueForTableColumnRow] || [[CPBinder allBindingsForObject:aTableColumn] count] > 0)
        return YES;

    return !![self infoForBinding:@"content"] && ![aDataView isKindOfClass:[CPTextField class]];
}

/*
    Returns YES if the user can edit the cell at the given place. The delegate is asked with
    tableView:shouldEditTableColumn:row:.
*/
- (BOOL)_userCanEditColumn:(CPInteger)aColumn row:(CPInteger)aRow
{
    var tableColumn = _tableColumns[aColumn],
        dataView = [self _loadedDataViewAtColumn:aColumn row:aRow] || [tableColumn dataView];

    if (_isViewBased || !tableColumn || [tableColumn isHidden] || ![tableColumn isEditable] || ![self isRowSelected:aRow])
        return NO;

    if ([dataView respondsToSelector:@selector(isEnabled)] && ![dataView isEnabled])
        return NO;

    return [self _storesValueOfDataView:dataView inTableColumn:tableColumn] && [self _sendDelegateShouldEditTableColumn:tableColumn row:aRow];
}

/*
    Returns YES if the user can edit the cell at the given place and the table view edits its
    text itself.
*/
- (BOOL)_userCanEditTextAtColumn:(CPInteger)aColumn row:(CPInteger)aRow
{
    var dataView = [self _loadedDataViewAtColumn:aColumn row:aRow] || [_tableColumns[aColumn] dataView];

    return [self _editsTextOfDataView:dataView] && [self _userCanEditColumn:aColumn row:aRow];
}

/*
    Edits the first text cell of aRow that the user can edit, from aColumn on. aStep is 1 to go
    forward and -1 to go back. Returns NO if there is none.
*/
- (BOOL)_editTextCellInRow:(CPInteger)aRow fromColumn:(CPInteger)aColumn step:(CPInteger)aStep
{
    var column = [self _textColumnInRow:aRow fromColumn:aColumn step:aStep];

    if (column === CPNotFound)
        return NO;

    [self editColumn:column row:aRow withEvent:nil select:YES];

    return YES;
}

- (CPInteger)_textColumnInRow:(CPInteger)aRow fromColumn:(CPInteger)aColumn step:(CPInteger)aStep
{
    if (_isViewBased || aRow < 0 || aRow >= [self numberOfRows])
        return CPNotFound;

    for (var column = aColumn, count = _tableColumns.length; column >= 0 && column < count; column += aStep)
        if ([self _userCanEditTextAtColumn:column row:aRow])
            return column;

    return CPNotFound;
}

/*
    Starts the edit of the text in aDataView with the window's field editor.
*/
- (void)_editTextOfDataView:(CPView)aDataView atColumn:(CPInteger)aColumn row:(CPInteger)aRow withEvent:(CPEvent)anEvent select:(BOOL)shouldSelect
{
    var window = [self window];

    if (!window || ![aDataView isEnabled])
        return;

    [self _setEditingState:YES forView:aDataView];

    var session = {
            dataView: aDataView,
            tableColumn: _tableColumns[aColumn],
            isEnding: NO,
            staysThroughReload: NO,
            isDetached: NO,
            refusedString: nil,
            refusingEvent: nil
        };

    _editingSession = session;
    _editingRow = aRow;
    _editingColumn = aColumn;

    /*
        The controls of a window share its field editor. If it edits another control, that edit
        ends first, and if it may not end, this one does not start.
    */
    var cell = [self _editingCell],
        editor = [window fieldEditor:YES forObject:self],
        canEdit = !!editor && (![editor superview] || [editor resignFirstResponder]);

    if (_editingSession !== session)
        return;

    if (canEdit)
    {
        if (shouldSelect)
            [cell selectWithFrame:[aDataView bounds] inView:aDataView editor:editor delegate:self start:0 length:[[cell _stringForEditing] length]];
        else
            [cell editWithFrame:[aDataView bounds] inView:aDataView editor:editor delegate:self event:anEvent];
    }

    if (_editingSession !== session)
        return;

    if ([self currentEditor])
        [aDataView _fieldEditorSessionDidBegin];
    else
        [self _finishEditingSessionReloadingValue:NO];
}

/*
    Returns the cell that is being edited, through which the window finds the field editor.
*/
- (CPCell)_editingCell
{
    return _editingSession ? [_editingSession.dataView _editingCell] : nil;
}

/*!
    Returns the field editor that edits the text of a cell, or nil if none is being edited.
*/
- (CPText)currentEditor
{
    return _editingSession ? [[self _editingCell] _fieldEditorInView:_editingSession.dataView] : nil;
}

/*
    The field editor asks its delegate whether to keep the text out of the browser's AutoFill.

    2026-12-22: A cell in a table view is never the user name or the password of a sign-in form,
    and Safari offered passwords while one was edited. In canonical AppKit too, only controls and
    text views can say that they hold such a text (NSTextContent), and a cell cannot. A secure
    cell keeps its password input; see _CPSecureFieldEditor.
*/
- (BOOL)_excludesTextFromAutoFill
{
    return YES;
}

/*
    Returns the formatter of the edited cell, which judges the text.
*/
- (CPFormatter)_editingFormatter
{
    return [_editingSession.dataView formatter];
}

/*!
    Takes the text of the field editor as the value of the edited cell. Editing continues, and
    the value is not stored yet.
*/
- (void)validateEditing
{
    if ([self currentEditor])
        [_editingSession.dataView validateEditing];
}

/*!
    Ends the editing of a cell and discards the text. The cell shows its value again, and the
    table view becomes first responder if the field editor was. No notification is posted.
    @return YES if a cell was being edited, NO otherwise
*/
- (BOOL)abortEditing
{
    if (![self currentEditor])
        return NO;

    [self _abortEditingReloadingValue:YES];

    return YES;
}

- (void)_abortEditingReloadingValue:(BOOL)shouldReloadValue
{
    var window = [self window],
        hadFocus = [window firstResponder] === [self currentEditor];

    [self _finishEditingSessionReloadingValue:shouldReloadValue];

    /*
        The window becomes first responder when the field editor leaves the view hierarchy. If
        something else is by now, it stays.
    */
    if (hadFocus && [window firstResponder] === window)
        [window makeFirstResponder:self];
}

/*!
    Discards the text of the cell that is being edited, as Escape does. Without an edit, the
    message goes on along the responder chain.
*/
- (void)cancelOperation:(id)sender
{
    if (![self abortEditing])
        [[self nextResponder] tryToPerform:_cmd with:sender];
}

/*!
    @ignore
    2026-12-22: The window sends Escape as a key only if no responder performs its command. Without
    an edit the table view has nothing to cancel, so it does not count as one that does. A subclass
    or a superview that looks for the key in -keyDown: goes on receiving it.
*/
- (BOOL)tryToPerform:(SEL)aSelector with:(id)anObject
{
    if (aSelector === @selector(cancelOperation:) &&
        ![self currentEditor] &&
        [self methodForSelector:aSelector] === [CPTableView instanceMethodForSelector:aSelector])
    {
        return [[self nextResponder] tryToPerform:aSelector with:anObject];
    }

    return [super tryToPerform:aSelector with:anObject];
}

/*
    Ends the edit, if there is one, and stores its value, unless the formatter or the delegate
    does not allow it to end. Returns NO if the edit goes on.
*/
- (BOOL)_endEditingIfAllowed
{
    var editor = [self currentEditor];

    if (!editor || _editingSession.isEnding)
        return YES;

    var window = [self window];

    if ([window firstResponder] === editor)
        [window makeFirstResponder:self];
    else
        [editor resignFirstResponder];

    return ![self currentEditor];
}

/*
    Ends the edit, if there is one, because its cell cannot stay as it is. The value is stored if
    the edit is allowed to end with it, and discarded if not. Apple calls this ending the editing
    gracefully.
*/
- (void)_endEditingGracefully
{
    var session = _editingSession;

    if (!session || session.isEnding)
        return;

    if (![self _endEditingIfAllowed] && _editingSession === session)
        [self abortEditing];
}

/*
    Stores the value of the edited cell with the data source and with the bindings of the column.
    A row that no longer exists receives nothing.

    No object stands for a text that the formatter rejected and the delegate accepted, so the
    text itself is stored.
*/
- (void)_storeEditedValue
{
    var dataView = _editingSession.dataView,
        tableColumn = _editingSession.tableColumn,
        row = _editingRow;

    if (row === CPNotFound || row >= [self numberOfRows])
        return;

    var value = [dataView objectValue];

    if (value === undefined)
        value = [dataView stringValue];

    if ([self _dataSourceRespondsToSetObjectValueForTableColumnRow])
        [_dataSource tableView:self setObjectValue:value forTableColumn:tableColumn row:row];

    /* As in canonical AppKit, a bound column sets its value although the data source has too. */
    [tableColumn _reverseSetValue:value ofDataView:dataView forRow:row];
}

/*
    Takes the field editor out of the edited cell and forgets the session. The cell shows its
    value from the data source or the binding again if shouldReloadValue is YES, which it must
    not be if the row may be gone.
*/
- (void)_finishEditingSessionReloadingValue:(BOOL)shouldReloadValue
{
    var session = _editingSession;

    if (!session)
        return;

    var dataView = session.dataView,
        cell = [dataView _editingCell],
        wasEditing = [cell _isEditingTextInView:dataView],
        row = _editingRow;

    _editingSession = nil;
    _editingRow = CPNotFound;
    _editingColumn = CPNotFound;

    if (wasEditing)
        [cell endEditing:[cell _fieldEditorInView:dataView]];

    /* The cell has ended by now, so a field that stops being editable has no session to end. */
    [self _setEditingState:NO forView:dataView];

    if (shouldReloadValue && !session.isDetached && row !== CPNotFound && row < [self numberOfRows])
        [self _setObjectValueForTableColumn:session.tableColumn row:row forView:dataView useCache:NO];

    if (session.isDetached)
    {
        [dataView removeFromSuperview];
        [self _enqueueReusableDataView:dataView];
    }

    [self _updateDataViewsFocusState];
    [self setNeedsDisplay:YES];

    /* Observers hear of this and can start another edit, so it comes last. */
    if (wasEditing)
        [dataView _fieldEditorSessionDidEnd];
}

// MARK: Field editor delegate

/*!
    Returns YES if the field editor may begin to change the text, which the delegate decides with
    control:textShouldBeginEditing:.
*/
- (BOOL)textShouldBeginEditing:(CPText)aFieldEditor
{
    return [self _delegateAllowsFieldEditorToBeginEditing:aFieldEditor];
}

/*!
    Returns YES if the edit may end with the text of the field editor, which the cell's formatter
    and the delegate decide; see control:didFailToFormatString:errorDescription:,
    control:textShouldEndEditing: and control:isValidObject:.

    A press can ask more than once: as the first responder changes, and as the table view takes
    the press. A refusal holds for the rest of the event as long as the text is the same, so that
    a delegate that shows an alert shows one.
*/
- (BOOL)textShouldEndEditing:(CPText)aFieldEditor
{
    var session = _editingSession,
        event = [CPApp currentEvent],
        string = [aFieldEditor string];

    if (session && event && session.refusingEvent === event && session.refusedString === string)
        return NO;

    var isAllowed = [self _allowsFieldEditorToEndEditing:aFieldEditor];

    if (session)
    {
        session.refusingEvent = isAllowed ? nil : event;
        session.refusedString = isAllowed ? nil : string;
    }

    return isAllowed;
}

/*!
    Returns YES if the cell's formatter accepts the text as it would be with aString in place of
    the characters in aRange.
*/
- (BOOL)textView:(CPText)aTextView shouldChangeTextInRange:(CPRange)aRange replacementString:(CPString)aString
{
    return [self _allowsFieldEditor:aTextView toChangeTextInRange:aRange replacementString:aString];
}

/*!
    Offers a command of the field editor to the delegate, with
    control:textView:doCommandBySelector:. Escape then discards the text: Apple documents that a
    table view aborts the editing for -cancelOperation:. Returns YES if the command was handled.
*/
- (BOOL)textView:(CPText)aTextView doCommandBySelector:(SEL)aSelector
{
    if ([self _delegateHandlesCommand:aSelector ofFieldEditor:aTextView])
        return YES;

    if (aSelector !== @selector(cancelOperation:))
        return NO;

    [self cancelOperation:aTextView];

    return YES;
}

- (void)textDidBeginEditing:(CPNotification)aNotification
{
    if (![self _isNotificationFromCurrentEditor:aNotification])
        return [super textDidBeginEditing:aNotification];

    [self _sendControlTextNotificationNamed:CPControlTextDidBeginEditingNotification fieldEditor:[aNotification object] movement:nil];
}

- (void)textDidChange:(CPNotification)aNotification
{
    if (![self _isNotificationFromCurrentEditor:aNotification])
        return [super textDidChange:aNotification];

    [self _sendControlTextNotificationNamed:CPControlTextDidChangeNotification fieldEditor:[aNotification object] movement:nil];
}

/*!
    Ends the edit: stores the value, tells the delegate and the observers, removes the field
    editor, and moves on. Return gives the table view the focus. Tab and Shift-Tab edit the next
    and the previous text cell of the row. After the last cell, Tab goes to the key view that
    follows the table view; before the first, Shift-Tab goes to the table view itself.

    2026-12-22: Apple documents this loop in the AppKit release notes for Mac OS X 10.5. Apple's
    loop also stops at cells that show a button. Here it stops only at text cells, because a
    button does not become first responder.
*/
- (void)textDidEndEditing:(CPNotification)aNotification
{
    if (![self _isNotificationFromCurrentEditor:aNotification])
        return [super textDidEndEditing:aNotification];

    var session = _editingSession,
        dataView = session.dataView,
        editor = [aNotification object],
        movement = [[aNotification userInfo] objectForKey:@"CPTextMovement"],
        window = [self window],
        row = _editingRow;

    session.isEnding = YES;

    [dataView validateEditing];
    [self _storeEditedValue];
    [self _sendControlTextNotificationNamed:CPControlTextDidEndEditingNotification fieldEditor:editor movement:movement];

    if (_editingSession === session)
        [self _finishEditingSessionReloadingValue:YES];

    /* The delegate or an observer has started another edit, which keeps the focus. */
    if (_editingSession)
        return;

    /*
        2026-12-22: A data view with an action of its own sent it when Return ended the edit, and
        still does, once the value is stored.
    */
    if ([dataView action] && (movement === CPReturnTextMovement || [dataView sendsActionOnEndEditing]))
        [dataView sendAction:[dataView action] to:[dataView target]];

    if (_editingSession)
        return;

    if (movement === CPReturnTextMovement)
    {
        /*
            The window became first responder when the editor left its view. Anything else has
            been given the status by the delegate, an observer or the action, and keeps it.
        */
        if ([window firstResponder] === window)
            [window makeFirstResponder:self];
    }
    else if (movement === CPTabTextMovement || movement === CPBacktabTextMovement)
        [self _moveFromTableColumn:session.tableColumn row:row movement:movement];
}

/*
    Moves the focus to the text cell after or before the one that was edited, or out of the row.
    Storing the value can move the row, for example in a sorted table view, and the selection
    moves with it.
*/
- (void)_moveFromTableColumn:(CPTableColumn)aTableColumn row:(CPInteger)aRow movement:(CPTextMovement)aMovement
{
    var window = [self window],
        row = [self isRowSelected:aRow] ? aRow : [self selectedRow],
        column = [_tableColumns indexOfObjectIdenticalTo:aTableColumn],
        step = aMovement === CPTabTextMovement ? 1 : -1;

    if (column !== CPNotFound && [self _editTextCellInRow:row fromColumn:column + step step:step])
        return;

    [window makeFirstResponder:self];

    if (aMovement === CPTabTextMovement)
        [window selectKeyViewFollowingView:self];
}

/*!
    Enables or disables the table view. Disabling it ends the edit of a cell. The value is stored if
    the edit is allowed to end with it, and discarded if not.

    2026-12-22: Problem: the cell of a table view that was disabled during an edit could still be
    typed in. Cause: the field editor does not know that the table view was disabled. A text field
    ends its editing in the same way.
*/
- (void)setEnabled:(BOOL)shouldBeEnabled
{
    if (!shouldBeEnabled)
    {
        [self _cancelPendingEdit];
        [self _endEditingGracefully];
    }

    [super setEnabled:shouldBeEnabled];
}

// MARK: Clicks

/*
    Edits the cell at the given place once the time for a double-click has passed.

    2026-12-22: Apple documents that a click on the text of the only selected row edits it, and
    that a double-click then still sends the double action, as in the Finder: a double-click
    opens, a click renames. A click can be the first half of a double-click, so the edit waits
    until it no longer can.
*/
- (void)_editColumnAfterClick:(CPInteger)aColumn row:(CPInteger)aRow
{
    [self _cancelPendingEdit];

    _pendingEdit = { row: aRow, tableColumn: _tableColumns[aColumn] };

    [self performSelector:@selector(_editClickedCell) withObject:nil afterDelay:[CPEvent doubleClickInterval]];
}

- (void)_cancelPendingEdit
{
    if (!_pendingEdit)
        return;

    _pendingEdit = nil;

    [CPObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(_editClickedCell) object:nil];
}

/*
    Starts the edit that a click asked for, if the table view still has the focus and the row is
    still the only one selected.
*/
- (void)_editClickedCell
{
    var pendingEdit = _pendingEdit;

    if (!pendingEdit)
        return;

    [self _cancelPendingEdit];

    var column = [_tableColumns indexOfObjectIdenticalTo:pendingEdit.tableColumn],
        row = pendingEdit.row;

    if ([[self window] firstResponder] !== self || ![self isEnabled] || [_selectedRowIndexes count] !== 1)
        return;

    if (column !== CPNotFound && [self _userCanEditTextAtColumn:column row:row])
        [self editColumn:column row:row withEvent:nil select:YES];
}

- (void)observeValueForKeyPath:(CPString)keyPath ofObject:(id)object change:(CPDictionary)change context:(void)context
{
    if (context === "editing" && [object superview] === self)
    {
        [object removeObserver:self forKeyPath:keyPath];

        var row,
            column;

        [self getColumn:@ref(column) row:@ref(row) forView:object];
        [self _commitDataViewObjectValue:object forColumn:column andRow:row];
    }
}

/*!
    Returns the column of the currently edited cell, or CPNotFound if none.
*/
- (CPInteger)editedColumn
{
    return _editingColumn;
}

/*!
    Returns the row of the currently edited cell, or CPNotFound if none.
*/
- (CPInteger)editedRow
{
    return _editingRow;
}

/*!
    @ignore
*/
- (void)keyDown:(CPEvent)anEvent
{
    /*
        2026-12-07: A table view disabled while it was first responder still moved its
        selection with the arrow keys and sent the delete key to its delegate. Nothing in the
        key path checked the enabled state. A disabled table view now passes every key on.
    */
    if (![self isEnabled])
        return [super keyDown:anEvent];

    var character = [anEvent charactersIgnoringModifiers],
        modifierFlags = [anEvent modifierFlags];

    // Check for the key events manually, as opposed to waiting for CPWindow to sent the actual action message
    // in _processKeyboardUIKey:, because we might not want to handle the arrow events.
    if (character === CPUpArrowFunctionKey || character === CPDownArrowFunctionKey)
    {
        // We're not interested in the arrow keys if there are no rows.
        // Technically we should also not be interested if we can't scroll,
        // but Cocoa doesn't handle that situation either.
        if ([self numberOfRows] !== 0)
        {
            [self _moveSelectionWithEvent:anEvent upward:(character === CPUpArrowFunctionKey)];

            return;
        }
    }
    else if (character === CPDeleteCharacter || character === CPDeleteFunctionKey)
    {
        // Don't call super if the delegate is interested in the delete key
        if ([self _sendDelegateDeleteKeyPressed])
            return;
    }
    else if ((character === CPTabCharacter || character === CPBackTabCharacter) &&
             !(modifierFlags & (CPControlKeyMask | CPAlternateKeyMask | CPCommandKeyMask)))
    {
        // The window sends the key here only if -_wantsTabKey returned YES.
        var goesBack = character === CPBackTabCharacter || !!(modifierFlags & CPShiftKeyMask);

        if (goesBack)
            [[self window] selectKeyViewPrecedingView:self];

        if (goesBack || [self _editTextCellInRow:[self selectedRow] fromColumn:0 step:1])
        {
            // The browser must not move its own focus as well.
            if (CPDOMAvailable)
                [[[anEvent window] platformWindow] _propagateCurrentDOMEvent:NO];

            return;
        }
    }

    [super keyDown:anEvent];
}

/*!
    @ignore
    Returns YES if Tab goes into the selected row: the row has a text cell that the user can edit.

    2026-12-22: Apple documents that Tab first gives the focus to the whole table view, then to the
    first cell of the selected row that can take it, and that editing begins if the cell can be
    edited.
*/
- (BOOL)_wantsTabKey
{
    return [self isEnabled] && [self _textColumnInRow:[self selectedRow] fromColumn:0 step:1] !== CPNotFound;
}

/*!
    @ignore
    Going back along the key view loop enters the table view at its last cell: Apple documents that
    Shift-Tab into a table view goes to the last cell of the selected row that can take the focus.
*/
- (BOOL)becomeFirstResponder
{
    if (![super becomeFirstResponder])
        return NO;

    if ([[self window] keyViewSelectionDirection] === CPSelectingPrevious)
        [self _editTextCellInRow:[self selectedRow] fromColumn:_tableColumns.length - 1 step:-1];

    return YES;
}

/*!
    @ignore
    Determines if the selection is broken. A broken selection
    is a non-continuous selection of rows.
*/
- (BOOL)_selectionIsBroken
{
    return [self selectedRowIndexes]._ranges.length !== 1;
}

/*!
    @ignore
    Selection behaviour depends on two things:
    _lastSelectedRow and the anchored selection (the last row selected by itself)
*/
- (void)_moveSelectionWithEvent:(CPEvent)theEvent upward:(BOOL)shouldGoUpward
{
    if (![self _sendDelegateSelectionShouldChangeInTableView])
        return;

    var selectedIndexes = [self selectedRowIndexes];

    if ([selectedIndexes count] > 0)
    {
        var extend = (([theEvent modifierFlags] & CPShiftKeyMask) && _allowsMultipleSelection),
            i = [self selectedRow];

        if ([self _selectionIsBroken])
        {
            while ([selectedIndexes containsIndex:i])
            {
                shouldGoUpward ? i-- : i++;
            }
            _wasSelectionBroken = true;
        }
        else if (_wasSelectionBroken && ((shouldGoUpward && i !== [selectedIndexes firstIndex]) || (!shouldGoUpward && i !== [selectedIndexes lastIndex])))
        {
            shouldGoUpward ? i = [selectedIndexes firstIndex] - 1 : i = [selectedIndexes lastIndex];
            _wasSelectionBroken = false;
        }
        else
        {
            shouldGoUpward ? i-- : i++;
        }
    }
    else
    {
        var extend = NO;
        //no rows are currently selected
        if ([self numberOfRows] > 0)
            var i = shouldGoUpward ? [self numberOfRows] - 1 : 0; // if we select upward select the last row, otherwise select the first row
    }

    if (i >= [self numberOfRows] || i < 0)
        return;

    if ([self _delegateRespondsToSelectionIndexesForProposedSelection] || [self _delegateRespondsToShouldSelectRow])
    {
        var shouldSelect = !![[self _cleanUpSelectionRowIndexes:[CPIndexSet indexSetWithIndex:i]] count];

        /* If shouldSelect returns NO it means this row cannot be selected.
            The proper behaviour is to then try to see if the next/previous
            row(s) can be selected, until we hit the first one that can be.
        */
        while (!shouldSelect && (i < [self numberOfRows] && i > 0))
        {
            shouldGoUpward ? --i : ++i; //check to see if the row can be selected. If it can't be then see if the next row can be selected.
            shouldSelect = !![[self _cleanUpSelectionRowIndexes:[CPIndexSet indexSetWithIndex:i]] count];
        }

        if (!shouldSelect)
            return;
    }

    // If we go upward and see that this row is already selected we should deselect the row below.
    if (extend && [selectedIndexes containsIndex:i])
    {
        // The row we're on is the last to be selected.
        var differedLastSelectedRow = i;

        // no remove the one before/after it
        shouldGoUpward ? i++ : i--;

        [selectedIndexes removeIndex:i];

        //we're going to replace the selection
        extend = NO;
    }
    else if (extend)
    {
        if ([selectedIndexes containsIndex:i])
        {
            i = shouldGoUpward ? [selectedIndexes firstIndex] -1 : [selectedIndexes lastIndex] + 1;
            i = MIN(MAX(i, 0), [self numberOfRows] - 1);
        }

        [selectedIndexes addIndex:i];
        var differedLastSelectedRow = i;
    }
    else
    {
        selectedIndexes = [CPIndexSet indexSetWithIndex:i];
        var differedLastSelectedRow = i;
    }

    selectedIndexes = [self _sendDelegateSelectionIndexesForProposedSelection:selectedIndexes];

    [self selectRowIndexes:selectedIndexes byExtendingSelection:extend];

    // we differ because selectRowIndexes: does its own thing which would set the wrong index
    _lastSelectedRow = differedLastSelectedRow;

    if (i !== CPNotFound)
        [self scrollRowToVisible:i];
}

- (void)_updateDataViewsFocusState
{
    var isFocused = [self _isFocused];

    // enumerateAvailableViewsUsingBlock calls [self reloadData], which is destructive
    // during a focus change (causes editing session to reset).
    [self _enumerateViewsInRows:_exposedRows columns:_exposedColumns usingBlock:function(view, row, column, stop)
    {
        // Only selected rows need to toggle between White and Black text
        if ([self isRowSelected:row] || [self isColumnSelected:column])
        {
            if (isFocused)
                [view setThemeState:CPThemeStateFirstResponder];
            else
                [view unsetThemeState:CPThemeStateFirstResponder];
        }
    }];
}

@end
