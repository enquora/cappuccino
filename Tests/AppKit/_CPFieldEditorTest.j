/*
 *  _CPFieldEditorTest.j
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
    Tests of the window's field editor against the NSText contract for a
    field editor: its text and selection, the attributes a cell gives it,
    the delegate messages and notifications of an editing session, and the
    text movements that end one. The tests need no DOM.
*/

@import <AppKit/AppKit.j>

@class _CPFieldEditorTestDelegate
@class _CPFieldEditorTestResponder

@implementation _CPFieldEditorTest : OJTestCase
{
    CPWindow                    theWindow;
    _CPFieldEditor              editor;
    _CPFieldEditorTestDelegate  delegate;
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];

    theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 300.0, 100.0) styleMask:CPBorderlessWindowMask];
    editor = [theWindow fieldEditor:YES forObject:nil];
    delegate = [_CPFieldEditorTestDelegate new];

    [[theWindow contentView] addSubview:editor];
    [editor setDelegate:delegate];
}

- (void)tearDown
{
    [editor setDelegate:nil];
}

// MARK: - Text and selection

- (void)testANewFieldEditorIsAnEmptyEditableFieldEditor
{
    var newEditor = [[_CPFieldEditor alloc] initWithFrame:CGRectMakeZero()];

    [self assertTrue:[newEditor isFieldEditor]];
    [self assert:@"" equals:[newEditor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(0, 0), [newEditor selectedRange])];
    [self assertTrue:[newEditor isEditable]];
    [self assertTrue:[newEditor isSelectable]];
}

- (void)testTheSelectionIsLimitedToTheText
{
    [editor setString:@"abcd"];
    [editor setSelectedRange:CPMakeRange(2, 10)];

    [self assertTrue:CPEqualRanges(CPMakeRange(2, 2), [editor selectedRange])];

    [editor setSelectedRange:CPMakeRange(9, 1)];

    [self assertTrue:CPEqualRanges(CPMakeRange(4, 0), [editor selectedRange])];
}

- (void)testNewTextKeepsTheSelectionInsideIt
{
    [editor setString:@"abcdef"];
    [editor setSelectedRange:CPMakeRange(3, 2)];
    [editor setString:@"abcd"];

    [self assertTrue:CPEqualRanges(CPMakeRange(3, 1), [editor selectedRange])];

    [editor setString:@"ab"];

    [self assertTrue:CPEqualRanges(CPMakeRange(2, 0), [editor selectedRange])];
}

- (void)testSelectAllSelectsTheWholeText
{
    [editor setString:@"Select all"];
    [editor selectAll:nil];

    [self assertTrue:CPEqualRanges(CPMakeRange(0, 10), [editor selectedRange])];
}

- (void)testSettingTheTextSendsNoDelegateMessages
{
    [editor setString:@"Set in code"];

    [self assert:[] equals:[delegate messages]];
}

// MARK: - Attributes from the cell

- (void)testTheFieldEditorKeepsTheAttributesTheCellGivesIt
{
    var cell = [[CPTextFieldCell alloc] initTextCell:@"Cell"],
        font = [CPFont boldSystemFontOfSize:15.0],
        textColor = [CPColor redColor];

    [cell setFont:font];
    [cell setTextColor:textColor];
    [cell setAlignment:CPRightTextAlignment];
    [cell setEditable:NO];
    [cell setSelectable:YES];
    [cell setAllowsEditingTextAttributes:YES];
    [cell setImportsGraphics:YES];
    [cell setAllowsUndo:NO];
    [cell setBaseWritingDirection:CPWritingDirectionRightToLeft];

    [cell setUpFieldEditorAttributes:editor];

    [self assert:font same:[editor font]];
    [self assert:textColor same:[editor textColor]];
    [self assertFalse:[editor drawsBackground]];
    [self assert:CPRightTextAlignment equals:[editor alignment]];
    [self assertFalse:[editor isEditable]];
    [self assertTrue:[editor isSelectable]];
    [self assertTrue:[editor isRichText]];
    [self assertTrue:[editor importsGraphics]];
    [self assertFalse:[editor allowsUndo]];
    [self assert:CPWritingDirectionRightToLeft equals:[editor baseWritingDirection]];
}

// MARK: - Typing

- (void)testTypingReplacesTheSelection
{
    [editor setString:@"Hello"];
    [editor setSelectedRange:CPMakeRange(1, 3)];
    [editor insertText:@"a"];

    [self assert:@"Hao" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(2, 0), [editor selectedRange])];
}

- (void)testTypingAnAttributedStringInsertsItsCharacters
{
    [editor insertText:[[CPAttributedString alloc] initWithString:@"styled"]];

    [self assert:@"styled" equals:[editor string]];
}

- (void)testTheFirstChangeBeginsEditing
{
    [editor insertText:@"a"];
    [editor insertText:@"b"];

    [self assert:[@"textShouldBeginEditing:", @"textDidBeginEditing:", @"textDidChange:", @"textDidChange:"] equals:[delegate messages]];
    [self assert:editor same:[delegate lastNotificationObject]];
}

- (void)testTheDelegateCanRefuseToBeginEditing
{
    [delegate setShouldBeginEditing:NO];
    [editor setString:@"Kept"];
    [editor insertText:@"x"];

    [self assert:@"Kept" equals:[editor string]];
    [self assert:[@"textShouldBeginEditing:"] equals:[delegate messages]];
}

- (void)testTheDelegateIsAskedAboutEachChange
{
    [editor setString:@"12"];
    [editor setSelectedRange:CPMakeRange(1, 1)];
    [editor insertText:@"3"];

    [self assertTrue:CPEqualRanges(CPMakeRange(1, 1), [delegate lastChangeRange])];
    [self assert:@"3" equals:[delegate lastReplacementString]];

    [editor deleteBackward:nil];

    [self assertTrue:CPEqualRanges(CPMakeRange(1, 1), [delegate lastChangeRange])];
    [self assert:@"" equals:[delegate lastReplacementString]];
}

- (void)testTheDelegateCanRefuseAChange
{
    [delegate setRefusedReplacement:@"a"];
    [editor setString:@"12"];
    [editor setSelectedRange:CPMakeRange(2, 0)];
    [editor insertText:@"a"];

    [self assert:@"12" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(2, 0), [editor selectedRange])];
    [self assert:[@"textShouldBeginEditing:"] equals:[delegate messages] message:@"a refused change does not begin editing"];
}

- (void)testAFieldEditorThatIsNotEditableDoesNotChange
{
    [editor setString:@"Fixed"];
    [editor setEditable:NO];
    [editor insertText:@"x"];
    [editor deleteBackward:nil];

    [self assert:@"Fixed" equals:[editor string]];
    [self assert:[] equals:[delegate messages]];
}

- (void)testDeletingBackwardRemovesTheCharacterBeforeTheInsertionPoint
{
    [editor setString:@"abc"];
    [editor setSelectedRange:CPMakeRange(2, 0)];
    [editor deleteBackward:nil];

    [self assert:@"ac" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(1, 0), [editor selectedRange])];
}

- (void)testDeletingForwardRemovesTheCharacterAfterTheInsertionPoint
{
    [editor setString:@"abc"];
    [editor setSelectedRange:CPMakeRange(1, 0)];
    [editor deleteForward:nil];

    [self assert:@"ac" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(1, 0), [editor selectedRange])];
}

- (void)testDeletingRemovesTheSelection
{
    [editor setString:@"abcdef"];
    [editor setSelectedRange:CPMakeRange(1, 3)];
    [editor delete:nil];

    [self assert:@"aef" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(1, 0), [editor selectedRange])];
}

- (void)testDeletingPastAnEndChangesNothingAndBeginsNoEditing
{
    [editor setString:@"abc"];
    [editor setSelectedRange:CPMakeRange(0, 0)];
    [editor deleteBackward:nil];

    [editor setSelectedRange:CPMakeRange(3, 0)];
    [editor deleteForward:nil];

    [editor delete:nil];

    [self assert:@"abc" equals:[editor string]];
    [self assert:[] equals:[delegate messages]];
}

- (void)testInsertingIgnoringTheFieldEditorInsertsTheCharacter
{
    [editor insertNewlineIgnoringFieldEditor:nil];
    [editor insertTabIgnoringFieldEditor:nil];

    [self assert:@"\n\t" equals:[editor string]];
    [self assertFalse:[[delegate messages] containsObject:@"textDidEndEditing:"]];
}

// MARK: - Ending

- (void)testEachEndingCommandEndsEditingWithItsMovement
{
    var commands = [
            [@selector(insertNewline:), CPReturnTextMovement],
            [@selector(insertTab:), CPTabTextMovement],
            [@selector(insertBacktab:), CPBacktabTextMovement],
            [@selector(cancelOperation:), CPCancelTextMovement]
        ];

    for (var i = 0; i < commands.length; i++)
    {
        [delegate reset];
        [editor insertText:@"x"];
        [editor performSelector:commands[i][0] withObject:nil];

        [self assert:@"textDidEndEditing:" equals:[[delegate messages] lastObject] message:CPStringFromSelector(commands[i][0])];
        [self assert:commands[i][1] equals:[delegate lastTextMovement] message:CPStringFromSelector(commands[i][0])];
    }
}

- (void)testReturnEndsEditingWithoutAnEdit
{
    [editor insertNewline:nil];

    [self assert:[@"textShouldEndEditing:", @"textDidEndEditing:"] equals:[delegate messages]];
    [self assert:CPReturnTextMovement equals:[delegate lastTextMovement]];
}

- (void)testEditingBeginsAgainAfterItEnds
{
    [editor insertText:@"a"];
    [editor insertNewline:nil];
    [delegate reset];
    [editor insertText:@"b"];

    [self assert:[@"textShouldBeginEditing:", @"textDidBeginEditing:", @"textDidChange:"] equals:[delegate messages]];
}

- (void)testTheDelegateCanRefuseToEndEditing
{
    [delegate setShouldEndEditing:NO];
    [editor insertText:@"a"];
    [editor insertNewline:nil];

    [self assertFalse:[[delegate messages] containsObject:@"textDidEndEditing:"]];
    [self assert:@"a" equals:[editor string]];
}

- (void)testAFieldEditorThatIsNotEditableDoesNotAskToEndEditing
{
    [editor setEditable:NO];
    [editor insertNewline:nil];

    [self assert:[@"textDidEndEditing:"] equals:[delegate messages]];
}

// MARK: - First responder

- (void)testASelectableFieldEditorAcceptsFirstResponder
{
    [self assertTrue:[editor acceptsFirstResponder]];

    [editor setSelectable:NO];

    [self assertFalse:[editor acceptsFirstResponder]];
}

- (void)testResigningEndsAnEditThatBegan
{
    [theWindow makeFirstResponder:editor];
    [editor insertText:@"a"];
    [delegate reset];
    [theWindow makeFirstResponder:nil];

    [self assert:[@"textShouldEndEditing:", @"textDidEndEditing:"] equals:[delegate messages]];
    [self assert:CPOtherTextMovement equals:[delegate lastTextMovement]];
    [self assert:theWindow same:[theWindow firstResponder]];
}

- (void)testResigningWithoutAnEditEndsEditing
{
    [theWindow makeFirstResponder:editor];
    [theWindow makeFirstResponder:nil];

    [self assert:[@"textShouldEndEditing:", @"textDidEndEditing:"] equals:[delegate messages]];
    [self assert:CPOtherTextMovement equals:[delegate lastTextMovement]];
}

- (void)testTheFieldEditorTakesTheTabKey
{
    [self assertTrue:[editor _wantsTabKey]];
}

- (void)testAKeyPressDoesNotReachTheNextResponder
{
    var nextResponder = [_CPFieldEditorTestResponder new];

    [editor setNextResponder:nextResponder];
    [editor keyDown:[CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:0 timestamp:0 windowNumber:0 context:nil characters:@"a" charactersIgnoringModifiers:@"a" isARepeat:NO keyCode:65]];
    [editor keyUp:[CPEvent keyEventWithType:CPKeyUp location:CGPointMakeZero() modifierFlags:0 timestamp:0 windowNumber:0 context:nil characters:@"a" charactersIgnoringModifiers:@"a" isARepeat:NO keyCode:65]];

    [self assertFalse:[nextResponder receivedKey]];
    [self assert:@"a" equals:[editor string] message:@"without a DOM the key is typed into the editor's text"];
}

- (void)testTheDelegateCanRefuseResigning
{
    [delegate setShouldEndEditing:NO];
    [theWindow makeFirstResponder:editor];
    [editor insertText:@"a"];

    [self assertFalse:[theWindow makeFirstResponder:nil]];
    [self assert:editor same:[theWindow firstResponder]];
    [self assertFalse:[[delegate messages] containsObject:@"textDidEndEditing:"]];
}

// MARK: - Delegate

- (void)testANewDelegateStartsANewSession
{
    var otherDelegate = [_CPFieldEditorTestDelegate new];

    [editor insertText:@"a"];
    [editor setDelegate:otherDelegate];
    [editor insertText:@"b"];

    [self assert:[@"textShouldBeginEditing:", @"textDidBeginEditing:", @"textDidChange:"] equals:[otherDelegate messages]];
    [self assert:[@"textShouldBeginEditing:", @"textDidBeginEditing:", @"textDidChange:"] equals:[delegate messages]];

    [editor setDelegate:nil];
}

- (void)testSettingTheSameDelegateKeepsTheSession
{
    [editor insertText:@"a"];
    [editor setDelegate:delegate];
    [editor insertText:@"b"];

    [self assert:[@"textShouldBeginEditing:", @"textDidBeginEditing:", @"textDidChange:", @"textDidChange:"] equals:[delegate messages]];
}

- (void)testAFormerDelegateGetsNoNotifications
{
    [editor setDelegate:nil];
    [editor insertText:@"a"];
    [editor insertNewline:nil];

    [self assert:[] equals:[delegate messages]];
}

- (void)testACommandGoesToTheDelegateFirst
{
    [delegate setHandledCommand:@selector(insertNewline:)];
    [editor insertText:@"a"];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assert:@"textView:doCommandBySelector: insertNewline:" equals:[[delegate messages] lastObject]];
    [self assertFalse:[[delegate messages] containsObject:@"textDidEndEditing:"]];
}

- (void)testACommandTheDelegateDoesNotHandleIsPerformed
{
    [editor insertText:@"a"];
    [editor doCommandBySelector:@selector(insertTab:)];

    [self assert:@"textDidEndEditing:" equals:[[delegate messages] lastObject]];
    [self assert:CPTabTextMovement equals:[delegate lastTextMovement]];
}

// MARK: - Pasteboard

- (void)testCopyPutsTheSelectionOnThePasteboard
{
    [editor setString:@"abcdef"];
    [editor setSelectedRange:CPMakeRange(1, 3)];
    [editor copy:nil];

    [self assert:@"bcd" equals:[[CPPasteboard generalPasteboard] stringForType:CPStringPboardType]];
    [self assert:@"abcdef" equals:[editor string]];
}

- (void)testCutRemovesTheSelection
{
    [editor setString:@"abcdef"];
    [editor setSelectedRange:CPMakeRange(1, 3)];
    [editor cut:nil];

    [self assert:@"bcd" equals:[[CPPasteboard generalPasteboard] stringForType:CPStringPboardType]];
    [self assert:@"aef" equals:[editor string]];
    [self assert:@"textDidChange:" equals:[[delegate messages] lastObject]];
}

- (void)testPasteReplacesTheSelectionIfTheDelegateAgrees
{
    [self putOnPasteboard:@"xyz"];
    [editor setString:@"abc"];
    [editor setSelectedRange:CPMakeRange(1, 1)];
    [editor paste:nil];

    [self assert:@"axyzc" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(4, 0), [editor selectedRange])];

    [delegate setRefusedReplacement:@"xyz"];
    [editor paste:nil];

    [self assert:@"axyzc" equals:[editor string] message:@"the delegate refused the paste"];
}

- (void)testAPasteIntoOneLineLosesItsLineBreaks
{
    [self putOnPasteboard:@"one\r\ntwo\nthree"];
    [editor paste:nil];

    [self assert:@"onetwothree" equals:[editor string]];

    [editor setString:@""];
    [editor _setWrapsLines:YES];
    [editor paste:nil];

    [self assert:@"one\r\ntwo\nthree" equals:[editor string] message:@"a field of several lines keeps them"];
}

- (void)putOnPasteboard:(CPString)aString
{
    var pasteboard = [CPPasteboard generalPasteboard];

    [pasteboard declareTypes:[CPStringPboardType] owner:nil];
    [pasteboard setString:aString forType:CPStringPboardType];
}

// MARK: - Keys from the browser

/*
    Stands in for the browser's input element, holding the browser's focus.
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
            ownerDocument: { activeElement: null },
            blur: function() {},
            setSelectionRange: function(start, end) { this.selectionStart = start; this.selectionEnd = end; }
        };

    editor._DOMInputElement = element;
    editor._isInputFocused = YES;

    return element;
}

/*
    Sends the editor a key press that came from the browser, and returns YES
    if the press goes on to the input element.
*/
- (BOOL)pressReachesInputElement:(CPString)aCharacter flags:(unsigned)flags
{
    var event = [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:flags timestamp:0 windowNumber:0 context:nil characters:aCharacter charactersIgnoringModifiers:aCharacter isARepeat:NO keyCode:0];

    event._DOMEvent = {};
    [[theWindow platformWindow] _propagateCurrentDOMEvent:NO];
    [editor keyDown:event];

    return [[theWindow platformWindow] _willPropagateCurrentDOMEvent];
}

- (void)testTheBrowserTypesAndDeletesItself
{
    [editor setString:@"abc"];
    [editor setSelectedRange:CPMakeRange(3, 0)];
    [self installInputElement];

    [self assertTrue:[self pressReachesInputElement:@"d" flags:0]];
    [self assertTrue:[self pressReachesInputElement:CPDeleteCharacter flags:0]];
    [self assert:@"abc" equals:[editor string] message:@"the editor must not make the change as well"];

    editor._DOMInputElement = nil;
    editor._isInputFocused = NO;
}

- (void)testKeysThatEndEditingDoNotReachTheInputElement
{
    var keys = [
            [CPCarriageReturnCharacter, 0, CPReturnTextMovement],
            [CPTabCharacter, 0, CPTabTextMovement],
            [CPTabCharacter, CPShiftKeyMask, CPBacktabTextMovement]
        ];

    [self installInputElement];

    for (var i = 0; i < keys.length; i++)
    {
        [self assertFalse:[self pressReachesInputElement:keys[i][0] flags:keys[i][1]]];
        [self assert:keys[i][2] equals:[delegate lastTextMovement]];
    }

    editor._DOMInputElement = nil;
    editor._isInputFocused = NO;
}

- (void)testAKeyThatTheDelegateHandlesDoesNotReachTheInputElement
{
    [self installInputElement];
    [delegate setHandledCommand:@selector(moveDown:)];

    [self assertFalse:[self pressReachesInputElement:CPDownArrowFunctionKey flags:0]];

    [delegate setHandledCommand:nil];

    [self assertTrue:[self pressReachesInputElement:CPDownArrowFunctionKey flags:0]];

    editor._DOMInputElement = nil;
    editor._isInputFocused = NO;
}

// MARK: - Losing the browser's focus

- (void)testTheDoneKeyOfAMobileKeyboardEndsEditing
{
    var keyWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 300.0, 100.0) styleMask:CPTitledWindowMask];

    [[keyWindow contentView] addSubview:editor];
    [keyWindow makeKeyWindow];
    [keyWindow makeFirstResponder:editor];
    [self installInputElement];
    [editor _inputElementDidBlur:{}];

    [self assert:keyWindow same:[keyWindow firstResponder]];
    [self assert:@"textDidEndEditing:" equals:[[delegate messages] lastObject]];

    editor._DOMInputElement = nil;
}

- (void)testAnotherApplicationTakingTheFocusDoesNotEndEditing
{
    var keyWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 300.0, 100.0) styleMask:CPTitledWindowMask];

    [[keyWindow contentView] addSubview:editor];
    [editor setString:@"abcdef"];
    [keyWindow makeKeyWindow];
    [keyWindow makeFirstResponder:editor];

    var element = [self installInputElement];

    /* The element stays the active one when the page loses the focus. */
    element.ownerDocument.activeElement = element;
    element.selectionStart = 2;
    element.selectionEnd = 4;
    [editor _inputElementDidBlur:{}];

    [self assert:editor same:[keyWindow firstResponder]];
    [self assertFalse:[[delegate messages] containsObject:@"textDidEndEditing:"]];
    [self assertTrue:CPEqualRanges(CPMakeRange(2, 2), [editor selectedRange]) message:@"the selection is kept for the return"];

    editor._DOMInputElement = nil;
}

// MARK: - Escape

- (void)testEscapeEndsEditingAndGoesOnToTheNextResponder
{
    var nextResponder = [_CPFieldEditorTestResponder new];

    [editor setNextResponder:nextResponder];
    [editor cancelOperation:nil];

    [self assert:CPCancelTextMovement equals:[delegate lastTextMovement]];
    [self assertTrue:[nextResponder receivedCancel] message:@"a popover or panel closes on Escape"];
}

- (void)testTheDelegateIsAskedAboutEscapeFirst
{
    var nextResponder = [_CPFieldEditorTestResponder new];

    [editor setNextResponder:nextResponder];
    [delegate setHandledCommand:@selector(cancelOperation:)];
    [editor cancelOperation:nil];

    [self assertNull:[delegate lastTextMovement]];
    [self assertFalse:[nextResponder receivedCancel]];
}

// MARK: - Menus and the rest of NSText

- (void)testMenuItemsFollowTheSelection
{
    var item = [[CPMenuItem alloc] initWithTitle:@"" action:@selector(copy:) keyEquivalent:nil];

    [editor setString:@"abc"];
    [editor setSelectedRange:CPMakeRange(1, 0)];
    [self assertFalse:[editor validateUserInterfaceItem:item] message:@"nothing to copy"];

    [editor setSelectedRange:CPMakeRange(1, 1)];
    [self assertTrue:[editor validateUserInterfaceItem:item]];

    [editor setEditable:NO];
    [self assertTrue:[editor validateUserInterfaceItem:item]];

    [item setAction:@selector(cut:)];
    [self assertFalse:[editor validateUserInterfaceItem:item] message:@"text that cannot be edited cannot be cut"];
}

- (void)testStyleCommandsAreNeitherOfferedNorRaise
{
    var actions = [@selector(changeFont:), @selector(copyFont:), @selector(pasteFont:), @selector(underline:)];

    [editor setString:@"abc"];

    for (var i = 0; i < actions.length; i++)
    {
        var item = [[CPMenuItem alloc] initWithTitle:@"" action:actions[i] keyEquivalent:nil];

        [self assertFalse:[editor validateUserInterfaceItem:item] message:CPStringFromSelector(actions[i])];
        [editor performSelector:actions[i] withObject:nil];
    }

    [self assertFalse:[editor usesFontPanel]];
    [self assertFalse:[editor isRulerVisible]];
    [self assert:@"abc" equals:[editor string]];
}

- (void)testTheFieldEditorIsNoKeyView
{
    [self assertFalse:[editor canBecomeKeyView]];
}

- (void)testATextViewIsNoFieldEditor
{
    [self assertFalse:[[[CPTextView alloc] initWithFrame:CGRectMakeZero()] isFieldEditor]];
}

// MARK: - With a cell

- (void)testACellEditsWithTheFieldEditor
{
    var view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 200.0, 40.0)],
        cell = [[CPTextFieldCell alloc] initTextCell:@"Edit me"];

    [[theWindow contentView] addSubview:view];
    [editor setDelegate:nil];

    [cell setEditable:YES];
    [cell selectWithFrame:CGRectMake(0.0, 0.0, 200.0, 40.0) inView:view editor:editor delegate:delegate start:0 length:4];

    [self assert:view same:[editor superview]];
    [self assert:@"Edit me" equals:[editor string]];
    [self assertTrue:CPEqualRanges(CPMakeRange(0, 4), [editor selectedRange])];
    [self assert:delegate same:[editor delegate]];
    [self assert:editor same:[theWindow firstResponder]];

    [cell endEditing:editor];

    [self assertNull:[editor superview]];
    [self assert:@"" equals:[editor string]];
    [self assertNull:[editor delegate]];
}

@end

/*
    Records the delegate messages and notifications of the field editor, in
    order, and answers its questions as a test sets.
*/
@implementation _CPFieldEditorTestDelegate : CPObject
{
    CPArray     _messages @accessors(readonly, property=messages);
    id          _lastNotificationObject @accessors(readonly, property=lastNotificationObject);
    id          _lastTextMovement @accessors(readonly, property=lastTextMovement);
    BOOL        _shouldBeginEditing @accessors(setter=setShouldBeginEditing:);
    BOOL        _shouldEndEditing @accessors(setter=setShouldEndEditing:);
    SEL         _handledCommand @accessors(setter=setHandledCommand:);
    CPString    _refusedReplacement @accessors(setter=setRefusedReplacement:);
    CPRange     _lastChangeRange @accessors(readonly, property=lastChangeRange);
    CPString    _lastReplacementString @accessors(readonly, property=lastReplacementString);
}

- (id)init
{
    self = [super init];

    if (self)
    {
        _shouldBeginEditing = YES;
        _shouldEndEditing = YES;
        [self reset];
    }

    return self;
}

- (void)reset
{
    _messages = [];
    _lastNotificationObject = nil;
    _lastTextMovement = nil;
}

- (BOOL)textShouldBeginEditing:(CPText)aTextObject
{
    [_messages addObject:@"textShouldBeginEditing:"];
    return _shouldBeginEditing;
}

- (BOOL)textShouldEndEditing:(CPText)aTextObject
{
    [_messages addObject:@"textShouldEndEditing:"];
    return _shouldEndEditing;
}

- (void)textDidBeginEditing:(CPNotification)aNotification
{
    [_messages addObject:@"textDidBeginEditing:"];
    _lastNotificationObject = [aNotification object];
}

- (void)textDidChange:(CPNotification)aNotification
{
    [_messages addObject:@"textDidChange:"];
    _lastNotificationObject = [aNotification object];
}

- (void)textDidEndEditing:(CPNotification)aNotification
{
    [_messages addObject:@"textDidEndEditing:"];
    _lastNotificationObject = [aNotification object];
    _lastTextMovement = [[aNotification userInfo] objectForKey:@"CPTextMovement"];
}

- (BOOL)textView:(CPText)aTextObject shouldChangeTextInRange:(CPRange)aRange replacementString:(CPString)aString
{
    _lastChangeRange = CPMakeRangeCopy(aRange);
    _lastReplacementString = aString;

    return aString !== _refusedReplacement;
}

- (BOOL)textView:(CPText)aTextObject doCommandBySelector:(SEL)aSelector
{
    if (aSelector !== _handledCommand)
        return NO;

    [_messages addObject:@"textView:doCommandBySelector: " + CPStringFromSelector(aSelector)];
    return YES;
}

@end

/*
    A responder that records whether a key event or Escape reached it.
*/
@implementation _CPFieldEditorTestResponder : CPResponder
{
    BOOL    _receivedKey @accessors(readonly, property=receivedKey);
    BOOL    _receivedCancel @accessors(readonly, property=receivedCancel);
}

- (void)cancelOperation:(id)sender
{
    _receivedCancel = YES;
}

- (void)keyDown:(CPEvent)anEvent
{
    _receivedKey = YES;
}

- (void)keyUp:(CPEvent)anEvent
{
    _receivedKey = YES;
}

@end
