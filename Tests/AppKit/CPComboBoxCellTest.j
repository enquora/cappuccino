/*
 *  CPComboBoxCellTest.j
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

/*
    Tests of CPComboBoxCell on its own: its items, internal or from a data
    source, the selection and the settings of its list, the completion of a
    text, copying and coding. The expected behaviour is the one that Apple
    documents for NSComboBoxCell. The tests need no DOM. A window shows only
    with a DOM, so the lists here open without showing a panel.
*/

@import <AppKit/AppKit.j>

@class _CPComboBoxCellTestCompletingDataSource
@class _CPComboBoxCellTestDataSource
@class _CPComboBoxCellTestList

@implementation CPComboBoxCellTest : OJTestCase
{
    CPComboBoxCell  cell;
    CPArray         warnings;
    Function        logWarning;
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];

    warnings = [];
    logWarning = CPLog.warn;

    CPLog.warn = function(aMessage)
    {
        warnings.push(String(aMessage));
    };

    cell = [[CPComboBoxCell alloc] initTextCell:@""];
    [cell addItemsWithObjectValues:[@"Alpha", @"Beta", @"Gamma"]];
}

- (void)tearDown
{
    CPLog.warn = logWarning;
}

/*
    Makes the cell take its items from a new data source.
*/
- (_CPComboBoxCellTestDataSource)useDataSourceOfClass:(Class)aClass
{
    var dataSource = [aClass new];

    [cell setUsesDataSource:YES];
    [cell setDataSource:dataSource];

    return dataSource;
}

- (void)assertSize:(CGSize)aSize equals:(CGSize)anotherSize
{
    [self assertTrue:CGSizeEqualToSize(aSize, anotherSize) message:@"expected " + CGStringFromSize(aSize) + ", got " + CGStringFromSize(anotherSize)];
}

// MARK: - Defaults

- (void)testAComboBoxCellIsATextFieldCell
{
    [self assertTrue:[cell isKindOfClass:CPTextFieldCell]];
}

- (void)testTheDefaults
{
    cell = [[CPComboBoxCell alloc] initTextCell:@""];

    [self assert:5 equals:[cell numberOfVisibleItems]];
    [self assertTrue:[cell hasVerticalScroller]];
    [self assertTrue:[cell isButtonBordered]];
    [self assertFalse:[cell completes]];
    [self assertFalse:[cell usesDataSource]];
    [self assert:0 equals:[cell numberOfItems]];
    [self assert:[] equals:[cell objectValues]];
    [self assertSize:CGSizeMake(3.0, 2.0) equals:[cell intercellSpacing]];
}

/*
    The items are as high as the rows of a new table view, whose height
    comes from the theme.
*/
- (void)testTheDefaultItemHeightIsTheRowHeightOfATableView
{
    var tableView = [[CPTableView alloc] initWithFrame:CGRectMakeZero()];

    [self assert:[tableView rowHeight] equals:[cell itemHeight]];
}

// MARK: - Items

- (void)testItemsAreAddedAndInserted
{
    [cell addItemWithObjectValue:@"Delta"];
    [cell insertItemWithObjectValue:@"First" atIndex:0];

    [self assert:[@"First", @"Alpha", @"Beta", @"Gamma", @"Delta"] equals:[cell objectValues]];
    [self assert:5 equals:[cell numberOfItems]];
    [self assert:@"Beta" equals:[cell itemObjectValueAtIndex:2]];
    [self assert:2 equals:[cell indexOfItemWithObjectValue:@"Beta"]];
    [self assert:CPNotFound equals:[cell indexOfItemWithObjectValue:@"Unknown"]];
}

- (void)testItemsAreRemoved
{
    [cell addItemWithObjectValue:@"Alpha"];

    [cell removeItemWithObjectValue:@"Alpha"];
    [self assert:[@"Beta", @"Gamma"] equals:[cell objectValues] message:@"every occurrence is removed"];

    [cell removeItemAtIndex:0];
    [self assert:[@"Gamma"] equals:[cell objectValues]];

    [cell removeAllItems];
    [self assert:0 equals:[cell numberOfItems]];
}

- (void)testAnIndexBeyondTheItemsRaises
{
    [self assertThrows:function() { [cell itemObjectValueAtIndex:3]; }];
    [self assertThrows:function() { [cell removeItemAtIndex:3]; }];
    [self assertThrows:function() { [cell insertItemWithObjectValue:@"Far" atIndex:4]; }];
}

- (void)testTheObjectValuesAreACopy
{
    [[cell objectValues] removeAllObjects];

    [self assert:3 equals:[cell numberOfItems]];
}

// MARK: - Selection

- (void)testNothingIsSelectedAtFirst
{
    [self assert:-1 equals:[cell indexOfSelectedItem]];
    [self assertNull:[cell objectValueOfSelectedItem]];
}

- (void)testNothingIsSelectedInANewList
{
    [self assert:-1 equals:[[cell _list] selectedRow]];
    [self assert:-1 equals:[cell indexOfSelectedItem]];
}

/*
    The list was never opened here.
*/
- (void)testAnItemIsSelectedWithoutOpeningTheList
{
    [cell selectItemAtIndex:2];

    [self assert:2 equals:[cell indexOfSelectedItem]];
    [self assert:@"Gamma" equals:[cell objectValueOfSelectedItem]];
    [self assert:@"" equals:[cell stringValue] message:@"the selection does not change the text"];
}

- (void)testAnItemIsSelectedByItsObjectValue
{
    [cell selectItemWithObjectValue:@"Beta"];
    [self assert:1 equals:[cell indexOfSelectedItem]];

    [cell selectItemWithObjectValue:@"Unknown"];
    [self assert:1 equals:[cell indexOfSelectedItem]];
}

- (void)testOnlyTheSelectedItemIsDeselected
{
    [cell deselectItemAtIndex:0];
    [self assert:-1 equals:[cell indexOfSelectedItem]];

    [cell selectItemAtIndex:1];
    [cell deselectItemAtIndex:0];
    [self assert:1 equals:[cell indexOfSelectedItem]];

    [cell deselectItemAtIndex:1];
    [self assert:-1 equals:[cell indexOfSelectedItem]];
}

- (void)testAnIndexBeyondTheItemsLeavesTheSelectionAlone
{
    [cell selectItemAtIndex:1];
    [cell selectItemAtIndex:3];
    [self assert:1 equals:[cell indexOfSelectedItem]];

    [cell selectItemAtIndex:CPNotFound];
    [self assert:1 equals:[cell indexOfSelectedItem]];
}

/*
    An empty list shows one empty row. It is not an item, so it cannot stay
    selected in place of the first one.
*/
- (void)testNothingIsSelectedOnceTheItemsAreGone
{
    [cell selectItemAtIndex:0];
    [cell removeAllItems];

    [self assert:-1 equals:[cell indexOfSelectedItem]];
    [self assertNull:[cell objectValueOfSelectedItem]];
    [self assertFalse:[[[cell _list] tableView] isEnabled]];

    [cell addItemWithObjectValue:@"New"];

    [self assert:-1 equals:[cell indexOfSelectedItem]];
    [self assertTrue:[[[cell _list] tableView] isEnabled]];
}

// MARK: - Settings of the list

- (void)testTheListGetsTheSettingsMadeBeforeItExists
{
    [cell setItemHeight:31.0];
    [cell setIntercellSpacing:CGSizeMake(5.0, 7.0)];
    [cell setHasVerticalScroller:NO];

    var list = [cell _list];

    [self assert:31.0 equals:[[list tableView] rowHeight]];
    [self assertSize:CGSizeMake(5.0, 7.0) equals:[[list tableView] intercellSpacing]];
    [self assertFalse:[[list scrollView] hasVerticalScroller]];
}

- (void)testTheListGetsTheSettingsMadeLater
{
    var list = [cell _list];

    [cell setItemHeight:31.0];
    [cell setIntercellSpacing:CGSizeMake(5.0, 7.0)];
    [cell setHasVerticalScroller:NO];

    [self assert:31.0 equals:[[list tableView] rowHeight]];
    [self assertSize:CGSizeMake(5.0, 7.0) equals:[[list tableView] intercellSpacing]];
    [self assertFalse:[[list scrollView] hasVerticalScroller]];
}

- (void)testTheSettingsAreReadBack
{
    [cell setItemHeight:31.0];
    [cell setIntercellSpacing:CGSizeMake(5.0, 7.0)];
    [cell setNumberOfVisibleItems:8];
    [cell setButtonBordered:NO];
    [cell setCompletes:YES];

    [self assert:31.0 equals:[cell itemHeight]];
    [self assertSize:CGSizeMake(5.0, 7.0) equals:[cell intercellSpacing]];
    [self assert:8 equals:[cell numberOfVisibleItems]];
    [self assertFalse:[cell isButtonBordered]];
    [self assertTrue:[cell completes]];
}

- (void)testAtLeastOneItemIsVisible
{
    [cell setNumberOfVisibleItems:0];

    [self assert:1 equals:[cell numberOfVisibleItems]];
}

- (void)testTheIntercellSpacingIsACopy
{
    [cell intercellSpacing].width = 50.0;

    [self assertSize:CGSizeMake(3.0, 2.0) equals:[cell intercellSpacing]];
}

- (void)testTheListTakesTheFontAndTheAlignmentOfTheCell
{
    var font = [CPFont boldSystemFontOfSize:15.0];

    [cell setFont:font];
    [cell setAlignment:CPRightTextAlignment];

    var dataView = [[[cell _list] tableColumn] dataView];

    [self assert:font equals:[dataView font]];
    [self assert:CPRightTextAlignment equals:[dataView alignment]];

    font = [CPFont systemFontOfSize:9.0];

    [cell setFont:font];
    [cell setAlignment:CPCenterTextAlignment];

    dataView = [[[cell _list] tableColumn] dataView];

    [self assert:font equals:[dataView font]];
    [self assert:CPCenterTextAlignment equals:[dataView alignment]];
}

// MARK: - Opening the list

/*
    Gives the cell twenty items and a list that opens five rows high.
*/
- (_CPComboBoxCellTestList)setUpLongList
{
    [cell removeAllItems];

    for (var i = 0; i < 20; i++)
        [cell addItemWithObjectValue:@"Item " + i];

    var list = [[_CPComboBoxCellTestList alloc] initWithDataSource:cell];

    [cell _setList:list];

    return list;
}

- (void)assertTopItem:(CPInteger)anIndex ofList:(_CPPopUpList)aList
{
    var top = CGRectGetMinY([[[aList scrollView] contentView] bounds]);

    [self assert:CGRectGetMinY([[aList tableView] rectOfRow:anIndex]) equals:top];
}

- (void)testTheListOpensAtItsTop
{
    var list = [self setUpLongList];

    [list open];

    [self assertTopItem:0 ofList:list];
}

- (void)testTheListOpensAtTheSelectedItem
{
    var list = [self setUpLongList];

    [cell selectItemAtIndex:7];
    [list open];

    [self assertTopItem:7 ofList:list];
}

- (void)testAnItemIsScrolledToTheTopBeforeTheListOpens
{
    var list = [self setUpLongList];

    [cell scrollItemAtIndexToTop:9];
    [list open];

    [self assertTopItem:9 ofList:list];
}

- (void)testScrollingAfterSelectingDecidesWhereTheListOpens
{
    var list = [self setUpLongList];

    [cell selectItemAtIndex:2];
    [cell scrollItemAtIndexToTop:9];
    [list open];

    [self assertTopItem:9 ofList:list];
}

- (void)testSelectingAfterScrollingDecidesWhereTheListOpens
{
    var list = [self setUpLongList];

    [cell scrollItemAtIndexToTop:9];
    [cell selectItemAtIndex:2];
    [list open];

    [self assertTopItem:2 ofList:list];
}

- (void)testAnItemIsScrolledIntoViewBeforeTheListOpens
{
    var list = [self setUpLongList];

    [cell scrollItemAtIndexToVisible:12];
    [list open];

    var visibleRect = [[[list scrollView] contentView] bounds],
        rowRect = [[list tableView] rectOfRow:12];

    [self assertTrue:CGRectGetMinY(rowRect) >= CGRectGetMinY(visibleRect)];
    [self assertTrue:CGRectGetMaxY(rowRect) <= CGRectGetMaxY(visibleRect)];
}

/*
    The look follows the window in which the list opens. A combo box can move
    to another window after its list was created.
*/
- (void)testTheListTakesTheHUDLookOfTheViewItOpensFor
{
    var view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 100.0, 25.0)],
        list = [cell _list];

    [list _takeLookOfView:view];
    [self assertFalse:!!([[list panel] styleMask] & CPHUDBackgroundWindowMask)];
    [self assert:CPBezelBorder equals:[[list scrollView] borderType]];
    [self assertFalse:[[list tableView] hasThemeState:CPThemeStateHUD]];

    [view setThemeState:CPThemeStateHUD];
    [list _takeLookOfView:view];
    [self assertTrue:!!([[list panel] styleMask] & CPHUDBackgroundWindowMask)];
    [self assert:CPNoBorder equals:[[list scrollView] borderType]];
    [self assertTrue:[[list tableView] hasThemeState:CPThemeStateHUD]];

    [view unsetThemeState:CPThemeStateHUD];
    [list _takeLookOfView:view];
    [self assertFalse:!!([[list panel] styleMask] & CPHUDBackgroundWindowMask)];
    [self assert:CPBezelBorder equals:[[list scrollView] borderType]];
    [self assertFalse:[[list tableView] hasThemeState:CPThemeStateHUD]];
}

// MARK: - Completion

- (void)testATextIsCompletedWithTheFirstItemThatStartsWithIt
{
    [cell addItemWithObjectValue:@"Better"];

    [self assert:@"Beta" equals:[cell completedString:@"Bet"]];
    [self assert:@"Better" equals:[cell completedString:@"Bett"]];
}

- (void)testCompletionIsCaseSensitive
{
    [self assertNull:[cell completedString:@"bet"]];
}

- (void)testATextInsideAnItemIsNotCompleted
{
    [self assertNull:[cell completedString:@"eta"]];
}

- (void)testTheCompletedStringOfANumberIsAString
{
    [cell removeAllItems];
    [cell addItemsWithObjectValues:[10, 125]];

    [self assertTrue:[cell completedString:@"12"] === @"125"];
}

// MARK: - Data source

- (void)testTheItemsComeFromTheDataSource
{
    [self useDataSourceOfClass:_CPComboBoxCellTestDataSource];

    [self assert:3 equals:[cell numberOfItems]];
    [self assert:@"Two" equals:[cell _stringOfItemAtIndex:1]];
    [self assert:[] equals:warnings];
}

- (void)testUsingADataSourceEmptiesTheInternalList
{
    [self useDataSourceOfClass:_CPComboBoxCellTestDataSource];
    [cell setUsesDataSource:NO];

    [self assert:0 equals:[cell numberOfItems]];
}

- (void)testACellWithoutItsDataSourceHasNoItems
{
    [cell setUsesDataSource:YES];

    [self assert:0 equals:[cell numberOfItems]];
    [self assertNull:[cell completedString:@"T"]];
}

/*
    The source does not complete texts itself, so the cell goes through its
    items.
*/
- (void)testTheItemsOfADataSourceCompleteAText
{
    [self useDataSourceOfClass:_CPComboBoxCellTestDataSource];

    [self assert:@"Two" equals:[cell completedString:@"T"]];
    [self assertNull:[cell completedString:@"X"]];
}

- (void)testADataSourceCompletesATextItself
{
    [self useDataSourceOfClass:_CPComboBoxCellTestCompletingDataSource];

    [self assert:@"Twenty" equals:[cell completedString:@"T"]];
}

- (void)testADataSourceIsSetWithAWarningWhileTheCellDoesNotUseOne
{
    var dataSource = [_CPComboBoxCellTestDataSource new];

    [cell setDataSource:dataSource];
    [self assert:1 equals:warnings.length];

    [cell setUsesDataSource:YES];
    [self assert:dataSource same:[cell dataSource]];
    [self assert:3 equals:[cell numberOfItems]];
    [self assert:1 equals:warnings.length];
}

- (void)testADataSourceWithoutTheRequiredMethodsIsSetWithAWarning
{
    var dataSource = [CPObject new];

    [cell setUsesDataSource:YES];
    [cell setDataSource:dataSource];

    [self assert:1 equals:warnings.length];
    [self assert:dataSource same:[cell dataSource]];
    [self assert:0 equals:[cell numberOfItems]];
}

- (void)testTheDataSourceIsTakenAway
{
    [self useDataSourceOfClass:_CPComboBoxCellTestDataSource];
    [cell setDataSource:nil];

    [self assertNull:[cell dataSource]];
    [self assert:[] equals:warnings];
}

- (void)testTheMethodsOfTheInternalListWarnWhileADataSourceIsUsed
{
    [self useDataSourceOfClass:_CPComboBoxCellTestDataSource];
    [cell selectItemAtIndex:1];

    [cell objectValues];
    [cell addItemWithObjectValue:@"New"];
    [cell addItemsWithObjectValues:[@"New"]];
    [cell insertItemWithObjectValue:@"New" atIndex:0];
    [cell itemObjectValueAtIndex:0];
    [cell indexOfItemWithObjectValue:@"New"];
    [cell removeItemAtIndex:0];
    [cell removeItemWithObjectValue:@"New"];
    [cell removeAllItems];
    [self assertNull:[cell objectValueOfSelectedItem]];

    [self assert:10 equals:warnings.length message:warnings.join("\n")];
}

- (void)testTheSelectionFollowsAText
{
    [cell _selectItemWithString:@"Beta"];
    [self assert:1 equals:[cell indexOfSelectedItem]];

    [cell _selectItemWithString:@"Bet"];
    [self assert:-1 equals:[cell indexOfSelectedItem]];
}

- (void)testTheDataSourceFindsTheItemOfAText
{
    [self useDataSourceOfClass:_CPComboBoxCellTestCompletingDataSource];

    [cell _selectItemWithString:@"Three"];
    [self assert:2 equals:[cell indexOfSelectedItem]];

    [cell _selectItemWithString:@"Unknown"];
    [self assert:-1 equals:[cell indexOfSelectedItem]];
}

/*
    Without -comboBoxCell:indexOfItemWithStringValue: the selection is not
    synchronized with the text.
*/
- (void)testADataSourceThatFindsNoItemsLeavesTheSelectionAlone
{
    [self useDataSourceOfClass:_CPComboBoxCellTestDataSource];
    [cell selectItemAtIndex:1];

    [cell _selectItemWithString:@"Three"];

    [self assert:1 equals:[cell indexOfSelectedItem]];
}

- (void)testTheSelectionIsLostWithTheItemsOfADataSource
{
    var dataSource = [self useDataSourceOfClass:_CPComboBoxCellTestDataSource];

    [cell selectItemAtIndex:2];

    [dataSource items].length = 2;
    [cell noteNumberOfItemsChanged];
    [self assert:-1 equals:[cell indexOfSelectedItem]];

    [cell selectItemAtIndex:0];
    [dataSource items].length = 0;
    [cell reloadData];
    [self assert:-1 equals:[cell indexOfSelectedItem]];
}

// MARK: - Copying and coding

- (void)testACopyHasItsOwnItemsAndSelection
{
    [cell setNumberOfVisibleItems:8];
    [cell selectItemAtIndex:1];

    var copy = [cell copy];

    [copy addItemWithObjectValue:@"Delta"];
    [self assert:3 equals:[cell numberOfItems]];
    [self assert:4 equals:[copy numberOfItems]];
    [self assert:8 equals:[copy numberOfVisibleItems]];

    [copy selectItemAtIndex:3];
    [self assert:1 equals:[cell indexOfSelectedItem]];
    [self assert:3 equals:[copy indexOfSelectedItem]];
}

- (CPComboBoxCell)decodedCell
{
    return [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:cell]];
}

- (void)testCodingKeepsTheItemsAndTheSettings
{
    [cell setStringValue:@"Typed"];
    [cell setNumberOfVisibleItems:8];
    [cell setHasVerticalScroller:NO];
    [cell setButtonBordered:NO];
    [cell setCompletes:YES];
    [cell setItemHeight:31.0];
    [cell setIntercellSpacing:CGSizeMake(5.0, 7.0)];

    var decoded = [self decodedCell];

    [self assert:@"Typed" equals:[decoded stringValue]];
    [self assert:[@"Alpha", @"Beta", @"Gamma"] equals:[decoded objectValues]];
    [self assert:8 equals:[decoded numberOfVisibleItems]];
    [self assertFalse:[decoded hasVerticalScroller]];
    [self assertFalse:[decoded isButtonBordered]];
    [self assertTrue:[decoded completes]];
    [self assertFalse:[decoded usesDataSource]];
    [self assert:31.0 equals:[decoded itemHeight]];
    [self assertSize:CGSizeMake(5.0, 7.0) equals:[decoded intercellSpacing]];
}

- (void)testCodingLeavesAnUnsetItemHeightToTheTheme
{
    [self assert:[cell itemHeight] equals:[[self decodedCell] itemHeight]];
}

/*
    The list belongs to the running application: a decoded cell makes its
    own when it needs one.
*/
- (void)testCodingLeavesOutTheListAndItsSelection
{
    [cell selectItemAtIndex:1];

    var decoded = [self decodedCell];

    [self assert:-1 equals:[decoded indexOfSelectedItem]];

    [decoded selectItemAtIndex:2];
    [self assert:@"Gamma" equals:[decoded objectValueOfSelectedItem]];
    [self assert:1 equals:[cell indexOfSelectedItem]];
}

- (void)testCodingKeepsThatADataSourceIsUsed
{
    [cell setUsesDataSource:YES];

    [self assertTrue:[[self decodedCell] usesDataSource]];
}

@end

/*
    A list that opens at the size of five rows, without showing its panel.
*/
@implementation _CPComboBoxCellTestList : _CPPopUpList

- (void)open
{
    [[self scrollView] setFrameSize:CGSizeMake(100.0, 5.0 * CGRectGetHeight([[self tableView] rectOfRow:0]) + 2.0)];
    [self _scrollToOpeningPosition];
}

@end

/*
    A data source with the two methods that a cell needs.
*/
@implementation _CPComboBoxCellTestDataSource : CPObject
{
    CPArray _items @accessors(readonly, property=items);
}

- (id)init
{
    self = [super init];

    if (self)
        _items = [@"One", @"Two", @"Three"];

    return self;
}

- (CPInteger)numberOfItemsInComboBoxCell:(CPComboBoxCell)aCell
{
    return _items.length;
}

- (id)comboBoxCell:(CPComboBoxCell)aCell objectValueForItemAtIndex:(CPInteger)anIndex
{
    return _items[anIndex];
}

@end

/*
    A data source that completes a text and finds the item of a text itself.
*/
@implementation _CPComboBoxCellTestCompletingDataSource : _CPComboBoxCellTestDataSource

- (CPString)comboBoxCell:(CPComboBoxCell)aCell completedString:(CPString)aString
{
    return @"Twenty";
}

- (CPInteger)comboBoxCell:(CPComboBoxCell)aCell indexOfItemWithStringValue:(CPString)aString
{
    return [[self items] indexOfObject:aString];
}

@end
