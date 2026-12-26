/*
 *  CPTableViewEditingTest.j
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
    Tests the editing of text cells in a cell-based table view and outline
    view: how an edit starts, how it ends, where the value goes, and which
    messages the table's delegate receives.

    The table has four columns. Name and Comments can be edited. Kind
    cannot. Locked can, but shows a checkbox, which has no text to edit.

    The tests need no DOM.
*/

@import <AppKit/AppKit.j>

@class _CPTableEditingTestDataSource
@class _CPTableEditingTestDelegate
@class _CPTableEditingTestKeyView
@class _CPTableEditingTestNumberFormatter
@class _CPTableEditingTestOutlineDataSource
@class _CPTableEditingTestReadOnlyDataSource
@class _CPTableEditingTestResponderView
@class _CPTableEditingTestTarget
@class _CPTableEditingTestWindowDelegate

@implementation CPTableViewEditingTest : OJTestCase
{
    CPWindow                        theWindow;
    CPTableView                     tableView;
    CPTableColumn                   nameColumn;
    CPTableColumn                   kindColumn;
    CPTableColumn                   commentsColumn;
    CPTableColumn                   lockedColumn;
    _CPTableEditingTestDataSource   dataSource;
    _CPTableEditingTestDelegate     delegate;
    CPArray                         messages;
    CPArray                         observedNotifications;
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];

    messages = [];
    observedNotifications = [];

    /*
        Titled, so that it can become the key window. A press in a window that is not key only
        makes it key, unless the view under the pointer accepts it, and a text cell does not.
    */
    theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 600.0, 400.0) styleMask:CPTitledWindowMask];
    [theWindow makeKeyWindow];

    tableView = [[CPTableView alloc] initWithFrame:CGRectMake(0.0, 0.0, 500.0, 300.0)];

    nameColumn = [self columnWithIdentifier:@"name" isEditable:YES];
    kindColumn = [self columnWithIdentifier:@"kind" isEditable:NO];
    commentsColumn = [self columnWithIdentifier:@"comments" isEditable:YES];
    lockedColumn = [self columnWithIdentifier:@"locked" isEditable:YES];
    [lockedColumn setDataView:[CPCheckBox checkBoxWithTitle:@""]];

    var columns = [nameColumn, kindColumn, commentsColumn, lockedColumn];

    for (var i = 0; i < columns.length; i++)
        [tableView addTableColumn:columns[i]];

    [tableView setAllowsMultipleSelection:YES];
    [[theWindow contentView] addSubview:tableView];

    dataSource = [[_CPTableEditingTestDataSource alloc] initWithMessages:messages];
    delegate = [[_CPTableEditingTestDelegate alloc] initWithMessages:messages];

    [tableView setDataSource:dataSource];
    [tableView setDelegate:delegate];
    [tableView layoutIfNeeded];
    [theWindow makeFirstResponder:tableView];

    [self observeEditingOf:tableView];
}

- (void)tearDown
{
    [[CPNotificationCenter defaultCenter] removeObserver:self];
    [tableView abortEditing];
}

- (CPTableColumn)columnWithIdentifier:(CPString)anIdentifier isEditable:(BOOL)isEditable
{
    var column = [[CPTableColumn alloc] initWithIdentifier:anIdentifier];

    [column setWidth:100.0];
    [column setEditable:isEditable];

    return column;
}

- (void)observeEditingOf:(CPTableView)aTableView
{
    var center = [CPNotificationCenter defaultCenter],
        names = [CPControlTextDidBeginEditingNotification, CPControlTextDidChangeNotification, CPControlTextDidEndEditingNotification];

    for (var i = 0; i < names.length; i++)
        [center addObserver:self selector:@selector(controlTextNotification:) name:names[i] object:aTableView];
}

- (void)controlTextNotification:(CPNotification)aNotification
{
    observedNotifications.push(aNotification);
}

- (CPArray)observedNames
{
    return observedNotifications.map(function(aNotification) { return [aNotification name]; });
}

- (void)selectRow:(CPInteger)aRow
{
    [tableView selectRowIndexes:[CPIndexSet indexSetWithIndex:aRow] byExtendingSelection:NO];
}

/*
    Selects the row, starts an edit, and returns the field editor.
*/
- (CPText)editColumn:(CPInteger)aColumn row:(CPInteger)aRow
{
    [self selectRow:aRow];
    [tableView editColumn:aColumn row:aRow withEvent:nil select:YES];

    return [tableView currentEditor];
}

- (void)type:(CPString)aString inEditor:(CPText)anEditor
{
    [anEditor selectAll:nil];
    [anEditor insertText:aString];
}

- (CPView)viewAtColumn:(CPInteger)aColumn row:(CPInteger)aRow
{
    return [tableView viewAtColumn:aColumn row:aRow makeIfNecessary:NO];
}

- (void)assertNoEdit
{
    [self assertNull:[tableView currentEditor]];
    [self assert:CPNotFound equals:[tableView editedColumn]];
    [self assert:CPNotFound equals:[tableView editedRow]];
}

- (void)assertEditAtColumn:(CPInteger)aColumn row:(CPInteger)aRow
{
    [self assertNotNull:[tableView currentEditor]];
    [self assert:aColumn equals:[tableView editedColumn]];
    [self assert:aRow equals:[tableView editedRow]];
}

// MARK: - Starting

- (void)testTheTableIsTheDelegateOfTheFieldEditor
{
    var editor = [self editColumn:0 row:1];

    [self assertTrue:[editor isFieldEditor]];
    [self assert:tableView same:[editor delegate]];
    [self assert:editor same:[theWindow firstResponder]];
    [self assert:@"Beta" equals:[editor string]];
    [self assertEditAtColumn:0 row:1];
}

- (void)testTheWindowIsAskedForTheFieldEditorOfTheTable
{
    var windowDelegate = [_CPTableEditingTestWindowDelegate new];

    [theWindow setDelegate:windowDelegate];
    [self editColumn:0 row:1];

    [self assert:tableView same:[windowDelegate lastClient]];
}

- (void)testSelectingSelectsTheWholeText
{
    var editor = [self editColumn:0 row:1];

    [self assertTrue:CPEqualRanges(CPMakeRange(0, 4), [editor selectedRange])];
}

- (void)testNotSelectingSelectsNothing
{
    [self selectRow:1];
    [tableView editColumn:0 row:1 withEvent:nil select:NO];

    [self assertEditAtColumn:0 row:1];
    [self assert:0 equals:[[tableView currentEditor] selectedRange].length];
}

/*
    A secure cell has a field editor of its own, which the window finds
    through the cell that the table edits.
*/
- (void)testASecureCellEditsInItsOwnFieldEditor
{
    [commentsColumn setDataView:[[CPSecureTextField alloc] initWithFrame:CGRectMakeZero()]];
    [tableView reloadData];
    [tableView layoutIfNeeded];

    var editor = [self editColumn:2 row:1];

    [self assertFalse:editor === [theWindow fieldEditor:YES forObject:nil]];
    [self assert:tableView same:[editor delegate]];

    [self type:@"Secret" inEditor:editor];
    [theWindow endEditingFor:tableView];

    [self assertNoEdit];
    [self assert:@"Secret" equals:[dataSource valueForColumn:@"comments" row:1]];
}

/*
    Safari offered passwords while a name in a table was edited. A <textarea> gets no such offer.
*/
- (void)testATextCellIsEditedInAnElementWithoutAutoFill
{
    var editor = [self editColumn:0 row:1];

    [self assert:@"textarea" equals:[editor _inputElementTagName]];
}

- (void)testASecureCellIsEditedInAPasswordInput
{
    [commentsColumn setDataView:[[CPSecureTextField alloc] initWithFrame:CGRectMakeZero()]];
    [tableView reloadData];
    [tableView layoutIfNeeded];

    var editor = [self editColumn:2 row:1];

    [self assert:@"input" equals:[editor _inputElementTagName]];
    [self assert:@"password" equals:[editor _inputElementType]];
}

- (void)testATextFieldThatEditsAfterTheTableGetsAnInput
{
    var field = [[CPTextField alloc] initWithFrame:CGRectMake(0.0, 320.0, 100.0, 20.0)];

    [field setEditable:YES];
    [[theWindow contentView] addSubview:field];
    [self editColumn:0 row:1];
    [theWindow makeFirstResponder:field];

    [self assertNoEdit];
    [self assertNotNull:[field currentEditor]];
    [self assert:@"input" equals:[[field currentEditor] _inputElementTagName]];
}

- (void)testEditingAnotherCellEndsTheFirstEdit
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [tableView editColumn:2 row:1 withEvent:nil select:YES];

    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
    [self assertEditAtColumn:2 row:1];
    [self assert:@"Second" equals:[[tableView currentEditor] string]];
}

- (void)testAnEditThatMayNotEndKeepsItsCell
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [delegate setShouldEndEditing:NO];
    [tableView editColumn:2 row:1 withEvent:nil select:YES];

    [self assertEditAtColumn:0 row:1];
    [self assert:@"Edited" equals:[editor string]];
    [self assert:0 equals:[dataSource setCount]];

    [delegate setShouldEndEditing:YES];
}

// MARK: - Return

- (void)testReturnSetsTheValueAndGivesTheTableFirstResponder
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assertNoEdit];
    [self assert:1 equals:[dataSource setCount]];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
    [self assert:@"Edited" equals:[[self viewAtColumn:0 row:1] stringValue]];
    [self assert:tableView same:[theWindow firstResponder]];
    [self assertFalse:[[self viewAtColumn:0 row:1] isEditable]];
}

- (void)testTheCellShowsWhatTheDataSourceMadeOfTheValue
{
    [dataSource setStoresCapitals:YES];

    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assert:@"EDITED" equals:[[self viewAtColumn:0 row:1] stringValue]];
}

/*
    A cell with a target of its own sent its action when Return ended the
    edit, and still does. The value is stored first.
*/
- (void)testReturnSendsTheActionOfTheDataViewOnce
{
    var target = [[_CPTableEditingTestTarget alloc] initWithMessages:messages],
        editor = [self editColumn:0 row:1],
        view = [self viewAtColumn:0 row:1];

    [view setTarget:target];
    [view setAction:@selector(cellAction:)];
    [self type:@"Edited" inEditor:editor];
    [messages removeAllObjects];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assert:@"cellAction:" equals:[messages lastObject]];
    [self assert:1 equals:messages.filter(function(aMessage) { return aMessage === @"cellAction:"; }).length];
    [self assertTrue:[messages containsObject:@"setObjectValue"]];
}

/*
    An application often reloads the table when it stores a value.
*/
- (void)testADataSourceCanReloadTheTableAsItStoresTheValue
{
    [dataSource setReloadsWhenSet:YES];

    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [editor doCommandBySelector:@selector(insertNewline:)];
    [tableView layoutIfNeeded];

    [self assertNoEdit];
    [self assert:1 equals:[dataSource setCount]];
    [self assert:@"Edited" equals:[[self viewAtColumn:0 row:1] stringValue]];
    [self assert:tableView same:[theWindow firstResponder]];
}

// MARK: - Tab

- (void)testTabEditsTheNextTextCellOfTheRow
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [editor doCommandBySelector:@selector(insertTab:)];

    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
    [self assertEditAtColumn:2 row:1];
    [self assert:@"Second" equals:[[tableView currentEditor] string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(0, 6), [[tableView currentEditor] selectedRange])];
}

- (void)testTabSkipsACellTheDelegateRefusesToEdit
{
    [delegate setRefusedColumn:commentsColumn];

    var nextView = [self addKeyViewAfterTable],
        editor = [self editColumn:0 row:1];

    [editor doCommandBySelector:@selector(insertTab:)];

    [self assertNoEdit];
    [self assert:nextView same:[theWindow firstResponder]];
}

- (void)testTabInTheLastTextCellLeavesTheTable
{
    var nextView = [self addKeyViewAfterTable],
        editor = [self editColumn:2 row:1];

    [self type:@"Edited" inEditor:editor];
    [editor doCommandBySelector:@selector(insertTab:)];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"comments" row:1]];
    [self assert:nextView same:[theWindow firstResponder]];
}

- (void)testBacktabEditsThePreviousTextCellOfTheRow
{
    var editor = [self editColumn:2 row:1];

    [editor doCommandBySelector:@selector(insertBacktab:)];

    [self assertEditAtColumn:0 row:1];
}

/*
    The loop runs from the whole table through the cells of the row, so
    going back from the first cell arrives at the whole table.
*/
- (void)testBacktabInTheFirstTextCellGoesToTheTable
{
    var editor = [self editColumn:0 row:1];

    [editor doCommandBySelector:@selector(insertBacktab:)];

    [self assertNoEdit];
    [self assert:tableView same:[theWindow firstResponder]];
}

- (void)testTabInTheTableEditsTheFirstTextCellOfTheSelectedRow
{
    [self selectRow:1];
    [self pressTabWithFlags:0];

    [self assertEditAtColumn:0 row:1];
}

- (void)testTabInATableWithoutASelectedRowLeavesIt
{
    var nextView = [self addKeyViewAfterTable];

    [self pressTabWithFlags:0];

    [self assertNoEdit];
    [self assert:nextView same:[theWindow firstResponder]];
}

- (void)testTabInATableThatCannotBeEditedLeavesIt
{
    var nextView = [self addKeyViewAfterTable];

    [nameColumn setEditable:NO];
    [commentsColumn setEditable:NO];
    [self selectRow:1];
    [self pressTabWithFlags:0];

    [self assertNoEdit];
    [self assert:nextView same:[theWindow firstResponder]];
}

- (void)testBacktabInTheTableLeavesIt
{
    var otherView = [self addKeyViewAfterTable];

    [otherView setNextKeyView:tableView];
    [self selectRow:1];
    [self pressTabWithFlags:CPShiftKeyMask];

    [self assertNoEdit];
    [self assert:otherView same:[theWindow firstResponder]];
}

- (void)testGoingBackIntoTheTableEditsTheLastTextCellOfTheSelectedRow
{
    var nextView = [self addKeyViewAfterTable];

    [self selectRow:1];
    [theWindow makeFirstResponder:nextView];
    [theWindow selectKeyViewPrecedingView:nextView];

    [self assertEditAtColumn:2 row:1];
}

- (void)testGoingForwardIntoTheTableGivesTheWholeTableTheFocus
{
    var otherView = [self addKeyViewAfterTable];

    [otherView setNextKeyView:tableView];
    [self selectRow:1];
    [theWindow makeFirstResponder:otherView];
    [theWindow selectKeyViewFollowingView:otherView];

    [self assertNoEdit];
    [self assert:tableView same:[theWindow firstResponder]];
}

- (CPView)addKeyViewAfterTable
{
    var view = [[_CPTableEditingTestResponderView alloc] initWithFrame:CGRectMake(0.0, 320.0, 50.0, 20.0)];

    [theWindow setAutorecalculatesKeyViewLoop:NO];
    [[theWindow contentView] addSubview:view];
    [tableView setNextKeyView:view];

    return view;
}

/*
    The table asks its delegate which cell Tab can edit. No other key does.
*/
- (void)testOnlyTabAsksTheDelegateWhichCellCanBeEdited
{
    [self selectRow:1];
    [self pressKey:CPDownArrowFunctionKey keyCode:CPDownArrowKeyCode flags:0];

    [self assertTrue:[tableView isRowSelected:2]];
    [self assert:0 equals:[delegate shouldEditCount]];

    [self pressTabWithFlags:0];

    [self assertEditAtColumn:0 row:2];
    [self assertTrue:[delegate shouldEditCount] > 0];
}

- (void)pressTabWithFlags:(unsigned)theFlags
{
    [self pressKey:CPTabCharacter keyCode:CPTabKeyCode flags:theFlags];
}

- (void)pressKey:(CPString)aCharacter keyCode:(int)aKeyCode flags:(unsigned)theFlags
{
    [theWindow sendEvent:[CPEvent keyEventWithType:CPKeyDown
                                          location:CGPointMakeZero()
                                     modifierFlags:theFlags
                                         timestamp:0
                                      windowNumber:[theWindow windowNumber]
                                           context:nil
                                        characters:aCharacter
                       charactersIgnoringModifiers:aCharacter
                                         isARepeat:NO
                                           keyCode:aKeyCode]];
}

// MARK: - Escape

- (void)testEscapeDiscardsTheText
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [editor cancelOperation:nil];

    [self assertNoEdit];
    [self assert:0 equals:[dataSource setCount]];
    [self assert:@"Beta" equals:[[self viewAtColumn:0 row:1] stringValue]];
    [self assert:tableView same:[theWindow firstResponder]];
    [self assertFalse:[[self observedNames] containsObject:CPControlTextDidEndEditingNotification]];
    [self assertFalse:[messages containsObject:@"control:textShouldEndEditing:"]];
}

/*
    Reading the value of the edited cell takes in the text typed so far.
*/
- (void)testEscapeDiscardsATextThatWasReadMeanwhile
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [self assert:@"Edited" equals:[[self viewAtColumn:0 row:1] stringValue]];
    [editor cancelOperation:nil];

    [self assert:@"Beta" equals:[[self viewAtColumn:0 row:1] stringValue]];
}

- (void)testTheDelegateCanTakeEscape
{
    [delegate setHandledCommand:@selector(cancelOperation:)];

    var editor = [self editColumn:0 row:1];

    [editor cancelOperation:nil];

    [self assertEditAtColumn:0 row:1];
}

/*
    A popover or a panel closes on Escape, which reaches it through the
    responder chain.
*/
- (void)testEscapeGoesOnWhenNothingIsEdited
{
    var superview = [[_CPTableEditingTestResponderView alloc] initWithFrame:CGRectMake(0.0, 0.0, 500.0, 300.0)];

    [tableView removeFromSuperview];
    [superview addSubview:tableView];
    [[theWindow contentView] addSubview:superview];
    [tableView cancelOperation:nil];

    [self assert:1 equals:[superview cancelCount]];
}

/*
    The window sends Escape as a key only if no responder performs its
    command. An application can look for the key in a view around the table.
*/
- (void)testEscapeArrivesAsAKeyWhenNothingIsEdited
{
    var superview = [[_CPTableEditingTestKeyView alloc] initWithFrame:CGRectMake(0.0, 0.0, 500.0, 300.0)];

    [tableView removeFromSuperview];
    [superview addSubview:tableView];
    [[theWindow contentView] addSubview:superview];
    [theWindow makeFirstResponder:tableView];
    [self pressKey:CPEscapeFunctionKey keyCode:CPEscapeKeyCode flags:0];

    [self assert:[CPEscapeFunctionKey] equals:[superview characters]];
}

- (void)testAbortEditingWithoutAnEditReturnsNO
{
    [self assertFalse:[tableView abortEditing]];

    [self editColumn:0 row:1];

    [self assertTrue:[tableView abortEditing]];
    [self assertNoEdit];
}

// MARK: - Delegate

- (void)testTheDelegateAndTheObserversFollowTheEdit
{
    var editor = [self editColumn:0 row:1];

    [editor selectAll:nil];
    [messages removeAllObjects];
    [editor insertText:@"Edited"];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assert:[
            @"control:textShouldBeginEditing:",
            @"controlTextDidBeginEditing:",
            @"controlTextDidChange:",
            @"control:textShouldEndEditing:",
            @"control:isValidObject:",
            @"setObjectValue",
            @"controlTextDidEndEditing:"
        ] equals:messages];
    [self assert:[CPControlTextDidBeginEditingNotification, CPControlTextDidChangeNotification, CPControlTextDidEndEditingNotification]
          equals:[self observedNames]];
    [self assert:tableView same:[delegate lastControl]];

    var userInfo = [[observedNotifications lastObject] userInfo];

    [self assert:CPReturnTextMovement equals:[userInfo objectForKey:@"CPTextMovement"]];
    [self assert:editor same:[userInfo objectForKey:@"CPFieldEditor"]];
}

- (void)testTheTableStillHasItsEditorWhenTheEndIsPosted
{
    var editor = [self editColumn:0 row:1];

    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assert:editor same:[delegate editorAtEnd]];
    [self assert:1 equals:[delegate rowAtEnd]];
}

- (void)testTheDelegateCanKeepTheTextFromChanging
{
    [delegate setShouldBeginEditing:NO];

    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];

    [self assert:@"Beta" equals:[editor string]];
}

- (void)testTheDelegateCanRefuseToEndTheEdit
{
    [delegate setShouldEndEditing:NO];

    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assertEditAtColumn:0 row:1];
    [self assert:0 equals:[dataSource setCount]];

    [delegate setShouldEndEditing:YES];
}

- (void)testTheDelegateCanRefuseAnObject
{
    [delegate setAcceptsObjects:NO];

    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assertEditAtColumn:0 row:1];
    [self assert:@"Edited" equals:[delegate judgedObject]];

    [delegate setAcceptsObjects:YES];
}

/*
    An application moves on to another cell when it hears of the end, for
    example to the row below.
*/
- (void)testTheDelegateCanEditAnotherCellWhenItHearsOfTheEnd
{
    [delegate setEditsNextRowAtEnd:YES];

    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
    [self assert:1 equals:[dataSource setCount]];
    [self assertEditAtColumn:0 row:2];
    [self assert:@"Gamma" equals:[[tableView currentEditor] string]];
    [self assert:tableView same:[[tableView currentEditor] delegate]];
}

// MARK: - Formatter

- (void)useNumberFormatterInCommentsColumn
{
    var dataView = [[CPTextField alloc] initWithFrame:CGRectMakeZero()];

    [dataView setFormatter:[_CPTableEditingTestNumberFormatter new]];
    [commentsColumn setDataView:dataView];
    [dataSource setValue:12 forColumn:@"comments" row:1];
    [tableView reloadData];
    [tableView layoutIfNeeded];
}

- (void)testTheDataSourceReceivesTheObjectOfTheFormatter
{
    [self useNumberFormatterInCommentsColumn];

    var editor = [self editColumn:2 row:1];

    [self type:@"42" inEditor:editor];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assertTrue:42 === [dataSource valueForColumn:@"comments" row:1]];
}

- (void)testATextTheFormatterRejectsKeepsTheEdit
{
    [self useNumberFormatterInCommentsColumn];

    var editor = [self editColumn:2 row:1];

    [self type:@"4 2" inEditor:editor];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assertEditAtColumn:2 row:1];
    [self assert:@"4 2" equals:[delegate rejectedString]];
    [self assert:tableView same:[delegate lastControl]];
    [self assert:0 equals:[dataSource setCount]];
}

/*
    No object stands for such a text, so the data source receives the text.
*/
- (void)testTheDelegateCanAcceptATextTheFormatterRejects
{
    [self useNumberFormatterInCommentsColumn];
    [delegate setAcceptsRejectedStrings:YES];

    var editor = [self editColumn:2 row:1];

    [self type:@"4 2" inEditor:editor];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assertNoEdit];
    [self assert:@"4 2" equals:[dataSource valueForColumn:@"comments" row:1]];
}

- (void)testTheFormatterKeepsCharactersOutAsTheyAreTyped
{
    [self useNumberFormatterInCommentsColumn];

    var editor = [self editColumn:2 row:1];

    [self type:@"x" inEditor:editor];

    [self assert:@"12" equals:[editor string]];
    [self assert:@"x" equals:[delegate refusedPartialString]];
}

// MARK: - Clicks

- (CPEvent)mouseEvent:(CPEventType)aType column:(CPInteger)aColumn row:(CPInteger)aRow flags:(unsigned)theFlags clicks:(int)aClickCount
{
    var rect = CGRectIntersection([tableView rectOfColumn:aColumn], [tableView rectOfRow:aRow]);

    return [CPEvent mouseEventWithType:aType
                              location:[tableView convertPoint:CGPointMake(CGRectGetMidX(rect), CGRectGetMidY(rect)) toView:nil]
                         modifierFlags:theFlags
                             timestamp:0
                          windowNumber:[theWindow windowNumber]
                               context:nil
                           eventNumber:0
                            clickCount:aClickCount
                              pressure:0];
}

- (void)clickColumn:(CPInteger)aColumn row:(CPInteger)aRow flags:(unsigned)theFlags clicks:(int)aClickCount
{
    [self assertTrue:[theWindow isKeyWindow] message:@"a press on a text cell reaches the table only in the key window"];

    [CPApp sendEvent:[self mouseEvent:CPLeftMouseDown column:aColumn row:aRow flags:theFlags clicks:aClickCount]];
    [CPApp sendEvent:[self mouseEvent:CPLeftMouseUp column:aColumn row:aRow flags:theFlags clicks:aClickCount]];
}

- (void)clickColumn:(CPInteger)aColumn row:(CPInteger)aRow
{
    [self clickColumn:aColumn row:aRow flags:0 clicks:1];
}

/*
    An edit that a click asks for starts when the time for a double-click
    has passed. The tests do not wait: they send the message that the table
    sends itself then.
*/
- (void)letTheDoubleClickIntervalPass
{
    [tableView _editClickedCell];
}

- (void)testAClickThatSelectsTheRowDoesNotEdit
{
    [self clickColumn:0 row:1];
    [self letTheDoubleClickIntervalPass];

    [self assertTrue:[tableView isRowSelected:1]];
    [self assertNoEdit];
}

- (void)testAClickOnTheTextOfTheSelectedRowEdits
{
    [self clickColumn:0 row:1];
    [self clickColumn:0 row:1];

    [self assertNoEdit];

    [self letTheDoubleClickIntervalPass];

    [self assertEditAtColumn:0 row:1];
    [self assert:[[tableView currentEditor] string].length equals:[[tableView currentEditor] selectedRange].length];
}

- (void)testAClickInAColumnThatIsNotEditableDoesNotEdit
{
    [self clickColumn:1 row:1];
    [self clickColumn:1 row:1];
    [self letTheDoubleClickIntervalPass];

    [self assertTrue:[tableView isRowSelected:1]];
    [self assertNoEdit];
}

- (void)testAClickWithSeveralSelectedRowsDoesNotEdit
{
    [tableView selectRowIndexes:[CPIndexSet indexSetWithIndexesInRange:CPMakeRange(1, 2)] byExtendingSelection:NO];
    [self clickColumn:0 row:1];
    [self letTheDoubleClickIntervalPass];

    [self assert:1 equals:[tableView numberOfSelectedRows]];
    [self assertNoEdit];
}

- (void)testAClickWithAModifierKeyDoesNotEdit
{
    [self clickColumn:0 row:1];
    [self clickColumn:0 row:1 flags:CPShiftKeyMask clicks:1];
    [self letTheDoubleClickIntervalPass];

    [self assertTrue:[tableView isRowSelected:1]];
    [self assertNoEdit];
}

- (void)testAnotherSelectionKeepsAClickFromEditing
{
    [self clickColumn:0 row:1];
    [self clickColumn:0 row:1];
    [self selectRow:2];
    [self letTheDoubleClickIntervalPass];

    [self assertNoEdit];
}

- (void)testAClickDoesNotEditOnceTheTableHasLostTheFocus
{
    var otherView = [self addKeyViewAfterTable];

    [self clickColumn:0 row:1];
    [self clickColumn:0 row:1];
    [theWindow makeFirstResponder:otherView];
    [self letTheDoubleClickIntervalPass];

    [self assertNoEdit];
}

- (void)testADoubleClickEditsWithoutADoubleAction
{
    [self clickColumn:0 row:1];
    [self clickColumn:0 row:1 flags:0 clicks:2];

    [self assertEditAtColumn:0 row:1];
}

/*
    As in the Finder, where a double-click opens an item and a click on the
    name of the selected item renames it.
*/
- (void)testADoubleClickSendsTheDoubleActionInsteadOfEditing
{
    var target = [[_CPTableEditingTestTarget alloc] initWithMessages:messages];

    [tableView setTarget:target];
    [tableView setDoubleAction:@selector(doubleAction:)];
    [self selectRow:1];
    [self clickColumn:0 row:1];
    [self clickColumn:0 row:1 flags:0 clicks:2];
    [self letTheDoubleClickIntervalPass];

    [self assertTrue:[messages containsObject:@"doubleAction:"]];
    [self assertNoEdit];
}

- (void)testAPressElsewhereIsIgnoredWhileTheEditMayNotEnd
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [delegate setShouldEndEditing:NO];
    [messages removeAllObjects];
    [self clickColumn:0 row:2];

    [self assert:[@"control:textShouldEndEditing:"] equals:messages];
    [self assertEditAtColumn:0 row:1];
    [self assert:@"Edited" equals:[editor string]];
    [self assertTrue:[tableView isRowSelected:1]];

    [delegate setShouldEndEditing:YES];
}

- (void)testAPressInAnotherRowEndsTheEdit
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [self clickColumn:0 row:2];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
    [self assertTrue:[tableView isRowSelected:2]];
}

/*
    A refused press on a checkbox goes to the table instead. The window then
    changes its first responder, and the table takes the press. Each of them
    asks whether the edit may end.
*/
- (void)testTheDelegateIsAskedOnceAboutAPress
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [delegate setShouldEndEditing:NO];
    [messages removeAllObjects];
    [self clickColumn:3 row:2];

    [self assert:[@"control:textShouldEndEditing:"] equals:messages];

    [self clickColumn:3 row:2];

    [self assert:2 equals:messages.length message:@"another press asks again"];

    [delegate setShouldEndEditing:YES];
}

/*
    A checkbox takes a press itself, so the press does not reach the table.
*/
- (void)testAPressOnACheckBoxEndsTheEditFirst
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [self clickColumn:3 row:2];

    [self assertNoEdit];
    [self assert:2 equals:[dataSource setCount]];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
    [self assertTrue:!![dataSource valueForColumn:@"locked" row:2]];
}

- (void)testAPressOnACheckBoxIsIgnoredWhileTheEditMayNotEnd
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [delegate setShouldEndEditing:NO];
    [self clickColumn:3 row:2];

    [self assertEditAtColumn:0 row:1];
    [self assert:0 equals:[dataSource setCount]];
    [self assertFalse:!![dataSource valueForColumn:@"locked" row:2]];

    [delegate setShouldEndEditing:YES];
}

- (void)testAClickOnAHeaderAppliesTheValueBeforeTheTableSorts
{
    [nameColumn setSortDescriptorPrototype:[CPSortDescriptor sortDescriptorWithKey:@"name" ascending:YES]];

    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [tableView _didClickTableColumn:0 modifierFlags:0];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
    [self assert:1 equals:[[tableView sortDescriptors] count]];
}

- (void)testAClickOnAHeaderIsIgnoredWhileTheEditMayNotEnd
{
    [nameColumn setSortDescriptorPrototype:[CPSortDescriptor sortDescriptorWithKey:@"name" ascending:YES]];

    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [delegate setShouldEndEditing:NO];
    [tableView _didClickTableColumn:0 modifierFlags:0];

    [self assertEditAtColumn:0 row:1];
    [self assert:0 equals:[[tableView sortDescriptors] count]];

    [delegate setShouldEndEditing:YES];
}

- (void)testDisablingTheTableAppliesTheValue
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [tableView setEnabled:NO];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
}

// MARK: - Columns

- (void)testAnEditMovesWithItsColumn
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [tableView moveColumn:0 toColumn:2];
    [tableView layoutIfNeeded];

    [self assertEditAtColumn:2 row:1];
    [self assert:@"Edited" equals:[editor string]];

    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
    [self assert:@"Second" equals:[dataSource valueForColumn:@"comments" row:1]];
}

- (void)testRemovingTheEditedColumnAppliesTheValue
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [tableView removeTableColumn:nameColumn];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
}

- (void)testHidingTheEditedColumnAppliesTheValue
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [nameColumn setHidden:YES];
    [tableView layoutIfNeeded];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
}

// MARK: - Selection

- (void)testSelectingAnotherRowAppliesTheValue
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [self selectRow:2];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
    [self assertTrue:[tableView isRowSelected:2]];
}

- (void)testDeselectingEveryRowAppliesTheValue
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [tableView deselectAll:nil];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
}

- (void)testSelectingSeveralRowsAppliesTheValue
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [tableView selectRowIndexes:[CPIndexSet indexSetWithIndex:2] byExtendingSelection:YES];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
    [self assert:2 equals:[tableView numberOfSelectedRows]];
}

- (void)testSelectingAColumnAppliesTheValue
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [tableView selectColumnIndexes:[CPIndexSet indexSetWithIndex:1] byExtendingSelection:NO];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
}

- (void)testSelectingAnotherRowDiscardsAValueThatIsNotValid
{
    [self useNumberFormatterInCommentsColumn];

    var editor = [self editColumn:2 row:1];

    [self type:@"4 2" inEditor:editor];
    [self selectRow:2];

    [self assertNoEdit];
    [self assert:0 equals:[dataSource setCount]];
    [self assertTrue:[tableView isRowSelected:2]];
}

// MARK: - Reloading

- (void)testReloadingTheTableDiscardsTheText
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [tableView reloadData];
    [tableView layoutIfNeeded];

    [self assertNoEdit];
    [self assert:0 equals:[dataSource setCount]];
    [self assert:@"Beta" equals:[[self viewAtColumn:0 row:1] stringValue]];
    [self assertFalse:[[self observedNames] containsObject:CPControlTextDidEndEditingNotification]];
}

- (void)testEndingTheEditBeforeAReloadKeepsTheText
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [theWindow endEditingFor:tableView];
    [tableView reloadData];
    [tableView layoutIfNeeded];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[[self viewAtColumn:0 row:1] stringValue]];
}

- (void)testReloadingAnotherRowLeavesTheEditAlone
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [dataSource setValue:@"Changed" forColumn:@"name" row:2];
    [tableView reloadDataForRowIndexes:[CPIndexSet indexSetWithIndex:2] columnIndexes:[CPIndexSet indexSetWithIndex:0]];
    [tableView layoutIfNeeded];

    [self assertEditAtColumn:0 row:1];
    [self assert:editor same:[theWindow firstResponder]];
    [self assert:@"Edited" equals:[editor string]];
    [self assert:@"Changed" equals:[[self viewAtColumn:0 row:2] stringValue]];
}

- (void)testReloadingTheEditedCellDiscardsTheText
{
    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [tableView reloadDataForRowIndexes:[CPIndexSet indexSetWithIndex:1] columnIndexes:[CPIndexSet indexSetWithIndex:0]];
    [tableView layoutIfNeeded];

    [self assertNoEdit];
    [self assert:0 equals:[dataSource setCount]];
    [self assert:@"Beta" equals:[[self viewAtColumn:0 row:1] stringValue]];
}

- (void)testARowThatIsGoneReceivesNoValue
{
    var editor = [self editColumn:0 row:3];

    [self type:@"Edited" inEditor:editor];
    [dataSource removeLastRow];
    [tableView noteNumberOfRowsChanged];
    [tableView layoutIfNeeded];

    [self assertNoEdit];
    [self assert:0 equals:[dataSource setCount]];
}

/*
    A cell has a view only while its row is on screen, so an edit cannot go
    on once the row has scrolled away. The value is kept.
*/
- (void)testScrollingTheRowAwayAppliesTheValue
{
    var scrollView = [[CPScrollView alloc] initWithFrame:CGRectMake(0.0, 0.0, 500.0, 100.0)];

    [dataSource setNumberOfRows:200];
    [tableView removeFromSuperview];
    [scrollView setDocumentView:tableView];
    [[theWindow contentView] addSubview:scrollView];
    [tableView reloadData];
    [tableView layoutIfNeeded];
    [theWindow makeFirstResponder:tableView];

    var editor = [self editColumn:0 row:1];

    [self assertEditAtColumn:0 row:1];
    [self type:@"Edited" inEditor:editor];
    [tableView scrollRowToVisible:150];
    [tableView layoutIfNeeded];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
}

// MARK: - Bound columns

/*
    Returns an array controller with the rows of the data source, and gives
    the table one column, bound to the names, and no data source.
*/
- (CPArrayController)bindTableToArrayControllerAddingColumnFirst:(BOOL)shouldAddFirst
{
    var arrayController = [[CPArrayController alloc] init],
        column = [self columnWithIdentifier:@"boundName" isEditable:YES];

    [arrayController setContent:[dataSource rows]];
    [tableView removeFromSuperview];

    tableView = [[CPTableView alloc] initWithFrame:CGRectMake(0.0, 0.0, 500.0, 300.0)];
    [[theWindow contentView] addSubview:tableView];

    if (shouldAddFirst)
        [tableView addTableColumn:column];

    [column bind:CPValueBinding toObject:arrayController withKeyPath:@"arrangedObjects.name" options:nil];

    if (!shouldAddFirst)
        [tableView addTableColumn:column];

    [tableView reloadData];
    [tableView layoutIfNeeded];
    [theWindow makeFirstResponder:tableView];

    return arrayController;
}

- (void)testADoubleClickEditsABoundColumn
{
    [self bindTableToArrayControllerAddingColumnFirst:YES];
    [self clickColumn:0 row:1];
    [self clickColumn:0 row:1 flags:0 clicks:2];

    [self assertEditAtColumn:0 row:1];
    [self assert:@"Beta" equals:[[tableView currentEditor] string]];

    var editor = [tableView currentEditor];

    [self type:@"Edited" inEditor:editor];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[dataSource valueForColumn:@"name" row:1]];
    [self assert:@"Edited" equals:[[self viewAtColumn:0 row:1] stringValue]];
}

- (void)testAColumnCanBeBoundBeforeItJoinsTheTable
{
    [self bindTableToArrayControllerAddingColumnFirst:NO];

    [self assert:4 equals:[tableView numberOfRows]];

    [self clickColumn:0 row:1];
    [self clickColumn:0 row:1 flags:0 clicks:2];

    [self assertEditAtColumn:0 row:1];
}

- (void)testAChangeOfAnotherRowLeavesTheEditAlone
{
    [self bindTableToArrayControllerAddingColumnFirst:YES];

    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [[dataSource rows][2] setValue:@"Changed" forKey:@"name"];

    [self assertEditAtColumn:0 row:1];
    [self assert:@"Edited" equals:[editor string]];
    [self assert:@"Changed" equals:[[self viewAtColumn:0 row:2] stringValue]];
}

/*
    The bound column gives the table a content binding, which says nothing
    about the other column.
*/
- (void)testAnUnboundColumnBesideABoundOneIsNotEdited
{
    [self bindTableToArrayControllerAddingColumnFirst:YES];
    [tableView addTableColumn:[self columnWithIdentifier:@"unbound" isEditable:YES]];
    [tableView reloadData];
    [tableView layoutIfNeeded];
    [self clickColumn:1 row:1];
    [self clickColumn:1 row:1 flags:0 clicks:2];

    [self assertTrue:[tableView isRowSelected:1]];
    [self assertNoEdit];
}

/*
    No object stands for such a text, so the binding receives the text.
*/
- (void)testABoundColumnStoresATextTheDelegateAccepted
{
    [self bindTableToArrayControllerAddingColumnFirst:YES];

    var dataView = [[CPTextField alloc] initWithFrame:CGRectMakeZero()];

    [dataView setFormatter:[_CPTableEditingTestNumberFormatter new]];
    [[tableView tableColumns][0] setDataView:dataView];
    [tableView setDelegate:delegate];
    [delegate setAcceptsRejectedStrings:YES];
    [dataSource setValue:12 forColumn:@"name" row:1];
    [tableView reloadData];
    [tableView layoutIfNeeded];

    var editor = [self editColumn:0 row:1];

    [self type:@"4 2" inEditor:editor];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assertNoEdit];
    [self assert:@"4 2" equals:[dataSource valueForColumn:@"name" row:1]];
}

- (void)testAColumnThatNothingStoresIsNotEdited
{
    [tableView setDataSource:[[_CPTableEditingTestReadOnlyDataSource alloc] init]];
    [tableView layoutIfNeeded];
    [self clickColumn:0 row:0];
    [self clickColumn:0 row:0 flags:0 clicks:2];

    [self assertTrue:[tableView isRowSelected:0]];
    [self assertNoEdit];
}

// MARK: - Outline view

- (CPOutlineView)outlineView
{
    [tableView removeFromSuperview];

    var outlineView = [[CPOutlineView alloc] initWithFrame:CGRectMake(0.0, 0.0, 500.0, 300.0)],
        column = [self columnWithIdentifier:@"name" isEditable:YES];

    [outlineView addTableColumn:column];
    [outlineView setOutlineTableColumn:column];
    [[theWindow contentView] addSubview:outlineView];
    [outlineView setDataSource:[_CPTableEditingTestOutlineDataSource new]];
    [outlineView setDelegate:delegate];
    [outlineView layoutIfNeeded];
    [theWindow makeFirstResponder:outlineView];

    tableView = outlineView;

    return outlineView;
}

- (CPString)nameOfFirstChildOf:(id)anItem
{
    var children = [anItem objectForKey:@"children"];

    return [children[0] objectForKey:@"name"];
}

- (void)testAnOutlineViewStoresTheValueByItem
{
    var outlineView = [self outlineView],
        folder = [outlineView itemAtRow:0];

    [outlineView expandItem:folder];
    [outlineView layoutIfNeeded];

    var editor = [self editColumn:0 row:1];

    [self assert:@"Child" equals:[editor string]];
    [self assert:outlineView same:[editor delegate]];
    [self type:@"Edited" inEditor:editor];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assert:@"Edited" equals:[self nameOfFirstChildOf:folder]];
    [self assert:outlineView same:[delegate lastControl]];
}

- (void)testCollapsingTheParentAppliesTheValue
{
    var outlineView = [self outlineView],
        folder = [outlineView itemAtRow:0];

    [outlineView expandItem:folder];
    [outlineView layoutIfNeeded];

    var editor = [self editColumn:0 row:1];

    [self type:@"Edited" inEditor:editor];
    [outlineView collapseItem:folder];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[self nameOfFirstChildOf:folder]];
}

/*
    Apple documents that an edited cell keeps its field editor when it moves
    because another item is expanded or collapsed.
*/
- (void)testAnEditMovesWithItsItemWhenAnotherItemIsExpanded
{
    var outlineView = [self outlineView],
        folder = [outlineView itemAtRow:0],
        last = [outlineView itemAtRow:1],
        editor = [self editColumn:0 row:1];

    [self assert:@"Last" equals:[editor string]];
    [self type:@"Edited" inEditor:editor];
    [outlineView expandItem:folder];
    [outlineView layoutIfNeeded];

    [self assertEditAtColumn:0 row:2];
    [self assertTrue:[outlineView isRowSelected:2]];
    [self assert:editor same:[outlineView currentEditor]];
    [self assert:editor same:[theWindow firstResponder]];
    [self assert:@"Edited" equals:[editor string]];
    [self assert:@"Child" equals:[[self viewAtColumn:0 row:1] stringValue]];
    [self assert:CGRectGetMinY([outlineView frameOfDataViewAtColumn:0 row:2]) equals:CGRectGetMinY([[self viewAtColumn:0 row:2] frame])];

    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[last objectForKey:@"name"]];
    [self assert:@"Child" equals:[self nameOfFirstChildOf:folder]];
}

- (void)testAnEditMovesWithItsItemWhenAnotherItemIsCollapsed
{
    var outlineView = [self outlineView],
        folder = [outlineView itemAtRow:0];

    [outlineView expandItem:folder];
    [outlineView layoutIfNeeded];

    var last = [outlineView itemAtRow:2],
        editor = [self editColumn:0 row:2];

    [self assert:@"Last" equals:[editor string]];
    [self type:@"Edited" inEditor:editor];
    [outlineView collapseItem:folder];
    [outlineView layoutIfNeeded];

    [self assertEditAtColumn:0 row:1];
    [self assertTrue:[outlineView isRowSelected:1]];
    [self assert:@"Edited" equals:[editor string]];

    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assertNoEdit];
    [self assert:@"Edited" equals:[last objectForKey:@"name"]];
    [self assert:@"Child" equals:[self nameOfFirstChildOf:folder]];
}

@end

/*
    Holds four rows, and stores the values that the table sets.
*/
@implementation _CPTableEditingTestDataSource : CPObject
{
    CPArray _messages;
    CPArray _rows @accessors(readonly, property=rows);
    int     _setCount @accessors(readonly, property=setCount);
    BOOL    _storesCapitals @accessors(setter=setStoresCapitals:);
    BOOL    _reloadsWhenSet @accessors(setter=setReloadsWhenSet:);
}

- (id)initWithMessages:(CPArray)someMessages
{
    self = [super init];

    if (self)
    {
        _messages = someMessages;
        _setCount = 0;
        _rows = [
            [self rowWithName:@"Alpha" comments:@"First"],
            [self rowWithName:@"Beta" comments:@"Second"],
            [self rowWithName:@"Gamma" comments:@"Third"],
            [self rowWithName:@"Delta" comments:@"Fourth"]
        ];
    }

    return self;
}

- (CPMutableDictionary)rowWithName:(CPString)aName comments:(CPString)someComments
{
    return [CPMutableDictionary dictionaryWithObjects:[aName, @"File", someComments, NO] forKeys:[@"name", @"kind", @"comments", @"locked"]];
}

- (void)setNumberOfRows:(int)aNumber
{
    while (_rows.length < aNumber)
        _rows.push([self rowWithName:@"Row " + _rows.length comments:@""]);
}

- (void)removeLastRow
{
    _rows.pop();
}

- (id)valueForColumn:(CPString)anIdentifier row:(CPInteger)aRow
{
    return [_rows[aRow] objectForKey:anIdentifier];
}

- (void)setValue:(id)aValue forColumn:(CPString)anIdentifier row:(CPInteger)aRow
{
    [_rows[aRow] setObject:aValue forKey:anIdentifier];
}

- (int)numberOfRowsInTableView:(CPTableView)aTableView
{
    return _rows.length;
}

- (id)tableView:(CPTableView)aTableView objectValueForTableColumn:(CPTableColumn)aColumn row:(CPInteger)aRow
{
    return [_rows[aRow] objectForKey:[aColumn identifier]];
}

- (void)tableView:(CPTableView)aTableView setObjectValue:(id)aValue forTableColumn:(CPTableColumn)aColumn row:(CPInteger)aRow
{
    _setCount++;
    [_messages addObject:@"setObjectValue"];
    [_rows[aRow] setObject:(_storesCapitals ? aValue.toUpperCase() : aValue) forKey:[aColumn identifier]];

    if (_reloadsWhenSet)
        [aTableView reloadData];
}

@end

/*
    Shows a value but cannot store one.
*/
@implementation _CPTableEditingTestReadOnlyDataSource : CPObject

- (int)numberOfRowsInTableView:(CPTableView)aTableView
{
    return 1;
}

- (id)tableView:(CPTableView)aTableView objectValueForTableColumn:(CPTableColumn)aColumn row:(CPInteger)aRow
{
    return @"Fixed";
}

@end

/*
    A folder with one child, and an item after the folder.
*/
@implementation _CPTableEditingTestOutlineDataSource : CPObject
{
    CPArray _items;
}

- (id)init
{
    self = [super init];

    if (self)
        _items = [
            [self itemWithName:@"Folder" children:[[self itemWithName:@"Child" children:[]]]],
            [self itemWithName:@"Last" children:[]]
        ];

    return self;
}

- (CPMutableDictionary)itemWithName:(CPString)aName children:(CPArray)theChildren
{
    return [CPMutableDictionary dictionaryWithObjects:[aName, theChildren] forKeys:[@"name", @"children"]];
}

- (CPArray)childrenOfItem:(id)anItem
{
    return anItem ? [anItem objectForKey:@"children"] : _items;
}

- (int)outlineView:(CPOutlineView)anOutlineView numberOfChildrenOfItem:(id)anItem
{
    return [self childrenOfItem:anItem].length;
}

- (id)outlineView:(CPOutlineView)anOutlineView child:(CPInteger)anIndex ofItem:(id)anItem
{
    return [self childrenOfItem:anItem][anIndex];
}

- (BOOL)outlineView:(CPOutlineView)anOutlineView isItemExpandable:(id)anItem
{
    return [self childrenOfItem:anItem].length > 0;
}

- (id)outlineView:(CPOutlineView)anOutlineView objectValueForTableColumn:(CPTableColumn)aColumn byItem:(id)anItem
{
    return [anItem objectForKey:@"name"];
}

- (void)outlineView:(CPOutlineView)anOutlineView setObjectValue:(id)aValue forTableColumn:(CPTableColumn)aColumn byItem:(id)anItem
{
    [anItem setObject:aValue forKey:@"name"];
}

@end

/*
    Records the messages it receives and answers as the test asks.
*/
@implementation _CPTableEditingTestDelegate : CPObject
{
    CPArray         _messages;
    BOOL            _shouldBeginEditing @accessors(setter=setShouldBeginEditing:);
    BOOL            _shouldEndEditing @accessors(setter=setShouldEndEditing:);
    BOOL            _acceptsRejectedStrings @accessors(setter=setAcceptsRejectedStrings:);
    BOOL            _acceptsObjects @accessors(setter=setAcceptsObjects:);
    BOOL            _editsNextRowAtEnd @accessors(setter=setEditsNextRowAtEnd:);
    SEL             _handledCommand @accessors(setter=setHandledCommand:);
    CPTableColumn   _refusedColumn @accessors(setter=setRefusedColumn:);
    CPControl       _lastControl @accessors(readonly, property=lastControl);
    CPString        _rejectedString @accessors(readonly, property=rejectedString);
    CPString        _refusedPartialString @accessors(readonly, property=refusedPartialString);
    id              _judgedObject @accessors(readonly, property=judgedObject);
    CPText          _editorAtEnd @accessors(readonly, property=editorAtEnd);
    CPInteger       _rowAtEnd @accessors(readonly, property=rowAtEnd);
    int             _shouldEditCount @accessors(readonly, property=shouldEditCount);
}

- (id)initWithMessages:(CPArray)someMessages
{
    self = [super init];

    if (self)
    {
        _messages = someMessages;
        _shouldBeginEditing = YES;
        _shouldEndEditing = YES;
        _acceptsRejectedStrings = NO;
        _acceptsObjects = YES;
        _shouldEditCount = 0;
    }

    return self;
}

- (BOOL)tableView:(CPTableView)aTableView shouldEditTableColumn:(CPTableColumn)aColumn row:(CPInteger)aRow
{
    _shouldEditCount++;
    return aColumn !== _refusedColumn;
}

- (BOOL)control:(CPControl)aControl textShouldBeginEditing:(CPText)aFieldEditor
{
    _lastControl = aControl;
    [_messages addObject:@"control:textShouldBeginEditing:"];
    return _shouldBeginEditing;
}

- (BOOL)control:(CPControl)aControl textShouldEndEditing:(CPText)aFieldEditor
{
    _lastControl = aControl;
    [_messages addObject:@"control:textShouldEndEditing:"];
    return _shouldEndEditing;
}

- (BOOL)control:(CPControl)aControl didFailToFormatString:(CPString)aString errorDescription:(CPString)anError
{
    _lastControl = aControl;
    _rejectedString = aString;
    return _acceptsRejectedStrings;
}

- (void)control:(CPControl)aControl didFailToValidatePartialString:(CPString)aString errorDescription:(CPString)anError
{
    _lastControl = aControl;
    _refusedPartialString = aString;
}

- (BOOL)control:(CPControl)aControl isValidObject:(id)anObject
{
    _lastControl = aControl;
    _judgedObject = anObject;
    [_messages addObject:@"control:isValidObject:"];
    return _acceptsObjects;
}

- (BOOL)control:(CPControl)aControl textView:(CPText)aFieldEditor doCommandBySelector:(SEL)aSelector
{
    _lastControl = aControl;
    return aSelector === _handledCommand;
}

- (void)controlTextDidBeginEditing:(CPNotification)aNotification
{
    [_messages addObject:@"controlTextDidBeginEditing:"];
}

- (void)controlTextDidChange:(CPNotification)aNotification
{
    [_messages addObject:@"controlTextDidChange:"];
}

- (void)controlTextDidEndEditing:(CPNotification)aNotification
{
    var control = [aNotification object];

    [_messages addObject:@"controlTextDidEndEditing:"];
    _editorAtEnd = [control currentEditor];
    _rowAtEnd = [control editedRow];

    if (_editsNextRowAtEnd)
    {
        _editsNextRowAtEnd = NO;

        var nextRow = _rowAtEnd + 1;

        [control selectRowIndexes:[CPIndexSet indexSetWithIndex:nextRow] byExtendingSelection:NO];
        [control editColumn:0 row:nextRow withEvent:nil select:YES];
    }
}

@end

@implementation _CPTableEditingTestTarget : CPObject
{
    CPArray _messages;
}

- (id)initWithMessages:(CPArray)someMessages
{
    self = [super init];

    if (self)
        _messages = someMessages;

    return self;
}

- (void)cellAction:(id)sender
{
    [_messages addObject:@"cellAction:"];
}

- (void)doubleAction:(id)sender
{
    [_messages addObject:@"doubleAction:"];
}

@end

/*
    Records for which object the window asks it for a field editor, and
    leaves the choice to the window.
*/
@implementation _CPTableEditingTestWindowDelegate : CPObject
{
    id  _lastClient @accessors(readonly, property=lastClient);
}

- (id)windowWillReturnFieldEditor:(CPWindow)aWindow toObject:(id)aClient
{
    _lastClient = aClient;
    return nil;
}

@end

/*
    Reads a whole number. While the text is typed it allows digits and
    spaces, so a text can be typed that is no number.
*/
@implementation _CPTableEditingTestNumberFormatter : CPFormatter

- (CPString)stringForObjectValue:(id)anObject
{
    return anObject === nil || anObject === undefined ? @"" : String(anObject);
}

- (BOOL)getObjectValue:(idRef)anObjectRef forString:(CPString)aString errorDescription:(CPStringRef)anErrorRef
{
    if (!/^[0-9]+$/.test(aString))
        return NO;

    @deref(anObjectRef) = parseInt(aString, 10);
    return YES;
}

- (BOOL)isPartialStringValid:(CPString)aPartialString newEditingString:(CPStringRef)aNewString errorDescription:(CPStringRef)anError
{
    return /^[0-9 ]*$/.test(aPartialString);
}

@end

/*
    A view that accepts first responder status, as a key view, and counts
    the Escape presses that reach it.
*/
@implementation _CPTableEditingTestResponderView : CPView
{
    int _cancelCount @accessors(readonly, property=cancelCount);
}

- (id)initWithFrame:(CGRect)aFrame
{
    self = [super initWithFrame:aFrame];

    if (self)
        _cancelCount = 0;

    return self;
}

- (BOOL)acceptsFirstResponder
{
    return YES;
}

- (void)cancelOperation:(id)sender
{
    _cancelCount++;
}

@end

/*
    Records the keys that its subviews do not take.
*/
@implementation _CPTableEditingTestKeyView : CPView
{
    CPArray _characters @accessors(readonly, property=characters);
}

- (id)initWithFrame:(CGRect)aFrame
{
    self = [super initWithFrame:aFrame];

    if (self)
        _characters = [];

    return self;
}

- (void)keyDown:(CPEvent)anEvent
{
    [_characters addObject:[anEvent charactersIgnoringModifiers]];
}

@end
