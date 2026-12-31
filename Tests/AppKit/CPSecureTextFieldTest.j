/*
 *  CPSecureTextFieldTest.j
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
    Tests of a secure text field while it is edited, against the
    NSSecureTextField and NSSecureTextFieldCell contracts: the cell supplies
    a field editor of its own, which does not show the text and does not let
    the user cut or copy it. They also test that the text does not stay in
    the editor or in the browser's input element once editing ends. The
    tests need no DOM; plain objects stand in for the input element.
*/

@import <AppKit/AppKit.j>

@class _CPSecureTextFieldTestWindowDelegate
@class _CPSecureTextFieldTestAbortingDelegate
@class _CPSecureTextFieldTestTarget
@class _CPSecureTextFieldTestLineHeightCell
@class _CPSecureTextFieldTestMeasuringEditor

@implementation CPSecureTextFieldTest : OJTestCase
{
    CPWindow            theWindow;
    CPSecureTextField   secureField;
    CPTextField         plainField;
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];

    theWindow = [self makeWindow];
    secureField = [self addField:CPSecureTextField toWindow:theWindow y:10.0 string:@"Secret"];
    plainField = [self addField:CPTextField toWindow:theWindow y:50.0 string:@"Plain"];

    [secureField setNextKeyView:plainField];
    [plainField setNextKeyView:secureField];
    [theWindow makeKeyWindow];

    [self putOnPasteboard:@"Earlier"];
}

/* Titled, so that it can become the key window. */
- (CPWindow)makeWindow
{
    return [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 200.0) styleMask:CPTitledWindowMask];
}

- (CPTextField)addField:(Class)aClass toWindow:(CPWindow)aWindow y:(float)y string:(CPString)aString
{
    var field = [[aClass alloc] initWithFrame:CGRectMake(10.0, y, 200.0, 29.0)];

    [field setEditable:YES];
    [field setStringValue:aString];
    [[aWindow contentView] addSubview:field];

    return field;
}

- (void)putOnPasteboard:(CPString)aString
{
    var pasteboard = [CPPasteboard generalPasteboard];

    [pasteboard declareTypes:[CPStringPboardType] owner:nil];
    [pasteboard setString:aString forType:CPStringPboardType];
}

- (CPString)stringOnPasteboard
{
    return [[CPPasteboard generalPasteboard] stringForType:CPStringPboardType];
}

/*
    Starts editing the secure field, and returns its field editor.
*/
- (_CPSecureFieldEditor)editSecureField
{
    [theWindow makeFirstResponder:secureField];

    return [secureField currentEditor];
}

/*
    Stands in for the browser's input element.
*/
- (JSObject)inputElementWithValue:(CPString)aString
{
    return {
        nodeName: "INPUT",
        value: aString,
        selectionStart: 0,
        selectionEnd: aString.length,
        style: {},
        parentNode: null,
        ownerDocument: { activeElement: null },
        addEventListener: function() {},
        blur: function() {},
        setSelectionRange: function(start, end) { this.selectionStart = start; this.selectionEnd = end; }
    };
}

// MARK: - The field editor

- (void)testASecureFieldIsEditedInASecureFieldEditor
{
    var editor = [self editSecureField];

    [self assertTrue:[editor isKindOfClass:_CPSecureFieldEditor]];
    [self assertTrue:[editor isFieldEditor]];
    [self assert:editor same:[theWindow firstResponder]];
    [self assert:secureField same:[editor delegate]];
    [self assert:@"Secret" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(0, 6), [editor selectedRange])];
    [self assertTrue:[secureField hasThemeState:CPThemeStateEditing]];
}

- (void)testAPlainFieldIsNotEditedInASecureFieldEditor
{
    [theWindow makeFirstResponder:plainField];

    [self assertFalse:[[plainField currentEditor] isKindOfClass:_CPSecureFieldEditor]];
    [self assert:[theWindow fieldEditor:NO forObject:nil] same:[plainField currentEditor]];
}

- (void)testTheWindowReturnsTheEditorOfTheFieldsCell
{
    var windowDelegate = [_CPSecureTextFieldTestWindowDelegate new];

    [theWindow setDelegate:windowDelegate];

    var editor = [theWindow fieldEditor:YES forObject:secureField];

    [self assertTrue:[editor isKindOfClass:_CPSecureFieldEditor]];
    [self assert:0 equals:[windowDelegate requestCount] message:@"the delegate is not asked for a cell with an editor of its own"];

    [self assert:[windowDelegate editor] same:[theWindow fieldEditor:YES forObject:plainField]];
    [self assert:[self editSecureField] same:editor];
}

- (void)testTheSecureFieldsOfAWindowShareOneEditor
{
    var otherField = [self addField:CPSecureTextField toWindow:theWindow y:90.0 string:@"Other"],
        otherWindow = [self makeWindow],
        fieldInOtherWindow = [self addField:CPSecureTextField toWindow:otherWindow y:10.0 string:@"Elsewhere"],
        editor = [self editSecureField];

    [theWindow makeFirstResponder:otherField];

    [self assert:editor same:[otherField currentEditor]];
    [self assertNull:[secureField currentEditor]];
    [self assert:@"Other" equals:[editor string]];
    [self assert:editor notSame:[otherWindow fieldEditor:YES forObject:fieldInOtherWindow]];
}

- (void)testTheTypedTextBecomesTheValue
{
    var target = [_CPSecureTextFieldTestTarget new],
        editor = [self editSecureField];

    [secureField setTarget:target];
    [secureField setAction:@selector(fieldAction:)];
    [editor selectAll:nil];
    [editor insertText:@"Changed"];
    [editor insertNewline:nil];

    [self assert:@"Changed" equals:[secureField stringValue]];
    [self assert:@"Changed" equals:[target valueAtAction]];
}

- (void)testTheValueReadWhileEditingIsTheTypedText
{
    var editor = [self editSecureField];

    [editor selectAll:nil];
    [editor insertText:@"Changed"];

    [self assert:@"Changed" equals:[secureField stringValue]];
    [self assert:@"Changed" equals:[secureField objectValue]];
    [self assert:editor same:[secureField currentEditor]];
}

// MARK: - Cut, copy and paste

- (void)testTheTextCannotBeCopiedOrCut
{
    var editor = [self editSecureField],
        actions = [@selector(copy:), @selector(cut:)];

    for (var i = 0; i < actions.length; i++)
    {
        var name = CPStringFromSelector(actions[i]);

        [editor selectAll:nil];
        [editor performSelector:actions[i] withObject:nil];

        [self assert:@"Earlier" equals:[self stringOnPasteboard] message:name + " to the editor, pasteboard"];
        [self assert:@"Secret" equals:[editor string] message:name + " to the editor, text"];

        [secureField performSelector:actions[i] withObject:nil];

        [self assert:@"Earlier" equals:[self stringOnPasteboard] message:name + " to the field, pasteboard"];
        [self assert:@"Secret" equals:[editor string] message:name + " to the field, text"];
    }
}

- (void)testMenusDoNotOfferCopyAndCut
{
    var editor = [self editSecureField],
        item = [[CPMenuItem alloc] initWithTitle:@"" action:@selector(copy:) keyEquivalent:nil];

    [editor selectAll:nil];

    [self assertFalse:!![editor validateUserInterfaceItem:item] message:@"Copy, asked of the editor"];
    [self assertFalse:!![secureField validateUserInterfaceItem:item] message:@"Copy, asked of the field"];

    [item setAction:@selector(cut:)];

    [self assertFalse:!![editor validateUserInterfaceItem:item] message:@"Cut, asked of the editor"];
    [self assertFalse:!![secureField validateUserInterfaceItem:item] message:@"Cut, asked of the field"];

    var allowedActions = [@selector(paste:), @selector(delete:), @selector(selectAll:)];

    for (var i = 0; i < allowedActions.length; i++)
    {
        var name = CPStringFromSelector(allowedActions[i]);

        [item setAction:allowedActions[i]];

        [self assertTrue:!![editor validateUserInterfaceItem:item] message:name + " asked of the editor"];
        [self assertTrue:!![secureField validateUserInterfaceItem:item] message:name + " asked of the field"];
    }
}

- (void)testAFieldThatIsNotEditedCannotBeCopiedEither
{
    var item = [[CPMenuItem alloc] initWithTitle:@"" action:@selector(copy:) keyEquivalent:nil];

    [secureField setEditable:NO];
    [secureField setSelectable:YES];
    [theWindow makeFirstResponder:secureField];
    [secureField copy:nil];
    [secureField cut:nil];

    [self assert:@"Earlier" equals:[self stringOnPasteboard]];
    [self assert:@"Secret" equals:[secureField stringValue]];
    [self assertFalse:!![secureField validateUserInterfaceItem:item] message:@"Copy"];

    [item setAction:@selector(cut:)];
    [self assertFalse:!![secureField validateUserInterfaceItem:item] message:@"Cut"];
}

- (void)testAPasswordCanBePasted
{
    var editor = [self editSecureField];

    [self putOnPasteboard:@"from a\npassword manager"];
    [editor selectAll:nil];
    [editor paste:nil];

    [self assert:@"from apassword manager" equals:[editor string]];
}

// MARK: - One line

- (void)testTheTextStaysOnOneLine
{
    var editor = [self editSecureField];

    [editor _setWrapsLines:YES];
    [self assertFalse:!![editor _wrapsLines]];

    [editor insertNewlineIgnoringFieldEditor:nil];
    [self assert:@"Secret" equals:[editor string]];
}

- (void)testATallFieldDrawsItsBulletsWhereItIsEdited
{
    var cell = [[_CPSecureTextFieldTestLineHeightCell alloc] initTextCell:@"Secret"];

    [secureField setValue:CPCenterVerticalTextAlignment forThemeAttribute:@"vertical-alignment"];
    [secureField setCell:cell];
    [cell setUsesSingleLineMode:NO];
    [cell setWraps:YES];

    var frame = [cell _titleTextFrameInRect:CGRectMake(0.0, 0.0, 100.0, 60.0) inView:secureField string:@"\u2022" lineHeight:16.0 wraps:YES];

    [self assert:16.0 equals:CGRectGetHeight(frame)];
    [self assert:22.0 equals:CGRectGetMinY(frame)];
}

// MARK: - The browser's input element

- (void)testTheInputElementIsAPasswordInput
{
    var editor = [self editSecureField],
        createdElement = [self inputElementWithValue:@""],
        tagName = nil;

    editor._DOMElement = {
        ownerDocument: {
            createElement: function(aTagName) { tagName = aTagName; return createdElement; }
        }
    };

    var element = [editor _inputElement];

    [self assert:createdElement same:element];
    [self assert:@"input" equals:tagName];
    [self assert:@"password" equals:element.type];

    editor._DOMInputElement = nil;
}

- (void)testThePlainEditorsInputElementIsNoPasswordInput
{
    var editor = [theWindow fieldEditor:YES forObject:plainField],
        createdElement = [self inputElementWithValue:@""];

    editor._DOMElement = { ownerDocument: { createElement: function() { return createdElement; } } };

    [self assert:@"text" equals:[editor _inputElement].type];

    editor._DOMInputElement = nil;
}

/*
    Ends editing the secure field with aFunction, and checks that neither
    the editor nor the input element keeps the text.
*/
- (void)assertNothingIsKeptAfter:(Function)aFunction message:(CPString)aMessage
{
    var editor = [self editSecureField],
        element = [self inputElementWithValue:@"Secret"];

    editor._DOMInputElement = element;
    aFunction();

    [self assertNull:[secureField currentEditor] message:aMessage + ": the session"];
    [self assertNull:[editor superview] message:aMessage + ": the editor's place"];
    [self assert:@"" equals:[editor string] message:aMessage + ": the editor's text"];
    [self assert:@"" equals:element.value message:aMessage + ": the element's text"];
    [self assertTrue:!editor._DOMInputElement message:aMessage + ": the element"];
}

- (void)testNothingIsKeptOnceEditingEnds
{
    [self assertNothingIsKeptAfter:function() { [theWindow makeFirstResponder:plainField]; } message:@"another field"];
    [self assertNothingIsKeptAfter:function() { [secureField abortEditing]; } message:@"abortEditing"];
    [self assertNothingIsKeptAfter:function() { [theWindow endEditingFor:secureField]; } message:@"endEditingFor: the field"];
    [self assertNothingIsKeptAfter:function() { [theWindow endEditingFor:nil]; } message:@"endEditingFor: nil"];
    [self assertNothingIsKeptAfter:function() { [secureField setEnabled:NO]; } message:@"a disabled field"];
}

/*
    The application ends editing when it is told that editing has begun,
    while the typed text is still on its way from the input element.
*/
- (void)testNothingIsKeptWhenEditingEndsWhileTextArrives
{
    var editor = [self editSecureField],
        element = [self inputElementWithValue:@"Secrets"];

    editor._DOMInputElement = element;
    [secureField setDelegate:[_CPSecureTextFieldTestAbortingDelegate new]];
    [editor _inputElementDidChange:{ isComposing: false }];

    [self assertNull:[secureField currentEditor]];
    [self assert:@"" equals:[editor string]];
    [self assert:@"" equals:element.value];
    [self assert:@"Secret" equals:[secureField stringValue]];
}

// MARK: - The window

- (void)testEndEditingForTakesTheTypedText
{
    var editor = [self editSecureField];

    [editor selectAll:nil];
    [editor insertText:@"Typed"];
    [theWindow endEditingFor:nil];

    [self assert:theWindow same:[theWindow firstResponder]];
    [self assert:@"Typed" equals:[secureField stringValue]];
    [self assertFalse:[secureField hasThemeState:CPThemeStateEditing]];
}

- (void)testTabMovesBetweenASecureFieldAndAPlainOne
{
    var editor = [self editSecureField];

    [editor insertTab:nil];

    var plainEditor = [plainField currentEditor];

    [self assert:plainEditor same:[theWindow firstResponder]];
    [self assert:@"Plain" equals:[plainEditor string]];

    [plainEditor insertTab:nil];

    [self assert:editor same:[theWindow firstResponder]];
    [self assert:@"Secret" equals:[editor string]];
}

- (void)testTheKeyViewLoopRunsThroughTheFieldNotItsEditor
{
    [self editSecureField];
    [theWindow recalculateKeyViewLoop];

    [self assert:plainField same:[secureField nextKeyView]];
}

// MARK: - Echoing bullets

- (void)testTheEditorEchoesBulletsAsTheCellDoes
{
    var editor = [self editSecureField];

    [self assertTrue:[editor echosBullets]];

    [[secureField cell] setEchosBullets:NO];

    [self assertFalse:[editor echosBullets] message:@"changed while the field is edited"];
    [self assert:@"Secret" equals:[editor string]];

    var otherField = [self addField:CPSecureTextField toWindow:theWindow y:90.0 string:@"abc"];

    [theWindow makeFirstResponder:otherField];
    [self assertTrue:[editor echosBullets] message:@"another field"];

    [theWindow makeFirstResponder:secureField];
    [self assertFalse:[editor echosBullets] message:@"the first field again"];
}

/*
    A press places the insertion point by the width of the text that shows.
*/
- (void)testAPressIsMeasuredAgainstTheBullets
{
    var editor = [self editSecureField];

    [self assert:@"\u2022\u2022\u2022\u2022\u2022\u2022" equals:[editor _shownString]];

    [theWindow makeFirstResponder:plainField];
    [self assert:@"Plain" equals:[[plainField currentEditor] _shownString]];
}

- (void)testADoubleClickDoesNotRevealTheWordsOfThePassword
{
    var editor = [[_CPSecureTextFieldTestMeasuringEditor alloc] initWithFrame:CGRectMakeZero()];

    [editor setString:@"one two"];
    [editor mouseDown:[CPEvent mouseEventWithType:CPLeftMouseDown location:CGPointMakeZero() modifierFlags:0 timestamp:0 windowNumber:[theWindow windowNumber] context:nil eventNumber:0 clickCount:2 pressure:0]];

    [self assert:@"{0, 7}" equals:CPStringFromRange([editor selectedRange])];
}

- (void)testWithoutBulletsTheInputElementShowsOnlyTheInsertionPoint
{
    var editor = [self editSecureField],
        element = [self inputElementWithValue:@"Secret"];

    editor._DOMInputElement = element;
    [editor setTextColor:[CPColor redColor]];

    var textColor = [[CPColor redColor] cssString];

    [self assert:textColor equals:element.style.color];
    [self assert:textColor equals:element.style.caretColor];

    [[secureField cell] setEchosBullets:NO];

    [self assert:@"transparent" equals:element.style.color];
    [self assert:textColor equals:element.style.caretColor];

    editor._DOMInputElement = nil;
}

@end

/*
    A window delegate that supplies a field editor of its own for every
    object, and counts how often it is asked.
*/
@implementation _CPSecureTextFieldTestWindowDelegate : CPObject
{
    CPText  _editor @accessors(readonly, property=editor);
    int     _requestCount @accessors(readonly, property=requestCount);
}

- (id)init
{
    self = [super init];

    if (self)
    {
        _editor = [[_CPFieldEditor alloc] initWithFrame:CGRectMakeZero()];
        _requestCount = 0;
    }

    return self;
}

- (CPText)windowWillReturnFieldEditor:(CPWindow)aWindow toObject:(id)anObject
{
    _requestCount++;

    return _editor;
}

@end

/*
    A delegate that aborts the editing of its field as soon as it begins.
*/
@implementation _CPSecureTextFieldTestAbortingDelegate : CPObject

- (void)controlTextDidBeginEditing:(CPNotification)aNotification
{
    [[aNotification object] abortEditing];
}

@end

/*
    Records the sender's value when it receives the action.
*/
@implementation _CPSecureTextFieldTestTarget : CPObject
{
    CPString    _valueAtAction @accessors(readonly, property=valueAtAction);
}

- (void)fieldAction:(id)sender
{
    _valueAtAction = [sender stringValue];
}

@end

/*
    A secure cell with a fixed line height of 16 points, so that the placing
    of its text can be tested without a DOM to measure the font.
*/
@implementation _CPSecureTextFieldTestLineHeightCell : CPSecureTextFieldCell

- (float)_titleLineHeight
{
    return 16.0;
}

@end

/*
    Replaces the measurement of text, which requires a DOM.
*/
@implementation _CPSecureTextFieldTestMeasuringEditor : _CPSecureFieldEditor

- (CPInteger)_characterIndexForEvent:(CPEvent)anEvent
{
    return 1;
}

@end
