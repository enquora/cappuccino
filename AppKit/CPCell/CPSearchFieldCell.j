/*
 *  CPSearchFieldCell.j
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

@import <Foundation/CPArray.j>
@import <Foundation/CPUserDefaults.j>

@import "CPMenu.j"
@import "CPMenuItem.j"
@import "CPStringDrawing.j"
@import "CPTextFieldCell.j"

@class CPSearchField

/*
    The tags of the items that a search menu template can hold for the recent
    searches; see -[CPSearchFieldCell setSearchMenuTemplate:].
*/
CPSearchFieldRecentsTitleMenuItemTag    = 1000; /*! The title above the recent searches. Hidden while there are none. */
CPSearchFieldRecentsMenuItemTag         = 1001; /*! The place of the recent searches. */
CPSearchFieldClearRecentsMenuItemTag    = 1002; /*! Clears the recent searches. Hidden while there are none. */
CPSearchFieldNoRecentsMenuItemTag       = 1003; /*! Shown while there are no recent searches. */

var CPSearchFieldCellDefaultMaximumRecents  = 10,
    CPSearchFieldCellLargestMaximumRecents  = 254;

/*!
    @ingroup appkit
    @class CPSearchFieldCell

    A text field cell for searching, as canonical AppKit's NSSearchFieldCell:
    it keeps the recent searches and the template of the search menu, says
    when a search is sent, and gives the places of the search button, the
    text and the cancel button.

    CPSearchField has a method for nearly every method of the cell, and
    leaves the work to the cell.
*/
/*
    2026-12-22: The settings, the recent searches and the search menu
    belonged to CPSearchField. In canonical AppKit they belong to the cell.

    The control keeps what needs a control: the search and cancel buttons,
    which are views, the keyboard focus, the pause before a search is sent,
    and the messages to the delegate. In canonical AppKit the buttons are
    cells of this cell (-searchButtonCell and -cancelButtonCell). Cappuccino
    has no button cell yet, so those methods are missing here.
*/
@implementation CPSearchFieldCell : CPTextFieldCell
{
    CPMenu      _searchMenuTemplate;
    CPArray     _recentSearches;    /* The oldest first; not used while there is an autosave name */
    CPString    _recentsAutosaveName;
    int         _maximumRecents;
    BOOL        _sendsWholeSearchString;
    BOOL        _sendsSearchStringImmediately;

    /* YES while the cell works out the frame of the field editor */
    BOOL        _isPlacingFieldEditor;
}

/*
    Sets the values that each initializer shares. Apple documents that a new
    search field cell uses single-line mode.
*/
- (void)_initCellDefaults
{
    [super _initCellDefaults];

    _searchMenuTemplate = nil;
    _recentSearches = [];
    _recentsAutosaveName = nil;
    _maximumRecents = CPSearchFieldCellDefaultMaximumRecents;
    _sendsWholeSearchString = NO;
    _sendsSearchStringImmediately = NO;
    _isPlacingFieldEditor = NO;

    [self setUsesSingleLineMode:YES];
}

// MARK: - Sending a search

/*!
    Returns YES if the action is sent only when the user presses Return or
    the search button, and NO if it is sent as the user types. The default is
    NO.
*/
- (BOOL)sendsWholeSearchString
{
    return _sendsWholeSearchString;
}

- (void)setSendsWholeSearchString:(BOOL)flag
{
    _sendsWholeSearchString = !!flag;
}

/*!
    Returns YES if the action is sent at each change of the text, and NO if
    it is sent when the user pauses. The default is NO. It has no effect
    while -sendsWholeSearchString is YES.
*/
- (BOOL)sendsSearchStringImmediately
{
    return _sendsSearchStringImmediately;
}

- (void)setSendsSearchStringImmediately:(BOOL)flag
{
    _sendsSearchStringImmediately = !!flag;
}

// MARK: - Recent searches

/*!
    Returns how many recent searches are kept. The default is 10.
*/
- (int)maximumRecents
{
    return _maximumRecents;
}

/*!
    Sets how many recent searches are kept, up to 254. A negative number sets
    the default. When there are more, the oldest are dropped.
*/
- (void)setMaximumRecents:(int)aCount
{
    _maximumRecents = aCount < 0 ? CPSearchFieldCellDefaultMaximumRecents : MIN(aCount, CPSearchFieldCellLargestMaximumRecents);
    _recentSearches = [self _newestOfSearches:_recentSearches];
}

/*!
    Returns the recent searches, the oldest first.
*/
/*
    2026-12-22: Problem: of two fields with one autosave name, each showed a
    list of its own, and every new search wrote both lists to the user
    defaults, one over the other. Cause: each field loaded the saved list
    once and then kept its own copy. While there is an autosave name, the
    user defaults now hold the only list.

    The name is a key of the application's own choice, so the value may be
    something else than a list.
*/
- (CPArray)recentSearches
{
    if (!_recentsAutosaveName)
        return [_recentSearches copy];

    var searches = [[CPUserDefaults standardUserDefaults] objectForKey:_recentsAutosaveName];

    return [searches isKindOfClass:[CPArray class]] ? [self _newestOfSearches:searches] : [];
}

/*!
    Sets the recent searches, the oldest first. nil empties the list.
*/
- (void)setRecentSearches:(CPArray)someSearches
{
    var searches = [self _newestOfSearches:someSearches || []];

    if (_recentsAutosaveName)
        [[CPUserDefaults standardUserDefaults] setObject:searches forKey:_recentsAutosaveName];
    else
        _recentSearches = searches;
}

/*
    Returns a copy of someSearches without the oldest that are more than the
    maximum.

    2026-12-22: Problem: a field that had its maximum of recent searches kept
    no new one. Cause: the first searches of the list were kept, and a new
    one is added at its end. Apple documents that the oldest is dropped.
*/
- (CPArray)_newestOfSearches:(CPArray)someSearches
{
    var count = [someSearches count],
        length = MIN(count, _maximumRecents);

    return [someSearches subarrayWithRange:CPMakeRange(count - length, length)];
}

/*
    Records aString as the newest search. Apple documents that recent
    searches are not tracked without a menu template.
*/
- (void)_addRecentSearch:(CPString)aString
{
    if (!aString || !_searchMenuTemplate)
        return;

    var searches = [self recentSearches];

    [searches removeObject:aString];
    [searches addObject:aString];
    [self setRecentSearches:searches];
}

/*!
    Returns the key under which the user defaults keep the recent searches,
    or nil if they are not saved. The default is nil.
*/
- (CPString)recentsAutosaveName
{
    return _recentsAutosaveName;
}

/*!
    Sets the key under which the user defaults keep the recent searches. The
    searches saved under aName replace the present ones. With nil or an empty
    string the searches are no longer saved; those saved before stay in the
    user defaults.
*/
- (void)setRecentsAutosaveName:(CPString)aName
{
    var name = aName || nil;

    if (name === _recentsAutosaveName)
        return;

    _recentSearches = name ? [] : [self recentSearches];
    _recentsAutosaveName = name;
}

// MARK: - Search menu

/*!
    Returns the menu from which the search menu is made each time it opens,
    or nil if there is no search menu. The default is nil.
*/
- (CPMenu)searchMenuTemplate
{
    return _searchMenuTemplate;
}

/*!
    Sets the menu from which the search menu is made. Items with the tags
    CPSearchFieldRecentsTitleMenuItemTag, CPSearchFieldRecentsMenuItemTag,
    CPSearchFieldClearRecentsMenuItemTag and CPSearchFieldNoRecentsMenuItemTag
    stand for the recent searches and need no action. Any other item is the
    application's own, such as a search category, and works as in any menu.
*/
- (void)setSearchMenuTemplate:(CPMenu)aMenu
{
    _searchMenuTemplate = aMenu;
    [self _updateControlView];
}

/*
    Returns a new search menu, made from the template, or nil without one.

    2026-12-22: Problem: an item of the template without a target could not
    be chosen, though its action then goes up the responder chain. Cause: an
    item was enabled only if it had a target. The template now validates its
    own items, as any menu does. -[CPMenu update] enables an item without an
    action, which nothing would follow here, so such an item is disabled.
    The items for the recent searches get their action from the cell.
*/
- (CPMenu)_makeSearchMenu
{
    if (!_searchMenuTemplate)
        return nil;

    [_searchMenuTemplate update];

    var menu = [[CPMenu alloc] initWithTitle:[_searchMenuTemplate title]],
        searches = [self recentSearches],
        hasSearches = searches.length > 0,
        needsAction = [_searchMenuTemplate autoenablesItems],
        items = [_searchMenuTemplate itemArray];

    [menu setAutoenablesItems:NO];

    for (var i = 0, count = [items count]; i < count; i++)
    {
        var item = [items[i] copy];

        switch ([item tag])
        {
            case CPSearchFieldRecentsTitleMenuItemTag:
                if (!hasSearches)
                    continue;

                [item setEnabled:NO];
                break;

            case CPSearchFieldRecentsMenuItemTag:
                for (var j = 0; j < searches.length; j++)
                {
                    var searchItem = [item copy];

                    [searchItem setTitle:searches[j]];
                    [self _setAction:@selector(_chooseRecentSearch:) ofItem:searchItem];
                    [menu addItem:searchItem];
                }

                continue;

            case CPSearchFieldClearRecentsMenuItemTag:
                if (!hasSearches)
                    continue;

                [self _setAction:@selector(_clearRecentSearches:) ofItem:item];
                break;

            case CPSearchFieldNoRecentsMenuItemTag:
                if (hasSearches)
                    continue;

                [item setEnabled:NO];
                break;

            default:
                if (needsAction && ![item action])
                    [item setEnabled:NO];
        }

        [menu addItem:item];
    }

    return menu;
}

- (void)_setAction:(SEL)anAction ofItem:(CPMenuItem)anItem
{
    [anItem setTarget:self];
    [anItem setAction:anAction];
    [anItem setEnabled:YES];
}

- (void)_chooseRecentSearch:(id)sender
{
    [[self _searchField] _searchForString:[sender title]];
}

/*
    2026-12-22: Problem: clearing the recent searches also emptied the field,
    without a new search. Only the list is cleared.
*/
- (void)_clearRecentSearches:(id)sender
{
    [self setRecentSearches:nil];
}

// MARK: - Geometry

/*
    Returns the search field whose cell this is, or nil if the cell is in
    another view.
*/
- (CPSearchField)_searchField
{
    var view = [self _themeView];

    return ([view isKindOfClass:[CPSearchField class]] && [view cell] === self) ? view : nil;
}

/*!
    Returns the rectangle of the search button in aRect, the bounds of the
    cell. A subclass can override it to place the button elsewhere.
*/
/*
    The theme gives the image, its inset and the margin before the text. The
    placement is the cell's own.
*/
- (CGRect)searchButtonRectForBounds:(CGRect)aRect
{
    var view = [self _themeView],
        size = [[self _themeValueForAttribute:@"image-search" inView:view] size] || CGSizeMakeZero(),
        inset = [self _themeValueForAttribute:@"image-search-inset" inView:view] || CGInsetMakeZero();

    return CGRectMake(CGRectGetMinX(aRect) + inset.left - inset.right,
                      CGRectGetMinY(aRect) + inset.top - inset.bottom + (CGRectGetHeight(aRect) - size.height) / 2,
                      size.width,
                      size.height);
}

/*!
    Returns the rectangle of the cancel button in aRect, the bounds of the
    cell. A subclass can override it to place the button elsewhere.
*/
- (CGRect)cancelButtonRectForBounds:(CGRect)aRect
{
    var view = [self _themeView],
        size = [[self _themeValueForAttribute:@"image-cancel" inView:view] size] || CGSizeMakeZero(),
        inset = [self _themeValueForAttribute:@"image-cancel-inset" inView:view] || CGInsetMakeZero();

    return CGRectMake(CGRectGetMaxX(aRect) - size.width + inset.left - inset.right,
                      CGRectGetMinY(aRect) + inset.top - inset.bottom + (CGRectGetHeight(aRect) - size.height) / 2,
                      size.width,
                      size.height);
}

/*!
    Returns the rectangle of the text in aRect, the bounds of the cell: what
    the buttons leave between them. A subclass can override it to place the
    text elsewhere.
*/
/*
    An application can take a button away from a search field, and the text
    then has its place. A cell in another view shows no buttons.
*/
- (CGRect)searchTextRectForBounds:(CGRect)aRect
{
    var textRect = [super titleRectForBounds:aRect],
        field = [self _searchField],
        minX = CGRectGetMinX(textRect),
        maxX = CGRectGetMaxX(textRect);

    if ([field searchButton])
        minX = CGRectGetMaxX([self searchButtonRectForBounds:aRect]) + [self _searchButtonMargin];

    if ([field cancelButton])
        maxX = CGRectGetMinX([self cancelButtonRectForBounds:aRect]);

    return CGRectMake(minX, CGRectGetMinY(textRect), MAX(maxX - minX, 0.0), CGRectGetHeight(textRect));
}

/*
    Returns the space between the search button and the text.
*/
- (float)_searchButtonMargin
{
    return [self _themeValueForAttribute:@"search-right-margin" inView:[self _themeView]] || 0.0;
}

/*
    Returns how far the search button and the placeholder stand to the right
    of their leading place in aRect, so that they are centred as one group.
    They are centred only while the field is empty and is not edited.

    A placeholder wider than the field would put the button to the left of
    the field, so the group then keeps its leading place and the placeholder
    is truncated. A placeholder of one space shows nothing that could be
    centred.
*/
- (float)_centringOffsetForBounds:(CGRect)aRect
{
    var field = [self _searchField],
        placeholder = [self _placeholderText];

    if (![field centersPlaceholder] || ![field searchButton] || placeholder === @" ")
        return 0.0;

    if (_isPlacingFieldEditor || [self _isEditingTextInView:field] || ![self _showsPlaceholderInView:field])
        return 0.0;

    var buttonRect = [self searchButtonRectForBounds:aRect],
        placeholderWidth = [placeholder sizeWithFont:[self font]].width,
        centredX = CGRectGetMinX(aRect) + (CGRectGetWidth(aRect) - placeholderWidth) / 2 - CGRectGetWidth(buttonRect) - [self _searchButtonMargin];

    return MAX(centredX - CGRectGetMinX(buttonRect), 0.0);
}

/*
    Returns where the search button shows in aRect, which is to the right of
    its own place while the placeholder is centred.
*/
- (CGRect)_shownSearchButtonRectForBounds:(CGRect)aRect
{
    return CGRectOffset([self searchButtonRectForBounds:aRect], [self _centringOffsetForBounds:aRect], 0.0);
}

/*
    Returns where the text shows in aRect. It ends at the same place whether
    or not the placeholder is centred.
*/
- (CGRect)_shownSearchTextRectForBounds:(CGRect)aRect
{
    var rect = [self searchTextRectForBounds:aRect],
        offset = MIN([self _centringOffsetForBounds:aRect], CGRectGetWidth(rect));

    return CGRectMake(CGRectGetMinX(rect) + offset, CGRectGetMinY(rect), CGRectGetWidth(rect) - offset, CGRectGetHeight(rect));
}

/*!
    Returns the rectangle in which the cell draws its text. In a search field
    it is the field's -searchTextBounds, which a subclass can override.
*/
- (CGRect)titleRectForBounds:(CGRect)aRect
{
    var field = [self _searchField];

    if (field && CGRectEqualToRect(aRect, [field bounds]))
        return [field searchTextBounds];

    return [self _shownSearchTextRectForBounds:aRect];
}

/*
    Returns the frame of the field editor. The cell is asked for it before
    editing begins, while the placeholder can still be centred, and the
    editor belongs where the text will be.
*/
- (CGRect)_fieldEditorFrameForBounds:(CGRect)aRect inView:(CPView)aView
{
    _isPlacingFieldEditor = YES;

    try
    {
        return [super _fieldEditorFrameForBounds:aRect inView:aView];
    }
    finally
    {
        _isPlacingFieldEditor = NO;
    }
}

@end

var CPSearchFieldCellMenuTemplateKey                = @"CPSearchFieldCellMenuTemplateKey",
    CPSearchFieldCellRecentsAutosaveNameKey         = @"CPSearchFieldCellRecentsAutosaveNameKey",
    CPSearchFieldCellMaximumRecentsKey              = @"CPSearchFieldCellMaximumRecentsKey",
    CPSearchFieldCellSendsWholeSearchStringKey      = @"CPSearchFieldCellSendsWholeSearchStringKey",
    CPSearchFieldCellSendsImmediatelyKey            = @"CPSearchFieldCellSendsSearchStringImmediatelyKey";

@implementation CPSearchFieldCell (CPCoding)

/*
    The recent searches are the user's, not part of the cell's design, so
    they are not archived. An autosave name keeps them.
*/
- (id)initWithCoder:(CPCoder)aCoder
{
    self = [super initWithCoder:aCoder];

    if (self)
    {
        _searchMenuTemplate = [aCoder decodeObjectForKey:CPSearchFieldCellMenuTemplateKey];
        _recentsAutosaveName = [aCoder decodeObjectForKey:CPSearchFieldCellRecentsAutosaveNameKey];
        _maximumRecents = [aCoder decodeIntForKey:CPSearchFieldCellMaximumRecentsKey];
        _sendsWholeSearchString = [aCoder decodeBoolForKey:CPSearchFieldCellSendsWholeSearchStringKey];
        _sendsSearchStringImmediately = [aCoder decodeBoolForKey:CPSearchFieldCellSendsImmediatelyKey];
    }

    return self;
}

- (void)encodeWithCoder:(CPCoder)aCoder
{
    [super encodeWithCoder:aCoder];

    if (_searchMenuTemplate)
        [aCoder encodeObject:_searchMenuTemplate forKey:CPSearchFieldCellMenuTemplateKey];

    if (_recentsAutosaveName)
        [aCoder encodeObject:_recentsAutosaveName forKey:CPSearchFieldCellRecentsAutosaveNameKey];

    [aCoder encodeInt:_maximumRecents forKey:CPSearchFieldCellMaximumRecentsKey];
    [aCoder encodeBool:_sendsWholeSearchString forKey:CPSearchFieldCellSendsWholeSearchStringKey];
    [aCoder encodeBool:_sendsSearchStringImmediately forKey:CPSearchFieldCellSendsImmediatelyKey];
}

@end
