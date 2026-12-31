/*
 *  CPTextFieldEditingTest.j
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
    Tests of a text field as the delegate of the window's field editor,
    against the NSTextField and NSControl contracts: the current editor,
    the delegate's questions and notifications, the formatter's validation,
    the value, the action and the key view loop when editing ends, the
    value binding, and abortEditing. Each test starts a session through
    the field's cell, as the field will when it becomes first responder.
    The tests need no DOM.
*/

@import <AppKit/AppKit.j>

@class _CPTextFieldEditingTestDelegate
@class _CPTextFieldEditingTestTarget
@class _CPTextFieldEditingTestModel
@class _CPTextFieldEditingTestUppercaseFormatter
@class _CPTextFieldEditingTestWeightFormatter
@class _CPTextFieldEditingTestResponderView
@class _CPTextFieldEditingTestWindowDelegate
@class _CPTextFieldEditingTestMeasuringEditor

@implementation CPTextFieldEditingTest : OJTestCase
{
    CPWindow                        theWindow;
    CPTextField                     field;
    _CPFieldEditor                  editor;
    _CPTextFieldEditingTestDelegate delegate;
    _CPTextFieldEditingTestTarget   target;
    CPArray                         observedNotifications;
    CPArray                         observedChanges;
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];

    /* Titled, so that it can become the key window. */
    theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 200.0) styleMask:CPTitledWindowMask];
    [theWindow makeKeyWindow];

    field = [[CPTextField alloc] initWithFrame:CGRectMake(10.0, 10.0, 200.0, 29.0)];
    [field setEditable:YES];
    [field setStringValue:@"Original"];
    [[theWindow contentView] addSubview:field];

    delegate = [_CPTextFieldEditingTestDelegate new];
    [field setDelegate:delegate];

    target = [_CPTextFieldEditingTestTarget new];
    [field setTarget:target];
    [field setAction:@selector(fieldAction:)];

    editor = [theWindow fieldEditor:YES forObject:field];
    observedNotifications = [];
    observedChanges = [];

    var center = [CPNotificationCenter defaultCenter],
        names = [CPControlTextDidBeginEditingNotification, CPControlTextDidChangeNotification, CPControlTextDidEndEditingNotification];

    for (var i = 0; i < names.length; i++)
        [center addObserver:self selector:@selector(controlTextNotification:) name:names[i] object:field];
}

- (void)tearDown
{
    [[CPNotificationCenter defaultCenter] removeObserver:self];
    [editor setDelegate:nil];
}

- (void)controlTextNotification:(CPNotification)aNotification
{
    observedNotifications.push(aNotification);
}

- (CPArray)observedNames
{
    return observedNotifications.map(function(aNotification) { return [aNotification name]; });
}

/*
    Records the old and the new value of an observed change.
*/
- (void)observeValueForKeyPath:(CPString)aKeyPath ofObject:(id)anObject change:(CPDictionary)aChange context:(id)aContext
{
    observedChanges.push([aChange objectForKey:CPKeyValueChangeOldKey] + ", " + [aChange objectForKey:CPKeyValueChangeNewKey]);
}

/*
    Starts a session with the whole text selected, as the field will when
    it becomes first responder.
*/
- (void)startEditing
{
    [[field cell] selectWithFrame:[field bounds] inView:field editor:editor delegate:field start:0 length:[[field stringValue] length]];
}

- (void)replaceTextWith:(CPString)aString
{
    [editor selectAll:nil];
    [editor insertText:aString];
}

// MARK: - Becoming first responder

- (void)testBecomingFirstResponderGivesTheFieldItsFieldEditor
{
    [theWindow makeFirstResponder:field];

    [self assert:editor same:[theWindow firstResponder]];
    [self assert:editor same:[field currentEditor]];
    [self assert:field same:[editor delegate]];
    [self assert:@"Original" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(0, 8), [editor selectedRange])];
    [self assertTrue:[field hasThemeState:CPThemeStateEditing]];
}

- (void)testSelectTextStartsEditingWithTheWholeTextSelected
{
    [field selectText:nil];

    [self assert:editor same:[theWindow firstResponder]];
    [self assertTrue:CPEqualRanges(CPMakeRange(0, 8), [editor selectedRange])];
}

- (void)testFocusIsReportedOncePerSession
{
    [theWindow makeFirstResponder:field];
    [field selectText:nil];

    [self assert:1 equals:[delegate focusCount]];
}

- (void)testEndingEditingRemovesTheEditingStateAndReportsTheBlur
{
    var otherView = [[_CPTextFieldEditingTestResponderView alloc] initWithFrame:CGRectMake(10.0, 50.0, 20.0, 20.0)];

    [[theWindow contentView] addSubview:otherView];
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Left"];
    [theWindow makeFirstResponder:otherView];

    [self assert:@"Left" equals:[field stringValue]];
    [self assertFalse:[field hasThemeState:CPThemeStateEditing]];
    [self assertNull:[field currentEditor]];
    [self assert:1 equals:[delegate blurCount]];
    [self assert:otherView same:[theWindow firstResponder]];
}

- (void)testLeavingAnUneditedFieldEndsItsSession
{
    var otherView = [[_CPTextFieldEditingTestResponderView alloc] initWithFrame:CGRectMake(10.0, 50.0, 20.0, 20.0)];

    [[theWindow contentView] addSubview:otherView];
    [theWindow makeFirstResponder:field];
    [theWindow makeFirstResponder:otherView];

    [self assertNull:[editor superview]];
    [self assertFalse:[field hasThemeState:CPThemeStateEditing]];
}

- (void)testReturnSelectsTheTextAgain
{
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Entered"];
    [editor insertNewline:nil];

    [self assert:1 equals:[target actionCount]];
    [self assert:editor same:[theWindow firstResponder]];
    [self assert:field same:[editor delegate]];
    [self assert:@"Entered" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(0, 7), [editor selectedRange])];
}

- (void)testTabMovesToTheNextFieldsEditor
{
    var nextField = [[CPTextField alloc] initWithFrame:CGRectMake(10.0, 50.0, 200.0, 29.0)];

    [nextField setEditable:YES];
    [nextField setStringValue:@"Next"];
    [[theWindow contentView] addSubview:nextField];
    [field setNextKeyView:nextField];

    [theWindow makeFirstResponder:field];
    [editor insertTab:nil];

    [self assert:editor same:[theWindow firstResponder]];
    [self assert:nextField same:[editor delegate]];
    [self assert:@"Next" equals:[editor string]];
}

- (void)testTheInsertionPointSurvivesAChangeOfKeyWindow
{
    var otherWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 100.0, 100.0) styleMask:CPTitledWindowMask];

    [theWindow makeKeyWindow];
    [theWindow makeFirstResponder:field];
    [editor setSelectedRange:CPMakeRange(3, 0)];

    [otherWindow makeKeyWindow];

    [self assertFalse:[theWindow isKeyWindow]];
    [self assertFalse:[field hasThemeState:CPThemeStateEditing] message:@"no focus ring in a window that is not key"];

    [theWindow makeKeyWindow];

    [self assert:editor same:[theWindow firstResponder]];
    [self assertTrue:CPEqualRanges(CPMakeRange(3, 0), [editor selectedRange])];
    [self assertTrue:[field hasThemeState:CPThemeStateEditing]];
}

- (CPTextField)otherField
{
    var otherField = [[CPTextField alloc] initWithFrame:CGRectMake(10.0, 50.0, 200.0, 29.0)];

    [otherField setEditable:YES];
    [otherField setStringValue:@"Other"];
    [[theWindow contentView] addSubview:otherField];

    return otherField;
}

- (void)testAPressStartsEditingAndALaterPressKeepsTheTyping
{
    var press = [CPEvent mouseEventWithType:CPLeftMouseDown location:CGPointMake(20.0, 20.0) modifierFlags:0 timestamp:0 windowNumber:[theWindow windowNumber] context:nil eventNumber:0 clickCount:1 pressure:0];

    [field mouseDown:press];

    [self assert:editor same:[field currentEditor]];
    [self assert:editor same:[theWindow firstResponder]];

    [self replaceTextWith:@"Typed"];
    [field mouseDown:press];

    [self assert:@"Typed" equals:[editor string]];
    [self assert:editor same:[field currentEditor]];
    [self assert:1 equals:[delegate focusCount]];
}

- (void)testSelectTextWhileEditingKeepsTheTyping
{
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Typed"];
    [field selectText:nil];

    [self assert:@"Typed" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(0, 5), [editor selectedRange])];
    [self assertFalse:[[self observedNames] containsObject:CPControlTextDidEndEditingNotification]];
}

- (void)testAnotherFieldThatStartsEditingEndsTheFirst
{
    var otherField = [self otherField];

    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"First"];
    [otherField selectText:nil];

    [self assert:@"First" equals:[field stringValue]];
    [self assertNull:[field currentEditor]];
    [self assertFalse:[field hasThemeState:CPThemeStateEditing]];
    [self assert:editor same:[otherField currentEditor]];
    [self assert:editor same:[theWindow firstResponder]];
    [self assert:@"Other" equals:[editor string]];
}

- (void)testAFieldThatRefusesToEndEditingKeepsTheFieldEditor
{
    var otherField = [self otherField];

    [delegate setShouldEndEditing:NO];
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Kept"];
    [otherField selectText:nil];

    [self assert:editor same:[field currentEditor]];
    [self assertNull:[otherField currentEditor]];
    [self assert:@"Kept" equals:[editor string]];
}

- (void)testTheKeyViewLoopRunsThroughTheFieldNotItsEditor
{
    var otherField = [self otherField];

    [theWindow makeFirstResponder:field];
    [theWindow recalculateKeyViewLoop];

    [self assert:otherField same:[field nextKeyView]];
}

- (void)testTheWindowMovesOnFromTheFieldBeingEdited
{
    var otherField = [self otherField];

    [field setNextKeyView:otherField];
    [otherField setNextKeyView:field];
    [theWindow makeFirstResponder:field];
    [theWindow selectNextKeyView:nil];

    [self assert:otherField same:[editor delegate]];

    [theWindow selectPreviousKeyView:nil];

    [self assert:field same:[editor delegate]];
}

- (void)testATypedLetterIsNoKeyEquivalent
{
    var letter = [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:0 timestamp:0 windowNumber:[theWindow windowNumber] context:nil characters:@"d" charactersIgnoringModifiers:@"d" isARepeat:NO keyCode:68];

    [self assertTrue:[letter _couldBeKeyEquivalent] message:@"with no text being edited"];

    [theWindow makeFirstResponder:field];

    [self assertFalse:[letter _couldBeKeyEquivalent] message:@"while a field is edited"];
}

- (void)testTheFieldsSelectionIsItsEditors
{
    [theWindow makeFirstResponder:field];
    [field setSelectedRange:CPMakeRange(2, 3)];

    [self assertTrue:CPEqualRanges(CPMakeRange(2, 3), [editor selectedRange])];
    [self assertTrue:CPEqualRanges(CPMakeRange(2, 3), [field selectedRange])];

    [field copy:nil];

    [self assert:@"igi" equals:[[CPPasteboard generalPasteboard] stringForType:CPStringPboardType]];

    [field cut:nil];

    [self assert:@"Ornal" equals:[editor string]];
}

- (void)testTheFieldsMenuFollowsItsEditorsSelection
{
    var item = [[CPMenuItem alloc] initWithTitle:@"" action:@selector(cut:) keyEquivalent:nil];

    [self assertFalse:!![field validateUserInterfaceItem:item]];

    [theWindow makeFirstResponder:field];

    [self assertTrue:!![field validateUserInterfaceItem:item]];

    /* The menu keeps the selection from when it opened, and Copy uses it. */
    [field setSelectedRange:CPMakeRange(0, 4)];

    var menu = [field menuForEvent:nil];

    [self assertTrue:[[menu itemAtIndex:0] isEnabled] message:@"Cut"];
    [self assertTrue:[[menu itemAtIndex:1] isEnabled] message:@"Copy"];

    [editor setSelectedRange:CPMakeRange(8, 0)];
    [field copy:[menu itemAtIndex:1]];

    [self assert:@"Orig" equals:[[CPPasteboard generalPasteboard] stringForType:CPStringPboardType]];
}

- (void)testInsertNewlineOnTheFieldEndsItsEditing
{
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Entered"];
    [field insertNewline:nil];

    [self assert:@"Entered" equals:[target valueAtAction]];
    [self assert:1 equals:[target actionCount]];
}

- (void)testInsertNewlineOnAFieldThatIsNotEditedSendsItsAction
{
    [field insertNewline:nil];

    [self assert:@"Original" equals:[target valueAtAction]];
}

- (void)testTheFieldEditorFollowsTheFieldsSize
{
    [theWindow makeFirstResponder:field];

    var width = CGRectGetWidth([editor frame]);

    [field setFrameSize:CGSizeMake(300.0, 29.0)];
    [field layoutSubviews];

    [self assert:width + 100.0 equals:CGRectGetWidth([editor frame])];
}

- (void)testAFieldThatLeavesItsWindowKeepsTheTyping
{
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Left"];
    [field removeFromSuperview];

    [self assert:@"Left" equals:[field stringValue]];
    [self assertNull:[field currentEditor]];
    [self assert:theWindow same:[theWindow firstResponder]];
}

- (void)testAFieldThatRefusesToEndEditingStillLeavesItsWindow
{
    [delegate setShouldEndEditing:NO];
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Refused"];
    [field removeFromSuperview];

    [self assert:@"Original" equals:[field stringValue]];
    [self assertNull:[field currentEditor]];
    [self assert:theWindow same:[theWindow firstResponder] message:@"the field must not keep the keyboard"];
    [self assert:1 equals:[delegate blurCount]];
}

- (void)testAFieldThatIsHiddenEndsItsEditing
{
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Hidden"];
    [field setHidden:YES];

    [self assert:@"Hidden" equals:[field stringValue]];
    [self assertNull:[field currentEditor]];
    [self assert:theWindow same:[theWindow firstResponder]];
}

/*
    Checks that the session has ended with aValue as the field's value, and
    that the field did not keep the keyboard.
*/
- (void)assertEditingEndedWithValue:(CPString)aValue
{
    [self assert:aValue equals:[field stringValue]];
    [self assertNull:[field currentEditor]];
    [self assertNull:[editor superview]];
    [self assertFalse:[field hasThemeState:CPThemeStateEditing]];
    [self assert:theWindow same:[theWindow firstResponder]];
}

- (void)testAFieldThatIsDisabledEndsItsEditing
{
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Typed"];
    [field setEnabled:NO];

    [self assertEditingEndedWithValue:@"Typed"];
}

- (void)testAFieldThatStopsBeingEditableEndsItsEditing
{
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Typed"];
    [field setEditable:NO];

    [self assertEditingEndedWithValue:@"Typed"];
}

- (void)testAFieldThatStopsBeingSelectableEndsItsEditing
{
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Typed"];
    [field setSelectable:NO];

    [self assertEditingEndedWithValue:@"Typed"];
    [self assertFalse:[field isEditable]];
}

- (void)testAFieldThatRefusesToEndEditingIsStillDisabled
{
    [delegate setShouldEndEditing:NO];
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Refused"];
    [field setEnabled:NO];

    [self assertEditingEndedWithValue:@"Original"];
    [self assertFalse:[field isEnabled]];
}

- (void)testReplacingTheCellEndsEditing
{
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Typed"];
    [field setCell:[[CPTextFieldCell alloc] initTextCell:@"New"]];

    [self assertNull:[field currentEditor]];
    [self assertNull:[editor superview]];
    [self assert:theWindow same:[theWindow firstResponder]];
}

- (void)testADisabledFieldDoesNotStartEditing
{
    [field setEnabled:NO];
    [field selectText:nil];

    [self assertNull:[field currentEditor]];
    [self assert:theWindow same:[theWindow firstResponder]];
}

- (void)testAnActionThatDisablesTheFieldLeavesItUnedited
{
    [target setDisablesSender:YES];
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Typed"];
    [editor insertNewline:nil];

    [self assert:1 equals:[target actionCount]];
    [self assertEditingEndedWithValue:@"Typed"];
}

- (void)testSettingTheValueWhileEditingAbortsEditing
{
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Typed"];
    [field setStringValue:@"Set"];

    [self assertNull:[field currentEditor]];
    [self assert:@"Set" equals:[field stringValue]];
    [self assertFalse:[field hasThemeState:CPThemeStateEditing]];
}

// MARK: - The current editor

- (void)testTheFieldEditorIsTheCurrentEditorWhileItEditsTheField
{
    [self assertNull:[field currentEditor]];

    [self startEditing];

    [self assert:editor same:[field currentEditor]];
    [self assert:editor same:[theWindow firstResponder]];
}

- (void)testAFieldEditorThatEditsAnotherFieldIsNotTheCurrentEditor
{
    var otherField = [[CPTextField alloc] initWithFrame:CGRectMake(10.0, 50.0, 200.0, 29.0)];

    [[theWindow contentView] addSubview:otherField];
    [[otherField cell] selectWithFrame:[otherField bounds] inView:otherField editor:editor delegate:otherField start:0 length:0];

    [self assertNull:[field currentEditor]];
    [self assert:editor same:[otherField currentEditor]];
}

// MARK: - Beginning

- (void)testTheFieldEditorStartsWithTheFieldsText
{
    [self startEditing];

    [self assert:@"Original" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(0, 8), [editor selectedRange])];
}

- (void)testTypingTellsTheDelegateAndTheObservers
{
    [self startEditing];
    [self replaceTextWith:@"T"];

    [self assert:[@"control:textShouldBeginEditing:", @"controlTextDidBeginEditing:", @"controlTextDidChange:"] equals:[delegate messages]];
    [self assert:[CPControlTextDidBeginEditingNotification, CPControlTextDidChangeNotification] equals:[self observedNames]];

    for (var i = 0; i < observedNotifications.length; i++)
    {
        [self assert:field same:[observedNotifications[i] object]];
        [self assert:editor same:[[observedNotifications[i] userInfo] objectForKey:@"CPFieldEditor"]];
    }
}

- (void)testAFieldThatIsNotEditableRefusesToBeginEditing
{
    [field setEditable:NO];

    [self assertFalse:[field textShouldBeginEditing:editor]];
}

- (void)testTheDelegateCanRefuseToBeginEditing
{
    [delegate setShouldBeginEditing:NO];
    [self startEditing];
    [self replaceTextWith:@"Refused"];

    [self assert:@"Original" equals:[editor string]];
    [self assert:[] equals:[self observedNames]];
}

// MARK: - Ending

- (void)testReturnTakesTheTextSendsTheActionAndEndsEditing
{
    [self startEditing];
    [self replaceTextWith:@"Typed"];
    [editor insertNewline:nil];

    [self assert:@"Typed" equals:[field stringValue]];
    [self assert:1 equals:[target actionCount]];
    [self assert:@"Typed" equals:[target valueAtAction]];
    [self assert:CPControlTextDidEndEditingNotification equals:[[self observedNames] lastObject]];

    var userInfo = [[observedNotifications lastObject] userInfo];

    [self assert:CPReturnTextMovement equals:[userInfo objectForKey:@"CPTextMovement"]];
    [self assert:editor same:[userInfo objectForKey:@"CPFieldEditor"]];
    [self assertTrue:[[delegate messages] containsObject:@"controlTextDidEndEditing:"]];
}

- (void)testTabMovesToTheNextKeyView
{
    var nextView = [[_CPTextFieldEditingTestResponderView alloc] initWithFrame:CGRectMake(10.0, 50.0, 20.0, 20.0)];

    [[theWindow contentView] addSubview:nextView];
    [field setNextKeyView:nextView];

    [self startEditing];
    [editor insertTab:nil];

    [self assert:nextView same:[theWindow firstResponder]];
    [self assert:CPTabTextMovement equals:[[[observedNotifications lastObject] userInfo] objectForKey:@"CPTextMovement"]];
}

- (void)testBacktabMovesToThePreviousKeyView
{
    var previousView = [[_CPTextFieldEditingTestResponderView alloc] initWithFrame:CGRectMake(10.0, 50.0, 20.0, 20.0)];

    [[theWindow contentView] addSubview:previousView];
    [previousView setNextKeyView:field];

    [self startEditing];
    [editor insertBacktab:nil];

    [self assert:previousView same:[theWindow firstResponder]];
}

- (void)testOtherEndingsSendTheActionOnlyIfTheFieldSendsItOnEndEditing
{
    var nextView = [[_CPTextFieldEditingTestResponderView alloc] initWithFrame:CGRectMake(10.0, 50.0, 20.0, 20.0)];

    [[theWindow contentView] addSubview:nextView];
    [field setNextKeyView:nextView];
    [field setSendsActionOnEndEditing:NO];

    [self startEditing];
    [editor insertTab:nil];

    [self assert:0 equals:[target actionCount]];

    [field setSendsActionOnEndEditing:YES];
    [self startEditing];
    [editor insertTab:nil];

    [self assert:1 equals:[target actionCount]];
}

// MARK: - Validation

- (void)testAStringTheFormatterRejectsAsksTheDelegate
{
    [field setFormatter:[CPNumberFormatter new]];
    [field setObjectValue:12];

    [self startEditing];
    [self replaceTextWith:@"twelve"];
    [editor insertNewline:nil];

    [self assert:@"twelve" equals:[delegate rejectedString]];
    [self assert:editor same:[field currentEditor] message:@"the delegate answered NO, so editing continues"];
    [self assertFalse:[[self observedNames] containsObject:CPControlTextDidEndEditingNotification]];
    [self assert:0 equals:[target actionCount]];
}

- (void)testTheDelegateCanAcceptAStringTheFormatterRejects
{
    [field setFormatter:[CPNumberFormatter new]];
    [field setObjectValue:12];
    [delegate setAcceptsRejectedStrings:YES];

    [self startEditing];
    [self replaceTextWith:@"twelve"];
    [editor insertNewline:nil];

    [self assertTrue:[[self observedNames] containsObject:CPControlTextDidEndEditingNotification]];
    [self assert:1 equals:[target actionCount]];
}

- (void)testWithoutADelegateAStringTheFormatterRejectsKeepsEditing
{
    [field setDelegate:nil];
    [field setFormatter:[CPNumberFormatter new]];
    [field setObjectValue:12];

    [self startEditing];
    [self replaceTextWith:@"twelve"];
    [editor insertNewline:nil];

    [self assert:editor same:[field currentEditor]];
}

- (void)testTheDelegateCanRefuseToEndEditing
{
    [delegate setShouldEndEditing:NO];

    [self startEditing];
    [self replaceTextWith:@"Kept"];
    [editor insertNewline:nil];

    [self assert:editor same:[field currentEditor]];
    [self assert:0 equals:[target actionCount]];
}

- (void)testTheDelegateJudgesTheFormattersObject
{
    [field setFormatter:[CPNumberFormatter new]];
    [field setObjectValue:12];
    [delegate setAcceptsObjects:NO];

    [self startEditing];
    [self replaceTextWith:@"42"];
    [editor insertNewline:nil];

    /* The formatter makes a CPDecimalNumber, so its value is compared. */
    [self assert:42 equals:[[delegate judgedObject] doubleValue]];
    [self assert:editor same:[field currentEditor] message:@"the delegate judged the object invalid, so editing continues"];
}

// MARK: - Partial string validation

/*
    Gives the field a number formatter from 0 to 100 that refuses partial
    strings no number can contain, and starts editing "50.000" with the
    insertion point at its start.
*/
- (void)startEditingAValidatedNumber
{
    var formatter = [CPNumberFormatter new];

    [formatter setNumberStyle:CPNumberFormatterDecimalStyle];
    [formatter setMinimumFractionDigits:3];
    [formatter setMaximumFractionDigits:3];
    [formatter setMinimum:0];
    [formatter setMaximum:100];
    [formatter setPartialStringValidationEnabled:YES];

    [field setFormatter:formatter];
    [field setObjectValue:50];
    [theWindow makeFirstResponder:field];
    [editor setSelectedRange:CPMakeRange(0, 0)];
}

/*
    Stands in for the browser's input element, with the editor's text and
    selection, so that the browser's input events can be tested without a
    DOM.
*/
- (JSObject)installInputElement
{
    var range = [editor selectedRange],
        element = {
            nodeName: "INPUT",
            value: [editor string],
            selectionStart: range.location,
            selectionEnd: CPMaxRange(range),
            style: {},
            parentNode: null,
            blur: function() {},
            setSelectionRange: function(start, end) { this.selectionStart = start; this.selectionEnd = end; }
        };

    editor._DOMInputElement = element;
    editor._isInputFocused = YES;

    return element;
}

- (void)removeInputElement
{
    editor._DOMInputElement = nil;
    editor._isInputFocused = NO;
}

/*
    Types aString as the browser does: it announces the change, and makes it
    unless the announcement is cancelled. Returns YES if the change was made.
*/
- (BOOL)typeInBrowser:(CPString)aString into:(JSObject)anElement
{
    var isCancelled = NO,
        start = anElement.selectionStart,
        end = anElement.selectionEnd;

    [editor _inputElementWillChange:{ inputType: "insertText", data: aString, isComposing: NO, preventDefault: function() { isCancelled = YES; } }];

    if (isCancelled)
        return NO;

    [self changeInBrowser:anElement to:anElement.value.substring(0, start) + aString + anElement.value.substring(end) caret:start + aString.length isComposing:NO];

    return YES;
}

- (void)changeInBrowser:(JSObject)anElement to:(CPString)aValue caret:(int)aLocation isComposing:(BOOL)isComposing
{
    anElement.value = aValue;
    anElement.selectionStart = aLocation;
    anElement.selectionEnd = aLocation;

    [editor _inputElementDidChange:{ inputType: "", data: null, isComposing: isComposing }];
}

- (void)testALetterIsRefusedAsItIsTyped
{
    [self startEditingAValidatedNumber];
    [editor insertText:@"a"];

    [self assert:@"50.000" equals:[editor string]];
    [self assert:@"a50.000" equals:[delegate refusedPartialString]];
    [self assertTrue:!![delegate partialStringError] message:@"the delegate is given the reason"];
    [self assert:[] equals:[self observedNames]];
}

- (void)testADigitIsAcceptedAsItIsTyped
{
    [self startEditingAValidatedNumber];
    [editor insertText:@"1"];

    [self assert:@"150.000" equals:[editor string] message:@"the range is judged when editing ends"];
}

- (void)testAFormatterThatDoesNotValidatePartiallyAcceptsALetter
{
    [field setFormatter:[CPNumberFormatter new]];
    [field setObjectValue:12];
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"a"];

    [self assert:@"a" equals:[editor string]];
}

- (void)testAFormatterCanReplaceThePartialString
{
    [field setFormatter:[_CPTextFieldEditingTestUppercaseFormatter new]];
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"ab"];

    [self assert:@"AB" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(2, 0), [editor selectedRange])];
    [self assert:[CPControlTextDidBeginEditingNotification, CPControlTextDidChangeNotification] equals:[self observedNames]];
}

- (void)testTheBrowserDoesNotTypeARefusedLetter
{
    [self startEditingAValidatedNumber];

    var element = [self installInputElement];

    [self assertFalse:[self typeInBrowser:@"a" into:element]];
    [self assert:@"50.000" equals:element.value];
    [self assert:@"50.000" equals:[editor string]];

    [self assertTrue:[self typeInBrowser:@"1" into:element]];
    [self assert:@"150.000" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(1, 0), [editor selectedRange])];

    [self removeInputElement];
}

- (void)testAChangeTheBrowserDidNotDescribeIsTakenBack
{
    [self startEditingAValidatedNumber];

    var element = [self installInputElement];

    /* A paste: the text it inserts is known only once it is in the element. */
    [editor _inputElementWillChange:{ inputType: "insertFromPaste", data: null, isComposing: NO, preventDefault: function() {} }];
    [self changeInBrowser:element to:@"abc50.000" caret:3 isComposing:NO];

    [self assert:@"50.000" equals:element.value];
    [self assert:@"50.000" equals:[editor string]];
    [self assert:0 equals:element.selectionStart message:@"the insertion point is back where it was"];

    [self removeInputElement];
}

- (void)testComposedTextIsJudgedWhenTheCompositionEnds
{
    [self startEditingAValidatedNumber];

    var element = [self installInputElement];

    /* A dead key and a letter: the accent shows while it is composed. */
    [editor _inputElementWillCompose:{}];
    [self changeInBrowser:element to:@"´50.000" caret:1 isComposing:YES];
    [self assert:@"´50.000" equals:element.value];

    [self changeInBrowser:element to:@"é50.000" caret:1 isComposing:YES];
    [editor _inputElementDidCompose:{}];

    [self assert:@"50.000" equals:element.value];
    [self assert:@"50.000" equals:[editor string]];

    [self removeInputElement];
}

// MARK: - Value

- (void)testValidateEditingTakesTheEditorsTextWhileEditingContinues
{
    [self startEditing];
    [self replaceTextWith:@"Validated"];
    [field validateEditing];

    [self assert:@"Validated" equals:[field stringValue]];
    [self assert:editor same:[field currentEditor]];
}

- (void)testReadingTheCellsValueTakesTheEditorsText
{
    [self startEditing];
    [self replaceTextWith:@"Read"];

    [self assert:@"Read" equals:[[field cell] stringValue]];
}

/*
    Each getter reads in a session of its own, because the first read makes
    the typed text the value.
*/
- (void)testEveryGetterReturnsTheTextBeingTyped
{
    var getters = [@selector(stringValue), @selector(objectValue), @selector(intValue), @selector(integerValue), @selector(floatValue), @selector(doubleValue)],
        values = [@"42.5", @"42.5", 42, 42, 42.5, 42.5];

    for (var i = 0; i < getters.length; i++)
    {
        var name = CPStringFromSelector(getters[i]);

        [field setStringValue:@"7"];
        [self startEditing];
        [self replaceTextWith:@"42.5"];

        [self assert:values[i] equals:[field performSelector:getters[i]] message:name];
        [self assert:editor same:[field currentEditor] message:name + ", editing continues"];
        [self assert:@"42.5" equals:[editor string] message:name + ", the editor's text"];
    }
}

- (void)testTheDelegateReadsTheTypedTextAtEveryChange
{
    [delegate setReadsValueAtChange:YES];

    [self startEditing];
    [self replaceTextWith:@"a"];
    [editor insertText:@"b"];

    [self assert:[@"a", @"ab"] equals:[delegate valuesAtChange]];
}

- (void)testReadingTheValueReturnsTheFormattersObject
{
    [field setFormatter:[CPNumberFormatter new]];
    [field setObjectValue:12];

    [self startEditing];
    [self replaceTextWith:@"42"];

    /* The formatter makes a CPDecimalNumber, so its value is compared. */
    [self assert:42 equals:[[field objectValue] doubleValue]];
    [self assert:@"42" equals:[field stringValue]];
}

- (void)testAStringTheFormatterRejectsIsReadAsItIsTyped
{
    [field setFormatter:[CPNumberFormatter new]];
    [field setObjectValue:12];

    [self startEditing];
    [self replaceTextWith:@"twelve"];

    [self assert:@"twelve" equals:[field stringValue]];
    [self assertTrue:([field objectValue] == nil) message:@"the text stands for no object"];
    [self assert:editor same:[field currentEditor]];
}

/*
    The editor holds the formatted text, which has fewer digits than the
    number.
*/
- (void)testReadingAnUntouchedValueKeepsItsPrecision
{
    var formatter = [CPNumberFormatter new];

    [formatter setNumberStyle:CPNumberFormatterDecimalStyle];
    [formatter setMaximumFractionDigits:2];
    [field setFormatter:formatter];
    [field setObjectValue:3.14159];

    [self startEditing];

    [self assert:3.14159 equals:[field objectValue]];
    [self assert:3.14159 equals:[field doubleValue]];
}

/*
    An observer that asks for the old value reads it while the new value is
    being announced, and the read finds typed text that is not yet the
    field's value.
*/
- (void)testSettingAnObservedValueWhileEditingAnnouncesTheTypedTextFirst
{
    [field addObserver:self forKeyPath:@"objectValue" options:CPKeyValueObservingOptionOld | CPKeyValueObservingOptionNew context:nil];

    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Typed"];
    [field setStringValue:@"Set"];

    [field removeObserver:self forKeyPath:@"objectValue"];

    [self assert:[@"Original, Typed", @"Typed, Set"] equals:observedChanges];
    [self assert:@"Set" equals:[field stringValue]];
    [self assertNull:[field currentEditor]];
}

/*
    In a window that is not key, a field that is being edited does not show
    the editing state.
*/
- (void)testAValueSetOnTheCellLeavesTheTextBeingEditedInAWindowThatIsNotKey
{
    var otherWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 100.0, 100.0) styleMask:CPTitledWindowMask];

    [theWindow makeFirstResponder:field];
    [otherWindow makeKeyWindow];
    [field addObserver:self forKeyPath:@"objectValue" options:CPKeyValueObservingOptionOld | CPKeyValueObservingOptionNew context:nil];

    [[field cell] setStringValue:@"Cell"];

    [field removeObserver:self forKeyPath:@"objectValue"];

    [self assert:[] equals:observedChanges];
    [self assert:@"Original" equals:[field stringValue]];
    [self assert:editor same:[field currentEditor]];
}

/*
    Apple documents that a text field posts the end of editing and then
    sends endEditing: to its cell.
*/
- (void)testTheFieldStillHasItsEditorWhenTheEndIsPosted
{
    var editorAtEnd = nil,
        testField = field;

    [delegate setEndHandler:function() { editorAtEnd = [testField currentEditor]; }];
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Typed"];
    [editor insertNewline:nil];

    [self assert:editor same:editorAtEnd];
}

/*
    The other field takes the same field editor while the first one is
    still ending its session, and must keep it.
*/
- (void)testTheDelegateCanEditAnotherFieldWhenItHearsOfTheEnd
{
    var otherField = [self otherField],
        testWindow = theWindow;

    [delegate setEndHandler:function() { [testWindow makeFirstResponder:otherField]; }];
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Typed"];
    [[delegate messages] removeAllObjects];
    [editor insertNewline:nil];

    [self assert:@"Typed" equals:[field stringValue]];
    [self assertNull:[field currentEditor]];
    [self assertFalse:[field hasThemeState:CPThemeStateEditing]];
    [self assert:editor same:[otherField currentEditor]];
    [self assert:editor same:[theWindow firstResponder]];
    [self assert:otherField same:[editor delegate]];
    [self assert:@"Other" equals:[editor string]];
    [self assert:[@"control:textShouldEndEditing:", @"control:isValidObject:", @"controlTextDidEndEditing:"] equals:[delegate messages]
         message:@"the first field is asked, and told, once"];
}

- (void)testTheDelegateCanEditAnotherFieldWhenTheWindowEndsTheEditing
{
    var otherField = [self otherField],
        testWindow = theWindow;

    [delegate setEndHandler:function() { [testWindow makeFirstResponder:otherField]; }];
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Typed"];
    [theWindow endEditingFor:field];

    [self assert:@"Typed" equals:[field stringValue]];
    [self assertNull:[field currentEditor]];
    [self assert:editor same:[otherField currentEditor]];
    [self assert:editor same:[theWindow firstResponder]];
    [self assert:otherField same:[editor delegate]];
    [self assert:@"Other" equals:[editor string]];
}

/*
    A field for entering one item after another is emptied when its text
    has been taken.
*/
- (void)testTheDelegateCanSetTheValueWhenItHearsOfTheEnd
{
    var testField = field;

    [delegate setEndHandler:function() { [testField setStringValue:@""]; }];
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Typed"];
    [editor insertNewline:nil];

    [self assert:@"" equals:[field stringValue]];
    [self assert:1 equals:[target actionCount]];
    [self assert:[CPControlTextDidBeginEditingNotification, CPControlTextDidChangeNotification, CPControlTextDidEndEditingNotification]
          equals:[self observedNames]];
}

- (void)testAbortEditingDiscardsTheTyping
{
    [self startEditing];
    [self replaceTextWith:@"Discarded"];

    [self assertTrue:[field abortEditing]];
    [self assert:@"Original" equals:[field stringValue]];
    [self assertNull:[field currentEditor]];
    [self assertNull:[editor superview]];
    [self assert:theWindow same:[theWindow firstResponder]];
    [self assertFalse:[[self observedNames] containsObject:CPControlTextDidEndEditingNotification]];
}

- (void)testAbortEditingWithoutASessionReturnsNO
{
    [self assertFalse:[field abortEditing]];
}

// MARK: - Binding

- (void)testEndingEditingSetsTheBoundValue
{
    var model = [_CPTextFieldEditingTestModel new];

    [model setName:@"Bound"];
    [field bind:CPValueBinding toObject:model withKeyPath:@"name" options:nil];

    [self startEditing];
    [self replaceTextWith:@"Edited"];

    [self assert:@"Bound" equals:[model name] message:@"the binding is set when editing ends"];

    [editor insertNewline:nil];

    [self assert:@"Edited" equals:[model name]];

    [field unbind:CPValueBinding];
}

- (void)testReadingTheValueLeavesTheBindingUntilEditingEnds
{
    var model = [_CPTextFieldEditingTestModel new];

    [model setName:@"Bound"];
    [field bind:CPValueBinding toObject:model withKeyPath:@"name" options:nil];

    [self startEditing];
    [self replaceTextWith:@"Edited"];

    [self assert:@"Edited" equals:[field stringValue]];
    [self assert:@"Bound" equals:[model name] message:@"after the read"];

    [editor insertNewline:nil];

    [self assert:@"Edited" equals:[model name] message:@"after editing"];

    [field unbind:CPValueBinding];
}

- (void)testAContinuousBindingFollowsEveryChange
{
    var model = [_CPTextFieldEditingTestModel new];

    [model setName:@"Bound"];
    [field bind:CPValueBinding toObject:model withKeyPath:@"name" options:@{ CPContinuouslyUpdatesValueBindingOption: YES }];

    [self startEditing];
    [self replaceTextWith:@"E"];

    [self assert:@"E" equals:[model name]];

    [editor insertText:@"d"];

    [self assert:@"Ed" equals:[model name]];

    [field unbind:CPValueBinding];
}

// MARK: - Commands

- (void)testACommandGoesToTheDelegateFirst
{
    [delegate setHandledCommand:@selector(insertNewline:)];

    [self startEditing];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assert:@"control:textView:doCommandBySelector: insertNewline:" equals:[[delegate messages] lastObject]];
    [self assert:editor same:[field currentEditor]];
    [self assert:0 equals:[target actionCount]];
}

// MARK: - A field that can be selected but not edited

- (void)makeFieldSelectable
{
    [field setEditable:NO];
    [field setSelectable:YES];
}

- (void)testASelectableFieldIsGivenTheFieldEditor
{
    [self makeFieldSelectable];
    [theWindow makeFirstResponder:field];

    [self assert:editor same:[theWindow firstResponder]];
    [self assert:editor same:[field currentEditor]];
    [self assertTrue:[editor isSelectable]];
    [self assertFalse:[editor isEditable]];
    [self assert:@"Original" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(0, 8), [editor selectedRange])];
}

- (void)testAPressGivesASelectableFieldTheFieldEditor
{
    [self makeFieldSelectable];
    [field mouseDown:[self mouseEvent:CPLeftMouseDown atX:20.0]];

    [self assert:editor same:[theWindow firstResponder]];
    [self assert:editor same:[field currentEditor]];
}

- (void)testAFieldThatIsNotSelectableIsNotGivenTheFieldEditor
{
    [field setSelectable:NO];
    [theWindow makeFirstResponder:field];
    [field selectText:nil];

    [self assertNull:[field currentEditor]];
    [self assertNull:[editor superview]];
}

- (void)testASelectableFieldDoesNotShowThatItIsEdited
{
    [self makeFieldSelectable];
    [theWindow makeFirstResponder:field];

    [self assertTrue:[theWindow isKeyWindow]];
    [self assertFalse:[field hasThemeState:CPThemeStateEditing] message:@"no focus ring"];
}

- (void)testTypingInASelectableFieldChangesNothing
{
    [self makeFieldSelectable];
    [theWindow makeFirstResponder:field];
    [self replaceTextWith:@"Typed"];
    [editor deleteBackward:nil];

    [self assert:@"Original" equals:[editor string]];
    [self assert:@"Original" equals:[field stringValue]];
    [self assert:[] equals:[delegate messages]];
}

/*
    The end is reported although nothing was edited, because the field
    editor left the field. Nothing can need validating, and there is no
    edited value to send an action for.
*/
- (void)testLeavingASelectableFieldIsReportedButSendsNoAction
{
    [self makeFieldSelectable];
    [field setSendsActionOnEndEditing:YES];
    [delegate setShouldEndEditing:NO];
    [theWindow makeFirstResponder:field];
    [theWindow makeFirstResponder:nil];

    [self assertNull:[field currentEditor]];
    [self assert:[@"controlTextDidEndEditing:"] equals:[delegate messages]];
    [self assert:[CPControlTextDidEndEditingNotification] equals:[self observedNames]];
    [self assert:1 equals:[delegate focusCount]];
    [self assert:1 equals:[delegate blurCount]];
    [self assert:0 equals:[target actionCount]];
    [self assert:@"Original" equals:[field stringValue]];
}

- (void)testReturnInASelectableFieldDoesNothing
{
    [self makeFieldSelectable];
    [theWindow makeFirstResponder:field];
    [editor setSelectedRange:CPMakeRange(2, 3)];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assert:editor same:[field currentEditor]];
    [self assertTrue:CPEqualRanges(CPMakeRange(2, 3), [editor selectedRange])];
    [self assert:0 equals:[target actionCount]];
    [self assert:[] equals:[self observedNames]];
}

- (void)testTabLeavesASelectableField
{
    var nextField = [self otherField];

    [self makeFieldSelectable];
    [field setNextKeyView:nextField];
    [theWindow makeFirstResponder:field];
    [editor doCommandBySelector:@selector(insertTab:)];

    [self assertNull:[field currentEditor]];
    [self assert:editor same:[nextField currentEditor]];
    [self assertTrue:[editor isEditable] message:@"the next field can be edited"];
}

/*
    A label can show a value that its model only computes, and has no way
    to set.
*/
- (void)testSelectingDoesNotSetTheBoundValue
{
    var model = [_CPTextFieldEditingTestModel new];

    [model setName:@"Bound"];
    [field bind:CPValueBinding toObject:model withKeyPath:@"name" options:nil];
    [self makeFieldSelectable];
    [model addObserver:self forKeyPath:@"name" options:CPKeyValueObservingOptionOld | CPKeyValueObservingOptionNew context:nil];

    [theWindow makeFirstResponder:field];
    [self assert:@"Bound" equals:[editor string]];
    [theWindow makeFirstResponder:nil];

    [model removeObserver:self forKeyPath:@"name"];
    [field unbind:CPValueBinding];

    [self assert:[] equals:observedChanges];
}

- (void)testASelectableFieldKeepsShowingItsFormattedValue
{
    [field setFormatter:[_CPTextFieldEditingTestWeightFormatter new]];
    [field setObjectValue:21.5];
    [self makeFieldSelectable];
    [theWindow makeFirstResponder:field];

    [self assert:@"21.5 kg" equals:[editor string]];
    [self assert:21.5 equals:[field objectValue] message:@"while it is selected"];

    [theWindow makeFirstResponder:nil];

    [self assert:21.5 equals:[field objectValue] message:@"afterwards"];
    [self assert:@"21.5 kg" equals:[field stringValue]];
}

- (void)testASelectableFieldThatBecomesEditableIsEditedAtOnce
{
    [field setFormatter:[_CPTextFieldEditingTestWeightFormatter new]];
    [field setObjectValue:21.5];
    [self makeFieldSelectable];
    [theWindow makeFirstResponder:field];
    [field setEditable:YES];

    [self assert:editor same:[field currentEditor]];
    [self assert:editor same:[theWindow firstResponder]];
    [self assertTrue:[editor isEditable]];
    [self assert:@"21.5" equals:[editor string] message:@"the text to edit has no unit"];
    [self assertTrue:[field hasThemeState:CPThemeStateEditing]];

    [self replaceTextWith:@"22"];
    [editor insertNewline:nil];

    [self assert:22 equals:[field objectValue]];
    [self assert:1 equals:[target actionCount]];
}

- (void)testASelectableFieldThatStopsBeingSelectableLosesTheFieldEditor
{
    [self makeFieldSelectable];
    [theWindow makeFirstResponder:field];
    [field setSelectable:NO];

    [self assertNull:[field currentEditor]];
    [self assert:theWindow same:[theWindow firstResponder]];
}

- (void)testSettingTheValueOfASelectableFieldTakesTheFieldEditorAway
{
    [self makeFieldSelectable];
    [theWindow makeFirstResponder:field];
    [field setStringValue:@"Changed"];

    [self assertNull:[field currentEditor]];
    [self assert:@"Changed" equals:[field stringValue]];
}

- (void)testASelectableFieldOffersAndCopiesItsSelection
{
    var item = [[CPMenuItem alloc] initWithTitle:@"" action:@selector(copy:) keyEquivalent:nil];

    [self makeFieldSelectable];
    [self assertFalse:!![field validateUserInterfaceItem:item] message:@"nothing is selected yet"];

    [theWindow makeFirstResponder:field];
    [field setSelectedRange:CPMakeRange(0, 4)];

    [self assertTrue:CPEqualRanges(CPMakeRange(0, 4), [field selectedRange])];
    [self assertTrue:!![field validateUserInterfaceItem:item]];

    /* The menu keeps the selection from when it opened, and Copy uses it. */
    var menu = [field menuForEvent:nil];

    [editor setSelectedRange:CPMakeRange(8, 0)];
    [field copy:[menu itemAtIndex:1]];

    [self assert:@"Orig" equals:[[CPPasteboard generalPasteboard] stringForType:CPStringPboardType]];

    var refusedActions = [@selector(cut:), @selector(paste:), @selector(delete:)];

    for (var i = 0; i < refusedActions.length; i++)
    {
        [item setAction:refusedActions[i]];
        [self assertFalse:!![field validateUserInterfaceItem:item] message:CPStringFromSelector(refusedActions[i])];
    }
}

// MARK: - Dragging from the first press

/*
    Returns a mouse event at aX in the window.
*/
- (CPEvent)mouseEvent:(CPEventType)aType atX:(float)aX
{
    return [self mouseEvent:aType atX:aX clickCount:1];
}

- (CPEvent)mouseEvent:(CPEventType)aType atX:(float)aX clickCount:(CPInteger)aClickCount
{
    return [CPEvent mouseEventWithType:aType location:CGPointMake(aX, 20.0) modifierFlags:0 timestamp:0 windowNumber:[theWindow windowNumber] context:nil eventNumber:0 clickCount:aClickCount pressure:0];
}

/*
    The press that gives a field the field editor goes to the field, and so
    does the drag that follows it.
*/
- (void)assertDraggingSelectsText
{
    var windowDelegate = [_CPTextFieldEditingTestWindowDelegate new],
        measuringEditor = [[_CPTextFieldEditingTestMeasuringEditor alloc] initWithFrame:CGRectMakeZero()];

    [windowDelegate setEditor:measuringEditor];
    [theWindow setDelegate:windowDelegate];

    [field mouseDown:[self mouseEvent:CPLeftMouseDown atX:20.0]];
    [self assert:measuringEditor same:[field currentEditor]];

    [field mouseDragged:[self mouseEvent:CPLeftMouseDragged atX:60.0]];
    [self assertTrue:CPEqualRanges(CPMakeRange(2, 4), [measuringEditor selectedRange])];

    [field mouseUp:[self mouseEvent:CPLeftMouseUp atX:60.0]];
    [field mouseDragged:[self mouseEvent:CPLeftMouseDragged atX:80.0]];
    [self assertTrue:CPEqualRanges(CPMakeRange(2, 4), [measuringEditor selectedRange]) message:@"the drag is over"];

    [theWindow setDelegate:nil];
}

- (void)testDraggingInASelectableFieldSelectsText
{
    [self makeFieldSelectable];
    [self assertDraggingSelectsText];
}

- (void)testDraggingInAnEditableFieldSelectsText
{
    [self assertDraggingSelectsText];
}

- (void)testTheReleaseOfATripleClickKeepsTheSelectedParagraph
{
    var windowDelegate = [_CPTextFieldEditingTestWindowDelegate new],
        measuringEditor = [[_CPTextFieldEditingTestMeasuringEditor alloc] initWithFrame:CGRectMakeZero()],
        release = [self mouseEvent:CPLeftMouseUp atX:20.0 clickCount:3];

    [windowDelegate setEditor:measuringEditor];
    [theWindow setDelegate:windowDelegate];
    [field setStringValue:@"one two\nthree"];

    [field mouseDown:[self mouseEvent:CPLeftMouseDown atX:20.0 clickCount:3]];
    CPApp._currentEvent = release;
    [field mouseUp:release];

    [self assert:@"{0, 8}" equals:CPStringFromRange([measuringEditor selectedRange])];

    [theWindow setDelegate:nil];
}

@end

/*
    Gives every object in the window the test's field editor.
*/
@implementation _CPTextFieldEditingTestWindowDelegate : CPObject
{
    CPText  _editor @accessors(property=editor);
}

- (CPText)windowWillReturnFieldEditor:(CPWindow)aWindow toObject:(id)anObject
{
    return _editor;
}

@end

/*
    A field editor whose characters are all 10 points wide, starting at the
    left edge of the window. Text cannot be measured without a DOM.
*/
@implementation _CPTextFieldEditingTestMeasuringEditor : _CPFieldEditor

- (CPInteger)_characterIndexForEvent:(CPEvent)anEvent
{
    return MIN(ROUND([anEvent locationInWindow].x / 10.0), [self string].length);
}

@end

/*
    Records the delegate messages of a text field, in order, and answers its
    questions as a test sets.
*/
@implementation _CPTextFieldEditingTestDelegate : CPObject
{
    CPArray     _messages @accessors(readonly, property=messages);
    BOOL        _shouldBeginEditing @accessors(setter=setShouldBeginEditing:);
    BOOL        _shouldEndEditing @accessors(setter=setShouldEndEditing:);
    BOOL        _acceptsRejectedStrings @accessors(setter=setAcceptsRejectedStrings:);
    BOOL        _acceptsObjects @accessors(setter=setAcceptsObjects:);
    SEL         _handledCommand @accessors(setter=setHandledCommand:);
    CPString    _rejectedString @accessors(readonly, property=rejectedString);
    id          _judgedObject @accessors(readonly, property=judgedObject);
    int         _focusCount @accessors(readonly, property=focusCount);
    int         _blurCount @accessors(readonly, property=blurCount);
    CPString    _refusedPartialString @accessors(readonly, property=refusedPartialString);
    CPString    _partialStringError @accessors(readonly, property=partialStringError);
    BOOL        _readsValueAtChange @accessors(setter=setReadsValueAtChange:);
    CPArray     _valuesAtChange @accessors(readonly, property=valuesAtChange);
    Function    _endHandler @accessors(setter=setEndHandler:);
}

- (id)init
{
    self = [super init];

    if (self)
    {
        _messages = [];
        _shouldBeginEditing = YES;
        _shouldEndEditing = YES;
        _acceptsObjects = YES;
        _focusCount = 0;
        _blurCount = 0;
        _valuesAtChange = [];
    }

    return self;
}

- (void)controlTextDidFocus:(CPNotification)aNotification
{
    _focusCount++;
}

- (void)controlTextDidBlur:(CPNotification)aNotification
{
    _blurCount++;
}

- (BOOL)control:(CPControl)aControl textShouldBeginEditing:(CPText)aFieldEditor
{
    [_messages addObject:@"control:textShouldBeginEditing:"];
    return _shouldBeginEditing;
}

- (BOOL)control:(CPControl)aControl textShouldEndEditing:(CPText)aFieldEditor
{
    [_messages addObject:@"control:textShouldEndEditing:"];
    return _shouldEndEditing;
}

- (BOOL)control:(CPControl)aControl didFailToFormatString:(CPString)aString errorDescription:(CPString)anError
{
    [_messages addObject:@"control:didFailToFormatString:errorDescription:"];
    _rejectedString = aString;
    return _acceptsRejectedStrings;
}

- (void)control:(CPControl)aControl didFailToValidatePartialString:(CPString)aString errorDescription:(CPString)anError
{
    _refusedPartialString = aString;
    _partialStringError = anError;
}

- (BOOL)control:(CPControl)aControl isValidObject:(id)anObject
{
    [_messages addObject:@"control:isValidObject:"];
    _judgedObject = anObject;
    return _acceptsObjects;
}

- (BOOL)control:(CPControl)aControl textView:(CPText)aFieldEditor doCommandBySelector:(SEL)aSelector
{
    if (aSelector !== _handledCommand)
        return NO;

    [_messages addObject:@"control:textView:doCommandBySelector: " + CPStringFromSelector(aSelector)];
    return YES;
}

- (void)controlTextDidBeginEditing:(CPNotification)aNotification
{
    [_messages addObject:@"controlTextDidBeginEditing:"];
}

- (void)controlTextDidChange:(CPNotification)aNotification
{
    [_messages addObject:@"controlTextDidChange:"];

    if (_readsValueAtChange)
        [_valuesAtChange addObject:[[aNotification object] stringValue]];
}

- (void)controlTextDidEndEditing:(CPNotification)aNotification
{
    [_messages addObject:@"controlTextDidEndEditing:"];

    if (_endHandler)
        _endHandler();
}

@end

/*
    Counts the actions it receives and records the sender's value at the
    last one. It disables the sender if a test asks for that.
*/
@implementation _CPTextFieldEditingTestTarget : CPObject
{
    int         _actionCount @accessors(readonly, property=actionCount);
    CPString    _valueAtAction @accessors(readonly, property=valueAtAction);
    BOOL        _disablesSender @accessors(setter=setDisablesSender:);
}

- (id)init
{
    self = [super init];

    if (self)
        _actionCount = 0;

    return self;
}

- (void)fieldAction:(id)sender
{
    _actionCount++;
    _valueAtAction = [sender stringValue];

    if (_disablesSender)
        [sender setEnabled:NO];
}

@end

/*
    A formatter that replaces a partial string holding lower-case letters
    with the same text in capitals.
*/
@implementation _CPTextFieldEditingTestUppercaseFormatter : CPFormatter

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

    if (capitals === aPartialString)
        return YES;

    @deref(aNewString) = capitals;
    return NO;
}

@end

/*
    Shows a number with its unit, and gives the number alone as the editing
    string. It reads only a number without a unit.
*/
@implementation _CPTextFieldEditingTestWeightFormatter : CPFormatter

- (CPString)stringForObjectValue:(id)anObject
{
    return [anObject isKindOfClass:[CPNumber class]] ? [anObject description] + @" kg" : nil;
}

- (CPString)editingStringForObjectValue:(id)anObject
{
    return [anObject isKindOfClass:[CPNumber class]] ? [anObject description] : nil;
}

- (BOOL)getObjectValue:(idRef)anObjectRef forString:(CPString)aString errorDescription:(CPStringRef)anErrorRef
{
    if (!/^[0-9.]+$/.test(aString))
        return NO;

    @deref(anObjectRef) = parseFloat(aString);
    return YES;
}

@end

/*
    An object with a name, for the value binding.
*/
@implementation _CPTextFieldEditingTestModel : CPObject
{
    CPString    _name @accessors(property=name);
}

@end

/*
    A view that accepts first responder status, as a key view.
*/
@implementation _CPTextFieldEditingTestResponderView : CPView

- (BOOL)acceptsFirstResponder
{
    return YES;
}

@end
