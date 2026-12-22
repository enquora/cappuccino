/*
 *  CPComboBoxCell.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-22.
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
@import "_CPPopUpList.j"

@class CPComboBox

/*!
    The methods with which a data source gives a CPComboBoxCell its items.
    The number of items and the object value of an item are needed; the
    other two are optional.
*/
@protocol CPComboBoxCellDataSource <CPObject>

@optional
- (CPInteger)numberOfItemsInComboBoxCell:(CPComboBoxCell)aComboBoxCell;
- (id)comboBoxCell:(CPComboBoxCell)aComboBoxCell objectValueForItemAtIndex:(CPInteger)anIndex;
- (CPInteger)comboBoxCell:(CPComboBoxCell)aComboBoxCell indexOfItemWithStringValue:(CPString)aString;
- (CPString)comboBoxCell:(CPComboBoxCell)aComboBoxCell completedString:(CPString)anUncompletedString;

@end

/* The theme state in which the pop-up button has a border. */
CPComboBoxStateButtonBordered = CPThemeState("button-bordered");

var CPComboBoxCellDefaultNumberOfVisibleItems = 5;

/*!
    @ingroup appkit
    @class CPComboBoxCell

    A text field cell with a pop-up list of items, as canonical AppKit's
    NSComboBoxCell: the user types a value or chooses it from the list. The
    items are in a list of the cell's own, or come from a data source.

    CPComboBox has a method for nearly every method of the cell, and leaves
    the work to the cell.
*/
/*
    2026-12-22: The items, the settings of the list, its selection and the
    completion of a text belonged to CPComboBox. In canonical AppKit they
    belong to the cell, so that a combo box also works where there is a cell
    and no control of its own, as in a table column.

    The control keeps what needs a control: the pop-up button, which is a
    view, the keyboard focus, the text being edited, the value binding, and
    the notifications, whose object is the combo box.
*/
@implementation CPComboBoxCell : CPTextFieldCell
{
    CPArray                         _items;
    id <CPComboBoxCellDataSource>   _dataSource;
    BOOL                            _usesDataSource;
    BOOL                            _completes;
    BOOL                            _isButtonBordered;
    BOOL                            _hasVerticalScroller;
    CGSize                          _intercellSpacing;
    int                             _numberOfVisibleItems;

    /* nil while none is set: the items are then as high as the rows of a table view */
    float                           _itemHeight;

    /* The pop-up list, or nil until it is needed; see -_list */
    _CPPopUpList                    _list;
}

/*
    Sets the values that each initializer shares.
*/
- (void)_initCellDefaults
{
    [super _initCellDefaults];

    _items = [];
    _dataSource = nil;
    _usesDataSource = NO;
    _completes = NO;
    _isButtonBordered = YES;
    _hasVerticalScroller = YES;
    _intercellSpacing = CGSizeMake(3.0, 2.0);
    _numberOfVisibleItems = CPComboBoxCellDefaultNumberOfVisibleItems;
    _itemHeight = nil;
    _list = nil;
}

/*!
    Returns a copy of the cell, with items of its own and with no item
    selected.
*/
- (id)copy
{
    var copy = [super copy];

    copy._items = [_items copy];
    copy._intercellSpacing = CGSizeMakeCopy(_intercellSpacing);
    copy._list = nil;

    return copy;
}

// MARK: - Display attributes

/*!
    Returns YES if the list has a vertical scroller. The default is YES. The
    scroller shows even when every item can be seen.
*/
- (BOOL)hasVerticalScroller
{
    return _hasVerticalScroller;
}

- (void)setHasVerticalScroller:(BOOL)flag
{
    _hasVerticalScroller = !!flag;
    [[_list scrollView] setHasVerticalScroller:_hasVerticalScroller];
}

/*!
    Returns the space between the items of the list, horizontally and
    vertically. The default is 3 by 2.
*/
- (CGSize)intercellSpacing
{
    return CGSizeMakeCopy(_intercellSpacing);
}

- (void)setIntercellSpacing:(CGSize)aSize
{
    _intercellSpacing = CGSizeMakeCopy(aSize);
    [[_list tableView] setIntercellSpacing:_intercellSpacing];
}

/*!
    Returns YES if the pop-up button has a border. The default is YES.
*/
- (BOOL)isButtonBordered
{
    return _isButtonBordered;
}

- (void)setButtonBordered:(BOOL)flag
{
    _isButtonBordered = !!flag;
    [self _updateControlView];
}

/*!
    Returns the height of an item in the list. Until one is set, it is the
    height that the theme gives the rows of a table view.
*/
/*
    2026-12-22: Problem: the height and the spacing of a combo box whose list
    had not opened yet were undefined, even after they had been set. Cause:
    the list was asked, and it did not exist.

    Apple documents a default height of 16. A Cappuccino theme gives a table
    view's rows a height that suits its font, and the list keeps to it.
*/
- (float)itemHeight
{
    return _itemHeight !== nil ? _itemHeight : [[[self _list] tableView] rowHeight];
}

- (void)setItemHeight:(float)aHeight
{
    _itemHeight = aHeight;
    [[_list tableView] setRowHeight:aHeight];

    /* A table view takes a new row height into its size only as it reloads. */
    [_list reloadData];
}

/*!
    Returns how many items the list shows at a time. The default is 5.
*/
- (int)numberOfVisibleItems
{
    return _numberOfVisibleItems;
}

/*!
    Sets how many items the list shows at a time, which is at least one.
*/
- (void)setNumberOfVisibleItems:(int)aCount
{
    _numberOfVisibleItems = MAX(aCount, 1);
}

/*
    The items are in the font and the alignment of the cell's text.
*/
- (void)setFont:(CPFont)aFont
{
    [super setFont:aFont];
    [_list setFont:[self font]];
}

- (void)setAlignment:(CPTextAlignment)anAlignment
{
    [super setAlignment:anAlignment];
    [_list setAlignment:[self alignment]];
}

/*
    Returns the theme state of the cell in aView, with the cell's own state
    for the button's border in place of the view's.
*/
- (ThemeState)_themeStateInView:(CPView)aView
{
    var state = [super _themeStateInView:aView];

    return _isButtonBordered ? state.and(CPComboBoxStateButtonBordered) : state.without(CPComboBoxStateButtonBordered);
}

// MARK: - Data source

/*!
    Returns the object that gives the cell its items while -usesDataSource is
    YES. Logs a warning while it is NO.
*/
- (id <CPComboBoxCellDataSource>)dataSource
{
    [self _warnIfUsesDataSourceIs:NO method:_cmd];

    return _dataSource;
}

/*!
    Sets the object that gives the cell its items while -usesDataSource is
    YES. Logs a warning while it is NO, or else if aSource cannot give the
    number of items and the object value of each.

    The cell of a CPComboBox asks aSource with the methods of
    CPComboBoxDataSource, and with its own if aSource has not those.
*/
/*
    2026-12-22: Problem: a source that was set before -setUsesDataSource:, one
    that lacked a method, and nil were ignored. Cause: the method warned and
    returned. Apple documents the warnings, and that the source is set.
*/
- (void)setDataSource:(id <CPComboBoxCellDataSource>)aSource
{
    [self _warnIfUsesDataSourceIs:NO method:_cmd];

    _dataSource = aSource;

    var isComplete = ([aSource respondsToSelector:@selector(numberOfItemsInComboBoxCell:)] && [aSource respondsToSelector:@selector(comboBoxCell:objectValueForItemAtIndex:)])
                  || ([aSource respondsToSelector:@selector(numberOfItemsInComboBox:)] && [aSource respondsToSelector:@selector(comboBox:objectValueForItemAtIndex:)]);

    if (aSource && _usesDataSource && !isComplete)
        CPLog.warn("Illegal %s data source (%s). Must implement numberOfItemsInComboBox: and comboBox:objectValueForItemAtIndex:, or numberOfItemsInComboBoxCell: and comboBoxCell:objectValueForItemAtIndex:", [self className], [aSource description]);

    [self reloadData];
}

/*!
    Returns YES if the items come from the data source, and NO if they are in
    the cell's own list. The default is NO.
*/
- (BOOL)usesDataSource
{
    return _usesDataSource;
}

/*!
    Sets whether the items come from the data source. YES empties the cell's
    own list.
*/
- (void)setUsesDataSource:(BOOL)flag
{
    flag = !!flag;

    if (_usesDataSource === flag)
        return;

    _usesDataSource = flag;

    if (_usesDataSource)
        _items = [];

    [self reloadData];
}

/*
    Logs a warning for a method that has no use while -usesDataSource is flag.
*/
- (void)_warnIfUsesDataSourceIs:(BOOL)flag method:(SEL)aSelector
{
    if (_usesDataSource === flag)
        CPLog.warn("-[%s %s] should not be called when usesDataSource is set to %s", [self className], aSelector, flag ? "YES" : "NO");
}

/*
    Returns the combo box whose cell this is, or nil if the cell is in
    another view. A data source gets the combo box, or else the cell.
*/
- (CPComboBox)_comboBox
{
    var view = [self controlView];

    return [view isKindOfClass:[CPComboBox class]] ? view : nil;
}

// MARK: - Items

/*!
    Adds an item at the end of the cell's own list. Logs a warning while
    -usesDataSource is YES, as every method for that list does.
*/
- (void)addItemWithObjectValue:(id)anObject
{
    [self _warnIfUsesDataSourceIs:YES method:_cmd];

    [_items addObject:anObject];
    [self reloadData];
}

- (void)addItemsWithObjectValues:(CPArray)someObjects
{
    [self _warnIfUsesDataSourceIs:YES method:_cmd];

    [_items addObjectsFromArray:someObjects];
    [self reloadData];
}

/*!
    Inserts an item. Raises CPRangeException if anIndex is beyond the end of
    the list.
*/
- (void)insertItemWithObjectValue:(id)anObject atIndex:(CPInteger)anIndex
{
    [self _warnIfUsesDataSourceIs:YES method:_cmd];

    [_items insertObject:anObject atIndex:anIndex];
    [self reloadData];
}

/*!
    Removes every item that equals anObject.
*/
- (void)removeItemWithObjectValue:(id)anObject
{
    [self _warnIfUsesDataSourceIs:YES method:_cmd];

    [_items removeObject:anObject];
    [self reloadData];
}

/*!
    Removes an item. Raises CPRangeException if there is none at anIndex.
*/
- (void)removeItemAtIndex:(CPInteger)anIndex
{
    [self _warnIfUsesDataSourceIs:YES method:_cmd];

    [_items removeObjectAtIndex:anIndex];
    [self reloadData];
}

- (void)removeAllItems
{
    [self _warnIfUsesDataSourceIs:YES method:_cmd];

    [self _setItems:nil];
}

/*
    Puts the objects of anArray, or none if it is nil, in the cell's own list
    in place of its items.

    2026-12-22: The list is a new array each time. A content binding sets
    items from an array of its own, which the cell must not change.
*/
- (void)_setItems:(CPArray)anArray
{
    _items = anArray ? [anArray copy] : [];
    [self reloadData];
}

/*!
    Returns a copy of the cell's own list.
*/
- (CPArray)objectValues
{
    [self _warnIfUsesDataSourceIs:YES method:_cmd];

    return [_items copy];
}

/*!
    Returns the object of an item. Raises CPRangeException if there is none at
    anIndex.
*/
- (id)itemObjectValueAtIndex:(CPInteger)anIndex
{
    [self _warnIfUsesDataSourceIs:YES method:_cmd];

    return [_items objectAtIndex:anIndex];
}

/*!
    Returns the lowest index of an item that equals anObject, or CPNotFound.
*/
- (CPInteger)indexOfItemWithObjectValue:(id)anObject
{
    [self _warnIfUsesDataSourceIs:YES method:_cmd];

    return [_items indexOfObject:anObject];
}

/*!
    Returns the number of items, in the cell's own list or in the data source.
*/
- (CPInteger)numberOfItems
{
    if (!_usesDataSource)
        return [_items count];

    var comboBox = [self _comboBox];

    if (comboBox && [_dataSource respondsToSelector:@selector(numberOfItemsInComboBox:)])
        return [_dataSource numberOfItemsInComboBox:comboBox];

    if ([_dataSource respondsToSelector:@selector(numberOfItemsInComboBoxCell:)])
        return [_dataSource numberOfItemsInComboBoxCell:self];

    return 0;
}

/*
    Returns the object of an item, from the cell's own list or from the data
    source, or nil if there is none at anIndex.
*/
- (id)_objectValueOfItemAtIndex:(CPInteger)anIndex
{
    if (anIndex < 0 || anIndex >= [self numberOfItems])
        return nil;

    if (!_usesDataSource)
        return _items[anIndex];

    var comboBox = [self _comboBox];

    if (comboBox && [_dataSource respondsToSelector:@selector(comboBox:objectValueForItemAtIndex:)])
        return [_dataSource comboBox:comboBox objectValueForItemAtIndex:anIndex];

    if ([_dataSource respondsToSelector:@selector(comboBoxCell:objectValueForItemAtIndex:)])
        return [_dataSource comboBoxCell:self objectValueForItemAtIndex:anIndex];

    return nil;
}

/*
    Returns the text of an item, or nil if there is none at anIndex.
*/
- (CPString)_stringOfItemAtIndex:(CPInteger)anIndex
{
    var value = [self _objectValueOfItemAtIndex:anIndex];

    return value === nil || value === undefined ? nil : String(value);
}

// MARK: - The displayed list

/*
    Returns the pop-up list, which is made here when it is first needed. Its
    table view holds the selection, which can be set before the list opens.
*/
- (_CPPopUpList)_list
{
    if (!_list)
        [self _setList:[[_CPPopUpList alloc] initWithDataSource:self]];

    return _list;
}

/*
    Sets the pop-up list, whose data source is the cell, and gives it the
    cell's settings.
*/
- (void)_setList:(_CPPopUpList)aList
{
    if (_list === aList)
        return;

    [_list setDelegate:nil];

    _list = aList;

    [_list setFont:[self font]];
    [_list setAlignment:[self alignment]];
    [[_list scrollView] setHasVerticalScroller:_hasVerticalScroller];
    [[_list tableView] setIntercellSpacing:_intercellSpacing];

    if (_itemHeight !== nil)
        [[_list tableView] setRowHeight:_itemHeight];

    [_list reloadData];
    [_list setDelegate:self];
}

- (BOOL)_isListVisible
{
    return _list ? [_list isVisible] : NO;
}

/*
    Opens the list for aRect in aView.
*/
- (void)_popUpListRelativeToRect:(CGRect)aRect inView:(CPView)aView offset:(int)anOffset
{
    var list = [self _list],
        font = [self font];

    /* The font can come from the theme or the control size, which can have changed. */
    if (![[[[list tableColumn] dataView] font] isEqual:font])
        [list setFont:font];

    [list popUpRelativeToRect:aRect view:aView offset:anOffset];
}

/*!
    Reloads the items into the list. Call it when the items of the data source
    change.
*/
- (void)reloadData
{
    [_list reloadData];
}

/*!
    Tells the cell that its data source has more or fewer items, so that the
    list can update its scroller without reloading the items.
*/
- (void)noteNumberOfItemsChanged
{
    [_list noteNumberOfItemsChanged];
}

/*!
    Scrolls the list so that an item is as close to the top as possible. The
    list need not be open.
*/
- (void)scrollItemAtIndexToTop:(CPInteger)anIndex
{
    [[self _list] scrollItemAtIndexToTop:anIndex];
}

/*!
    Scrolls the list so that an item can be seen. The list need not be open.
*/
- (void)scrollItemAtIndexToVisible:(CPInteger)anIndex
{
    [[self _list] scrollItemAtIndexToVisible:anIndex];
}

/*
    Performs a command of the keyboard that is for the open list. Returns NO
    if the list has no use for it.

    2026-12-21: Return with no item selected closes the list and then ends
    editing with the typed text, as it does without a list.
*/
- (BOOL)_performListCommand:(SEL)aSelector
{
    if (![self _isListVisible])
        return NO;

    if (aSelector === @selector(moveDown:))
        [_list selectNextItem];
    else if (aSelector === @selector(moveUp:))
        [_list selectPreviousItem];
    else if (aSelector === @selector(cancelOperation:))
        [_list close];
    else if (aSelector === @selector(insertNewline:))
    {
        if ([_list selectedRow] === CPNotFound)
        {
            [_list close];
            return NO;
        }

        [_list closeListAfterItemClick];
    }
    else
        return NO;

    return YES;
}

// MARK: - Selection

/*!
    Selects an item of the list, which need not be open. This does not change
    the text of the cell. An index at which there is no item is ignored.
*/
/*
    2026-12-22: Problem: selecting an item had no effect until the list had
    been open once. Cause: the selection was sent to a list that did not
    exist. Apple's guide selects an item to set the value of a new combo box.
*/
- (void)selectItemAtIndex:(CPInteger)anIndex
{
    if (anIndex >= 0 && anIndex < [self numberOfItems])
        [[self _list] selectRow:anIndex];
}

/*!
    Deselects an item, if it is the selected one.
*/
- (void)deselectItemAtIndex:(CPInteger)anIndex
{
    if (anIndex >= 0 && anIndex === [self indexOfSelectedItem])
        [_list selectRow:CPNotFound];
}

/*!
    Returns the index of the selected item, or -1 if none is selected, as in a
    new cell.
*/
- (CPInteger)indexOfSelectedItem
{
    return _list ? [_list selectedRow] : -1;
}

/*!
    Selects the first item that equals anObject, if there is one.
*/
- (void)selectItemWithObjectValue:(id)anObject
{
    [self selectItemAtIndex:[self indexOfItemWithObjectValue:anObject]];
}

/*!
    Returns the object of the selected item in the cell's own list, or nil if
    none is selected.
*/
- (id)objectValueOfSelectedItem
{
    [self _warnIfUsesDataSourceIs:YES method:_cmd];

    return _usesDataSource ? nil : [self _objectValueOfItemAtIndex:[self indexOfSelectedItem]];
}

/*
    Returns the text of the selected item, also of one from the data source, or
    nil if none is selected.
*/
- (CPString)_stringOfSelectedItem
{
    return [self _stringOfItemAtIndex:[self indexOfSelectedItem]];
}

/*
    Selects the item whose text is aString and scrolls it to the top of the
    list, or selects none if there is no such item.

    2026-12-22: Problem: with a data source that cannot find the item of a
    text, typing and opening the list deselected the item. Cause: no answer
    was taken for "not found". Apple documents that the selection is then
    not synchronized with the text.
*/
- (void)_selectItemWithString:(CPString)aString
{
    var comboBox = [self _comboBox],
        index;

    if (!_usesDataSource)
        index = [_items indexOfObject:aString];
    else if (comboBox && [_dataSource respondsToSelector:@selector(comboBox:indexOfItemWithStringValue:)])
        index = [_dataSource comboBox:comboBox indexOfItemWithStringValue:aString];
    else if ([_dataSource respondsToSelector:@selector(comboBoxCell:indexOfItemWithStringValue:)])
        index = [_dataSource comboBoxCell:self indexOfItemWithStringValue:aString];
    else
        return;

    [[self _list] selectRow:index];

    if (index !== CPNotFound)
        [_list scrollItemAtIndexToTop:index];
}

// MARK: - Completion

/*!
    Returns YES if the cell tries to complete the text that the user types.
    The default is NO.
*/
- (BOOL)completes
{
    return _completes;
}

- (void)setCompletes:(BOOL)flag
{
    _completes = !!flag;
}

/*!
    Returns the text that completes aString: the one that the data source
    gives, if it is used and completes texts itself, or else the first item
    that starts with aString, in the same case. Returns nil if there is none.
*/
/*
    2026-12-22: Problem: a data source without -comboBox:completedString: did
    not complete a text. Cause: only the cell's own list was searched. Apple
    documents that the items of such a data source are searched one by one.
*/
- (CPString)completedString:(CPString)aString
{
    if (_usesDataSource)
    {
        var comboBox = [self _comboBox];

        if (comboBox && [_dataSource respondsToSelector:@selector(comboBox:completedString:)])
            return [_dataSource comboBox:comboBox completedString:aString];

        if ([_dataSource respondsToSelector:@selector(comboBoxCell:completedString:)])
            return [_dataSource comboBoxCell:self completedString:aString];
    }

    for (var i = 0, count = [self numberOfItems]; i < count; i++)
    {
        var string = [self _stringOfItemAtIndex:i];

        if (string !== nil && string.indexOf(aString) === 0)
            return string;
    }

    return nil;
}

@end

/*
    What the pop-up list asks the cell.
*/
@implementation CPComboBoxCell (_CPPopUpListDataSource)

/*! @ignore */
- (int)numberOfItemsInList:(_CPPopUpList)aList
{
    return [self numberOfItems];
}

/*! @ignore */
- (int)numberOfVisibleItemsInList:(_CPPopUpList)aList
{
    return _numberOfVisibleItems;
}

/*! @ignore */
- (id)list:(_CPPopUpList)aList objectValueForItemAtIndex:(int)anIndex
{
    return [self _objectValueOfItemAtIndex:anIndex];
}

/*! @ignore */
- (id)list:(_CPPopUpList)aList displayValueForObjectValue:(id)aValue
{
    return aValue === nil || aValue === undefined ? @"" : aValue;
}

/*! @ignore */
- (CPString)list:(_CPPopUpList)aList stringValueForObjectValue:(id)aValue
{
    return String(aValue);
}

@end

/*
    What the pop-up list tells the cell. The combo box passes it on to its
    delegate and to the notification center, and takes the chosen item.
*/
@implementation CPComboBoxCell (_CPPopUpListDelegate)

/*! @ignore */
- (void)listWillPopUp:(_CPPopUpList)aList
{
    [[self _comboBox] _listWillPopUp];
}

/*! @ignore */
- (void)listWillDismiss:(_CPPopUpList)aList
{
    [[self _comboBox] _listWillDismiss];
}

/*! @ignore */
- (void)listDidDismiss:(_CPPopUpList)aList
{
    [[self _comboBox] _listDidDismiss];
}

/*! @ignore */
- (void)listItemWasClicked:(_CPPopUpList)aList
{
    [[self _comboBox] _listItemWasClicked];
}

/*! @ignore */
- (void)listSelectionIsChanging:(_CPPopUpList)aList
{
    [[self _comboBox] _listSelectionIsChanging];
}

/*! @ignore */
- (void)listSelectionDidChange:(_CPPopUpList)aList
{
    [[self _comboBox] _listSelectionDidChange];
}

@end

var CPComboBoxCellItemsKey                  = @"CPComboBoxCellItemsKey",
    CPComboBoxCellDataSourceKey             = @"CPComboBoxCellDataSourceKey",
    CPComboBoxCellUsesDataSourceKey         = @"CPComboBoxCellUsesDataSourceKey",
    CPComboBoxCellCompletesKey              = @"CPComboBoxCellCompletesKey",
    CPComboBoxCellIsButtonBorderedKey       = @"CPComboBoxCellIsButtonBorderedKey",
    CPComboBoxCellHasVerticalScrollerKey    = @"CPComboBoxCellHasVerticalScrollerKey",
    CPComboBoxCellIntercellSpacingKey       = @"CPComboBoxCellIntercellSpacingKey",
    CPComboBoxCellNumberOfVisibleItemsKey   = @"CPComboBoxCellNumberOfVisibleItemsKey",
    CPComboBoxCellItemHeightKey             = @"CPComboBoxCellItemHeightKey";

/*
    2026-12-22: The combo box archived its pop-up list, with the panel and
    the views in it, and left out the height and the spacing of the items.
    The list and its selection belong to the running application; a decoded
    cell makes a list of its own.
*/
@implementation CPComboBoxCell (CPCoding)

- (id)initWithCoder:(CPCoder)aCoder
{
    self = [super initWithCoder:aCoder];

    if (self)
    {
        _items = [aCoder decodeObjectForKey:CPComboBoxCellItemsKey] || [];
        _dataSource = [aCoder decodeObjectForKey:CPComboBoxCellDataSourceKey];
        _usesDataSource = [aCoder decodeBoolForKey:CPComboBoxCellUsesDataSourceKey];
        _completes = [aCoder decodeBoolForKey:CPComboBoxCellCompletesKey];
        _isButtonBordered = [aCoder decodeBoolForKey:CPComboBoxCellIsButtonBorderedKey];
        _hasVerticalScroller = [aCoder decodeBoolForKey:CPComboBoxCellHasVerticalScrollerKey];
        _intercellSpacing = [aCoder decodeSizeForKey:CPComboBoxCellIntercellSpacingKey];
        _numberOfVisibleItems = [aCoder decodeIntForKey:CPComboBoxCellNumberOfVisibleItemsKey];

        if ([aCoder containsValueForKey:CPComboBoxCellItemHeightKey])
            _itemHeight = [aCoder decodeFloatForKey:CPComboBoxCellItemHeightKey];
    }

    return self;
}

- (void)encodeWithCoder:(CPCoder)aCoder
{
    [super encodeWithCoder:aCoder];

    [aCoder encodeObject:_items forKey:CPComboBoxCellItemsKey];
    [aCoder encodeConditionalObject:_dataSource forKey:CPComboBoxCellDataSourceKey];
    [aCoder encodeBool:_usesDataSource forKey:CPComboBoxCellUsesDataSourceKey];
    [aCoder encodeBool:_completes forKey:CPComboBoxCellCompletesKey];
    [aCoder encodeBool:_isButtonBordered forKey:CPComboBoxCellIsButtonBorderedKey];
    [aCoder encodeBool:_hasVerticalScroller forKey:CPComboBoxCellHasVerticalScrollerKey];
    [aCoder encodeSize:_intercellSpacing forKey:CPComboBoxCellIntercellSpacingKey];
    [aCoder encodeInt:_numberOfVisibleItems forKey:CPComboBoxCellNumberOfVisibleItemsKey];

    if (_itemHeight !== nil)
        [aCoder encodeFloat:_itemHeight forKey:CPComboBoxCellItemHeightKey];
}

@end
