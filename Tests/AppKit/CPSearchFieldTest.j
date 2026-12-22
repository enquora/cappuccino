@import <AppKit/AppKit.j>

@class _CursorAreaTestSearchFieldCell

/*
    Under ojtest the theme of a search field provides no button images, and the button rect
    methods of its cell fall back to a zero size, so the buttons have empty frames. The cell of
    this subclass gives the buttons the rects that Aristo3 computes for a field 200 points wide
    with its 16-point images.
*/
@implementation _CursorAreaTestSearchField : CPSearchField

+ (Class)cellClass
{
    return [_CursorAreaTestSearchFieldCell class];
}

@end

@implementation _CursorAreaTestSearchFieldCell : CPSearchFieldCell

- (CGRect)searchButtonRectForBounds:(CGRect)aRect
{
    return CGRectMake(2.0, 2.0, 16.0, 16.0);
}

- (CGRect)cancelButtonRectForBounds:(CGRect)aRect
{
    return CGRectMake(CGRectGetWidth(aRect) - 24.0, 2.0, 16.0, 16.0);
}

@end

/*
    A search field that places its text itself, as a subclass can.
*/
@implementation _SearchTextBoundsTestSearchField : CPSearchField

- (CGRect)searchTextBounds
{
    return CGRectMake(50.0, 2.0, 60.0, 18.0);
}

@end

@implementation CPSearchFieldTest : OJTestCase
{
    CPSearchField _searchField;
}

- (void)setUp
{
    // This will init the global var CPApp which are used internally in the AppKit
    [[CPApplication alloc] init];

    _searchField = [[CPSearchField alloc] initWithFrame:CGRectMakeZero()];
}

- (void)testMakeCPSearchFieldInstance
{
    [self assertNotNull:_searchField];
}

- (void)testRecentSearchesStartsEmpty
{
    [self assertTrue:[[_searchField recentSearches] count] == 0 message:@"After instance creation we shouldn't have any recent searches."];
}

- (void)testSetRecentSearches
{
    var searches = ["foo", "bar", "baz"];
    [_searchField setRecentSearches:searches]
    [self assertTrue:[[_searchField recentSearches] count] == 3 message:@"After setRecentSearches array doesn't include results"];
}

// MARK: The cell

- (void)testTheCellIsASearchFieldCell
{
    [self assert:[CPSearchFieldCell class] same:[CPSearchField cellClass]];
    [self assert:[CPSearchFieldCell class] same:[[_searchField cell] class]];
}

/*
    The settings of a search field are its cell's.
*/
- (void)testTheFieldPassesItsSettingsToTheCell
{
    var cell = [_searchField cell],
        template = [[CPMenu alloc] initWithTitle:@"Search"];

    [_searchField setSearchMenuTemplate:template];
    [_searchField setMaximumRecents:5];
    [_searchField setRecentSearches:[@"one"]];
    [_searchField setSendsWholeSearchString:YES];
    [_searchField setSendsSearchStringImmediately:YES];

    [self assert:template same:[cell searchMenuTemplate]];
    [self assert:5 equals:[cell maximumRecents]];
    [self assert:[@"one"] equals:[cell recentSearches]];
    [self assertTrue:[cell sendsWholeSearchString]];
    [self assertTrue:[cell sendsSearchStringImmediately]];

    [cell setSearchMenuTemplate:nil];
    [cell setMaximumRecents:6];
    [cell setRecentSearches:nil];
    [cell setSendsWholeSearchString:NO];
    [cell setSendsSearchStringImmediately:NO];

    [self assertNull:[_searchField searchMenuTemplate]];
    [self assert:6 equals:[_searchField maximumRecents]];
    [self assert:[] equals:[_searchField recentSearches]];
    [self assertFalse:[_searchField sendsWholeSearchString]];
    [self assertFalse:[_searchField sendsSearchStringImmediately]];
}

- (void)testTheFieldPassesItsAutosaveNameToTheCell
{
    [_searchField setRecentsAutosaveName:@"CPSearchFieldTest"];
    [self assert:@"CPSearchFieldTest" equals:[[_searchField cell] recentsAutosaveName]];
    [self assert:@"CPSearchFieldTest" equals:[_searchField recentsAutosaveName]];

    [_searchField setRecentsAutosaveName:nil];
    [self assertNull:[_searchField recentsAutosaveName]];
}

- (void)testArchivingKeepsTheSettings
{
    var template = [[CPMenu alloc] initWithTitle:@"Search"];

    [template addItemWithTitle:@"Option" action:nil keyEquivalent:@""];
    [_searchField setSearchMenuTemplate:template];
    [_searchField setMaximumRecents:5];
    [_searchField setSendsWholeSearchString:YES];
    [_searchField setSendsSearchStringImmediately:YES];

    var decoded = [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:_searchField]];

    [self assert:[CPSearchFieldCell class] same:[[decoded cell] class]];
    [self assert:1 equals:[[decoded searchMenuTemplate] numberOfItems]];
    [self assert:5 equals:[decoded maximumRecents]];
    [self assertTrue:[decoded sendsWholeSearchString]];
    [self assertTrue:[decoded sendsSearchStringImmediately]];
}

/*
    A decoded search field had a rounded bezel and could be edited, whatever had been archived.
*/
- (void)testArchivingKeepsTheBezelAndTheEditability
{
    [_searchField setBezelStyle:CPTextFieldSquareBezel];
    [_searchField setEditable:NO];

    var decoded = [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:_searchField]];

    [self assert:CPTextFieldSquareBezel equals:[decoded bezelStyle]];
    [self assertFalse:[decoded isEditable]];
}

// MARK: Cursor areas

/*
    A search field owns a cursor area for each visible button and an I-beam cursor area for
    its text. The text area must not overlap a button area: the pointer over a button must
    find one area only.
*/
- (CPSearchField)searchFieldWithText:(CPString)aString
{
    var searchField = [[_CursorAreaTestSearchField alloc] initWithFrame:CGRectMake(0.0, 0.0, 200.0, 22.0)];

    [searchField setStringValue:aString];
    [searchField layoutSubviews];

    return searchField;
}

- (CPTrackingArea)textAreaOf:(CPSearchField)aSearchField
{
    return [[aSearchField trackingAreas] objectAtIndex:[[aSearchField trackingAreas] indexOfObjectPassingTest:function(anArea)
    {
        return ![[anArea userInfo] objectForKey:@"isButton"];
    }]];
}

- (CPArray)buttonAreasOf:(CPSearchField)aSearchField
{
    var areas = [aSearchField trackingAreas],
        buttonAreas = [];

    for (var i = 0; i < [areas count]; i++)
        if ([[areas[i] userInfo] objectForKey:@"isButton"])
            buttonAreas.push(areas[i]);

    return buttonAreas;
}

- (void)assertTextAreaOf:(CPSearchField)aSearchField overlapsNoneOf:(CPArray)buttonAreas
{
    var textRect = [[self textAreaOf:aSearchField] rect];

    [self assertTrue:CGRectGetWidth(textRect) > 0 message:@"the text area is empty"];

    for (var i = 0; i < [buttonAreas count]; i++)
    {
        var buttonRect = [buttonAreas[i] rect];

        [self assertTrue:CGRectGetWidth(buttonRect) > 0 message:@"button area " + i + " is empty"];
        [self assertFalse:CGRectIntersectsRect(textRect, buttonRect)
                  message:@"the text area " + CPStringFromRect(textRect) + " overlaps button area " + CPStringFromRect(buttonRect)];
    }
}

- (void)testTheTextAreaDoesNotOverlapTheSearchButtonArea
{
    var searchField = [self searchFieldWithText:@""],
        buttonAreas = [self buttonAreasOf:searchField];

    [self assert:1 equals:[buttonAreas count] message:@"an empty field has a search button area only"];
    [self assertTextAreaOf:searchField overlapsNoneOf:buttonAreas];
}

- (void)testTheTextAreaDoesNotOverlapEitherButtonAreaWhenTheFieldHoldsText
{
    var searchField = [self searchFieldWithText:@"text"],
        buttonAreas = [self buttonAreasOf:searchField];

    [self assert:2 equals:[buttonAreas count] message:@"a field with text has a search button area and a cancel button area"];
    [self assertTextAreaOf:searchField overlapsNoneOf:buttonAreas];
}

/*
    The search menu opens from the search button. A right click shows the text field's context
    menu.
*/
- (void)testARightClickShowsTheTextFieldMenuNotTheSearchMenu
{
    var template = [[CPMenu alloc] initWithTitle:@"Search"];

    [template addItemWithTitle:@"Option" action:nil keyEquivalent:@""];
    [_searchField setSearchMenuTemplate:template];

    var menu = [_searchField menuForEvent:nil];

    [self assertNotNull:menu message:@"the search field has a context menu"];
    [self assert:[@"Cut", @"Copy", @"", @"Select All"] equals:[[menu itemArray] valueForKey:@"title"]];
    [self assertNull:[_searchField menu] message:@"-menu is the context menu, not the search menu"];
}

/*
    A context menu set by the application comes first, as in a text field.
*/
- (void)testAContextMenuSetByTheApplicationComesFirst
{
    var menu = [[CPMenu alloc] initWithTitle:@"Application"];

    [_searchField setMenu:menu];

    [self assert:menu same:[_searchField menuForEvent:nil]];
}

// MARK: Search button placement

/*
    The theme gives the search button its image, its inset and the margin before the text; the
    field places the button. Under ojtest no theme is loaded, so each test field gets these
    measurements as its own theme values. -sizeWithFont: uses the DOM and gives a zero size in
    the terminal, so the tests compute the expected centred position with it too.
*/
- (CPSearchField)placementTestFieldOfWidth:(float)aWidth class:(Class)aClass
{
    var searchField = [[aClass alloc] initWithFrame:CGRectMake(0.0, 0.0, aWidth, 22.0)];

    [searchField setValue:[[CPImage alloc] initWithContentsOfFile:@"search.png" size:CGSizeMake(16.0, 16.0)] forThemeAttribute:@"image-search"];
    [searchField setValue:CGInsetMake(0.0, 0.0, 0.0, 5.0) forThemeAttribute:@"image-search-inset"];
    [searchField setValue:4 forThemeAttribute:@"search-right-margin"];

    return searchField;
}

- (float)centredSearchButtonXIn:(CPSearchField)aSearchField
{
    var placeholderWidth = [[aSearchField placeholderString] sizeWithFont:[aSearchField font]].width;

    return MAX(5.0, (CGRectGetWidth([aSearchField bounds]) - placeholderWidth) / 2 - 16.0 - 4.0);
}

- (float)searchButtonXIn:(CPSearchField)aSearchField
{
    return CGRectGetMinX([aSearchField searchButtonBounds]);
}

- (void)testASearchFieldCentersItsPlaceholderByDefault
{
    [self assertTrue:[_searchField centersPlaceholder]];
}

- (void)testAnEmptyFieldCentresTheSearchButtonWithThePlaceholder
{
    var searchField = [self placementTestFieldOfWidth:200.0 class:[CPSearchField class]];

    [self assert:[self centredSearchButtonXIn:searchField] equals:[self searchButtonXIn:searchField]];
    [self assertTrue:[self searchButtonXIn:searchField] > 5.0 message:@"the search button is not at its leading position"];
}

/*
    A placeholder wider than the field must not push the search button outside it.
*/
- (void)testANarrowFieldKeepsTheSearchButtonAtItsLeadingPosition
{
    var searchField = [self placementTestFieldOfWidth:30.0 class:[CPSearchField class]];

    [self assert:5.0 equals:[self searchButtonXIn:searchField]];
}

- (void)testAFieldWithAValueKeepsTheSearchButtonAtItsLeadingPosition
{
    var searchField = [self placementTestFieldOfWidth:200.0 class:[CPSearchField class]];

    [searchField setStringValue:@"text"];

    [self assert:5.0 equals:[self searchButtonXIn:searchField]];
}

- (void)testAnEditingFieldKeepsTheSearchButtonAtItsLeadingPosition
{
    var searchField = [self placementTestFieldOfWidth:200.0 class:[CPSearchField class]],
        theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 200.0) styleMask:CPTitledWindowMask];

    [theWindow makeKeyWindow];
    [[theWindow contentView] addSubview:searchField];
    [theWindow makeFirstResponder:searchField];

    [self assertNotNull:[searchField currentEditor]];
    [self assert:5.0 equals:[self searchButtonXIn:searchField]];

    /* The editor begins after the search button, where the text will be. */
    [self assert:5.0 + 16.0 + 4.0 equals:CGRectGetMinX([[searchField currentEditor] frame])];

    [searchField abortEditing];
    [self assert:[self centredSearchButtonXIn:searchField] equals:[self searchButtonXIn:searchField]];
}

/*
    The cell gives the places of the buttons and the text as they are without centring, and the
    field gives those that show.
*/
- (void)testTheCellPlacesTheSearchButtonWithoutCentring
{
    var searchField = [self placementTestFieldOfWidth:200.0 class:[CPSearchField class]],
        cell = [searchField cell],
        bounds = [searchField bounds],
        offset = [self centredSearchButtonXIn:searchField] - 5.0;

    [self assert:5.0 equals:CGRectGetMinX([cell searchButtonRectForBounds:bounds])];
    [self assert:25.0 equals:CGRectGetMinX([cell searchTextRectForBounds:bounds])];
    [self assert:25.0 + offset equals:CGRectGetMinX([searchField searchTextBounds])];

    [searchField setStringValue:@"text"];
    [self assertTrue:CGRectEqualToRect([cell searchButtonRectForBounds:bounds], [searchField searchButtonBounds])];
    [self assertTrue:CGRectEqualToRect([cell searchTextRectForBounds:bounds], [searchField searchTextBounds])];
    [self assertTrue:CGRectEqualToRect([cell cancelButtonRectForBounds:bounds], [searchField cancelButtonBounds])];
}

/*
    A cell can draw in a part of a view, such as a row of a table.
*/
- (void)testThePlacesFollowTheOriginOfTheBounds
{
    var searchField = [self placementTestFieldOfWidth:200.0 class:[CPSearchField class]],
        cell = [searchField cell],
        bounds = [searchField bounds],
        movedBounds = CGRectOffset(bounds, 30.0, 40.0);

    [self assertTrue:CGRectEqualToRect(CGRectOffset([cell searchButtonRectForBounds:bounds], 30.0, 40.0), [cell searchButtonRectForBounds:movedBounds]) message:@"search button"];
    [self assertTrue:CGRectEqualToRect(CGRectOffset([cell cancelButtonRectForBounds:bounds], 30.0, 40.0), [cell cancelButtonRectForBounds:movedBounds]) message:@"cancel button"];
    [self assertTrue:CGRectEqualToRect(CGRectOffset([cell searchTextRectForBounds:bounds], 30.0, 40.0), [cell searchTextRectForBounds:movedBounds]) message:@"text"];
}

- (void)testTheTextIsDrawnWhereTheFieldSays
{
    var searchField = [[_SearchTextBoundsTestSearchField alloc] initWithFrame:CGRectMake(0.0, 0.0, 200.0, 22.0)];

    [self assertTrue:CGRectEqualToRect(CGRectMake(50.0, 2.0, 60.0, 18.0), [[searchField cell] titleRectForBounds:[searchField bounds]])];
}

// MARK: Buttons

/*
    The search button shows another image once there is a search menu, and both buttons follow
    the theme. An image set by the application stays.
*/
- (void)testTheButtonsShowTheThemesImages
{
    var searchField = [self placementTestFieldOfWidth:200.0 class:[CPSearchField class]],
        findImage = [[CPImage alloc] initWithContentsOfFile:@"find.png" size:CGSizeMake(16.0, 16.0)],
        cancelImage = [[CPImage alloc] initWithContentsOfFile:@"cancel.png" size:CGSizeMake(16.0, 16.0)];

    [searchField setValue:findImage forThemeAttribute:@"image-find"];
    [searchField setValue:cancelImage forThemeAttribute:@"image-cancel"];
    [searchField layoutSubviews];
    [self assert:[searchField currentValueForThemeAttribute:@"image-search"] same:[[searchField searchButton] image]];
    [self assert:cancelImage same:[[searchField cancelButton] image]];

    [searchField setSearchMenuTemplate:[[CPMenu alloc] initWithTitle:@"Search"]];
    [searchField layoutSubviews];
    [self assert:findImage same:[[searchField searchButton] image]];
}

- (void)testAnImageSetByTheApplicationStays
{
    var searchField = [self placementTestFieldOfWidth:200.0 class:[CPSearchField class]],
        image = [[CPImage alloc] initWithContentsOfFile:@"own.png" size:CGSizeMake(16.0, 16.0)];

    [searchField layoutSubviews];
    [[searchField searchButton] setImage:image];
    [searchField layoutSubviews];
    [self assert:image same:[[searchField searchButton] image]];

    [searchField resetSearchButton];
    [self assert:[searchField currentValueForThemeAttribute:@"image-search"] same:[[searchField searchButton] image]];
}

- (void)testAButtonOfTheApplicationKeepsItsImage
{
    var searchField = [self placementTestFieldOfWidth:200.0 class:[CPSearchField class]],
        image = [[CPImage alloc] initWithContentsOfFile:@"own.png" size:CGSizeMake(16.0, 16.0)],
        button = [[CPButton alloc] initWithFrame:CGRectMakeZero()];

    [button setImage:image];
    [searchField setSearchButton:button];
    [searchField layoutSubviews];

    [self assert:button same:[searchField searchButton]];
    [self assert:searchField same:[button superview]];
    [self assert:image same:[button image]];
}

- (void)testResettingTheSearchButtonRemovesItsAction
{
    var button = [_searchField searchButton];

    [button setTarget:self];
    [button setAction:@selector(description)];
    [_searchField resetSearchButton];

    [self assertNull:[button target]];
    [self assertNull:[button action]];
}

- (void)testAFieldThatDoesNotCentreItsPlaceholderKeepsTheSearchButtonAtItsLeadingPosition
{
    var searchField = [self placementTestFieldOfWidth:200.0 class:[CPSearchField class]];

    [searchField setCentersPlaceholder:NO];

    [self assert:5.0 equals:[self searchButtonXIn:searchField]];
}

- (void)testAButtonBarSearchFieldDoesNotCentreItsPlaceholder
{
    var searchField = [[_CPButtonBarSearchField alloc] initWithPlaceholder:@"Search" minWidth:200.0 maxWidth:200.0];

    [self assertFalse:[searchField centersPlaceholder]];
}

- (void)testCentersPlaceholderIsArchived
{
    [_searchField setCentersPlaceholder:NO];

    var copy = [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:_searchField]];

    [self assertFalse:[copy centersPlaceholder]];
}

/*
    A hidden search field, or one that does not hit test, must not take clicks meant for the
    views beneath it, as -[CPView hitTest:] does for any view.
*/
- (void)testAHiddenSearchFieldTakesNoHits
{
    var field = [[CPSearchField alloc] initWithFrame:CGRectMake(10, 10, 100, 22)],
        inside = CGPointMake(20, 20);

    [self assert:field same:[field hitTest:inside] message:@"a shown search field takes a hit in its frame"];

    [field setHidden:YES];
    [self assertNull:[field hitTest:inside] message:@"a hidden search field takes no hit"];

    [field setHidden:NO];
    [field setHitTests:NO];
    [self assertNull:[field hitTest:inside] message:@"a search field that does not hit test takes no hit"];
}

@end
