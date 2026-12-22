/*
 * CPSearchField.j
 * AppKit
 *
 * Created by cacaodev.
 * Copyright 2009.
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

@import "CPArrayController.j"
@import "CPButton.j"
@import "CPMenu.j"
@import "CPMenuItem.j"
@import "CPSearchFieldCell.j"
@import "CPTextField.j"
@import "CPWorkspace.j"

/*!
    The methods with which the delegate of a CPSearchField follows its
    searches. Searching starts when the field sends its action with a text
    for the first time, and ends when the text is cleared.
*/
@protocol CPSearchFieldDelegate <CPTextFieldDelegate>

@optional
- (void)searchFieldDidStartSearching:(CPSearchField)sender;
- (void)searchFieldDidEndSearching:(CPSearchField)sender;

@end

/* How long the search button and the placeholder take to move, in milliseconds. */
var CPSearchFieldCentringDuration = 200;

/*!
    @ingroup appkit
    @class CPSearchField

    A text field for searching, as canonical AppKit's NSSearchField: it has a
    search button, a cancel button that shows while there is text, and, if it
    is given a menu template, a menu with the recent searches and with items
    of the application's own.

    The field sends its action as the user types: after a short pause, or at
    each change with -setSendsSearchStringImmediately:. With
    -setSendsWholeSearchString: it sends it only when the user presses Return
    or the search button. The action method asks its sender for the
    -stringValue to search for.
*/
/*
    2026-12-22: The settings, the recent searches, the search menu and the
    places of the buttons are the cell's, a CPSearchFieldCell. The field
    passes them on. It keeps the two buttons, which are views, and what needs
    a control: the text being edited, the pause before a search is sent, and
    the messages to the delegate.
*/
@implementation CPSearchField : CPTextField
{
    CPButton    _searchButton;
    CPButton    _cancelButton;

    /* The images of the theme that the buttons got last; see -_updateButtonImages */
    CPImage     _searchButtonImage;
    CPImage     _cancelButtonImage;
    CPImage     _cancelButtonPressedImage;

    CPTimer     _partialStringTimer;
    BOOL        _centersPlaceholder;
    BOOL        _isSearching;
    BOOL        _isCancelling;
    BOOL        _animatesNextLayout;
}

/*!
    Returns the class of the cell that a new search field uses:
    CPSearchFieldCell.
*/
+ (Class)cellClass
{
    return [CPSearchFieldCell class];
}

+ (CPString)defaultThemeClass
{
    return @"searchfield"
}

+ (CPDictionary)themeAttributes
{
    return @{
            @"image-search": [CPNull null],
            @"image-find": [CPNull null],
            @"image-cancel": [CPNull null],
            @"image-cancel-pressed": [CPNull null],
            @"image-search-inset" : CGInsetMake(0, 0, 0, 5),
            @"image-cancel-inset" : CGInsetMake(0, 5, 0, 0),
            @"search-right-margin": 2,
            @"search-menu-offset": CGPointMake(10, -4)
        };
}

+ (Class)_binderClassForBinding:(CPString)aBinding
{
    if (aBinding === CPPredicateBinding)
        return [_CPSearchFieldPredicateBinder class];

    return [super _binderClassForBinding:aBinding];
}

- (id)initWithFrame:(CGRect)aFrame
{
    self = [super initWithFrame:aFrame];

    if (self)
    {
        _centersPlaceholder = YES;

        [self setPlaceholderString:@"Search"];

        /*
            2026-12-17: A search field is bezeled with a rounded bezel, as
            canonical AppKit's NSSearchField is, and has no plain border. A
            text field has a bezel or a border, not both, so a border set
            after the bezel would remove it, and the field's bezeled theme
            values with it.
        */
        [self setBezeled:YES];
        [self setBezelStyle:CPTextFieldRoundedBezel];
        [self setEditable:YES];
        [self setContinuous:YES];

        /* The field archives this setting of its cell itself. */
        [self _setUsesSingleLineMode:YES];

        [self _makeButtons];
    }

    return self;
}

/*
    2026-11-27: a search field had a search and a cancel button only when a DOM was
    available. Outside the browser (the unit tests, nib2cib, the theme build) it had none,
    so a decoded field could not cancel its text and its default construction differed
    from main. Cause: a 2022 change removed both buttons, and a later one restored them
    for the DOM only. The buttons are created in every environment, as in AppKit.
*/
- (void)_makeButtons
{
    [self setCancelButton:[[CPButton alloc] initWithFrame:CGRectMakeZero()]];
    [self resetCancelButton];

    [self setSearchButton:[[CPButton alloc] initWithFrame:CGRectMakeZero()]];
    [self resetSearchButton];
}

// MARK: - Buttons

/*!
    Sets the button used to display the search-button image
    @param aButton The search button.
*/
- (void)setSearchButton:(CPButton)aButton
{
    if (aButton === _searchButton)
        return;

    [_searchButton removeFromSuperview];
    _searchButton = aButton;
    _searchButtonImage = nil;

    if (_searchButton)
    {
        [_searchButton setAutoresizingMask:CPViewMaxXMargin];
        [self addSubview:_searchButton];
    }

    [self _placeButtons];
    [self setNeedsLayout];
}

/*!
    Returns the button used to display the search-button image.
    @return The search button.
*/
- (CPButton)searchButton
{
    return _searchButton;
}

/*!
    Resets the search button to its default attributes.
    This method resets the target, action, regular image, and pressed image. By default, when users click the search button or press the Return key, the action defined for the receiver is sent to its designated target. This method gives you a way to customize the search button for specific situations and then reset the button defaults without having to undo changes individually.
*/
- (void)resetSearchButton
{
    [_searchButton setBordered:NO];
    [_searchButton setImageScaling:CPImageScaleAxesIndependently];
    [_searchButton setAutoresizingMask:CPViewMaxXMargin];
    [_searchButton setTarget:nil];
    [_searchButton setAction:nil];

    _searchButtonImage = [_searchButton image];
    [self _updateButtonImages];
}

/*!
    Sets the button object used to display the cancel-button image.
    @param aButton The cancel button.
*/
- (void)setCancelButton:(CPButton)aButton
{
    if (aButton === _cancelButton)
        return;

    [_cancelButton removeFromSuperview];
    _cancelButton = aButton;
    _cancelButtonImage = nil;
    _cancelButtonPressedImage = nil;

    if (_cancelButton)
    {
        [_cancelButton setAutoresizingMask:CPViewMinXMargin];
        [_cancelButton setTarget:self];
        [_cancelButton setAction:@selector(cancelOperation:)];
        [_cancelButton setButtonType:CPMomentaryChangeButton];
        [_cancelButton setHidden:![self _shownString]];
        [self addSubview:_cancelButton];
    }

    [self _placeButtons];
    [self setNeedsLayout];
}

/*!
    Returns the button object used to display the cancel-button image.
    @return The cancel button.
*/
- (CPButton)cancelButton
{
    return _cancelButton;
}

/*!
    Resets the cancel button to its default attributes.
    This method resets the target, action, regular image, and pressed image. This method gives you a way to customize the cancel button for specific situations and then reset the button defaults without having to undo changes individually.
*/
- (void)resetCancelButton
{
    [_cancelButton setBordered:NO];
    [_cancelButton setImageScaling:CPImageScaleAxesIndependently];
    [_cancelButton setAutoresizingMask:CPViewMinXMargin];
    [_cancelButton setTarget:self];
    [_cancelButton setAction:@selector(cancelOperation:)];

    _cancelButtonImage = [_cancelButton image];
    _cancelButtonPressedImage = [_cancelButton alternateImage];
    [self _updateButtonImages];
}

/*
    Gives the buttons the images of the theme for the field's present state.

    2026-12-22: Problem: the search button lost an image that the application
    had set, and the cancel button kept its first image when the field became
    small or its window took the HUD look. Cause: the search button got the
    theme's image at each layout, whatever it showed, and the cancel button
    only when it was made. A button now follows the theme as long as it shows
    the image that it got from the theme last.
*/
- (void)_updateButtonImages
{
    var searchImage = [self currentValueForThemeAttribute:[self searchMenuTemplate] ? @"image-find" : @"image-search"],
        cancelImage = [self currentValueForThemeAttribute:@"image-cancel"],
        pressedImage = [self currentValueForThemeAttribute:@"image-cancel-pressed"];

    if ([_searchButton image] == _searchButtonImage && searchImage != _searchButtonImage)
    {
        [_searchButton setImage:searchImage];
        _searchButtonImage = searchImage;
    }

    if ([_cancelButton image] == _cancelButtonImage && cancelImage != _cancelButtonImage)
    {
        [_cancelButton setImage:cancelImage];
        _cancelButtonImage = cancelImage;
    }

    if ([_cancelButton alternateImage] == _cancelButtonPressedImage && pressedImage != _cancelButtonPressedImage)
    {
        [_cancelButton setAlternateImage:pressedImage];
        _cancelButtonPressedImage = pressedImage;
    }
}

// MARK: - Layout

/*!
    Returns the rectangle of the text being searched for, in the coordinate
    system of the field. A subclass can override it for a layout of its own.
*/
- (CGRect)searchTextBounds
{
    return [_cell _shownSearchTextRectForBounds:[self bounds]];
}

/*!
    Returns the rectangle of the search button, in the coordinate system of
    the field. A subclass can override it for a layout of its own.
*/
- (CGRect)searchButtonBounds
{
    return [_cell _shownSearchButtonRectForBounds:[self bounds]];
}

/*!
    Returns the rectangle of the cancel button, in the coordinate system of
    the field. A subclass can override it for a layout of its own.
*/
- (CGRect)cancelButtonBounds
{
    return [_cell cancelButtonRectForBounds:[self bounds]];
}

/*
    Returns where the cell draws its text, for the pointer's I-beam.
*/
- (CGRect)contentRectForBounds:(CGRect)bounds
{
    return [_cell titleRectForBounds:bounds];
}

/*!
    Returns a Boolean value that indicates whether the receiver centres its placeholder.
    @return \c YES if the search button and the placeholder are centred as one group while the receiver is not editing and has no value; otherwise \c NO. The default value is \c YES.
*/
- (BOOL)centersPlaceholder
{
    return _centersPlaceholder;
}

/*!
    Sets whether the receiver centres its placeholder.
    @param shouldCenter \c YES to centre the search button and the placeholder as one group while the receiver is not editing and has no value; \c NO to keep them at the leading edge.
*/
- (void)setCentersPlaceholder:(BOOL)shouldCenter
{
    shouldCenter = !!shouldCenter;

    if (_centersPlaceholder === shouldCenter)
        return;

    _centersPlaceholder = shouldCenter;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    var previousX = _searchButton ? CGRectGetMinX([_searchButton frame]) : 0.0;

    [super layoutSubviews];
    [self _updateButtonImages];
    [self _placeButtons];
    [self updateTrackingAreas];

    if (_animatesNextLayout && _searchButton)
        [self _animateSearchButtonFromX:previousX];

    _animatesNextLayout = NO;
}

- (void)_placeButtons
{
    if (_searchButton)
        [_searchButton setFrame:[self searchButtonBounds]];

    if (_cancelButton)
        [_cancelButton setFrame:[self cancelButtonBounds]];
}

/*
    Moves the search button and the placeholder from where they were to where
    they are now.

    2026-12-22: Apple documents that a field that centres its placeholder
    animates its contents to the edge as it gets the focus. Both are in their
    new places already, and the browser shows them on their way there, so
    nothing has to be undone if the animation is cut short.
*/
- (void)_animateSearchButtonFromX:(float)aPreviousX
{
    var distance = aPreviousX - CGRectGetMinX([_searchButton frame]);

    if (!CPDOMAvailable || distance === 0.0 || [[CPWorkspace sharedWorkspace] accessibilityDisplayShouldReduceMotion])
        return;

    var elements = [_searchButton._DOMElement, [self _cellDrawingElement:@"title" forCell:_cell]];

    for (var i = 0; i < elements.length; i++)
        if (elements[i] && elements[i].animate)
            elements[i].animate([{ transform: "translateX(" + distance + "px)" }, { transform: "none" }], { duration: CPSearchFieldCentringDuration, easing: "ease-out" });
}

// MARK: - Settings of the Cell

/*!
    Returns the menu template object used to dynamically construct the search pop-up icon menu.
    @return The current menu template.
*/
- (CPMenu)searchMenuTemplate
{
    return [_cell searchMenuTemplate];
}

/*!
    Sets the menu template object used to dynamically construct the receiver's pop-up icon menu.
    @param aMenu The menu template to use. See -[CPSearchFieldCell setSearchMenuTemplate:] for the tags of the items that stand for the recent searches.
*/
- (void)setSearchMenuTemplate:(CPMenu)aMenu
{
    [_cell setSearchMenuTemplate:aMenu];
}

/*!
    Returns a Boolean value indicating whether the receiver sends the search action message when the user clicks the search button (or presses return) or after each keystroke.
    @return \c YES if the action message is sent all at once when the user clicks the search button or presses return; otherwise, NO if the search string is sent after each keystroke. The default value is NO.
*/
- (BOOL)sendsWholeSearchString
{
    return [_cell sendsWholeSearchString];
}

/*!
    Sets whether the receiver sends the search action message when the user clicks the search button (or presses return) or after each keystroke.
    @param flag \c YES to send the action message all at once when the user clicks the search button or presses return; otherwise, NO to send the search string after each keystroke.
*/
- (void)setSendsWholeSearchString:(BOOL)flag
{
    [_cell setSendsWholeSearchString:flag];
}

/*!
    Returns a Boolean value indicating whether the receiver sends its action immediately upon being notified of changes to the search field text or after a brief pause.
    @return \c YES if the text field sends its action immediately upon notification of any changes to the search field; otherwise, NO.
*/
- (BOOL)sendsSearchStringImmediately
{
    return [_cell sendsSearchStringImmediately];
}

/*!
    Sets whether the text field sends its action message to the target immediately upon notification of any changes to the search field text or after a brief pause.
    @param flag \c YES to send the text field's action immediately upon notification of any changes to the search field; otherwise, NO if you want the text field to pause briefly before sending its action message. Pausing gives the user the opportunity to type more text into the search field before initiating the search.
*/
- (void)setSendsSearchStringImmediately:(BOOL)flag
{
    [_cell setSendsSearchStringImmediately:flag];
}

/*!
    Returns the maximum number of recent search strings to display in the custom search menu.
    @return The maximum number of search strings that can appear in the menu. This value is between 0 and 254.
*/
- (int)maximumRecents
{
    return [_cell maximumRecents];
}

/*!
    Sets the maximum number of search strings that can appear in the search menu.
    @param aCount The maximum number of search strings that can appear in the menu. This value can be between 0 and 254. Specifying a value less than 0 sets the value to the default, which is 10. Specifying a value greater than 254 sets the maximum to 254.
*/
- (void)setMaximumRecents:(int)aCount
{
    [_cell setMaximumRecents:aCount];
}

/*!
    Returns the list of recent search strings for the control.
    @return An array of \c CPString objects, each of which contains a search string either displayed in the search menu or from a recent autosave archive. If there have been no recent searches and no prior searches saved under an autosave name, this array may be empty.
 */
- (CPArray)recentSearches
{
    return [_cell recentSearches];
}

/*!
    Sets the list of recent search strings to list in the pop-up icon menu of the receiver.
    @param someSearches An array of CPString objects containing the search strings.
    You might use this method to set the recent list of searches from an archived copy.
*/
- (void)setRecentSearches:(CPArray)someSearches
{
    [_cell setRecentSearches:someSearches];
}

/*!
    Returns the key under which the prior list of recent search strings has been archived.
    @return The autosave name, which is used as a key in the standard user defaults to save the recent searches. The default value is nil, which causes searches not to be autosaved.
*/
- (CPString)recentsAutosaveName
{
    return [_cell recentsAutosaveName];
}

/*!
    Sets the autosave name under which the receiver automatically archives the list of recent search strings.
    @param aName The autosave name, which is used as a key in the standard user defaults to save the recent searches. If you specify nil or an empty string for this parameter, no autosave name is set and searches are not autosaved.
*/
- (void)setRecentsAutosaveName:(CPString)aName
{
    [_cell setRecentsAutosaveName:aName];
}

// MARK: - Text

/*
    Returns the text that the field shows. While the field is edited, that is
    the editor's: asking for -stringValue would make the typed text the value,
    and -abortEditing could no longer discard it.
*/
- (CPString)_shownString
{
    var editor = [self currentEditor];

    return (editor ? [editor string] : [self stringValue]) || @"";
}

/*
    Shows the cancel button if there is text, and ends the search if there is
    none.
*/
- (void)_updateForText
{
    var isEmpty = ![self _shownString];

    if (_cancelButton && [_cancelButton isHidden] !== isEmpty)
    {
        [_cancelButton setHidden:isEmpty];
        [self updateTrackingAreas];
    }

    if (isEmpty)
        [self _endSearching];
}

- (void)setObjectValue:(id)anObject
{
    [self _dropPendingSearch];
    [super setObjectValue:anObject];
    [self _updateForText];
}

/*! @ignore */
- (void)textDidChange:(CPNotification)aNotification
{
    var isChangeOfUser = [self _isNotificationFromCurrentEditor:aNotification];

    [super textDidChange:aNotification];

    /* The delegate and the observers know of the change by now, and one can have ended the editing. */
    if (!isChangeOfUser || ![self currentEditor])
        return;

    [self _updateForText];

    if (_isCancelling || [self sendsWholeSearchString])
        return;

    if ([self sendsSearchStringImmediately])
        [self _sendPartialString];
    else
        [self _sendPartialStringAfterPause];
}

/*!
    Discards the text typed since the last change of the value, and the
    search for it.
    @ignore
*/
- (BOOL)abortEditing
{
    if (![self currentEditor])
        return NO;

    [self _dropPendingSearch];
    [super abortEditing];
    [self _updateForText];

    return YES;
}

/*
    The search button and the placeholder move as editing begins and ends.
*/
- (void)_fieldEditorSessionDidBegin
{
    _animatesNextLayout = YES;
    [super _fieldEditorSessionDidBegin];
}

- (void)_fieldEditorSessionDidEnd
{
    _animatesNextLayout = YES;
    [super _fieldEditorSessionDidEnd];
}

/*
    A table view that edits a cell takes the text of its text field into the
    field editor.

    2026-12-22: A search field in a table row is edited by itself, as it has
    buttons to press and searches as the user types.
*/
- (BOOL)_isEditedByTableView
{
    return NO;
}

/*
    The field editor asks whether to keep the text out of the browser's
    AutoFill.

    2026-12-22: Safari guesses from the page which <input> elements belong to
    a sign-in form, and can offer passwords in them; see
    -[_CPFieldEditor _inputElementTagName]. What a user searches for is not a
    user name or a password.
*/
- (BOOL)_excludesTextFromAutoFill
{
    return YES;
}

// MARK: - Sending a Search

+ (double)_keyboardDelayForPartialSearchString:(CPString)string
{
    return (6 - MIN([string length], 4)) / 10;
}

/*!
    Sends the action for the whole text, when the user presses Return or the
    search button or chooses a recent search. The text becomes the newest
    recent search if there is a search menu template.
    @return YES if the action was sent
*/
/*
    2026-12-22: Problem: this method returned nothing. Cause: it had no return
    statement; -[CPControl sendAction:to:] says whether the action was sent.
*/
- (BOOL)sendAction:(SEL)anAction to:(id)anObject
{
    [self _dropPendingSearch];
    [self _startSearching];
    [_cell _addRecentSearch:[self stringValue]];

    return [super sendAction:anAction to:anObject];
}

/*
    Sends the action for the text typed so far, which is not a recent search
    yet: the user can still be typing.
*/
- (void)_sendPartialString
{
    [self _dropPendingSearch];
    [self _startSearching];
    [super sendAction:[self action] to:[self target]];
}

/*
    The pause is shorter for a longer text, which finds less.

    2026-12-22: The search is still sent if the focus moves during the pause,
    because the text stays in the field.
*/
- (void)_sendPartialStringAfterPause
{
    [_partialStringTimer invalidate];

    _partialStringTimer = [CPTimer scheduledTimerWithTimeInterval:[CPSearchField _keyboardDelayForPartialSearchString:[self _shownString]]
                                                           target:self
                                                         selector:@selector(_sendPartialString)
                                                         userInfo:nil
                                                          repeats:NO];
}

- (void)_dropPendingSearch
{
    [_partialStringTimer invalidate];
    _partialStringTimer = nil;
}

- (void)viewWillMoveToWindow:(CPWindow)aWindow
{
    if (aWindow !== [self window])
        [self _dropPendingSearch];

    [super viewWillMoveToWindow:aWindow];
}

/*
    Tells the delegate that the user is searching, before the first action
    with a text is sent.
*/
- (void)_startSearching
{
    if (_isSearching || ![self stringValue])
        return;

    _isSearching = YES;

    if ([_delegate respondsToSelector:@selector(searchFieldDidStartSearching:)])
        [_delegate searchFieldDidStartSearching:self];
}

- (void)_endSearching
{
    if (!_isSearching)
        return;

    _isSearching = NO;

    if ([_delegate respondsToSelector:@selector(searchFieldDidEndSearching:)])
        [_delegate searchFieldDidEndSearching:self];
}

// MARK: - Cancelling

/*!
    Clears the text and sends the action at once, so that the target shows
    everything again. The cancel button and Escape send it. A field without
    text, or one that cannot be edited, passes it on to the next responder,
    such as a panel or a popover, which it closes.
*/
/*
    2026-12-22: Problem: the field gave up its focus when it was cancelled.
    Apple documents that the cancel button sends delete: to the text, which
    keeps the focus, so that the user can type the next search.

    The change is the user's, so it goes through the field editor, which asks
    and tells the delegate. The editor leaves the editing commands of a key
    press from the browser, -delete: among them, to the browser. Escape
    deletes nothing there, so the editor is told to replace the text.
*/
- (void)cancelOperation:(id)sender
{
    if (![self isEditable] || ![self _shownString])
    {
        [[self nextResponder] tryToPerform:_cmd with:sender];
        return;
    }

    var editor = [self currentEditor];

    if (editor)
    {
        _isCancelling = YES;

        try
        {
            if ([editor respondsToSelector:@selector(_replaceCharactersInRange:withTypedString:)])
                [editor _replaceCharactersInRange:CPMakeRange(0, [[editor string] length]) withTypedString:@""];
            else
            {
                [editor selectAll:self];
                [editor delete:self];
            }
        }
        finally
        {
            _isCancelling = NO;
        }
    }
    else
        [self setStringValue:@""];

    /* The delegate can have refused the change. */
    if (![self _shownString])
        [self sendAction:[self action] to:[self target]];
}

/*!
    The delegate gets a command of the field editor first. Escape then clears
    the text, if there is any.
    @ignore
*/
- (BOOL)textView:(CPText)aTextView doCommandBySelector:(SEL)aSelector
{
    if ([super textView:aTextView doCommandBySelector:aSelector])
        return YES;

    if (aSelector !== @selector(cancelOperation:) || ![self isEditable] || ![aTextView string])
        return NO;

    [self cancelOperation:aTextView];

    return YES;
}

// MARK: - Search Menu

/*
    Opens the search menu under the field. The field is edited while the menu
    is open, so that the choice of a recent search replaces the text.
*/
- (void)_openSearchMenu
{
    [self selectText:self];

    var menu = [_cell _makeSearchMenu];

    if (![menu numberOfItems])
        return;

    [menu setDelegate:self];
    [self _popUpSearchMenu:menu];
}

- (void)_popUpSearchMenu:(CPMenu)aMenu
{
    var offset = [self currentValueForThemeAttribute:@"search-menu-offset"],
        location = CGPointMake(offset.x, CGRectGetHeight([self bounds]) + offset.y);

    [aMenu popUpMenuPositioningItem:nil atLocation:location inView:self callback:nil];
}

/*! @ignore */
- (void)menuDidClose:(CPMenu)aMenu
{
    [self selectText:self];
}

/*
    Searches for aString, which the user chose from the recent searches.
*/
- (void)_searchForString:(CPString)aString
{
    var editor = [self currentEditor];

    if (editor && [self isEditable])
    {
        [self _setEditedString:aString];
        [editor selectAll:self];
        [self _takeStringFromFieldEditor];
        [self _updateForText];
    }
    else
    {
        [self setStringValue:aString];
        [self selectText:self];
    }

    [self sendAction:[self action] to:[self target]];
}

/*!
    Command-Down Arrow opens the search menu while the field is edited, as
    Apple documents. On systems without a Command key it is Control-Down
    Arrow.
    @ignore
*/
- (BOOL)performKeyEquivalent:(CPEvent)anEvent
{
    var editor = [self currentEditor];

    if (editor
        && [[self window] firstResponder] === editor
        && [self searchMenuTemplate]
        && [anEvent _triggersKeyEquivalent:CPDownArrowFunctionKey withModifierMask:CPCommandKeyMask])
    {
        [self _openSearchMenu];
        return YES;
    }

    return [super performKeyEquivalent:anEvent];
}

// MARK: - Pointer

/*
    The buttons take no presses themselves: the field gets them, and passes
    them on in -mouseDown:. So a press on a button also gives the field the
    focus. The field editor gets its own presses.
*/
- (CPView)hitTest:(CGPoint)aPoint
{
    var view = [super hitTest:aPoint];

    return ([view isDescendantOf:_searchButton] || [view isDescendantOf:_cancelButton]) ? self : view;
}

- (void)mouseDown:(CPEvent)anEvent
{
    var point = [self convertPoint:[anEvent locationInWindow] fromView:nil];

    if ([self isEnabled])
    {
        if (_searchButton && CGRectContainsPoint([self searchButtonBounds], point))
            return [self _searchButtonWasPressed:anEvent];

        if (_cancelButton && ![_cancelButton isHidden] && CGRectContainsPoint([self cancelButtonBounds], point))
            return [_cancelButton mouseDown:anEvent];
    }

    [super mouseDown:anEvent];
}

/*
    Apple documents that the search button opens the search menu if there is
    a template, and otherwise sends the field's action. A search button that
    has an action of its own sends that.
*/
- (void)_searchButtonWasPressed:(CPEvent)anEvent
{
    if ([self searchMenuTemplate])
        [self _openSearchMenu];
    else if ([_searchButton action])
        [_searchButton mouseDown:anEvent];
    else
    {
        [self selectText:self];
        [self sendAction:[self action] to:[self target]];
    }
}

// MARK: - Bindings

- (void)unbind:(CPString)aBinding
{
    [super unbind:aBinding];

    // our CPPredicateBinding binder adds a binding to the value.
    // this private binding has to be also removed
    if (aBinding === CPPredicateBinding)
        [[[self class] _binderClassForBinding:aBinding] unbind:CPValueBinding forObject:self];
}

@end

// MARK: -

@implementation CPSearchField (CPTrackingArea)
{
    CPTrackingArea      _searchButtonTrackingArea;
    CPTrackingArea      _cancelButtonTrackingArea;
}

- (void)updateTrackingAreas
{
    if (_searchButtonTrackingArea)
    {
        [self removeTrackingArea:_searchButtonTrackingArea];
        _searchButtonTrackingArea = nil;
    }

    if (_cancelButtonTrackingArea)
    {
        [self removeTrackingArea:_cancelButtonTrackingArea];
        _cancelButtonTrackingArea = nil;
    }

    if (_searchButton)
    {
        _searchButtonTrackingArea = [[CPTrackingArea alloc] initWithRect:[_searchButton frame]
                                                                 options:CPTrackingCursorUpdate | CPTrackingActiveInKeyWindow
                                                                   owner:self
                                                                userInfo:@{ @"isButton": YES }];

        [self addTrackingArea:_searchButtonTrackingArea];
    }

    if (_cancelButton && ![_cancelButton isHidden])
    {
        _cancelButtonTrackingArea = [[CPTrackingArea alloc] initWithRect:[_cancelButton frame]
                                                                 options:CPTrackingCursorUpdate | CPTrackingActiveInKeyWindow
                                                                   owner:self
                                                                userInfo:@{ @"isButton": YES }];

        [self addTrackingArea:_cancelButtonTrackingArea];
    }

    [super updateTrackingAreas];
}

- (void)cursorUpdate:(CPEvent)anEvent
{
    if ([[[anEvent trackingArea] userInfo] objectForKey:@"isButton"])
        [[CPCursor arrowCursor] set];
    else
        [super cursorUpdate:anEvent];
}

@end

// MARK: -

var CPCentersPlaceholderKey = @"CPCentersPlaceholderKey";

@implementation CPSearchField (CPCoding)

- (void)encodeWithCoder:(CPCoder)aCoder
{
    /*
        2026-11-27: archiving a search field changed the order of its subviews. The buttons
        are not archived, because the decoded field creates its own, so they are removed
        for the encode. They were then added back search button first, but -_makeButtons adds
        the cancel button first, so the archived field no longer matched its decoded copy. The
        subviews are now restored exactly as they were, which also keeps the place of a
        button an application set with -setSearchButton: or -setCancelButton:.
    */
    var subviews = [[self subviews] copy];

    [_searchButton removeFromSuperview];
    [_cancelButton removeFromSuperview];

    [super encodeWithCoder:aCoder];

    [self setSubviews:subviews];

    [aCoder encodeBool:_centersPlaceholder forKey:CPCentersPlaceholderKey];
}

/*
    2026-12-22: Problem: a decoded search field had a rounded bezel and could
    be edited, whatever had been archived. Cause: it was set up again as a new
    field is. The cell holds these settings, and only the buttons are made
    again.
*/
- (id)initWithCoder:(CPCoder)aCoder
{
    self = [super initWithCoder:aCoder];

    if (self)
    {
        /*
            Archives made before the property existed have no value for it; AppKit's default
            applies.
        */
        _centersPlaceholder = [aCoder containsValueForKey:CPCentersPlaceholderKey] ? [aCoder decodeBoolForKey:CPCentersPlaceholderKey] : YES;

        [self _makeButtons];
    }

    return self;
}

@end

@implementation _CPSearchFieldPredicateBinder : CPBinder
{
    CPArrayController  _controller;
    CPString           _predicateFormat;
}

- (void)setValue:(id)aValue forBinding:(CPString)aBinding
{
    if (aBinding === CPPredicateBinding)
    {
        var options = [_info objectForKey:CPOptionsKey];

        _controller = [_info objectForKey:CPObservedObjectKey];
        _predicateFormat = [options objectForKey:"CPPredicateFormat"];
        [_source bind:CPValueBinding toObject:self withKeyPath:"searchFieldValue" options:nil];
    }
}

- (void)setSearchFieldValue:(CPString)aValue
{
    var destination = [_info objectForKey:CPObservedObjectKey],
        keyPath     = [_info objectForKey:CPObservedKeyPathKey];

    [self suppressSpecificNotificationFromObject:destination keyPath:keyPath];

    if (aValue)
    {
        var values       = @[],
            formatString = _predicateFormat.replace(/\$value/g, function(x) {[values addObject:aValue]; return "%@";});

        [_controller setFilterPredicate:[CPPredicate predicateWithFormat:formatString argumentArray:values]];
    }
    else
        [_controller setFilterPredicate:nil];

    [self unsuppressSpecificNotificationFromObject:destination keyPath:keyPath];
}

- (CPString)searchFieldValue
{
    return [_source stringValue];
}

@end

