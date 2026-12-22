@import <AppKit/AppKit.j>
@import <Foundation/Foundation.j>

@import "CPNotificationCenterHelper.j"

@class _CPComboBoxTestDataSource
@class _CPComboBoxTestDelegate
@class _CPComboBoxTestModel

/*
    Tests of CPComboBox: what it leaves to its cell, what it reports of its
    list, its data source and content bindings, and its archive. The cell on
    its own is tested in CPComboBoxCellTest.j, and editing in
    CPComboBoxEditingTest.j.
*/
@implementation CPComboBoxTest : OJTestCase
{
    CPComboBox  comboBox;
    BOOL        wasClicked;
    CPArray     postedNames;
}

- (void)setUp
{
    // This will init the global var CPApp which are used internally in the AppKit
    [[CPApplication alloc] init];

    comboBox = [[CPComboBox alloc] initWithFrame:CGRectMake(0, 0, 200, 30)];
    postedNames = [];
}

- (void)tearDown
{
    [[CPNotificationCenter defaultCenter] removeObserver:self];
}

- (void)addItems
{
    [comboBox addItemsWithObjectValues:[@"Alpha", @"Beta", @"Gamma"]];
}

- (void)testCanCreate
{
    [self assertTrue:!!comboBox];
}

- (void)testPerformClick
{
    [comboBox setTarget:self];
    [comboBox setAction:@selector(clickMe:)];
    [comboBox performClick:nil];
    [self assertTrue:wasClicked];
}

- (void)clickMe:(id)sender
{
    wasClicked = YES;
}

// MARK: - Cell

- (void)testAComboBoxHasAComboBoxCell
{
    [self assert:CPComboBoxCell equals:[CPComboBox cellClass]];
    [self assertTrue:[[comboBox cell] isKindOfClass:CPComboBoxCell]];
}

- (void)testTheComboBoxIsBezeledAndEditable
{
    [self assertTrue:[comboBox isBezeled]];
    [self assertFalse:[comboBox isBordered]];
    [self assertTrue:[comboBox isEditable]];
}

- (void)testTheSettingsAreThoseOfTheCell
{
    var cell = [comboBox cell];

    [comboBox setHasVerticalScroller:NO];
    [comboBox setIntercellSpacing:CGSizeMake(5.0, 7.0)];
    [comboBox setItemHeight:30.0];
    [comboBox setNumberOfVisibleItems:10];
    [comboBox setCompletes:YES];

    [self assertFalse:[cell hasVerticalScroller]];
    [self assertTrue:CGSizeEqualToSize(CGSizeMake(5.0, 7.0), [cell intercellSpacing])];
    [self assert:30.0 equals:[cell itemHeight]];
    [self assert:10 equals:[cell numberOfVisibleItems]];
    [self assertTrue:[cell completes]];

    [self assertFalse:[comboBox hasVerticalScroller]];
    [self assertTrue:CGSizeEqualToSize(CGSizeMake(5.0, 7.0), [comboBox intercellSpacing])];
    [self assert:30.0 equals:[comboBox itemHeight]];
    [self assert:10 equals:[comboBox numberOfVisibleItems]];
    [self assertTrue:[comboBox completes]];
}

- (void)testTheItemsAreThoseOfTheCell
{
    [self addItems];
    [comboBox addItemWithObjectValue:@"Delta"];
    [comboBox insertItemWithObjectValue:@"First" atIndex:0];
    [comboBox removeItemWithObjectValue:@"Beta"];
    [comboBox removeItemAtIndex:1];

    [self assert:[@"First", @"Gamma", @"Delta"] equals:[[comboBox cell] objectValues]];
    [self assert:[@"First", @"Gamma", @"Delta"] equals:[comboBox objectValues]];
    [self assert:3 equals:[comboBox numberOfItems]];
    [self assert:@"Gamma" equals:[comboBox itemObjectValueAtIndex:1]];
    [self assert:2 equals:[comboBox indexOfItemWithObjectValue:@"Delta"]];

    [comboBox removeAllItems];

    [self assert:0 equals:[[comboBox cell] numberOfItems]];
}

- (void)testTheSelectionIsThatOfTheCell
{
    [self addItems];

    [self assert:-1 equals:[comboBox indexOfSelectedItem]];
    [self assertNull:[comboBox objectValueOfSelectedItem]];

    [comboBox selectItemAtIndex:2];

    [self assert:2 equals:[[comboBox cell] indexOfSelectedItem]];
    [self assert:2 equals:[comboBox indexOfSelectedItem]];
    [self assert:@"Gamma" equals:[comboBox objectValueOfSelectedItem]];
    [self assert:@"" equals:[comboBox stringValue] message:@"the selection does not change the text"];

    [comboBox selectItemWithObjectValue:@"Beta"];
    [self assert:1 equals:[comboBox indexOfSelectedItem]];

    [comboBox deselectItemAtIndex:1];
    [self assert:-1 equals:[comboBox indexOfSelectedItem]];
}

- (void)testTheValueDoesNotChangeTheSelection
{
    [self addItems];
    [comboBox selectItemAtIndex:2];
    [comboBox setStringValue:@"Beta"];

    [self assert:2 equals:[comboBox indexOfSelectedItem]];
}

/*
    The theme gives the button its look by a state of the control.
*/
- (void)testTheThemeStateOfTheButtonFollowsTheCell
{
    [self assertTrue:[comboBox isButtonBordered]];
    [self assertTrue:[comboBox hasThemeState:CPComboBoxStateButtonBordered]];

    [comboBox setButtonBordered:NO];
    [self assertFalse:[[comboBox cell] isButtonBordered]];
    [self assertFalse:[comboBox isButtonBordered]];
    [self assertFalse:[comboBox hasThemeState:CPComboBoxStateButtonBordered]];

    [[comboBox cell] setButtonBordered:YES];
    [self assertTrue:[comboBox isButtonBordered]];
    [self assertTrue:[comboBox hasThemeState:CPComboBoxStateButtonBordered]];

    var cell = [[CPComboBoxCell alloc] initTextCell:@""];

    [cell setButtonBordered:NO];
    [comboBox setCell:cell];
    [self assertFalse:[comboBox hasThemeState:CPComboBoxStateButtonBordered]];
}

// MARK: - Notices of the list

- (void)comboBoxNotification:(CPNotification)aNotification
{
    [postedNames addObject:[aNotification name]];
}

- (void)observeComboBox
{
    var center = [CPNotificationCenter defaultCenter],
        names = [CPComboBoxSelectionIsChangingNotification, CPComboBoxSelectionDidChangeNotification, CPComboBoxWillPopUpNotification, CPComboBoxWillDismissNotification];

    for (var i = 0; i < names.length; i++)
        [center addObserver:self selector:@selector(comboBoxNotification:) name:names[i] object:comboBox];
}

- (void)testASelectionInCodeIsReportedOnce
{
    var delegate = [_CPComboBoxTestDelegate new];

    [self addItems];
    [comboBox setDelegate:delegate];
    [self observeComboBox];

    [comboBox selectItemAtIndex:2];
    [self assert:[CPComboBoxSelectionDidChangeNotification] equals:postedNames];
    [self assert:[CPComboBoxSelectionDidChangeNotification] equals:[delegate names]];
    [self assert:comboBox same:[delegate lastObject]];

    [comboBox selectItemAtIndex:2];
    [self assert:1 equals:postedNames.length message:@"the selection did not change"];

    [comboBox deselectItemAtIndex:2];
    [self assert:2 equals:postedNames.length];
}

/*
    The list tells the cell, and the cell tells the combo box, so there is
    nothing to observe while the combo box is in a window, or to forget when
    it leaves one.
*/
- (void)testTheComboBoxObservesNothing
{
    var theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 1024.0, 768.0) styleMask:CPWindowNotSizable],
        delegate = [_CPComboBoxTestDelegate new];

    [self addItems];
    [comboBox setDelegate:delegate];
    [comboBox selectItemAtIndex:0];
    [self assert:[] equals:[CPNotificationCenterHelper registeredNotificationsForObserver:comboBox]];
    [self assert:[] equals:[CPNotificationCenterHelper registeredNotificationsForObserver:[comboBox cell]]];

    [[theWindow contentView] addSubview:comboBox];
    [comboBox selectItemAtIndex:1];
    [self assert:[] equals:[CPNotificationCenterHelper registeredNotificationsForObserver:comboBox]];
    [self assert:[] equals:[CPNotificationCenterHelper registeredNotificationsForObserver:[comboBox cell]]];

    [comboBox removeFromSuperview];
    [comboBox selectItemAtIndex:2];
    [self assert:[] equals:[CPNotificationCenterHelper registeredNotificationsForObserver:comboBox]];

    [self assert:3 equals:[delegate names].length message:@"each selection is reported, in a window or not"];
}

// MARK: - Data source

- (void)testTheDataSourceIsAskedForTheComboBox
{
    var dataSource = [_CPComboBoxTestDataSource new];

    [comboBox setUsesDataSource:YES];
    [comboBox setDataSource:dataSource];

    [self assertTrue:[comboBox usesDataSource]];
    [self assert:dataSource same:[comboBox dataSource]];
    [self assert:3 equals:[comboBox numberOfItems]];
    [self assert:@"Two" equals:[[comboBox cell] _stringOfItemAtIndex:1]];
    [self assert:@"Twenty" equals:[[comboBox cell] completedString:@"T"]];

    [[comboBox cell] _selectItemWithString:@"Three"];
    [self assert:2 equals:[comboBox indexOfSelectedItem]];

    [self assertTrue:[dataSource wasAskedOnlyFor:comboBox]];
}

- (void)testTheDataSourceReportsNewItems
{
    var dataSource = [_CPComboBoxTestDataSource new];

    [comboBox setUsesDataSource:YES];
    [comboBox setDataSource:dataSource];
    [comboBox selectItemAtIndex:0];

    [[dataSource items] addObject:@"Four"];
    [comboBox noteNumberOfItemsChanged];
    [comboBox selectItemAtIndex:3];
    [self assert:3 equals:[comboBox indexOfSelectedItem]];

    [[dataSource items] addObject:@"Five"];
    [comboBox reloadData];
    [comboBox selectItemAtIndex:4];
    [self assert:4 equals:[comboBox indexOfSelectedItem]];
}

// MARK: - Bindings

- (void)testTheContentValuesBindingSetsTheItems
{
    var model = [_CPComboBoxTestModel new];

    [model setValues:[@"One", @"Two"]];
    [comboBox bind:CPContentValuesBinding toObject:model withKeyPath:@"values" options:nil];
    [self assert:[@"One", @"Two"] equals:[comboBox objectValues]];

    [model setValues:[@"Three"]];
    [self assert:[@"Three"] equals:[comboBox objectValues]];

    [model setValues:nil];
    [self assert:[] equals:[comboBox objectValues]];

    [comboBox unbind:CPContentValuesBinding];
}

- (void)testTheContentBindingSetsTheDescriptionsOfTheObjects
{
    var model = [_CPComboBoxTestModel new];

    [model setValues:[1, 2]];
    [comboBox bind:CPContentBinding toObject:model withKeyPath:@"values" options:nil];

    [self assert:[@"1", @"2"] equals:[comboBox objectValues]];

    [comboBox unbind:CPContentBinding];
}

- (void)testChangingTheItemsLeavesTheBoundArrayAlone
{
    var model = [_CPComboBoxTestModel new],
        values = [@"One", @"Two"];

    [model setValues:values];
    [comboBox bind:CPContentValuesBinding toObject:model withKeyPath:@"values" options:nil];
    [comboBox addItemWithObjectValue:@"Three"];

    [self assert:2 equals:values.length];

    [comboBox unbind:CPContentValuesBinding];
}

// MARK: - Coding

- (id)decodedCopyOf:(id)anObject
{
    return [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:anObject]];
}

- (void)testCodingKeepsTheItemsAndTheSettings
{
    [self addItems];
    [comboBox setStringValue:@"Typed"];
    [comboBox setNumberOfVisibleItems:8];
    [comboBox setButtonBordered:NO];
    [comboBox setCompletes:YES];

    var decoded = [self decodedCopyOf:comboBox];

    [self assertTrue:[[decoded cell] isKindOfClass:CPComboBoxCell]];
    [self assert:@"Typed" equals:[decoded stringValue]];
    [self assert:[@"Alpha", @"Beta", @"Gamma"] equals:[decoded objectValues]];
    [self assert:8 equals:[decoded numberOfVisibleItems]];
    [self assertTrue:[decoded completes]];
    [self assertFalse:[decoded isButtonBordered]];
    [self assertFalse:[decoded hasThemeState:CPComboBoxStateButtonBordered]];
}

/*
    2026-12-22: Problem: a combo box whose text could only be selected could
    be edited once it was decoded. Cause: decoding set the values that a new
    combo box has.
*/
- (void)testCodingKeepsThatTheTextIsNotEditable
{
    [comboBox setEditable:NO];
    [comboBox setSelectable:YES];

    var decoded = [self decodedCopyOf:comboBox];

    [self assertFalse:[decoded isEditable]];
    [self assertTrue:[decoded isSelectable]];
}

/*
    2026-12-22: Problem: the delegate of a decoded combo box was not told of
    its list. Cause: decoding set the delegate without asking which methods
    it has.
*/
- (void)testADecodedDelegateIsToldOfTheList
{
    var delegate = [_CPComboBoxTestDelegate new];

    [self addItems];
    [comboBox setDelegate:delegate];

    var decoded = [self decodedCopyOf:[comboBox, delegate]];

    [self assert:decoded[1] same:[decoded[0] delegate]];

    [decoded[0] selectItemAtIndex:1];
    [self assert:[CPComboBoxSelectionDidChangeNotification] equals:[decoded[1] names]];
}

@end

/*
    Records what the combo box reports of its list. It is archived without
    its records.
*/
@implementation _CPComboBoxTestDelegate : CPObject
{
    CPArray _names @accessors(readonly, property=names);
    id      _lastObject @accessors(readonly, property=lastObject);
}

- (id)init
{
    self = [super init];

    if (self)
        _names = [];

    return self;
}

- (id)initWithCoder:(CPCoder)aCoder
{
    return [self init];
}

- (void)encodeWithCoder:(CPCoder)aCoder
{
}

- (void)record:(CPNotification)aNotification
{
    [_names addObject:[aNotification name]];
    _lastObject = [aNotification object];
}

- (void)comboBoxSelectionIsChanging:(CPNotification)aNotification
{
    [self record:aNotification];
}

- (void)comboBoxSelectionDidChange:(CPNotification)aNotification
{
    [self record:aNotification];
}

- (void)comboBoxWillPopUp:(CPNotification)aNotification
{
    [self record:aNotification];
}

- (void)comboBoxWillDismiss:(CPNotification)aNotification
{
    [self record:aNotification];
}

@end

/*
    A data source of a combo box, which records the combo boxes that ask it.
*/
@implementation _CPComboBoxTestDataSource : CPObject
{
    CPArray _items @accessors(readonly, property=items);
    CPArray _askers;
}

- (id)init
{
    self = [super init];

    if (self)
    {
        _items = [@"One", @"Two", @"Three"];
        _askers = [];
    }

    return self;
}

- (BOOL)wasAskedOnlyFor:(CPComboBox)aComboBox
{
    return _askers.length > 0 && _askers.every(function(anAsker) { return anAsker === aComboBox; });
}

- (int)numberOfItemsInComboBox:(CPComboBox)aComboBox
{
    _askers.push(aComboBox);
    return _items.length;
}

- (id)comboBox:(CPComboBox)aComboBox objectValueForItemAtIndex:(int)anIndex
{
    _askers.push(aComboBox);
    return _items[anIndex];
}

- (CPString)comboBox:(CPComboBox)aComboBox completedString:(CPString)aString
{
    _askers.push(aComboBox);
    return @"Twenty";
}

- (int)comboBox:(CPComboBox)aComboBox indexOfItemWithStringValue:(CPString)aString
{
    _askers.push(aComboBox);
    return [_items indexOfObject:aString];
}

@end

/*
    An object with an array, for the content bindings.
*/
@implementation _CPComboBoxTestModel : CPObject
{
    CPArray _values @accessors(property=values);
}

@end
