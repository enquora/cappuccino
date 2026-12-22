/*
 *  CPSearchFieldCellTest.j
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
    Tests of the search field cell: its settings, the recent searches and
    their autosave name, the menu it makes from its template, copying and
    archiving. The user defaults are kept in memory.
*/

@import <AppKit/AppKit.j>

@class _CPSearchFieldCellTestStore
@class _CPSearchFieldCellTestTarget

@global CPApp

@implementation CPSearchFieldCellTest : OJTestCase
{
    CPSearchFieldCell   cell;
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];

    var defaults = [CPUserDefaults standardUserDefaults];

    [defaults setPersistentStoreClass:_CPSearchFieldCellTestStore forDomain:CPApplicationDomain reloadData:YES];

    /* The defaults last as long as the test run, so each test starts without saved searches. */
    [defaults removeObjectForKey:@"Searches"];
    [defaults removeObjectForKey:@"Other Searches"];

    cell = [[CPSearchFieldCell alloc] initTextCell:@""];
}

- (id)savedSearchesForName:(CPString)aName
{
    return [[CPUserDefaults standardUserDefaults] objectForKey:aName];
}

- (void)saveSearches:(CPArray)someSearches forName:(CPString)aName
{
    [[CPUserDefaults standardUserDefaults] setObject:someSearches forKey:aName];
}

/*
    Returns a template with an item for each special tag.
*/
- (CPMenu)templateWithSpecialItems
{
    var template = [[CPMenu alloc] initWithTitle:@"Search"],
        items = [
            [@"Recent Searches", CPSearchFieldRecentsTitleMenuItemTag],
            [@"Recents", CPSearchFieldRecentsMenuItemTag],
            [@"Clear Recents", CPSearchFieldClearRecentsMenuItemTag],
            [@"No Recent Searches", CPSearchFieldNoRecentsMenuItemTag]
        ];

    for (var i = 0; i < items.length; i++)
        [[template addItemWithTitle:items[i][0] action:nil keyEquivalent:@""] setTag:items[i][1]];

    return template;
}

- (CPArray)titlesOfMenu:(CPMenu)aMenu
{
    return [[aMenu itemArray] valueForKey:@"title"];
}

// MARK: - Settings

- (void)testDefaults
{
    [self assertNull:[cell searchMenuTemplate]];
    [self assertNull:[cell recentsAutosaveName]];
    [self assert:[] equals:[cell recentSearches]];
    [self assert:10 equals:[cell maximumRecents]];
    [self assertFalse:[cell sendsWholeSearchString]];
    [self assertFalse:[cell sendsSearchStringImmediately]];
    [self assertTrue:[cell usesSingleLineMode]];
}

- (void)testTheSendingSettingsAreKept
{
    [cell setSendsWholeSearchString:YES];
    [cell setSendsSearchStringImmediately:YES];

    [self assertTrue:[cell sendsWholeSearchString]];
    [self assertTrue:[cell sendsSearchStringImmediately]];
}

- (void)testTheMaximumNumberOfRecentsStaysInItsRange
{
    [cell setMaximumRecents:0];
    [self assert:0 equals:[cell maximumRecents]];

    [cell setMaximumRecents:254];
    [self assert:254 equals:[cell maximumRecents]];

    [cell setMaximumRecents:255];
    [self assert:254 equals:[cell maximumRecents]];

    [cell setMaximumRecents:-1];
    [self assert:10 equals:[cell maximumRecents]];
}

// MARK: - Recent searches

- (void)testTheRecentSearchesAreCopied
{
    var searches = [@"one", @"two"];

    [cell setRecentSearches:searches];
    [searches addObject:@"three"];
    [self assert:[@"one", @"two"] equals:[cell recentSearches]];

    [[cell recentSearches] addObject:@"three"];
    [self assert:[@"one", @"two"] equals:[cell recentSearches]];
}

- (void)testNilResetsTheRecentSearches
{
    [cell setRecentSearches:[@"one"]];
    [cell setRecentSearches:nil];

    [self assert:[] equals:[cell recentSearches]];
}

- (void)testTheOldestSearchesAreDroppedAtTheMaximum
{
    [cell setMaximumRecents:2];
    [cell setRecentSearches:[@"one", @"two", @"three"]];

    [self assert:[@"two", @"three"] equals:[cell recentSearches]];
}

- (void)testALowerMaximumDropsTheOldestSearches
{
    [cell setRecentSearches:[@"one", @"two", @"three"]];
    [cell setMaximumRecents:2];
    [self assert:[@"two", @"three"] equals:[cell recentSearches]];

    [cell setMaximumRecents:0];
    [self assert:[] equals:[cell recentSearches]];
}

- (void)testANewSearchDropsTheOldest
{
    [cell setSearchMenuTemplate:[self templateWithSpecialItems]];
    [cell setMaximumRecents:2];
    [cell _addRecentSearch:@"one"];
    [cell _addRecentSearch:@"two"];
    [cell _addRecentSearch:@"three"];

    [self assert:[@"two", @"three"] equals:[cell recentSearches]];
}

- (void)testARepeatedSearchBecomesTheNewest
{
    [cell setSearchMenuTemplate:[self templateWithSpecialItems]];
    [cell setRecentSearches:[@"one", @"two", @"three"]];
    [cell _addRecentSearch:@"one"];

    [self assert:[@"two", @"three", @"one"] equals:[cell recentSearches]];
}

- (void)testAnEmptySearchIsNotRecorded
{
    [cell setSearchMenuTemplate:[self templateWithSpecialItems]];
    [cell _addRecentSearch:@""];
    [cell _addRecentSearch:nil];

    [self assert:[] equals:[cell recentSearches]];
}

/*
    Canonical AppKit does not track recent searches without a menu template.
*/
- (void)testSearchesAreNotRecordedWithoutATemplate
{
    [cell _addRecentSearch:@"one"];

    [self assert:[] equals:[cell recentSearches]];
}

// MARK: - Autosave name

- (void)testAnEmptyAutosaveNameIsNoName
{
    [cell setRecentsAutosaveName:@""];
    [self assertNull:[cell recentsAutosaveName]];

    [cell setRecentsAutosaveName:@"Searches"];
    [self assert:@"Searches" equals:[cell recentsAutosaveName]];

    [cell setRecentsAutosaveName:nil];
    [self assertNull:[cell recentsAutosaveName]];
}

- (void)testTheRecentSearchesAreSavedUnderTheName
{
    [cell setRecentsAutosaveName:@"Searches"];
    [cell setRecentSearches:[@"one", @"two"]];

    [self assert:[@"one", @"two"] equals:[self savedSearchesForName:@"Searches"]];
}

- (void)testSearchesWithoutANameAreNotSaved
{
    [cell setRecentSearches:[@"one"]];
    [cell setRecentsAutosaveName:@"Searches"];

    [self assertNull:[self savedSearchesForName:@"Searches"]];
}

- (void)testANameReplacesTheRecentSearchesWithTheSavedOnes
{
    [self saveSearches:[@"saved"] forName:@"Searches"];

    [cell setRecentSearches:[@"one"]];
    [cell setRecentsAutosaveName:@"Searches"];
    [self assert:[@"saved"] equals:[cell recentSearches]];

    [cell setRecentsAutosaveName:@"Other Searches"];
    [self assert:[] equals:[cell recentSearches] message:@"nothing is saved under this name"];
}

- (void)testWithoutTheNameTheSavedSearchesStay
{
    [cell setRecentsAutosaveName:@"Searches"];
    [cell setRecentSearches:[@"one"]];
    [cell setRecentsAutosaveName:nil];
    [cell setRecentSearches:[@"two"]];

    [self assert:[@"one"] equals:[self savedSearchesForName:@"Searches"]];
    [self assert:[@"two"] equals:[cell recentSearches]];
}

- (void)testTheRecentSearchesOutliveTheirName
{
    [cell setRecentsAutosaveName:@"Searches"];
    [cell setRecentSearches:[@"one"]];
    [cell setRecentsAutosaveName:nil];

    [self assert:[@"one"] equals:[cell recentSearches]];
}

/*
    Two fields with one name showed different lists, and each wrote its own
    over the other's.
*/
- (void)testCellsWithOneNameShareTheirSearches
{
    var other = [[CPSearchFieldCell alloc] initTextCell:@""];

    [cell setSearchMenuTemplate:[self templateWithSpecialItems]];
    [other setSearchMenuTemplate:[self templateWithSpecialItems]];
    [cell setRecentsAutosaveName:@"Searches"];
    [other setRecentsAutosaveName:@"Searches"];

    [cell _addRecentSearch:@"one"];
    [other _addRecentSearch:@"two"];

    [self assert:[@"one", @"two"] equals:[cell recentSearches]];
    [self assert:[@"one", @"two"] equals:[other recentSearches]];
    [self assert:[@"one", @"two"] equals:[self savedSearchesForName:@"Searches"]];
}

- (void)testSavedSearchesAreShortenedToTheMaximum
{
    [self saveSearches:[@"one", @"two", @"three"] forName:@"Searches"];

    [cell setMaximumRecents:2];
    [cell setRecentsAutosaveName:@"Searches"];

    [self assert:[@"two", @"three"] equals:[cell recentSearches]];
}

/*
    The name is a key of the application's own user defaults, which can hold
    anything.
*/
- (void)testASavedValueThatIsNoListIsIgnored
{
    [[CPUserDefaults standardUserDefaults] setObject:@"text" forKey:@"Searches"];
    [cell setRecentsAutosaveName:@"Searches"];

    [self assert:[] equals:[cell recentSearches]];
}

// MARK: - Search menu

- (void)testWithoutATemplateThereIsNoMenu
{
    [self assertNull:[cell _makeSearchMenu]];
}

- (void)testTheMenuShowsTheRecentSearchesInPlaceOfTheirItem
{
    [cell setSearchMenuTemplate:[self templateWithSpecialItems]];
    [cell setRecentSearches:[@"one", @"two"]];

    [self assert:[@"Recent Searches", @"one", @"two", @"Clear Recents"] equals:[self titlesOfMenu:[cell _makeSearchMenu]]];
}

- (void)testTheMenuSaysThatThereAreNoRecentSearches
{
    [cell setSearchMenuTemplate:[self templateWithSpecialItems]];

    [self assert:[@"No Recent Searches"] equals:[self titlesOfMenu:[cell _makeSearchMenu]]];
}

/*
    A separator can have the tag of the title, so that it goes with it.
*/
- (void)testASeparatorWithTheTitlesTagGoesWithTheTitle
{
    var template = [self templateWithSpecialItems],
        separator = [CPMenuItem separatorItem];

    [separator setTag:CPSearchFieldRecentsTitleMenuItemTag];
    [template insertItem:separator atIndex:0];
    [cell setSearchMenuTemplate:template];
    [self assertFalse:[[[cell _makeSearchMenu] itemAtIndex:0] isSeparatorItem]];

    [cell setRecentSearches:[@"one"]];
    [self assertTrue:[[[cell _makeSearchMenu] itemAtIndex:0] isSeparatorItem]];
}

- (void)testTheMenuLeavesTheTemplateAlone
{
    var template = [self templateWithSpecialItems];

    [cell setSearchMenuTemplate:template];
    [cell setRecentSearches:[@"one", @"two"]];
    [cell _makeSearchMenu];

    [self assert:template same:[cell searchMenuTemplate]];
    [self assert:4 equals:[template numberOfItems]];
}

/*
    The template's own items need no action for recent searches to be chosen
    and cleared.
*/
- (void)testTheRecentSearchesAndClearRecentsCanBeChosen
{
    [cell setSearchMenuTemplate:[self templateWithSpecialItems]];
    [cell setRecentSearches:[@"one"]];

    var menu = [cell _makeSearchMenu];

    [self assertFalse:[[menu itemWithTitle:@"Recent Searches"] isEnabled] message:@"the title"];
    [self assertTrue:[[menu itemWithTitle:@"one"] isEnabled] message:@"a recent search"];
    [self assertTrue:[[menu itemWithTitle:@"Clear Recents"] isEnabled] message:@"Clear Recents"];
}

- (void)testClearRecentsEmptiesTheList
{
    [cell setSearchMenuTemplate:[self templateWithSpecialItems]];
    [cell setRecentSearches:[@"one"]];

    var item = [[cell _makeSearchMenu] itemWithTitle:@"Clear Recents"];

    [CPApp sendAction:[item action] to:[item target] from:item];

    [self assert:[] equals:[cell recentSearches]];
}

/*
    An item without a target sends its action up the responder chain, so it
    can be chosen if someone there has the method.
*/
- (void)testTheTemplatesOwnItemsAreEnabledAsInAnyMenu
{
    var template = [[CPMenu alloc] initWithTitle:@"Search"],
        target = [_CPSearchFieldCellTestTarget new];

    [[template addItemWithTitle:@"Target" action:@selector(chooseCategory:) keyEquivalent:@""] setTarget:target];
    [[template addItemWithTitle:@"Refused" action:@selector(refuseCategory:) keyEquivalent:@""] setTarget:target];
    [[template addItemWithTitle:@"Unknown" action:@selector(unknownCategory:) keyEquivalent:@""] setTarget:target];
    [template addItemWithTitle:@"Chain" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
    [template addItemWithTitle:@"No One" action:@selector(unknownCategory:) keyEquivalent:@""];
    [template addItemWithTitle:@"Heading" action:nil keyEquivalent:@""];
    [cell setSearchMenuTemplate:template];

    var menu = [cell _makeSearchMenu];

    [self assertTrue:[[menu itemWithTitle:@"Target"] isEnabled] message:@"the target has the method"];
    [self assertFalse:[[menu itemWithTitle:@"Refused"] isEnabled] message:@"the target refuses the item"];
    [self assertFalse:[[menu itemWithTitle:@"Unknown"] isEnabled] message:@"the target has not the method"];
    [self assertTrue:[[menu itemWithTitle:@"Chain"] isEnabled] message:@"the application has the method"];
    [self assertFalse:[[menu itemWithTitle:@"No One"] isEnabled] message:@"no one has the method"];
    [self assertFalse:[[menu itemWithTitle:@"Heading"] isEnabled] message:@"no action"];
}

- (void)testATemplateThatDoesNotEnableItsItemsDecidesForItself
{
    var template = [[CPMenu alloc] initWithTitle:@"Search"];

    [template setAutoenablesItems:NO];
    [template addItemWithTitle:@"Enabled" action:nil keyEquivalent:@""];
    [[template addItemWithTitle:@"Disabled" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""] setEnabled:NO];
    [cell setSearchMenuTemplate:template];

    var menu = [cell _makeSearchMenu];

    [self assertTrue:[[menu itemWithTitle:@"Enabled"] isEnabled]];
    [self assertFalse:[[menu itemWithTitle:@"Disabled"] isEnabled]];
}

- (void)testAnItemOfTheMenuKeepsItsStateAndTag
{
    var template = [[CPMenu alloc] initWithTitle:@"Search"],
        item = [template addItemWithTitle:@"Last Name" action:nil keyEquivalent:@""];

    [item setTag:2];
    [item setState:CPOnState];
    [cell setSearchMenuTemplate:template];

    var copy = [[cell _makeSearchMenu] itemAtIndex:0];

    [self assert:2 equals:[copy tag]];
    [self assert:CPOnState equals:[copy state]];
}

// MARK: - Copying and archiving

- (void)assertSettingsOf:(CPSearchFieldCell)aCell
{
    [self assert:5 equals:[aCell maximumRecents]];
    [self assertTrue:[aCell sendsWholeSearchString]];
    [self assertTrue:[aCell sendsSearchStringImmediately]];
    [self assert:@"Searches" equals:[aCell recentsAutosaveName]];
    [self assert:4 equals:[[aCell searchMenuTemplate] numberOfItems]];
    [self assert:[@"saved"] equals:[aCell recentSearches]];
}

- (void)setSettings
{
    [self saveSearches:[@"saved"] forName:@"Searches"];

    [cell setMaximumRecents:5];
    [cell setSendsWholeSearchString:YES];
    [cell setSendsSearchStringImmediately:YES];
    [cell setRecentsAutosaveName:@"Searches"];
    [cell setSearchMenuTemplate:[self templateWithSpecialItems]];
}

- (void)testACopyKeepsTheSettings
{
    [self setSettings];
    [self assertSettingsOf:[cell copy]];
}

- (void)testACopyHasRecentSearchesOfItsOwn
{
    [cell setRecentSearches:[@"one"]];

    var copy = [cell copy];

    [copy setRecentSearches:[@"two"]];

    [self assert:[@"one"] equals:[cell recentSearches]];
    [self assert:[@"two"] equals:[copy recentSearches]];
}

- (void)testArchivingKeepsTheSettings
{
    [self setSettings];
    [self assertSettingsOf:[CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:cell]]];
}

- (void)testArchivingKeepsTheDefaults
{
    var decoded = [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:cell]];

    [self assertNull:[decoded searchMenuTemplate]];
    [self assertNull:[decoded recentsAutosaveName]];
    [self assert:[] equals:[decoded recentSearches]];
    [self assert:10 equals:[decoded maximumRecents]];
    [self assertFalse:[decoded sendsWholeSearchString]];
    [self assertFalse:[decoded sendsSearchStringImmediately]];
    [self assertTrue:[decoded usesSingleLineMode]];
}

@end

/*
    The target of a template's items, which refuses one of them.
*/
@implementation _CPSearchFieldCellTestTarget : CPObject

- (void)chooseCategory:(id)sender
{
}

- (void)refuseCategory:(id)sender
{
}

- (BOOL)validateMenuItem:(CPMenuItem)anItem
{
    return [anItem action] !== @selector(refuseCategory:);
}

@end

/*
    A user defaults store in memory, so that the tests save nothing outside
    the test run.
*/
@implementation _CPSearchFieldCellTestStore : CPUserDefaultsStore
{
    CPData  _data;
}

- (CPData)data
{
    return _data;
}

- (void)setData:(CPData)aData
{
    _data = aData;
}

@end
