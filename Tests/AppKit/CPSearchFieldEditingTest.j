/*
 *  CPSearchFieldEditingTest.j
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
    Tests of a search field that is edited with the window's field editor:
    when it sends its action, how a search is cancelled, what the delegate
    is told, the recent searches, and the search menu. The tests need no
    DOM. The field gives its menu to the test instead of showing it, and the
    test ends a pause in the typing by firing the field's timer.
*/

@import <AppKit/AppKit.j>

@class _CPSearchFieldEditingTestCell
@class _CPSearchFieldEditingTestField
@class _CPSearchFieldEditingTestLog
@class _CPSearchFieldEditingTestResponder

@global CPApp
@global CPPlatformActionKeyMask

@implementation CPSearchFieldEditingTest : OJTestCase
{
    CPWindow                        theWindow;
    _CPSearchFieldEditingTestField  searchField;
    CPTextField                     otherField;
    CPText                          editor;

    /* The field's target and delegate, which lists what the field tells it */
    _CPSearchFieldEditingTestLog    log;
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];

    /* Titled, so that it can become the key window. */
    theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 200.0) styleMask:CPTitledWindowMask];
    [theWindow makeKeyWindow];

    searchField = [[_CPSearchFieldEditingTestField alloc] initWithFrame:CGRectMake(10.0, 10.0, 200.0, 24.0)];
    [[theWindow contentView] addSubview:searchField];

    otherField = [[CPTextField alloc] initWithFrame:CGRectMake(10.0, 50.0, 200.0, 29.0)];
    [otherField setEditable:YES];
    [otherField setStringValue:@"Other"];
    [[theWindow contentView] addSubview:otherField];

    log = [_CPSearchFieldEditingTestLog new];
    [searchField setDelegate:log];
    [searchField setTarget:log];
    [searchField setAction:@selector(search:)];

    editor = [theWindow fieldEditor:YES forObject:searchField];
}

/*
    A field that leaves its window sends no more searches.
*/
- (void)tearDown
{
    [searchField removeFromSuperview];
    [editor setDelegate:nil];
}

- (void)startEditing
{
    [theWindow makeFirstResponder:searchField];
}

- (void)replaceTextWith:(CPString)aString
{
    [editor selectAll:nil];
    [editor insertText:aString];
}

- (void)deleteText
{
    [editor selectAll:nil];
    [editor delete:nil];
}

/*
    Ends the pause after which the field sends the text typed so far.
*/
- (void)endPause
{
    [self assertTrue:[self isSearchPending] message:@"a search is pending"];
    [searchField._partialStringTimer fire];
}

- (BOOL)isSearchPending
{
    return !!searchField._partialStringTimer && [searchField._partialStringTimer isValid];
}

/*
    Sends a key press through the application, which offers it as a key
    equivalent before the first responder gets it.
*/
- (void)pressKey:(CPString)aCharacter flags:(unsigned)someFlags
{
    [CPApp sendEvent:[CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:someFlags timestamp:0 windowNumber:[theWindow windowNumber] context:nil characters:aCharacter charactersIgnoringModifiers:aCharacter isARepeat:NO keyCode:0]];
}

- (void)pressKey:(CPString)aCharacter
{
    [self pressKey:aCharacter flags:0];
}

- (CPEvent)mouseEvent:(CPEventType)aType atCentreOf:(CGRect)aRect
{
    var centre = CGPointMake(CGRectGetMidX(aRect), CGRectGetMidY(aRect));

    return [CPEvent mouseEventWithType:aType location:[searchField convertPoint:centre toView:nil] modifierFlags:0 timestamp:0 windowNumber:[theWindow windowNumber] context:nil eventNumber:0 clickCount:1 pressure:0];
}

/*
    Presses the field at the centre of aRect, and releases it there.
*/
- (void)clickAtCentreOf:(CGRect)aRect
{
    [searchField layoutSubviews];
    [searchField mouseDown:[self mouseEvent:CPLeftMouseDown atCentreOf:aRect]];
    [CPApp sendEvent:[self mouseEvent:CPLeftMouseUp atCentreOf:aRect]];
}

- (CPMenu)templateWithRecents
{
    var template = [[CPMenu alloc] initWithTitle:@"Search"];

    [[template addItemWithTitle:@"Recents" action:nil keyEquivalent:@""] setTag:CPSearchFieldRecentsMenuItemTag];
    [[template addItemWithTitle:@"Clear Recents" action:nil keyEquivalent:@""] setTag:CPSearchFieldClearRecentsMenuItemTag];
    [[template addItemWithTitle:@"No Recent Searches" action:nil keyEquivalent:@""] setTag:CPSearchFieldNoRecentsMenuItemTag];

    return template;
}

/*
    Chooses the item with aTitle in the open menu, which closes first, as a
    menu on the screen does.
*/
- (void)chooseItemWithTitle:(CPString)aTitle
{
    var menu = [searchField openedMenu],
        item = [menu itemWithTitle:aTitle];

    [self assertTrue:[item isEnabled] message:aTitle + " can be chosen"];
    [searchField menuDidClose:menu];
    [CPApp sendAction:[item action] to:[item target] from:item];
}

- (void)assertEditingGoesOnWithSelectedString:(CPString)aString
{
    [self assert:editor same:[searchField currentEditor]];
    [self assert:editor same:[theWindow firstResponder]];
    [self assert:aString equals:[editor string]];

    var range = [editor selectedRange];

    [self assertTrue:CPEqualRanges(CPMakeRange(0, aString.length), range) message:@"selected " + CPStringFromRange(range)];
}

// MARK: - Session

- (void)testASearchFieldIsEditedWithTheFieldEditor
{
    [searchField setStringValue:@"text"];
    [self startEditing];

    [self assertEditingGoesOnWithSelectedString:@"text"];
}

/*
    Safari can offer passwords in an <input>, but not in a <textarea>.
*/
- (void)testASearchFieldIsEditedInAnElementWithoutAutoFill
{
    [self startEditing];

    [self assert:@"textarea" equals:[editor _inputElementTagName]];
}

- (void)testTheEditorLiesBetweenTheButtons
{
    [searchField setStringValue:@"text"];
    [self startEditing];

    var frame = [editor frame];

    [self assertTrue:CGRectGetMinX(frame) >= CGRectGetMaxX([searchField searchButtonBounds]) message:@"search button"];
    [self assertTrue:CGRectGetMaxX(frame) <= CGRectGetMinX([searchField cancelButtonBounds]) message:@"cancel button"];
}

/*
    An empty search field gave up its focus here.
*/
- (void)testAnEmptyFieldKeepsTheFocusWhenItsWindowIsNoLongerKey
{
    [self startEditing];
    [theWindow resignKeyWindow];

    [self assertEditingGoesOnWithSelectedString:@""];
}

// MARK: - Sending the action

- (void)testTypingSendsTheActionAfterAPause
{
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self assert:[] equals:[log events]];

    [self endPause];
    [self assert:[@"start", @"search a"] equals:[log events]];
    [self assertFalse:[self isSearchPending]];
}

- (void)testTypingOnStartsThePauseAgain
{
    [self startEditing];
    [self replaceTextWith:@"a"];

    var firstTimer = searchField._partialStringTimer;

    [self replaceTextWith:@"ab"];
    [self assertFalse:[firstTimer isValid]];

    [self endPause];
    [self assert:[@"start", @"search ab"] equals:[log events]];
}

- (void)testTypingSendsTheActionAtOnceIfToldTo
{
    [searchField setSendsSearchStringImmediately:YES];
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self replaceTextWith:@"ab"];

    [self assert:[@"start", @"search a", @"search ab"] equals:[log events]];
    [self assertFalse:[self isSearchPending]];
}

- (void)testOnlyReturnSendsTheWholeSearchString
{
    [searchField setSendsWholeSearchString:YES];
    [searchField setSendsSearchStringImmediately:YES];
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self assert:[] equals:[log events]];
    [self assertFalse:[self isSearchPending]];

    [self pressKey:CPCarriageReturnCharacter];
    [self assert:[@"start", @"search a"] equals:[log events]];
}

- (void)testReturnSendsTheActionOnceAndSelectsTheText
{
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self pressKey:CPCarriageReturnCharacter];

    [self assert:[@"start", @"search a"] equals:[log events]];
    [self assertFalse:[self isSearchPending] message:@"the pause is over"];
    [self assertEditingGoesOnWithSelectedString:@"a"];
}

- (void)testThePendingSearchIsSentAfterTheFocusMoves
{
    [self startEditing];
    [self replaceTextWith:@"a"];
    [theWindow makeFirstResponder:otherField];
    [self assert:[] equals:[log events]];

    [self endPause];
    [self assert:[@"start", @"search a"] equals:[log events]];
}

- (void)testAbortingTheEditingDropsThePendingSearch
{
    [searchField setStringValue:@"text"];
    [self startEditing];
    [self replaceTextWith:@"a"];
    [searchField abortEditing];

    [self assertFalse:[self isSearchPending]];
    [self assert:@"text" equals:[searchField stringValue]];
}

- (void)testSettingTheValueDropsThePendingSearch
{
    [self startEditing];
    [self replaceTextWith:@"a"];
    [searchField setStringValue:@"b"];

    [self assertFalse:[self isSearchPending]];
    [self assert:[] equals:[log events]];
}

- (void)testLeavingTheWindowDropsThePendingSearch
{
    [self startEditing];
    [self replaceTextWith:@"a"];
    [searchField removeFromSuperview];

    [self assertFalse:[self isSearchPending]];
}

/*
    -sendAction:to: returned nothing.
*/
- (void)testSendActionTellsWhetherTheActionWasSent
{
    [self assert:YES equals:[searchField sendAction:@selector(search:) to:log]];
    [self assert:NO equals:[searchField sendAction:@selector(unknownAction:) to:nil]];
}

// MARK: - Cancelling

- (void)testTheCancelButtonShowsWhileThereIsText
{
    var cancelButton = [searchField cancelButton];

    [self startEditing];
    [self assertTrue:[cancelButton isHidden] message:@"empty"];

    [self replaceTextWith:@"a"];
    [self assertFalse:[cancelButton isHidden] message:@"typed"];

    [self deleteText];
    [self assertTrue:[cancelButton isHidden] message:@"deleted"];

    [searchField setStringValue:@"b"];
    [self assertFalse:[cancelButton isHidden] message:@"set"];

    [searchField setStringValue:@""];
    [self assertTrue:[cancelButton isHidden] message:@"set to nothing"];
}

- (void)testTheCancelButtonEmptiesTheTextAndKeepsTheFocus
{
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self endPause];
    [self clickAtCentreOf:[searchField cancelButtonBounds]];

    [self assert:[@"start", @"search a", @"end", @"search "] equals:[log events]];
    [self assertFalse:[self isSearchPending]];
    [self assert:@"" equals:[searchField stringValue]];
    [self assertTrue:[[searchField cancelButton] isHidden]];
    [self assertEditingGoesOnWithSelectedString:@""];
}

- (void)testEscapeEmptiesTheTextAndKeepsTheFocus
{
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self endPause];
    [self pressKey:CPEscapeFunctionKey];

    [self assert:[@"start", @"search a", @"end", @"search "] equals:[log events]];
    [self assert:@"" equals:[searchField stringValue]];
    [self assertEditingGoesOnWithSelectedString:@""];
}

/*
    The browser edits its input element itself after a key press, so the
    field editor ignores the editing commands that belong to one. Escape is
    not among them.
*/
- (void)testEscapeFromTheBrowserEmptiesTheText
{
    var press = [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:0 timestamp:0 windowNumber:[theWindow windowNumber] context:nil characters:CPEscapeFunctionKey charactersIgnoringModifiers:CPEscapeFunctionKey isARepeat:NO keyCode:0];

    [self startEditing];
    [self replaceTextWith:@"a"];

    press._DOMEvent = {};
    editor._isInputFocused = YES;
    [editor keyDown:press];
    editor._isInputFocused = NO;

    [self assert:[@"search "] equals:[log events]];
    [self assertEditingGoesOnWithSelectedString:@""];
}

- (void)testCancellingAlsoSendsAWholeSearchString
{
    [searchField setSendsWholeSearchString:YES];
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self pressKey:CPCarriageReturnCharacter];
    [self pressKey:CPEscapeFunctionKey];

    [self assert:[@"start", @"search a", @"end", @"search "] equals:[log events]];
}

- (void)testAFieldThatIsNotEditedCanBeCancelled
{
    [searchField setStringValue:@"text"];
    [searchField cancelOperation:nil];

    [self assert:@"" equals:[searchField stringValue]];
    [self assert:[@"search "] equals:[log events]];
}

- (void)testAFieldThatCannotBeEditedCannotBeCancelled
{
    [searchField setStringValue:@"text"];
    [searchField setEditable:NO];
    [searchField cancelOperation:nil];

    [self assert:@"text" equals:[searchField stringValue]];
    [self assert:[] equals:[log events]];
}

/*
    Escape in an empty field is for what the field is in, such as a panel or
    a popover, which it closes.
*/
- (void)testEscapeWithoutTextGoesOnToTheNextResponder
{
    var responder = [_CPSearchFieldEditingTestResponder new];

    [searchField setNextResponder:responder];
    [self startEditing];
    [self pressKey:CPEscapeFunctionKey];

    [self assertNull:[searchField currentEditor]];
    [self assert:1 equals:[responder cancelCount]];
    [self assert:[] equals:[log events]];
}

- (void)testTheDelegateGetsEscapeFirst
{
    [log setHandledCommand:@selector(cancelOperation:)];
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self pressKey:CPEscapeFunctionKey];

    [self assert:@"a" equals:[editor string]];
    [self assert:[] equals:[log events]];
}

/*
    The cancel button is hidden while the field is empty, and its place then
    belongs to the text. A press there did nothing.
*/
- (void)testAPressWhereTheCancelButtonIsHiddenStartsEditing
{
    [self clickAtCentreOf:[searchField cancelButtonBounds]];

    [self assert:editor same:[searchField currentEditor]];
    [self assert:[] equals:[log events]];
}

- (void)testTheButtonsOfADisabledFieldDoNothing
{
    [searchField setSearchMenuTemplate:[self templateWithRecents]];
    [searchField setStringValue:@"text"];
    [searchField setEnabled:NO];
    [searchField setNextResponder:nil];

    [self clickAtCentreOf:[searchField searchButtonBounds]];
    [self assertNull:[searchField openedMenu]];

    [self clickAtCentreOf:[searchField cancelButtonBounds]];
    [self assert:@"text" equals:[searchField stringValue]];
    [self assert:[] equals:[log events]];
}

// MARK: - Start and end of searching

- (void)testSearchingEndsWhenTheTextIsDeleted
{
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self endPause];
    [self replaceTextWith:@"b"];
    [self endPause];
    [self deleteText];
    [self endPause];

    [self assert:[@"start", @"search a", @"search b", @"end", @"search "] equals:[log events]];
}

- (void)testSearchingEndsWhenCodeEmptiesTheField
{
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self endPause];
    [searchField setStringValue:@"b"];
    [self assert:[@"start", @"search a"] equals:[log events]];

    [searchField setStringValue:@""];
    [self assert:[@"start", @"search a", @"end"] equals:[log events]];
}

- (void)testSearchingStartsAgainAfterItsEnd
{
    [searchField setSendsSearchStringImmediately:YES];
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self deleteText];
    [self replaceTextWith:@"b"];

    [self assert:[@"start", @"search a", @"end", @"search ", @"start", @"search b"] equals:[log events]];
}

- (void)testASearchForNothingDoesNotStartSearching
{
    [self startEditing];
    [self pressKey:CPCarriageReturnCharacter];

    [self assert:[@"search "] equals:[log events]];
}

// MARK: - Recent searches

- (void)testReturnRecordsTheSearch
{
    [searchField setSearchMenuTemplate:[self templateWithRecents]];
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self endPause];
    [self assert:[] equals:[searchField recentSearches] message:@"the user can still be typing"];

    [self pressKey:CPCarriageReturnCharacter];
    [self assert:[@"a"] equals:[searchField recentSearches]];
}

- (void)testWithoutATemplateNoSearchIsRecorded
{
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self pressKey:CPCarriageReturnCharacter];

    [self assert:[] equals:[searchField recentSearches]];
}

// MARK: - Search button and menu

- (void)testWithoutATemplateTheSearchButtonSendsTheAction
{
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self clickAtCentreOf:[searchField searchButtonBounds]];

    [self assertNull:[searchField openedMenu]];
    [self assert:[@"start", @"search a"] equals:[log events]];
    [self assertEditingGoesOnWithSelectedString:@"a"];
}

- (void)testTheSearchButtonOpensTheMenu
{
    [searchField setSearchMenuTemplate:[self templateWithRecents]];
    [searchField setRecentSearches:[@"one"]];
    [searchField setStringValue:@"text"];
    [self clickAtCentreOf:[searchField searchButtonBounds]];

    [self assert:[@"one", @"Clear Recents"] equals:[[[searchField openedMenu] itemArray] valueForKey:@"title"]];
    [self assert:[] equals:[log events]];

    [searchField menuDidClose:[searchField openedMenu]];
    [self assertEditingGoesOnWithSelectedString:@"text"];
}

- (void)testCommandDownArrowOpensTheMenuWhileTheFieldIsEdited
{
    [searchField setSearchMenuTemplate:[self templateWithRecents]];
    [self pressKey:CPDownArrowFunctionKey flags:CPPlatformActionKeyMask];
    [self assertNull:[searchField openedMenu] message:@"not edited"];

    [self startEditing];
    [self pressKey:CPDownArrowFunctionKey];
    [self assertNull:[searchField openedMenu] message:@"without the Command key"];

    [self pressKey:CPDownArrowFunctionKey flags:CPPlatformActionKeyMask];
    [self assertNotNull:[searchField openedMenu]];
}

- (void)testChoosingARecentSearchSearchesForIt
{
    [searchField setSearchMenuTemplate:[self templateWithRecents]];
    [searchField setRecentSearches:[@"one", @"two"]];
    [self clickAtCentreOf:[searchField searchButtonBounds]];
    [self chooseItemWithTitle:@"one"];

    [self assert:[@"start", @"search one"] equals:[log events]];
    [self assert:@"one" equals:[searchField stringValue]];
    [self assert:[@"two", @"one"] equals:[searchField recentSearches]];
    [self assertFalse:[[searchField cancelButton] isHidden]];
    [self assertEditingGoesOnWithSelectedString:@"one"];
}

- (void)testARecentSearchReplacesTheTypedText
{
    [searchField setSearchMenuTemplate:[self templateWithRecents]];
    [searchField setRecentSearches:[@"one"]];
    [self startEditing];
    [self replaceTextWith:@"a"];
    [self clickAtCentreOf:[searchField searchButtonBounds]];
    [self chooseItemWithTitle:@"one"];

    [self assert:[@"start", @"search one"] equals:[log events]];
    [self assertFalse:[self isSearchPending]];
    [self assertEditingGoesOnWithSelectedString:@"one"];
}

/*
    Clearing the recent searches also emptied the field.
*/
- (void)testClearingTheRecentSearchesKeepsTheText
{
    [searchField setSearchMenuTemplate:[self templateWithRecents]];
    [searchField setRecentSearches:[@"one"]];
    [searchField setStringValue:@"text"];
    [self clickAtCentreOf:[searchField searchButtonBounds]];
    [self chooseItemWithTitle:@"Clear Recents"];

    [self assert:[] equals:[searchField recentSearches]];
    [self assert:@"text" equals:[searchField stringValue]];
    [self assert:[] equals:[log events]];
}

- (void)testASearchButtonWithAnActionOfItsOwnSendsThat
{
    [[searchField searchButton] setTarget:log];
    [[searchField searchButton] setAction:@selector(buttonAction:)];
    [self clickAtCentreOf:[searchField searchButtonBounds]];

    [self assert:[@"button"] equals:[log events]];
}

// MARK: - Bindings

- (void)testTypingFiltersThroughThePredicateBinding
{
    var controller = [[CPArrayController alloc] init];

    [controller setContent:[@{ @"name": @"apple" }, @{ @"name": @"pear" }]];
    [searchField bind:CPPredicateBinding toObject:controller withKeyPath:CPFilterPredicateBinding options:@{ @"CPPredicateFormat": @"name contains $value" }];
    [searchField setSendsSearchStringImmediately:YES];

    [self startEditing];
    [self replaceTextWith:@"pea"];
    [self assert:[@"pear"] equals:[[controller arrangedObjects] valueForKey:@"name"]];
    [self assert:@"pea" equals:[editor string]];

    [self pressKey:CPEscapeFunctionKey];
    [self assert:[@"apple", @"pear"] equals:[[controller arrangedObjects] valueForKey:@"name"]];

    [searchField unbind:CPPredicateBinding];
}

@end

/*
    A search field that keeps its menu for the test instead of showing it.
    Its cell gives the buttons a size, which a theme's images would give.
*/
@implementation _CPSearchFieldEditingTestField : CPSearchField
{
    CPMenu  _openedMenu @accessors(readonly, getter=openedMenu);
}

+ (Class)cellClass
{
    return [_CPSearchFieldEditingTestCell class];
}

- (void)_popUpSearchMenu:(CPMenu)aMenu
{
    _openedMenu = aMenu;
}

@end

@implementation _CPSearchFieldEditingTestCell : CPSearchFieldCell

- (CGRect)searchButtonRectForBounds:(CGRect)aRect
{
    return CGRectMake(2.0, 4.0, 16.0, 16.0);
}

- (CGRect)cancelButtonRectForBounds:(CGRect)aRect
{
    return CGRectMake(CGRectGetWidth(aRect) - 18.0, 4.0, 16.0, 16.0);
}

@end

/*
    The target and the delegate of the search field. It lists the actions,
    each with the field's text, and the messages about searching.
*/
@implementation _CPSearchFieldEditingTestLog : CPObject
{
    CPArray _events         @accessors(readonly, getter=events);
    SEL     _handledCommand @accessors(property=handledCommand);
}

- (id)init
{
    self = [super init];

    if (self)
        _events = [];

    return self;
}

- (void)search:(id)sender
{
    [_events addObject:@"search " + [sender stringValue]];
}

- (void)buttonAction:(id)sender
{
    [_events addObject:@"button"];
}

- (void)searchFieldDidStartSearching:(CPSearchField)sender
{
    [_events addObject:@"start"];
}

- (void)searchFieldDidEndSearching:(CPSearchField)sender
{
    [_events addObject:@"end"];
}

- (BOOL)control:(CPControl)aControl textView:(CPText)aTextView doCommandBySelector:(SEL)aSelector
{
    return !!_handledCommand && aSelector === _handledCommand;
}

@end

/*
    A responder that counts the cancel commands that reach it.
*/
@implementation _CPSearchFieldEditingTestResponder : CPResponder
{
    int _cancelCount @accessors(readonly, getter=cancelCount);
}

- (id)init
{
    self = [super init];

    if (self)
        _cancelCount = 0;

    return self;
}

- (void)cancelOperation:(id)sender
{
    _cancelCount++;
}

@end
