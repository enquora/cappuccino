/*
 * _CPPopUpList.j
 * AppKit
 *
 * Created by Aparajita Fishman.
 * Copyright (c) 2012, The Cappuccino Foundation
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

@import "CPPanel.j"
@import "CPTableView.j"
@import "CPText.j"
@import "_CPPopUpListDataSource.j"

@class CPScrollView
@class CPApp

@global CPBezelBorder
@global CPNoBorder


/*!
    What a _CPPopUpList tells its delegate.

    2026-12-22: The list posted notifications, which the combo box observed
    only while it was in a window, so a selection made in code before that
    was reported to no one. Observing them at all times would keep a list
    and its owner alive for good, since the notification center holds its
    observers. A list has one owner, so it tells that owner directly.
*/
@protocol _CPPopUpListDelegate <CPObject>

@optional
- (void)listWillPopUp:(_CPPopUpList)aList;
- (void)listWillDismiss:(_CPPopUpList)aList;
- (void)listDidDismiss:(_CPPopUpList)aList;

/* An item was chosen. The list has already been dismissed. */
- (void)listItemWasClicked:(_CPPopUpList)aList;

- (void)listSelectionIsChanging:(_CPPopUpList)aList;
- (void)listSelectionDidChange:(_CPPopUpList)aList;

@end

/*!
    @ignore

    The minimum number of items that must be visible below the related field.
    If less than this number would be completely visible, and there is room for this many complete items
    above the field, the list is displayed above.
*/
var ListMinimumItems = 3;

/*! @ignore */
var ListColumnIdentifier = @"1";


@implementation _CPPopUpPanel : CPPanel

- (id)initWithContentRect:(CGRect)aContentRect styleMask:(unsigned)aStyleMask
{
    if (self = [super initWithContentRect:aContentRect styleMask:aStyleMask])
        _constrainsToUsableScreen = NO;

    [self _trapNextMouseDown];

    return self;
}

/*!
    Returns \c YES if the receiver is able to receive input events
    even when a modal session is active.
*/
- (BOOL)worksWhenModal
{
    return YES;
}

- (void)sendEvent:(CPEvent)anEvent
{
    var type = [anEvent type];

    if (type === CPLeftMouseDown || type === CPRightMouseDown)
        [[self delegate] setListWasClicked:YES];

    return [super sendEvent:anEvent];
}

- (void)_mouseWasClicked:(CPEvent)anEvent
{
    // This is needed, when the user close the list with the key enter
    if (![self isVisible])
    {
        [CPApp sendEvent:anEvent];
        return;
    }

    var mouseWindow = [anEvent window],
        view = [[self delegate] _relatedView],
        rect = CGRectInsetByInset([view bounds], [view currentValueForThemeAttribute:@"content-inset"]),
        point = [view convertPoint:[anEvent locationInWindow] fromView:nil];

    // If we click somewhere else than the comboBox or the panel we close the panel
    if (mouseWindow != self && !CGRectContainsPoint(rect, point))
    {
        [[self delegate] close];
    }
    else
    {
        // If we click on the panel, the app will know what to do
        if (mouseWindow == self)
            [CPApp sendEvent:anEvent];

        // If we click on the comboBox field, we will trap the next mouse down
        if (CGRectContainsPoint(rect, point))
            [self _trapNextMouseDown];
    }

}

- (void)_trapNextMouseDown
{
    // Dequeue the event and mouseWasClicked will do what it needs to do
    [CPApp setTarget:self selector:@selector(_mouseWasClicked:) forNextEventMatchingMask:CPLeftMouseDownMask untilDate:nil inMode:CPDefaultRunLoopMode dequeue:YES];
}

@end

@implementation _CPPopUpTableView : CPTableView
{
    BOOL _acceptFirstResponder;
}

- (id)initWithFrame:(CGRect)aFrame
{
    if (self = [super initWithFrame:aFrame])
    {
        // We want the autocomplete to remain first responder until we are clicked.
        _acceptFirstResponder = NO;
    }

    return self;
}

- (void)trackMouse:(CPEvent)anEvent
{
    if (![self isEnabled])
        return;

    [[self delegate] setItemWasClicked:YES];

    // CPTableView will not track the click if it is not first responder
    _acceptFirstResponder = YES;
    [[self window] makeFirstResponder:self];
    [super trackMouse:anEvent];
}

- (void)stopTracking:(CGPoint)lastPoint at:(CGPoint)aPoint mouseIsUp:(BOOL)mouseIsUp
{
    _acceptFirstResponder = NO;
    [super stopTracking:lastPoint at:aPoint mouseIsUp:mouseIsUp];
}

- (BOOL)acceptsFirstResponder
{
    return _acceptFirstResponder;
}

/*!
    Return the column used for the list.
*/
- (CPTableColumn)listColumn
{
    return _tableColumns[0];
}

@end

/*!
    This class is a controller for a panel that can pop up and display a scrollable list of items in a CPTableView.
    It is used by CPComboBoxCell to display the list of choices.

    This class requires a data source which must conform to the interface of _CPPopUpListDataSource.
    It tells its delegate as the list opens and closes, and as its selection changes: see
    _CPPopUpListDelegate.
*/
@implementation _CPPopUpList : CPObject
{
    _CPPopUpListDataSource      _dataSource;
    id <_CPPopUpListDelegate>   _delegate @accessors(property=delegate);
    BOOL                        _isClosing;
    BOOL                        _itemWasClicked;
    BOOL                        _listWasClicked;
    int                         _listWidth;
    _CPPopUpPanel               _panel;
    CPScrollView                _scrollView;
    _CPPopUpTableView           _tableView;
    CPTableColumn               _tableColumn;

    /* The view that the list opened for last */
    CPView                      _relatedView @accessors(readonly, getter=_relatedView);

    /* Whether the list has the look of a HUD window; nil until it opens */
    BOOL                        _hasHUDLook;

    /* The item to scroll to as the list opens, or nil, and whether to the top */
    int                         _openingItem;
    BOOL                        _scrollsOpeningItemToTop;
}

// MARK: Creating and Displaying a List

/*!
    Creates a pop up list of choices that will display in a scrollable CPTableView.

    @param aDataSource    A subclass of _CPPopUpListDataSource
*/
- (id)initWithDataSource:(_CPPopUpListDataSource)aDataSource
{
    self = [super init];

    if (self)
    {
        [self setDataSource:aDataSource];
        _itemWasClicked = NO;
        _listWasClicked = NO;
        _listWidth = 0;

        _tableView = [self makeTableView];

        // Start with a default size, we will resize it later
        var frame = CGRectMake(0, 0, 200, 200);

        _scrollView = [self makeScrollViewWithFrame:CGRectMake(0, 0, CGRectGetWidth(frame), CGRectGetHeight(frame))];
        [_scrollView setDocumentView:_tableView];

        _tableColumn = [[CPTableColumn alloc] initWithIdentifier:ListColumnIdentifier];
        [_tableColumn setWidth:CGRectGetWidth(frame) - [[_scrollView verticalScroller] scrollerWidth]];
        [_tableColumn setResizingMask:CPTableColumnAutoresizingMask];
        [_tableView addTableColumn:_tableColumn];

        // This has to be done after setDocumentView so that the table knows which scroll view to update
        [_tableView setHeaderView:nil];

        _panel = [self makeListPanelWithFrame:frame];
        [[_panel contentView] addSubview:_scrollView];
        [_panel setInitialFirstResponder:_tableView];

        /*
            2026-12-22: The first item was selected here. Apple documents that
            nothing is initially selected in a combo box.
        */
        [_tableView setEnabled:[_dataSource numberOfItemsInList:self] > 0];
        [_scrollView scrollToBeginningOfDocument:nil];
    }

    return self;
}

/*! @ignore */
- (CPPanel)makeListPanelWithFrame:(CGRect)aFrame
{
    var panel = [[_CPPopUpPanel alloc] initWithContentRect:aFrame styleMask:CPBorderlessWindowMask];

    [panel setTitle:@""];
    [panel setFloatingPanel:YES];
    [panel setBecomesKeyOnlyIfNeeded:YES];
    [panel setLevel:CPPopUpMenuWindowLevel];
    [panel setDelegate:self];

    return panel;
}

/*
    Gives the list the look of aView's window: that of a HUD window or the
    standard one.

    2026-12-22: The look was that of the combo box as the list was created.
    A list can now be created before it opens, when an item is selected in
    code, and the combo box need not be in a window by then. A combo box can
    also move to another window later, and its list kept the look of the
    first. So the list takes the look each time it opens.

    2026-12-10: Outside a HUD window the list takes the bezel border, the thin
    light edge it has always shown. It asked for the line border, which
    Aristo3 drew as the bezel; the line border is now a solid dark line, too
    heavy for the edge of a list. In a HUD window it has no border, because
    the panel's background has one.
*/
- (void)_takeLookOfView:(CPView)aView
{
    var hasHUDLook = !![aView hasThemeState:CPThemeStateHUD];

    if (_hasHUDLook === hasHUDLook)
        return;

    _hasHUDLook = hasHUDLook;

    /*
        A HUD background brings its own shadow, which takes the place of the
        window's: the window's goes before that background comes, and comes
        back after it has gone.
    */
    if (hasHUDLook)
    {
        [_panel setHasShadow:NO];

        // hack to set the HUD background mask to the panel but using the standard WindowView class (not the HUD one).
        _panel._styleMask |= CPHUDBackgroundWindowMask;

        // Create the custom HUD background with dark fill, light border, and shadow
        [_panel setBackgroundColor:[CPColor colorWithCSSDictionary:@{
            @"background-color": @"rgba(30, 30, 30, 0.95)",
            @"border-color": @"rgba(255, 255, 255, 0.3)",
            @"border-style": @"solid",
            @"border-width": @"1px",
            @"border-radius": @"6px",
            @"box-shadow": @"0 5px 15px rgba(0,0,0,0.6)",
            @"box-sizing": @"border-box"
        }]];

        [_scrollView setBorderType:CPNoBorder];

        // The table is transparent, so that the background of the panel shows through
        [_tableView setBackgroundColor:[CPColor clearColor]];
        [[_panel contentView] _setThemeStateRecursively:CPThemeStateHUD];
    }
    else
    {
        _panel._styleMask &= ~CPHUDBackgroundWindowMask;

        [_panel setBackgroundColor:nil];
        [_panel setHasShadow:YES];
        [_panel setShadowStyle:CPMenuWindowShadowStyle];
        [_scrollView setBorderType:CPBezelBorder];
        [_tableView setBackgroundColor:nil];
        [[_panel contentView] _unsetThemeStateRecursively:CPThemeStateHUD];
    }
}

/*! @ignore */
- (_CPPopUpTableView)makeTableView
{
    var table = [[_CPPopUpTableView alloc] initWithFrame:CGRectMakeZero()];

    [table setDelegate:self];
    [table setDataSource:self];
    [table setColumnAutoresizingStyle:CPTableViewLastColumnOnlyAutoresizingStyle];
    [table setUsesAlternatingRowBackgroundColors:NO];
    [table setAllowsMultipleSelection:NO];
    [table setIntercellSpacing:CGSizeMake(3, 2)];
    [table setTarget:self];
    [table setDoubleAction:@selector(tableViewClickAction:)];
    [table setAction:@selector(tableViewClickAction:)];
    [table setRowHeight:[self rowHeightForTableView:table]];

    return table;
}

/*! @ignore */
- (CPScrollView)makeScrollViewWithFrame:(CGRect)aFrame
{
    var scroll = [[CPScrollView alloc] initWithFrame:aFrame];

    [scroll setAutohidesScrollers:NO];
    [scroll setHasVerticalScroller:YES];
    [scroll setHasHorizontalScroller:NO];
    [scroll setLineScroll:[_tableView rowHeight]];
    [scroll setVerticalPageScroll:0.0];

    return scroll;
}

/*!
    Pop up the list if it is not already visible.
    If it is not visible, the delegate is told first.

    @param aRect    A rect (in \c aView coordinates) to display relative to
    @param aView    The view whose coordinate system \c aRect is in
    @param offset   How far to offset the list from \c aRect
*/
- (void)popUpRelativeToRect:(CGRect)aRect view:(CPView)aView offset:(int)offset
{
    if ([_panel isVisible])
        return;

    _relatedView = aView;

    [self listWillPopUp];
    [self _takeLookOfView:aView];

    [_panel _trapNextMouseDown];
    [[aView window] addChildWindow:_panel ordered:CPWindowAbove];

    var rowRect = [_tableView rectOfRow:[self numberOfRowsInTableView:_tableView] - 1],
        frame = CGRectMake(0, 0, MAX(_listWidth, CGRectGetWidth(aRect)), CGRectGetMaxY(rowRect));

    // Place the frame relative to aRect and constrain it to the screen bounds
    frame = [self constrain:frame relativeToRect:aRect view:aView offset:offset];

    [_panel setFrame:frame];
    [_scrollView setFrameSize:CGSizeMakeCopy(frame.size)];
    [_tableView setEnabled:[_dataSource numberOfItemsInList:self] > 0];
    [self _scrollToOpeningPosition];
}

/*
    Scrolls an opening list, once it has its size, to the item that code last
    scrolled to while the list was closed, or to the selected item, whichever
    code asked for last.

    2026-12-22: Problem: a list that was scrolled in code before it opened
    opened at the selected item, or at its top. Cause: opening always
    scrolled to the selected row, and to the top if there was none. Apple
    documents that the list need not be visible to scroll it.
*/
- (void)_scrollToOpeningPosition
{
    var selectedRow = [_tableView selectedRow];

    if (_openingItem === nil)
    {
        if (selectedRow >= 0)
            [self scrollItemAtIndexToTop:selectedRow];
    }
    else if (_scrollsOpeningItemToTop)
        [self scrollItemAtIndexToTop:_openingItem];
    else
        [self scrollItemAtIndexToVisible:_openingItem];

    /* Without a DOM the panel does not show, and scrolling noted the item. */
    _openingItem = nil;
}

/*
    Notes the item to scroll to when the list opens. A closed list has not
    the size at which it will open, so scrolling it now is not enough.
*/
- (void)_noteOpeningItem:(int)anIndex scrollsToTop:(BOOL)scrollsToTop
{
    if ([self isVisible])
        return;

    _openingItem = anIndex;
    _scrollsOpeningItemToTop = scrollsToTop;
}

// MARK: Setting Display Attributes

/*!
    Returns the desired width of the list.
*/
- (int)listWidth
{
    return _listWidth;
}

/*!
    Sets the desired width of the list for the next call to \ref showListForfield:relativeTo:.
    Note that the actual display width may be larger if the given width is less than the width of the associated
    field.
*/
- (void)setListWidth:(int)width
{
    _listWidth = width;
}

- (void)setFont:(CPFont)aFont
{
    var oldDataView = [_tableColumn dataView],
        newDataView = [CPTextField new];

    [newDataView setFont:aFont];
    [newDataView setAlignment:[oldDataView alignment]];
    [_tableColumn setDataView:newDataView];

    // Force the data view cache to flush
    [_tableView reloadData];
}

- (void)setAlignment:(CPTextAlignment)alignment
{
    var oldDataView = [_tableColumn dataView],
        newDataView = [CPTextField new];

    [newDataView setAlignment:alignment];
    [newDataView setFont:[oldDataView font]];
    [_tableColumn setDataView:newDataView];

    // Force the data view cache to flush
    [_tableView reloadData];
}

/*!
    Returns whether the list is currently visible.
*/
- (BOOL)isVisible
{
    return [_panel isVisible];
}

/*!
    Returns the desired row height for the table view.
    Subclasses should override this if they want something other than the default.
*/
- (int)rowHeightForTableView:(CPTableView)aTableView
{
    return [aTableView rowHeight];
}

/*!
    Returns the table view used by the list.
*/
- (CPTableView)tableView
{
    return _tableView;
}

/*!
    Returns the single table column used by the list.
*/
- (CPTableColumn)tableColumn
{
    return _tableColumn;
}

/*!
    Returns the scroll view used by the list.
*/
- (CPScrollView)scrollView
{
    return _scrollView;
}

/*!
    Returns the panel in which the list appears.
*/
- (CPPanel)panel
{
    return _panel;
}

// MARK: Setting a Data Source

- (void)setDataSource:(_CPPopUpListDataSource)aDataSource
{
    if (_dataSource === aDataSource)
        return;

    if (![_CPPopUpListDataSource protocolIsImplementedByObject:aDataSource])
    {
        CPLog.warn("Illegal %s data source (%s). Must implement the methods in _CPPopUpListDataSource.", [self className], [aDataSource description]);
    }
    else
        _dataSource = aDataSource;
}

- (_CPPopUpListDataSource)dataSource
{
    return _dataSource;
}

// MARK: Manipulating the Selection

/*!
    Select the next item in the list if there one. If there is currently no selected item,
    the first item is selected. Returns YES if the selection changed.
*/
- (BOOL)selectNextItem
{
    if (![_tableView isEnabled])
        return NO;

    var row = [_tableView selectedRow];

    if (row < ([_dataSource numberOfItemsInList:self] - 1))
        return [self selectRow:++row];
    else
        return NO;
}

/*!
    Select the previous item in the list. If there is currently no selected item,
    nothing happens. Returns YES if the selection changed.
*/
- (BOOL)selectPreviousItem
{
    if (![_tableView isEnabled])
        return NO;

    var row = [_tableView selectedRow];

    if (row > 0)
        return [self selectRow:--row];
    else
        return NO;
}

/*!
    Returns the selected object value. If no value is selected,
    returns nil.
*/
- (id)selectedObjectValue
{
    var row = [_tableView selectedRow];

    return (row >= 0) ? [_dataSource list:self objectValueForItemAtIndex:row] : nil;
}

/*!
    Returns the selected value as a single-line string. If no value is selected,
    returns nil.
*/
- (CPString)selectedStringValue
{
    var value = [self selectedObjectValue];

    return value != nil ? [_dataSource list:self stringValueForObjectValue:value] : nil;
}

/*!
    Returns the last selected row in the list. If no row has been selected, returns -1.
*/
- (int)selectedRow
{
    return [_tableView selectedRow];
}

/*!
    Selects a row and scrolls it to be visible. Returns YES if the selection actually changed.
*/
- (BOOL)selectRow:(CPInteger)row
{
    /* A selection after a scroll decides where a closed list opens. */
    _openingItem = nil;

    if (row === [_tableView selectedRow])
        return NO;

    var validRow = (row >= 0 && row < [self numberOfRowsInTableView:_tableView]),
        indexes = validRow ? [CPIndexSet indexSetWithIndex:row] : [CPIndexSet indexSet];

    [_tableView selectRowIndexes:indexes byExtendingSelection:NO];

    if (validRow)
    {
        [_tableView scrollRowToVisible:row];
        return YES;
    }
    else
        return NO;
}

// MARK: Manipulating the Displayed List

/*!
    Reloads the items.
*/
- (void)reloadData
{
    [_tableView reloadData];
    [self _numberOfItemsDidChange];
}

/*!
    Tells the list that its data source has more or fewer items, without
    reloading them.
*/
- (void)noteNumberOfItemsChanged
{
    [_tableView noteNumberOfRowsChanged];
    [self _numberOfItemsDidChange];
}

/*
    An empty list shows one empty row, which can be neither pressed nor
    selected.

    2026-12-22: Problem: after every item was removed, the first one was
    still reported as selected. Cause: the table view keeps a selected row as
    long as the row exists, and the first row always exists.
*/
- (void)_numberOfItemsDidChange
{
    var hasItems = [_dataSource numberOfItemsInList:self] > 0;

    if (!hasItems)
        [self selectRow:CPNotFound];

    [_tableView setEnabled:hasItems];
}

/*!
    Scroll the list down one page.
*/
- (void)scrollPageDown
{
    [_scrollView scrollPageDown:nil];
}

/*!
    Scroll the list up one page.
*/
- (void)scrollPageUp
{
    [_scrollView scrollPageUp:nil];
}

/*!
    Scroll to the top of the list.
*/
- (void)scrollToTop
{
    [_scrollView scrollToBeginningOfDocument:nil];
}

/*!
    Scroll to the bottom of the list.
*/
- (void)scrollToBottom
{
    [_scrollView scrollToEndOfDocument:nil];
}

/*!
    Scroll the list so that an item is as close to the top as possible. The
    list need not be visible: it then opens there.
*/
- (void)scrollItemAtIndexToTop:(int)row
{
    var rect = [_tableView rectOfRow:row];

    [[_tableView superview] scrollToPoint:rect.origin];
    [self _noteOpeningItem:row scrollsToTop:YES];
}

/*!
    Scroll the list, if need be, so that an item can be seen. The list need
    not be visible: the item can then be seen when it opens.
*/
- (void)scrollItemAtIndexToVisible:(int)row
{
    [_tableView scrollRowToVisible:row];
    [self _noteOpeningItem:row scrollsToTop:NO];
}

/*!
    Close the list if it is currently visible. If it is visible, the
    delegate is told before and after. If the list is being closed
    after an item was clicked, the close is delayed slightly so
    the user can briefly see the clicked row get highlighted.

    2026-12-21: A list that is closing is not closed again. The delegate, as
    it is told that the list will close, can end the editing of the related
    field, which closes the list; each close would tell the delegate anew,
    without end.
*/
- (void)close
{
    if (_isClosing || ![_panel isVisible])
        return;

    if ([self listWasClicked])
    {
        [self setListWasClicked:NO];

        // Wait until we get through the run loop and delay a little
        // so the user can briefly see the clicked row get highlighted.
        if ([self itemWasClicked])
        {
            [self setItemWasClicked:NO];
            [CPTimer scheduledTimerWithTimeInterval:0.1 target:self selector:@selector(closeListAfterItemClick) userInfo:nil repeats:NO];
            return;
        }
    }

    _isClosing = YES;

    try
    {
        [self _tellDelegate:@selector(listWillDismiss:)];
        [_panel close];
    }
    finally
    {
        _isClosing = NO;
    }

    [self _tellDelegate:@selector(listDidDismiss:)];
}

/*!
    Close the list after an item was clicked.
*/
- (void)closeListAfterItemClick
{
    [self close];
    [self _tellDelegate:@selector(listItemWasClicked:)];
}

// MARK: Handling Events

/*!
    Handles standard key equivalents for moving the selection
    and selecting an item. This method should be called by
    the -performKeyEquivalent method of the field that is
    controlling the list.
*/
- (BOOL)performKeyEquivalent:(CPEvent)anEvent
{
    var key = [anEvent charactersIgnoringModifiers];

    switch (key)
    {
        case CPDownArrowFunctionKey:
            if ([self isVisible])
            {
                [self selectNextItem];
                return YES;
            }
            break;

        case CPUpArrowFunctionKey:
            if ([self isVisible])
            {
                [self selectPreviousItem];
                return YES;
            }
            break;

        case CPEscapeFunctionKey:
            if ([self isVisible])
            {
                [self close];
                return YES;
            }
            break;

        case CPPageUpFunctionKey:
            if ([self isVisible])
            {
                [self scrollPageUp];
                return YES;
            }
            break;

        case CPPageDownFunctionKey:
            if ([self isVisible])
            {
                [self scrollPageDown];
                return YES;
            }
            break;

        case CPHomeFunctionKey:
            if ([self isVisible])
            {
                [self scrollToTop];
                return YES;
            }
            break;

        case CPEndFunctionKey:
            if ([self isVisible])
            {
                [self scrollToBottom];
                return YES;
            }
            break;

        case CPCarriageReturnCharacter:
            if ([self isVisible])
            {
                [self closeListAfterItemClick];
                return YES;
            }
            break;
    }

    return NO;
}

/*!
    Returns whether an item in the list was clicked since it was opened.
    If there are no items, \ref itemWasClicked will always return NO.
*/
- (BOOL)itemWasClicked
{
    return _itemWasClicked && ([_dataSource numberOfItemsInList:self] > 0);
}

/*!
    Sets whether an item in the list was clicked since it was opened.
    If there are no items, \ref itemWasClicked will always return NO.

    Subclasses will usually want to set this in the mouseDown:
    of the control.
*/
- (void)setItemWasClicked:(BOOL)flag
{
    _itemWasClicked = ([_dataSource numberOfItemsInList:self] > 0) && flag;
}

/*!
    Returns whether any view in the list was clicked since it was opened.
    If there are no items, \ref listWasClicked will always return NO.
*/
- (BOOL)listWasClicked
{
    return _listWasClicked && ([_dataSource numberOfItemsInList:self] > 0);
}

/*!
    Sets whether any view in the list was clicked since it was opened.
    If there are no items, \ref listWasClicked will always return NO.

    Subclasses will usually want to use a subclass of CPPanel and override
    sendEvent: to set this flag when the event type is CPLeftMouseDown
    or CPRightMouseDown. This is distinct from \ref itemWasClicked because,
    for example, a scroller in the list may be clicked without clicking an
    item in the list.
*/
- (void)setListWasClicked:(BOOL)flag
{
    _listWasClicked = ([_dataSource numberOfItemsInList:self] > 0) && flag;
}

// MARK: Internal Helpers

/*! @ignore */
- (void)listWillPopUp
{
    [self _tellDelegate:@selector(listWillPopUp:)];
}

/*
    Sends the delegate a message of _CPPopUpListDelegate, if it has it.
*/
- (void)_tellDelegate:(SEL)aSelector
{
    if ([_delegate respondsToSelector:aSelector])
        [_delegate performSelector:aSelector withObject:self];
}

/*!
    Return a frame in platform window base coordinates such that the list, when displayed, will show at least ListMinimumItems
    items completely on screen. Normally the list should be displayed below \c aRect, but if there is not room
    for at least ListMinimumItems items, an attempt should be made to display that many
    items above \c aRect. If the minimum cannot be displayed on top, whichever direction can display more items
    is chosen.
    @ignore
*/
- (CGRect)constrain:(CGRect)aFrame relativeToRect:(CGRect)aRect view:(CPView)aView offset:(int)offset
{
    // Convert from the view's coordinate system to the coordinate system of the primary platform window
    var baseOrigin = [aView convertPointToBase:aRect.origin],
        windowOrigin = [[aView window] convertBaseToPlatformWindow:baseOrigin],
        rowHeight = [self rowHeightForTableView:_tableView] + [_tableView intercellSpacing].height,

        // Be sure to clip the number of displayed rows to what the field wants
        numberOfRows = MIN([self numberOfRowsInTableView:_tableView], [_dataSource numberOfVisibleItemsInList:self]),

        // Add 2 to height for border
        frame = CGRectMake(windowOrigin.x, windowOrigin.y + CGRectGetHeight(aRect) + offset, MAX(_listWidth, CGRectGetWidth(aFrame)), (rowHeight * numberOfRows) + 2),

        // Get the bottom coordinate of the frame and the platform window
        bottomFrame = CGRectMakeCopy(frame),
        bottom = CGRectGetMaxY(bottomFrame),
        viewRect = [[CPPlatformWindow primaryPlatformWindow] visibleFrame],
        visibleBottom = CGRectGetMaxY(viewRect),
        bottomVisibleRows = numberOfRows;

    // Make sure it will fit in the screen. If not, reduce the number of items till we reach the minimum.
    while (bottom > visibleBottom && bottomVisibleRows >= ListMinimumItems)
    {
        bottom -= rowHeight;
        bottomFrame.size.height -= rowHeight;
        --bottomVisibleRows;
    }

    if (bottom >= visibleBottom || bottomVisibleRows < ListMinimumItems)
    {
        // The minimum number of items will not fit, try above
        var topFrame = CGRectMakeCopy(frame);

        topFrame.origin.y = windowOrigin.y - offset - CGRectGetHeight(topFrame);

        var visibleTop = CGRectGetMinY(viewRect),
            topVisibleRows = numberOfRows;

        while (topFrame.origin.y <= visibleTop && topVisibleRows >= ListMinimumItems)
        {
            topFrame.origin.y += rowHeight;
            topFrame.size.height -= rowHeight;
            --topVisibleRows;
        }

        // If there is room on the top or it can display more than at the bottom, show it there
        if ((topFrame.origin.y > visibleTop && topVisibleRows >= ListMinimumItems) || topVisibleRows > bottomVisibleRows)
            frame = topFrame;
        else
            frame = bottomFrame;
    }
    else
        frame = bottomFrame;

    return frame;
}

- (void)tableViewClickAction:(id)sender
{
    [self close];
}

@end

@implementation _CPPopUpList (CPTableViewDelegate)

- (void)tableViewSelectionIsChanging:(CPNotification)aNotification
{
    [self _tellDelegate:@selector(listSelectionIsChanging:)];
}

- (void)tableViewSelectionDidChange:(CPNotification)aNotification
{
    [self _tellDelegate:@selector(listSelectionDidChange:)];
}

@end

@implementation _CPPopUpList (CPTableViewDataSource)

- (int)numberOfRowsInTableView:(id)aTableView
{
    return MAX([_dataSource numberOfItemsInList:self], 1);
}

- (id)tableView:(id)aTableView objectValueForTableColumn:(CPTableColumn)aColumn row:(CPInteger)aRow
{
    return [_dataSource list:self displayValueForObjectValue:[_dataSource list:self objectValueForItemAtIndex:aRow]];
}

@end
