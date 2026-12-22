/*
 * CPComboBox.j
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

@import "CPText.j"
@import "CPTextField.j"
@import "CPComboBoxCell.j"


// TODO : should conform to protocol CPTextFieldDelegate
@protocol CPComboBoxDelegate <CPObject>

@optional
- (void)comboBoxSelectionIsChanging:(CPNotification)aNotification;
- (void)comboBoxSelectionDidChange:(CPNotification)aNotification;
- (void)comboBoxWillPopUp:(CPNotification)aNotification;
- (void)comboBoxWillDismiss:(CPNotification)aNotification;

@end

@protocol CPComboBoxDataSource <CPObject>

@optional
- (CPString)comboBox:(CPComboBox)aComboBox completedString:(CPString)uncompletedString;
- (id)comboBox:(CPComboBox)aComboBox objectValueForItemAtIndex:(int)index;
- (int)comboBox:(CPComboBox)aComboBox indexOfItemWithStringValue:(CPString)stringValue;
- (int)numberOfItemsInComboBox:(CPComboBox)aComboBox;

@end

CPComboBoxSelectionDidChangeNotification  = @"CPComboBoxSelectionDidChangeNotification";
CPComboBoxSelectionIsChangingNotification = @"CPComboBoxSelectionIsChangingNotification";
CPComboBoxWillDismissNotification         = @"CPComboBoxWillDismissNotification";
CPComboBoxWillPopUpNotification           = @"CPComboBoxWillPopUpNotification";


/*!
    @ingroup appkit
    @class CPComboBox

    A text field with a pop-up list of items: the user types a value or
    chooses it from the list. The items, the list and the completion of a
    typed text are those of its cell; see CPComboBoxCell, which describes the
    methods that the combo box shares with it.

    To let the user enter only an item, refuse any other text in the
    delegate's -control:textShouldEndEditing:.
*/
/*
    2026-12-22: The combo box had a setting of its own, -setForceSelection:,
    that put the last item back in place of any other text. Canonical AppKit
    has no such setting: NSComboBox leaves the question to the delegate, as
    every text field does. The setting is gone, and with it the methods that
    canonical AppKit keeps private.
*/
@implementation CPComboBox : CPTextField
{
    BOOL        _isGivingUpFocus;
    CPString    _stringToComplete;
}

+ (CPString)defaultThemeClass
{
    return "combobox";
}

+ (CPDictionary)themeAttributes
{
    return @{
                @"popup-button-size": CGSizeMake(21.0, 29.0),
                @"border-inset": CGInsetMake(3.0, 3.0, 3.0, 3.0)
            };
}

+ (Class)_binderClassForBinding:(CPString)aBinding
{
    if (aBinding === CPContentBinding || aBinding === CPContentValuesBinding)
        return [_CPComboBoxContentBinder class];

    return [super _binderClassForBinding:aBinding];
}

/*!
    Returns the class of the cell that a new combo box uses: CPComboBoxCell.
*/
+ (Class)cellClass
{
    return [CPComboBoxCell class];
}

/*
    2026-12-01: The initializer set the active theme on the receiver, which
    already had it. A theme set on a view is now kept, not inherited, so the
    call would fix the combo box to the theme in force when it was made,
    through every later theme switch. The receiver inherits its theme.
*/
- (id)initWithFrame:(CGRect)aFrame
{
    self = [super initWithFrame:aFrame];

    if (self)
    {
        [self setBezeled:YES];
        [self setEditable:YES];
    }

    return self;
}

// MARK: Setting Display Attributes

- (BOOL)hasVerticalScroller
{
    return [_cell hasVerticalScroller];
}

- (void)setHasVerticalScroller:(BOOL)flag
{
    [_cell setHasVerticalScroller:flag];
}

- (CGSize)intercellSpacing
{
    return [_cell intercellSpacing];
}

- (void)setIntercellSpacing:(CGSize)aSize
{
    [_cell setIntercellSpacing:aSize];
}

- (BOOL)isButtonBordered
{
    return [_cell isButtonBordered];
}

- (void)setButtonBordered:(BOOL)flag
{
    [_cell setButtonBordered:flag];
}

- (float)itemHeight
{
    return [_cell itemHeight];
}

- (void)setItemHeight:(float)itemHeight
{
    [_cell setItemHeight:itemHeight];
}

- (int)numberOfVisibleItems
{
    return [_cell numberOfVisibleItems];
}

- (void)setNumberOfVisibleItems:(int)visibleItems
{
    [_cell setNumberOfVisibleItems:visibleItems];
}

/*
    The theme gives the button its size and its look by a theme state of the
    control, which follows the cell's setting.
*/
- (void)_takeButtonStateFromCell
{
    if ([_cell isButtonBordered])
        [self setThemeState:CPComboBoxStateButtonBordered];
    else
        [self unsetThemeState:CPComboBoxStateButtonBordered];
}

- (void)_takeThemeStatesFromCell
{
    [super _takeThemeStatesFromCell];
    [self _takeButtonStateFromCell];
}

/*! @ignore */
- (void)updateCell:(CPCell)aCell
{
    [self _takeButtonStateFromCell];
    [super updateCell:aCell];
}

// MARK: Setting a Data Source

- (id <CPComboBoxDataSource>)dataSource
{
    return [_cell dataSource];
}

/*!
    Sets the object that gives the combo box its items while -usesDataSource
    is YES. Of the methods of CPComboBoxDataSource it needs
    -numberOfItemsInComboBox: and -comboBox:objectValueForItemAtIndex:.
*/
- (void)setDataSource:(id <CPComboBoxDataSource>)aSource
{
    [_cell setDataSource:aSource];
}

- (BOOL)usesDataSource
{
    return [_cell usesDataSource];
}

- (void)setUsesDataSource:(BOOL)flag
{
    [_cell setUsesDataSource:flag];
}

// MARK: Working with an Internal List

- (void)addItemsWithObjectValues:(CPArray)objects
{
    [_cell addItemsWithObjectValues:objects];
}

- (void)addItemWithObjectValue:(id)anObject
{
    [_cell addItemWithObjectValue:anObject];
}

- (void)insertItemWithObjectValue:(id)anObject atIndex:(int)anIndex
{
    [_cell insertItemWithObjectValue:anObject atIndex:anIndex];
}

- (CPArray)objectValues
{
    return [_cell objectValues];
}

- (void)removeAllItems
{
    [_cell removeAllItems];
}

- (void)removeItemAtIndex:(int)index
{
    [_cell removeItemAtIndex:index];
}

- (void)removeItemWithObjectValue:(id)anObject
{
    [_cell removeItemWithObjectValue:anObject];
}

- (int)numberOfItems
{
    return [_cell numberOfItems];
}

// MARK: Manipulating the Displayed List

- (int)indexOfItemWithObjectValue:(id)anObject
{
    return [_cell indexOfItemWithObjectValue:anObject];
}

- (id)itemObjectValueAtIndex:(int)index
{
    return [_cell itemObjectValueAtIndex:index];
}

- (void)noteNumberOfItemsChanged
{
    [_cell noteNumberOfItemsChanged];
}

- (void)reloadData
{
    [_cell reloadData];
}

- (void)scrollItemAtIndexToTop:(int)index
{
    [_cell scrollItemAtIndexToTop:index];
}

- (void)scrollItemAtIndexToVisible:(int)index
{
    [_cell scrollItemAtIndexToVisible:index];
}

// MARK: Manipulating the Selection

- (void)deselectItemAtIndex:(int)index
{
    [_cell deselectItemAtIndex:index];
}

- (int)indexOfSelectedItem
{
    return [_cell indexOfSelectedItem];
}

- (id)objectValueOfSelectedItem
{
    return [_cell objectValueOfSelectedItem];
}

- (void)selectItemAtIndex:(int)index
{
    [_cell selectItemAtIndex:index];
}

- (void)selectItemWithObjectValue:(id)anObject
{
    [_cell selectItemWithObjectValue:anObject];
}

// MARK: Completing the Text Field

- (BOOL)completes
{
    return [_cell completes];
}

- (void)setCompletes:(BOOL)flag
{
    [_cell setCompletes:flag];
}

// MARK: Opening and Closing the List

/*
    Opens the list at the item of the text. Without a text it opens at the
    item that is selected, for example in code.

    2026-12-22: The text of the field editor is read from the editor:
    -stringValue would make the typed text the value, and abortEditing could
    no longer discard it.

    Note the offset is 1 less than the width of the border, because the outer
    edge of the focus ring there is very transparent and it looks better if
    the list is closer.
*/
- (void)_popUpList
{
    _isGivingUpFocus = NO;

    [_cell _popUpListRelativeToRect:[self bounds] inView:self offset:[self currentValueForThemeAttribute:@"border-inset"].bottom - 1];

    var editor = [self currentEditor],
        string = editor ? [editor string] : [self stringValue];

    if (string)
        [_cell _selectItemWithString:string];
}

/*
    Closes the list because the combo box gives up its focus.

    2026-12-21: The list otherwise closes a moment after an item in it was
    pressed, so that the item shows its highlight; here it closes now. If
    the list is closing already, because an observer of its closing moved
    the focus, the flag stays set until the list has closed.
*/
- (void)_closeListGivingUpFocus
{
    if (![_cell _isListVisible])
        return;

    var list = [_cell _list];

    _isGivingUpFocus = YES;

    [list setListWasClicked:NO];
    [list setItemWasClicked:NO];
    [list close];
}

/*
    Opens or closes the list. Opening it gives the combo box the focus, and a
    session with the field editor that is going on goes on.
*/
- (void)_popUpButtonWasClicked
{
    if (![self isEnabled])
        return;

    if ([_cell _isListVisible])
        [[_cell _list] close];
    else
    {
        if (![self currentEditor])
            [[self window] makeFirstResponder:self];

        [self _popUpList];
    }
}

/*
    Makes the selected item of the list the value of the combo box. Returns NO
    if none is selected.

    2026-12-21: While the combo box is edited, the item goes into the field
    editor, with its text selected, and becomes the value from there: setting
    the value itself would end the editing, and the next key would have
    nowhere to go.
*/
- (BOOL)_takeStringValueFromList
{
    var string = [_cell _stringOfSelectedItem],
        editor = [self currentEditor];

    if (string === nil)
        return NO;

    if (editor)
    {
        /*
            2026-12-21: The text is taken here, not by -validateEditing, which
            takes nothing from a field that is not editable. The user chooses
            items in such a combo box all the same.
        */
        [self _setEditedString:string];
        [editor selectAll:nil];
        [self _takeStringFromFieldEditor];
    }
    else
        [self setStringValue:string];

    [self _reverseSetBinding];

    return YES;
}

// MARK: What the Cell Tells of Its List

/*
    Tells the delegate, if it has the method aSelector, and then the
    observers of aName.
*/
- (void)_postNotificationName:(CPString)aName delegateSelector:(SEL)aSelector
{
    if ([_delegate respondsToSelector:aSelector])
        [_delegate performSelector:aSelector withObject:[[CPNotification alloc] initWithName:aName object:self userInfo:nil]];

    [[CPNotificationCenter defaultCenter] postNotificationName:aName object:self];
}

- (void)_listSelectionIsChanging
{
    [self _postNotificationName:CPComboBoxSelectionIsChangingNotification delegateSelector:@selector(comboBoxSelectionIsChanging:)];
}

- (void)_listSelectionDidChange
{
    [self _postNotificationName:CPComboBoxSelectionDidChangeNotification delegateSelector:@selector(comboBoxSelectionDidChange:)];
}

- (void)_listWillPopUp
{
    [self _postNotificationName:CPComboBoxWillPopUpNotification delegateSelector:@selector(comboBoxWillPopUp:)];
}

- (void)_listWillDismiss
{
    [self _postNotificationName:CPComboBoxWillDismissNotification delegateSelector:@selector(comboBoxWillDismiss:)];
}

/*
    The list has closed. The combo box then has the focus, unless the list
    closed because the combo box is giving it up.

    2026-12-21: While the combo box is edited, the focus is the field
    editor's. Making the combo box the first responder would end the editing
    and start it again.
*/
- (void)_listDidDismiss
{
    var isGivingUpFocus = _isGivingUpFocus;

    _isGivingUpFocus = NO;

    if (!isGivingUpFocus)
        [[self window] makeFirstResponder:[self currentEditor] || self];
}

/*
    The user chose an item.
*/
- (void)_listItemWasClicked
{
    [self _takeStringValueFromList];
    [self sendAction:[self action] to:[self target]];
}

// MARK: CPTextField Delegate Methods and Overrides

/*
    Returns NO: in a table view the combo box becomes first responder and
    edits for itself.

    2026-12-22: The cell has the items, the list and the completion of the
    text, but the pop-up button is a view of the control, and the keys of the
    list come through the control. A table view that edited the cell would
    show a combo box whose list does not open.
*/
- (BOOL)_isEditedByTableView
{
    return NO;
}

/*
    The field editor asks whether to keep the text out of the browser's
    AutoFill.

    2026-12-22: Problem: Safari showed its password button in a combo box and
    offered to suggest a password. Cause: Safari guesses from the page which
    <input> elements belong to a sign-in form, and the text was edited in
    one; see -[_CPFieldEditor _inputElementTagName]. In canonical AppKit a
    combo box holds a user name or a password only if its contentType says so
    (NSTextContent), which is nil by default. Cappuccino has no contentType
    yet; once it has, that decides here.
*/
- (BOOL)_excludesTextFromAutoFill
{
    return YES;
}

/*! @ignore */
- (BOOL)sendAction:(SEL)anAction to:(id)anObject
{
    // When the action is sent, be sure to get the value and close the list.
    // This covers the case where the action is triggered by pressing a key
    // that triggers the text field action.

    if ([_cell _isListVisible])
    {
        [self _takeStringValueFromList];
        [[_cell _list] close];
    }

    return [super sendAction:anAction to:anObject];
}

/*!
    Notes the text to complete: completion is attempted only when characters
    are added at the end, by typing or pasting, and not when some are
    deleted.

    2026-12-21: The field editor asks here before each change the user makes
    and posts the change once it is made. The text is noted now, because the
    posted change no longer says where the characters went. It is cleared
    first, because a formatter that puts a text of its own in place of the
    change posts that text before super returns.
    @ignore
*/
- (BOOL)textView:(CPText)aTextView shouldChangeTextInRange:(CPRange)aRange replacementString:(CPString)aString
{
    _stringToComplete = nil;

    if (![super textView:aTextView shouldChangeTextInRange:aRange replacementString:aString])
        return NO;

    var string = [aTextView string];

    if ([self completes] && aString.length > 0 && CPMaxRange(aRange) === string.length)
        _stringToComplete = string.substring(0, aRange.location) + aString;

    return YES;
}

/*!
    Completes the text and, while the list shows, selects its item there,
    before the delegate and the value binding get the change.
    @ignore
*/
- (void)textDidChange:(CPNotification)aNotification
{
    if ([self _isNotificationFromCurrentEditor:aNotification])
    {
        [self _completeEditedString];

        if ([_cell _isListVisible])
            [_cell _selectItemWithString:[[self currentEditor] string]];
    }

    [super textDidChange:aNotification];
}

/*!
    The delegate gets a command of the field editor first, then the list.

    2026-12-21: Down opens the list. The other commands are the list's only
    while it shows.
    @ignore
*/
- (BOOL)textView:(CPText)aTextView doCommandBySelector:(SEL)aSelector
{
    if ([super textView:aTextView doCommandBySelector:aSelector])
        return YES;

    if ([_cell _isListVisible])
        return [_cell _performListCommand:aSelector];

    if (aSelector !== @selector(moveDown:))
        return NO;

    [self _popUpList];

    return YES;
}

/*!
    While the list shows, its keys go to it before a default button or any
    other view can take them as key equivalents.

    2026-12-21: Return goes through the field editor, so that the delegate
    is asked about it, and so that it ends editing if no item is selected.
    @ignore
*/
- (BOOL)performKeyEquivalent:(CPEvent)anEvent
{
    var editor = [self currentEditor];

    if ([_cell _isListVisible] && [[self window] firstResponder] === (editor || self))
    {
        if (editor && [anEvent charactersIgnoringModifiers] === CPCarriageReturnCharacter)
        {
            [editor doCommandBySelector:@selector(insertNewline:)];
            return YES;
        }

        if ([[_cell _list] performKeyEquivalent:anEvent])
            return YES;
    }

    return [super performKeyEquivalent:anEvent];
}

/*! @ignore */
- (void)textDidEndEditing:(CPNotification)aNotification
{
    if ([self _isNotificationFromCurrentEditor:aNotification])
        [self _closeListGivingUpFocus];

    [super textDidEndEditing:aNotification];
}

/*!
    Closes the list as well.
    @ignore
*/
- (BOOL)abortEditing
{
    if (![self currentEditor])
        return NO;

    [self _closeListGivingUpFocus];

    return [super abortEditing];
}

/*
    Puts aString into the field editor in place of the text being edited.

    2026-12-21: The editor posts no change for text that code puts in, so the
    cell is told here, to show or hide the placeholder.
*/
- (void)_setEditedString:(CPString)aString
{
    [[self currentEditor] setString:aString];
    [[self _editingCell] _fieldEditorTextDidChange:nil];
}

/*
    Completes the text being edited if characters were just added at its end,
    and selects the characters that the completion added, so that typing on
    replaces them.
*/
- (void)_completeEditedString
{
    var editor = [self currentEditor],
        string = [editor string],
        isCompletable = string === _stringToComplete;

    _stringToComplete = nil;

    if (!isCompletable)
        return;

    var completedString = [_cell completedString:string];

    if (!completedString || !(completedString.length > string.length))
        return;

    [self _setEditedString:completedString];
    [editor setSelectedRange:CPMakeRange(string.length, completedString.length - string.length)];
}

// MARK: Pop Up Button Layout

- (CGRect)_popUpButtonRectForBounds:(CGRect)bounds
{
    var borderInset = [self currentValueForThemeAttribute:@"border-inset"],
        buttonSize = [self currentValueForThemeAttribute:@"popup-button-size"];

    bounds.origin.x = CGRectGetMaxX(bounds) - borderInset.right - buttonSize.width;
    bounds.origin.y += borderInset.top;

    bounds.size.width = buttonSize.width;
    bounds.size.height = buttonSize.height;

    return bounds;
}

- (CGRect)rectForEphemeralSubviewNamed:(CPString)aName
{
    if (aName === "popup-button-view")
        return [self _popUpButtonRectForBounds:[self bounds]];

    return [super rectForEphemeralSubviewNamed:aName];
}

- (CPView)createEphemeralSubviewNamed:(CPString)aName
{
    if (aName === "popup-button-view")
        return [[_CPComboBoxPopUpButton alloc] initWithFrame:CGRectMakeZero() comboBox:self];

    return [super createEphemeralSubviewNamed:aName];
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    [self layoutEphemeralSubviewNamed:@"popup-button-view"
                           positioned:CPWindowAbove
      relativeToEphemeralSubviewNamed:@"content-view"];
}

@end

@implementation CPComboBox (Bindings)

/*
    Sets the items for the content values binding, which takes the place of a
    data source.
*/
- (void)_setContentValues:(CPArray)anArray
{
    [self setUsesDataSource:NO];
    [_cell _setItems:anArray];
}

/*
    Sets the items for the content binding: the descriptions of its objects.
*/
- (void)_setContent:(CPArray)anArray
{
    [self _setContentValues:[anArray arrayByApplyingBlock:function(object)
    {
        return [object description];
    }]];
}

@end


/*
    This class is only used for CPContentBinding and CPContentValuesBinding.
*/
@implementation _CPComboBoxContentBinder : CPBinder

- (void)setValueFor:(CPString)aBinding
{
    var destination = [_info objectForKey:CPObservedObjectKey],
        keyPath = [_info objectForKey:CPObservedKeyPathKey],
        options = [_info objectForKey:CPOptionsKey],
        newValue = [destination valueForKeyPath:keyPath],
        isPlaceholder = CPIsControllerMarker(newValue);

    [_source removeAllItems];

    if (isPlaceholder)
    {
        // By default the placeholders will all result in an empty list
        switch (newValue)
        {
            case CPMultipleValuesMarker:
                newValue = [options objectForKey:CPMultipleValuesPlaceholderBindingOption] || [];
                break;

            case CPNoSelectionMarker:
                newValue = [options objectForKey:CPNoSelectionPlaceholderBindingOption] || [];
                break;

            case CPNotApplicableMarker:
                if ([options objectForKey:CPRaisesForNotApplicableKeysBindingOption])
                    [CPException raise:CPGenericException
                                reason:@"can't transform non applicable key on: " + _source + " value: " + newValue];

                newValue = [options objectForKey:CPNotApplicablePlaceholderBindingOption] || [];
                break;

            case CPNullMarker:
                newValue = [options objectForKey:CPNullPlaceholderBindingOption] || [];
                break;
        }

        if (![newValue isKindOfClass:[CPArray class]])
            newValue = [];
    }
    else
        newValue = [self transformValue:newValue withOptions:options];

    switch (aBinding)
    {
        case CPContentBinding:
            [_source _setContent:newValue];
            break;

        case CPContentValuesBinding:
            [_source _setContentValues:newValue];
            break;
    }
}

@end

@implementation _CPComboBoxPopUpButton : CPView
{
    CPComboBox _comboBox;
}

- (id)initWithFrame:(CGRect)aFrame comboBox:(CPComboBox)aComboBox
{
    self = [super initWithFrame:aFrame];

    if (self)
        _comboBox = aComboBox;

    return self;
}

- (void)mouseDown:(CPEvent)theEvent
{
    [_comboBox _popUpButtonWasClicked];
}

- (BOOL)acceptsFirstResponder
{
    return NO;
}

@end
