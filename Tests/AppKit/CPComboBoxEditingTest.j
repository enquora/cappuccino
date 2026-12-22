/*
 *  CPComboBoxEditingTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-21.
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
    Tests of a combo box that is edited with the window's field editor: the
    keys of its list, the completion of typed text, the choice of an item,
    forced selection, and the end of editing while the list shows. The tests
    need no DOM. A window shows only with a DOM, so the list's panel here
    keeps for itself whether it shows.
*/

@import <AppKit/AppKit.j>

@class _CPComboBoxEditingTestDelegate
@class _CPComboBoxEditingTestList
@class _CPComboBoxEditingTestModel
@class _CPComboBoxEditingTestPanel
@class _CPComboBoxEditingTestTarget
@class _CPComboBoxEditingTestUppercaseFormatter

@implementation CPComboBoxEditingTest : OJTestCase
{
    CPWindow                        theWindow;
    CPComboBox                      comboBox;
    CPTextField                     otherField;
    CPText                          editor;
    _CPComboBoxEditingTestList      list;
    _CPComboBoxEditingTestDelegate  delegate;
    _CPComboBoxEditingTestTarget    target;
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];

    /* Titled, so that it can become the key window. */
    theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 200.0) styleMask:CPTitledWindowMask];
    [theWindow makeKeyWindow];

    comboBox = [[CPComboBox alloc] initWithFrame:CGRectMake(10.0, 10.0, 200.0, 29.0)];
    [comboBox addItemsWithObjectValues:[@"Alpha", @"Beta", @"Gamma"]];
    [comboBox setStringValue:@"Alpha"];
    [[theWindow contentView] addSubview:comboBox];

    otherField = [[CPTextField alloc] initWithFrame:CGRectMake(10.0, 50.0, 200.0, 29.0)];
    [otherField setEditable:YES];
    [otherField setStringValue:@"Other"];
    [[theWindow contentView] addSubview:otherField];

    list = [[_CPComboBoxEditingTestList alloc] initWithDataSource:comboBox];
    [comboBox setListDelegate:list];

    delegate = [_CPComboBoxEditingTestDelegate new];
    [comboBox setDelegate:delegate];

    target = [_CPComboBoxEditingTestTarget new];
    [comboBox setTarget:target];
    [comboBox setAction:@selector(comboBoxAction:)];

    editor = [theWindow fieldEditor:YES forObject:comboBox];
}

- (void)tearDown
{
    [editor setDelegate:nil];
}

- (void)startEditing
{
    [theWindow makeFirstResponder:comboBox];
}

- (void)replaceTextWith:(CPString)aString
{
    [editor selectAll:nil];
    [editor insertText:aString];
}

/*
    Sends a key press through the application, which offers it as a key
    equivalent before the first responder gets it.
*/
- (void)pressKey:(CPString)aCharacter
{
    [CPApp sendEvent:[CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:0 timestamp:0 windowNumber:[theWindow windowNumber] context:nil characters:aCharacter charactersIgnoringModifiers:aCharacter isARepeat:NO keyCode:0]];
}

- (void)assertSelectedRange:(CPRange)aRange
{
    var range = [editor selectedRange];

    [self assertTrue:CPEqualRanges(aRange, range) message:@"selected " + CPStringFromRange(range) + ", expected " + CPStringFromRange(aRange)];
}

- (void)assertEditingGoesOn
{
    [self assert:editor same:[comboBox currentEditor]];
    [self assert:editor same:[theWindow firstResponder]];
}

// MARK: - Session

- (void)testAComboBoxIsEditedWithTheFieldEditor
{
    [self startEditing];

    [self assertEditingGoesOn];
    [self assert:@"Alpha" equals:[editor string]];
    [self assertSelectedRange:CPMakeRange(0, 5)];
}

- (void)testReturnMakesTheTypedTextTheValueAndSendsTheAction
{
    [self startEditing];
    [self replaceTextWith:@"New"];
    [self pressKey:CPCarriageReturnCharacter];

    [self assert:@"New" equals:[comboBox stringValue]];
    [self assert:1 equals:[target actionCount]];
    [self assert:@"New" equals:[target valueAtAction]];
}

// MARK: - Keys of the list

- (void)testTheDownArrowOpensTheListAtTheItemOfTheText
{
    [self startEditing];
    [self replaceTextWith:@"Beta"];
    [self pressKey:CPDownArrowFunctionKey];

    [self assertTrue:[comboBox listIsVisible]];
    [self assert:1 equals:[comboBox indexOfSelectedItem]];
    [self assert:@"Beta" equals:[editor string]];
    [self assertEditingGoesOn];
}

- (void)testTheArrowsMoveTheSelectionOfTheList
{
    [self startEditing];
    [self pressKey:CPDownArrowFunctionKey];
    [self assert:0 equals:[comboBox indexOfSelectedItem]];

    [self pressKey:CPDownArrowFunctionKey];
    [self pressKey:CPDownArrowFunctionKey];
    [self assert:2 equals:[comboBox indexOfSelectedItem]];

    [self pressKey:CPUpArrowFunctionKey];
    [self assert:1 equals:[comboBox indexOfSelectedItem]];
    [self assert:@"Alpha" equals:[editor string] message:@"the text changes when an item is chosen"];
}

- (void)testReturnChoosesTheSelectedItem
{
    [self startEditing];
    [self pressKey:CPDownArrowFunctionKey];
    [self pressKey:CPDownArrowFunctionKey];
    [self pressKey:CPCarriageReturnCharacter];

    [self assertFalse:[comboBox listIsVisible]];
    [self assert:@"Beta" equals:[comboBox stringValue]];
    [self assert:1 equals:[target actionCount]];
    [self assert:@"Beta" equals:[target valueAtAction]];
    [self assert:@"Beta" equals:[editor string]];
    [self assertSelectedRange:CPMakeRange(0, 4)];
    [self assertEditingGoesOn];
}

- (void)testEnterOnTheKeypadChoosesTheSelectedItem
{
    [self startEditing];
    [self pressKey:CPDownArrowFunctionKey];
    [self pressKey:CPDownArrowFunctionKey];
    [self pressKey:CPEnterCharacter];

    [self assertFalse:[comboBox listIsVisible]];
    [self assert:@"Beta" equals:[comboBox stringValue]];
    [self assert:1 equals:[target actionCount]];
}

/*
    With no item selected, Return does what it does without a list.
*/
- (void)testReturnWithNoSelectedItemEndsEditingWithTheTypedText
{
    var model = [_CPComboBoxEditingTestModel new];

    [model setName:@"Alpha"];
    [comboBox bind:CPValueBinding toObject:model withKeyPath:@"name" options:nil];

    [self startEditing];
    [self replaceTextWith:@"New"];
    [self pressKey:CPDownArrowFunctionKey];
    [self assert:CPNotFound equals:[comboBox indexOfSelectedItem]];

    [self pressKey:CPCarriageReturnCharacter];

    [self assertFalse:[comboBox listIsVisible]];
    [self assert:1 equals:[target actionCount]];
    [self assert:@"New" equals:[target valueAtAction]];
    [self assert:@"New" equals:[model name]];

    [comboBox unbind:CPValueBinding];
}

- (void)testReturnInTheListDoesNotPressTheDefaultButton
{
    var button = [[CPButton alloc] initWithFrame:CGRectMake(10.0, 90.0, 100.0, 24.0)];

    [button setTarget:target];
    [button setAction:@selector(buttonAction:)];
    [[theWindow contentView] addSubview:button];
    [theWindow setDefaultButton:button];

    [self startEditing];
    [self pressKey:CPDownArrowFunctionKey];
    [self pressKey:CPCarriageReturnCharacter];

    [self assertFalse:[comboBox listIsVisible]];
    [self assert:0 equals:[target buttonCount]];
}

- (void)testEscapeClosesTheListAndKeepsTheTypedText
{
    [self startEditing];
    [self replaceTextWith:@"New"];
    [self pressKey:CPDownArrowFunctionKey];
    [self pressKey:CPDownArrowFunctionKey];
    [self pressKey:CPEscapeFunctionKey];

    [self assertFalse:[comboBox listIsVisible]];
    [self assert:@"New" equals:[editor string]];
    [self assert:0 equals:[target actionCount]];
    [self assertEditingGoesOn];
}

/*
    Key bindings other than the arrows, Return and Escape stand for the same
    commands, such as Control-N for moveDown:.
*/
- (void)testTheCommandsOfTheFieldEditorReachTheList
{
    [self startEditing];

    [editor doCommandBySelector:@selector(moveDown:)];
    [self assertTrue:[comboBox listIsVisible]];

    [editor doCommandBySelector:@selector(moveDown:)];
    [editor doCommandBySelector:@selector(moveDown:)];
    [editor doCommandBySelector:@selector(moveUp:)];
    [self assert:1 equals:[comboBox indexOfSelectedItem]];

    [editor doCommandBySelector:@selector(insertNewline:)];
    [self assertFalse:[comboBox listIsVisible]];
    [self assert:@"Beta" equals:[comboBox stringValue]];

    [editor doCommandBySelector:@selector(moveDown:)];
    [editor doCommandBySelector:@selector(cancelOperation:)];
    [self assertFalse:[comboBox listIsVisible]];
    [self assertEditingGoesOn];
}

- (void)testTheDelegateGetsACommandBeforeTheList
{
    [delegate setHandledCommand:@selector(moveDown:)];

    [self startEditing];
    [self pressKey:CPDownArrowFunctionKey];

    [self assertFalse:[comboBox listIsVisible]];
}

- (void)testTheDelegateGetsReturnBeforeTheList
{
    [delegate setHandledCommand:@selector(insertNewline:)];

    [self startEditing];
    [self pressKey:CPDownArrowFunctionKey];
    [self pressKey:CPDownArrowFunctionKey];
    [self pressKey:CPCarriageReturnCharacter];

    [self assertTrue:[comboBox listIsVisible]];
    [self assert:0 equals:[target actionCount]];
}

// MARK: - Completion

- (void)testTypingCompletesTheTextWithAnItem
{
    [comboBox setCompletes:YES];

    [self startEditing];
    [self replaceTextWith:@"B"];

    [self assert:@"Beta" equals:[editor string]];
    [self assertSelectedRange:CPMakeRange(1, 3)];

    [editor insertText:@"e"];

    [self assert:@"Beta" equals:[editor string]];
    [self assertSelectedRange:CPMakeRange(2, 2)];
}

- (void)testTheDelegateIsToldOnceOfTheCompletedText
{
    [comboBox setCompletes:YES];
    [delegate setReadsValueAtChange:YES];

    [self startEditing];
    [self replaceTextWith:@"B"];

    [self assert:[@"Beta"] equals:[delegate valuesAtChange]];
}

- (void)testAContinuousBindingGetsTheCompletedText
{
    var model = [_CPComboBoxEditingTestModel new];

    [model setName:@"Alpha"];
    [comboBox setCompletes:YES];
    [comboBox bind:CPValueBinding toObject:model withKeyPath:@"name" options:@{ CPContinuouslyUpdatesValueBindingOption: YES }];

    [self startEditing];
    [self replaceTextWith:@"B"];

    [self assert:@"Beta" equals:[model name]];
    [self assertSelectedRange:CPMakeRange(1, 3)];

    [comboBox unbind:CPValueBinding];
}

- (void)testDeletingDoesNotComplete
{
    [comboBox setCompletes:YES];

    [self startEditing];
    [self replaceTextWith:@"B"];
    [editor deleteBackward:nil];

    [self assert:@"B" equals:[editor string]];
}

- (void)testTypingBeforeTheEndDoesNotComplete
{
    [comboBox setCompletes:YES];

    [self startEditing];
    [editor setString:@"Gmm"];
    [editor setSelectedRange:CPMakeRange(1, 0)];
    [editor insertText:@"a"];

    [self assert:@"Gamm" equals:[editor string]];
}

- (void)testPastingAtTheEndCompletes
{
    var pasteboard = [CPPasteboard generalPasteboard];

    [pasteboard declareTypes:[CPStringPboardType] owner:nil];
    [pasteboard setString:@"Ga" forType:CPStringPboardType];
    [comboBox setCompletes:YES];

    [self startEditing];
    [editor paste:nil];

    [self assert:@"Gamma" equals:[editor string]];
    [self assertSelectedRange:CPMakeRange(2, 3)];
}

/*
    The formatter refuses the typed text and puts capitals in its place. The
    user did not type those, so they are not completed.
*/
- (void)testTextThatTheFormatterPutsInIsNotCompleted
{
    [comboBox setCompletes:YES];
    [comboBox setFormatter:[_CPComboBoxEditingTestUppercaseFormatter new]];

    [self startEditing];
    [self replaceTextWith:@"b"];

    [self assert:@"B" equals:[editor string]];

    [self replaceTextWith:@"B"];

    [self assert:@"Beta" equals:[editor string]];
}

- (void)testAComboBoxThatDoesNotCompleteKeepsTheTypedText
{
    [self startEditing];
    [self replaceTextWith:@"B"];

    [self assert:@"B" equals:[editor string]];
}

- (void)testAbortEditingDiscardsTheCompletedText
{
    [comboBox setCompletes:YES];

    [self startEditing];
    [self replaceTextWith:@"B"];

    [self assertTrue:[comboBox abortEditing]];
    [self assert:@"Alpha" equals:[comboBox stringValue]];
}

// MARK: - Choosing an item

- (void)testPressingAnItemChoosesItWhileEditingGoesOn
{
    [self startEditing];
    [comboBox popUpList];
    [comboBox selectItemAtIndex:2];
    [list closeListAfterItemClick];

    [self assert:@"Gamma" equals:[comboBox stringValue]];
    [self assert:@"Gamma" equals:[editor string]];
    [self assert:1 equals:[target actionCount]];
    [self assert:0 equals:[delegate changeCount] message:@"a choice is not typing"];
    [self assertEditingGoesOn];
}

- (void)testPressingAnItemReplacesTheTypedText
{
    [self startEditing];
    [self replaceTextWith:@"Typed"];
    [comboBox popUpList];
    [comboBox selectItemAtIndex:1];
    [list closeListAfterItemClick];

    [self assert:@"Beta" equals:[comboBox stringValue]];
    [self assert:@"Beta" equals:[editor string]];
}

- (void)testPressingAnItemGivesTheComboBoxTheFocus
{
    [comboBox popUpList];
    [comboBox selectItemAtIndex:1];
    [list closeListAfterItemClick];

    [self assert:@"Beta" equals:[comboBox stringValue]];
    [self assertEditingGoesOn];
}

- (void)testChoosingAnItemSetsTheBinding
{
    var model = [_CPComboBoxEditingTestModel new];

    [model setName:@"Alpha"];
    [comboBox bind:CPValueBinding toObject:model withKeyPath:@"name" options:nil];

    [self startEditing];
    [comboBox popUpList];
    [comboBox selectItemAtIndex:1];
    [list closeListAfterItemClick];

    [self assert:@"Beta" equals:[model name]];
    [self assertEditingGoesOn];

    [comboBox unbind:CPValueBinding];
}

// MARK: - Pop-up button

- (void)testThePopUpButtonStartsEditingAndOpensTheList
{
    [comboBox _popUpButtonWasClicked];

    [self assertTrue:[comboBox listIsVisible]];
    [self assertEditingGoesOn];
}

- (void)testThePopUpButtonKeepsTheTypedText
{
    [self startEditing];
    [self replaceTextWith:@"Typed"];

    [comboBox _popUpButtonWasClicked];
    [self assertTrue:[comboBox listIsVisible]];
    [self assert:@"Typed" equals:[editor string]];

    [comboBox _popUpButtonWasClicked];
    [self assertFalse:[comboBox listIsVisible]];
    [self assert:@"Typed" equals:[editor string]];
    [self assertEditingGoesOn];
}

// MARK: - Forced selection

- (void)testForcedSelectionPutsTheLastItemBackWhenEditingEnds
{
    [comboBox setForceSelection:YES];

    [self startEditing];
    [self replaceTextWith:@"Unknown"];
    [self pressKey:CPCarriageReturnCharacter];

    [self assert:@"Alpha" equals:[comboBox stringValue]];
    [self assert:@"Alpha" equals:[target valueAtAction] message:@"the action does not see the unknown text"];
}

- (void)testForcedSelectionAcceptsATypedItem
{
    [comboBox setForceSelection:YES];

    [self startEditing];
    [self replaceTextWith:@"Beta"];
    [theWindow makeFirstResponder:otherField];

    [self assert:@"Beta" equals:[comboBox stringValue]];
}

- (void)testForcedSelectionAllowsNoText
{
    [comboBox setForceSelection:YES];

    [self startEditing];
    [editor deleteBackward:nil];
    [theWindow makeFirstResponder:otherField];

    [self assert:@"" equals:[comboBox stringValue]];

    [self startEditing];
    [self replaceTextWith:@"Unknown"];
    [theWindow makeFirstResponder:otherField];

    [self assert:@"" equals:[comboBox stringValue] message:@"no text is what there was before"];
}

- (void)testEscapeInTheListPutsTheLastItemBack
{
    [comboBox setForceSelection:YES];

    [self startEditing];
    [self replaceTextWith:@"Unknown"];
    [self pressKey:CPDownArrowFunctionKey];
    [self pressKey:CPEscapeFunctionKey];

    [self assertFalse:[comboBox listIsVisible]];
    [self assert:@"Alpha" equals:[editor string]];
    [self assertEditingGoesOn];
}

- (void)testReturnInTheListPutsTheLastItemBackIfNoneIsSelected
{
    [comboBox setForceSelection:YES];

    [self startEditing];
    [self replaceTextWith:@"Unknown"];
    [self pressKey:CPDownArrowFunctionKey];
    [self pressKey:CPCarriageReturnCharacter];

    [self assertFalse:[comboBox listIsVisible]];
    [self assert:@"Alpha" equals:[comboBox stringValue]];
    [self assert:1 equals:[target actionCount]];
    [self assert:@"Alpha" equals:[target valueAtAction]];
}

/*
    The cell draws the placeholder under an empty field editor, so it must
    be drawn again when the last item takes the place of no text.
*/
- (void)testPuttingTheLastItemBackHidesThePlaceholder
{
    [comboBox setPlaceholderString:@"Choose"];
    [comboBox setForceSelection:YES];

    [self startEditing];
    [editor deleteBackward:nil];
    [self pressKey:CPDownArrowFunctionKey];
    [comboBox setNeedsLayout:NO];
    [self pressKey:CPEscapeFunctionKey];

    [self assert:@"Alpha" equals:[editor string]];
    [self assertTrue:[comboBox needsLayout]];
}

/*
    An item that was typed and then discarded with the editing is not the
    last item.
*/
- (void)testForcedSelectionForgetsADiscardedItem
{
    [comboBox setForceSelection:YES];

    [self startEditing];
    [self replaceTextWith:@"Beta"];
    [comboBox abortEditing];

    [self startEditing];
    [theWindow makeFirstResponder:otherField];

    [self assert:@"Alpha" equals:[comboBox stringValue]];
}

// MARK: - Ending editing while the list shows

- (void)testMovingToAnotherFieldClosesTheList
{
    [self startEditing];
    [comboBox popUpList];
    [theWindow makeFirstResponder:otherField];

    [self assertFalse:[comboBox listIsVisible]];
    [self assertNull:[comboBox currentEditor]];
    [self assert:editor same:[otherField currentEditor]];
    [self assert:editor same:[theWindow firstResponder]];
}

/*
    A list closes a moment after an item in it was pressed, so that the item
    shows its highlight, but not when editing ends.
*/
- (void)testEndingEditingClosesAPressedListAtOnce
{
    [self startEditing];
    [comboBox popUpList];
    [list setListWasClicked:YES];
    [list setItemWasClicked:YES];
    [theWindow makeFirstResponder:otherField];

    [self assertFalse:[comboBox listIsVisible]];
}

/*
    The delegate moves the focus as it is told that the list closes, which
    ends editing and closes the list, while the list is closing already.
*/
- (void)testMovingTheFocusAsTheListClosesClosesItOnce
{
    [delegate setResponderAtDismiss:otherField];

    [self startEditing];
    [comboBox popUpList];
    [self pressKey:CPEscapeFunctionKey];

    [self assert:1 equals:[delegate dismissCount]];
    [self assertFalse:[comboBox listIsVisible]];
    [self assertNull:[comboBox currentEditor]];
    [self assert:editor same:[otherField currentEditor]];
    [self assert:editor same:[theWindow firstResponder]];
}

- (void)testSettingTheValueClosesTheList
{
    [self startEditing];
    [comboBox popUpList];
    [comboBox setStringValue:@"Gamma"];

    [self assertFalse:[comboBox listIsVisible]];
    [self assertNull:[comboBox currentEditor]];
    [self assert:@"Gamma" equals:[comboBox stringValue]];
}

// MARK: - A combo box that is not editable

- (void)testTheKeysChooseAnItemOfAComboBoxThatIsNotEditable
{
    [comboBox setEditable:NO];
    [comboBox setSelectable:YES];
    [theWindow makeFirstResponder:comboBox];

    [self pressKey:CPDownArrowFunctionKey];
    [self assertTrue:[comboBox listIsVisible]];

    [self pressKey:CPDownArrowFunctionKey];
    [self pressKey:CPCarriageReturnCharacter];

    [self assertFalse:[comboBox listIsVisible]];
    [self assert:@"Beta" equals:[comboBox stringValue]];
    [self assert:@"Beta" equals:[target valueAtAction]];
    [self assert:1 equals:[target actionCount]];
    [self assertEditingGoesOn];
}

- (void)testTypingInAComboBoxThatIsNotEditableChangesNothing
{
    [comboBox setEditable:NO];
    [comboBox setSelectable:YES];
    [theWindow makeFirstResponder:comboBox];
    [self replaceTextWith:@"Typed"];

    [self assert:@"Alpha" equals:[editor string]];

    [self pressKey:CPCarriageReturnCharacter];

    [self assert:@"Alpha" equals:[comboBox stringValue]];
    [self assert:0 equals:[target actionCount]];
    [self assertEditingGoesOn];
}

- (void)testMovingToAnotherFieldClosesTheListOfAComboBoxThatIsNotEditable
{
    [comboBox setEditable:NO];
    [comboBox setSelectable:YES];
    [theWindow makeFirstResponder:comboBox];
    [comboBox popUpList];
    [theWindow makeFirstResponder:otherField];

    [self assertFalse:[comboBox listIsVisible]];
    [self assert:editor same:[otherField currentEditor]];
}

@end

/*
    A list whose panel shows without a DOM.
*/
@implementation _CPComboBoxEditingTestList : _CPPopUpList

- (CPPanel)makeListPanelWithFrame:(CGRect)aFrame
{
    return [[_CPComboBoxEditingTestPanel alloc] initWithContentRect:aFrame styleMask:CPBorderlessWindowMask];
}

- (void)popUpRelativeToRect:(CGRect)aRect view:(CPView)aView offset:(int)anOffset
{
    if ([self isVisible])
        return;

    [self listWillPopUp];
    [[self panel] show];
}

@end

@implementation _CPComboBoxEditingTestPanel : _CPPopUpPanel
{
    BOOL    _isShown;
}

- (void)show
{
    _isShown = YES;
}

- (BOOL)isVisible
{
    return !!_isShown;
}

- (void)close
{
    _isShown = NO;
}

@end

/*
    Records the changes that a combo box reports and how often its list
    closes. If a test asks for it, handles a command, or moves the focus
    when the list closes.
*/
@implementation _CPComboBoxEditingTestDelegate : CPObject
{
    int         _changeCount @accessors(readonly, property=changeCount);
    int         _dismissCount @accessors(readonly, property=dismissCount);
    BOOL        _readsValueAtChange @accessors(setter=setReadsValueAtChange:);
    CPArray     _valuesAtChange @accessors(readonly, property=valuesAtChange);
    SEL         _handledCommand @accessors(setter=setHandledCommand:);
    CPView      _responderAtDismiss @accessors(setter=setResponderAtDismiss:);
}

- (id)init
{
    self = [super init];

    if (self)
    {
        _changeCount = 0;
        _dismissCount = 0;
        _valuesAtChange = [];
    }

    return self;
}

- (void)comboBoxWillDismiss:(CPNotification)aNotification
{
    _dismissCount++;

    if (_responderAtDismiss)
        [[_responderAtDismiss window] makeFirstResponder:_responderAtDismiss];
}

- (void)controlTextDidChange:(CPNotification)aNotification
{
    _changeCount++;

    if (_readsValueAtChange)
        [_valuesAtChange addObject:[[aNotification object] stringValue]];
}

- (BOOL)control:(CPControl)aControl textView:(CPText)aFieldEditor doCommandBySelector:(SEL)aSelector
{
    return aSelector === _handledCommand;
}

@end

/*
    Counts the actions of the combo box and of a button.
*/
@implementation _CPComboBoxEditingTestTarget : CPObject
{
    int         _actionCount @accessors(readonly, property=actionCount);
    CPString    _valueAtAction @accessors(readonly, property=valueAtAction);
    int         _buttonCount @accessors(readonly, property=buttonCount);
}

- (id)init
{
    self = [super init];

    if (self)
    {
        _actionCount = 0;
        _buttonCount = 0;
    }

    return self;
}

- (void)comboBoxAction:(id)sender
{
    _actionCount++;
    _valueAtAction = [sender stringValue];
}

- (void)buttonAction:(id)sender
{
    _buttonCount++;
}

@end

/*
    A formatter that takes any text as its object, and puts capitals in place
    of a single lower-case letter as it is typed.
*/
@implementation _CPComboBoxEditingTestUppercaseFormatter : CPFormatter

- (CPString)stringForObjectValue:(id)anObject
{
    return anObject;
}

- (BOOL)getObjectValue:(idRef)anObjectRef forString:(CPString)aString errorDescription:(CPStringRef)anErrorRef
{
    @deref(anObjectRef) = aString;
    return YES;
}

- (BOOL)isPartialStringValid:(CPString)aPartialString newEditingString:(CPStringRef)aNewString errorDescription:(CPStringRef)anError
{
    var capitals = aPartialString.toUpperCase();

    if (aPartialString.length !== 1 || capitals === aPartialString)
        return YES;

    @deref(aNewString) = capitals;
    return NO;
}

@end

/*
    An object with a name, for the value binding.
*/
@implementation _CPComboBoxEditingTestModel : CPObject
{
    CPString    _name @accessors(property=name);
}

@end
