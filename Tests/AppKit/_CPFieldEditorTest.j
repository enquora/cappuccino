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

@import "_CPInputElementTestObjects.j"
@import "_CPInputManagerTestObjects.j"

@class _CPFieldEditorTestDelegate
@class _CPFieldEditorTestMeasuringEditor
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
    editor._DOMInputElement = nil;
    editor._isInputFocused = NO;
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

/*
    The delegate can have a use for Return, as a combo box has for its list,
    so it is still asked.
*/
- (void)testTheReturnKeyDoesNotEndAFieldEditorThatIsNotEditable
{
    [editor setEditable:NO];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assert:[] equals:[delegate messages]];

    [delegate setHandledCommand:@selector(insertNewline:)];
    [editor doCommandBySelector:@selector(insertNewline:)];

    [self assert:[@"textView:doCommandBySelector: insertNewline:"] equals:[delegate messages]];
}

- (void)testTheTabKeyEndsAFieldEditorThatIsNotEditable
{
    [editor setEditable:NO];
    [editor doCommandBySelector:@selector(insertTab:)];

    [self assert:[@"textDidEndEditing:"] equals:[delegate messages]];
    [self assert:CPTabTextMovement equals:[delegate lastTextMovement]];
}

// MARK: - Pointer

/*
    Returns a mouse event at aX in the window. The measuring editor's
    characters are 10 points wide.
*/
- (CPEvent)mouseEvent:(CPEventType)aType atX:(float)aX
{
    return [self mouseEvent:aType atX:aX clickCount:1];
}

- (CPEvent)mouseEvent:(CPEventType)aType atX:(float)aX clickCount:(CPInteger)aClickCount
{
    return [CPEvent mouseEventWithType:aType location:CGPointMake(aX, 5.0) modifierFlags:0 timestamp:0 windowNumber:[theWindow windowNumber] context:nil eventNumber:0 clickCount:aClickCount pressure:0];
}

- (_CPFieldEditor)measuringEditor
{
    var measuringEditor = [[_CPFieldEditorTestMeasuringEditor alloc] initWithFrame:CGRectMake(0.0, 0.0, 100.0, 20.0)];

    [[theWindow contentView] addSubview:measuringEditor];
    [measuringEditor setString:@"Some text"];

    return measuringEditor;
}

- (void)testAPressPlacesTheInsertionPointAndADragSelects
{
    var measuringEditor = [self measuringEditor];

    [measuringEditor mouseDown:[self mouseEvent:CPLeftMouseDown atX:30.0]];
    [self assertTrue:CPEqualRanges(CPMakeRange(3, 0), [measuringEditor selectedRange])];

    [measuringEditor mouseDragged:[self mouseEvent:CPLeftMouseDragged atX:70.0]];
    [self assertTrue:CPEqualRanges(CPMakeRange(3, 4), [measuringEditor selectedRange]) message:@"to the right"];

    [measuringEditor mouseDragged:[self mouseEvent:CPLeftMouseDragged atX:10.0]];
    [self assertTrue:CPEqualRanges(CPMakeRange(1, 2), [measuringEditor selectedRange]) message:@"back past the press"];

    [measuringEditor mouseUp:[self mouseEvent:CPLeftMouseUp atX:10.0]];
    [measuringEditor mouseDragged:[self mouseEvent:CPLeftMouseDragged atX:90.0]];
    [self assertTrue:CPEqualRanges(CPMakeRange(1, 2), [measuringEditor selectedRange]) message:@"after the release"];
}

- (void)testADoubleClickSelectsAWordAndADragExtendsTheSelectionByWords
{
    var measuringEditor = [self measuringEditor];

    [measuringEditor mouseDown:[self mouseEvent:CPLeftMouseDown atX:20.0 clickCount:2]];
    [self assert:@"{0, 4}" equals:CPStringFromRange([measuringEditor selectedRange])];

    [measuringEditor mouseDragged:[self mouseEvent:CPLeftMouseDragged atX:70.0]];
    [self assert:@"{0, 9}" equals:CPStringFromRange([measuringEditor selectedRange]) message:@"to the second word"];

    [measuringEditor mouseDragged:[self mouseEvent:CPLeftMouseDragged atX:10.0]];
    [self assert:@"{0, 4}" equals:CPStringFromRange([measuringEditor selectedRange]) message:@"back to the first word"];

    [measuringEditor mouseDown:[self mouseEvent:CPLeftMouseDown atX:38.0 clickCount:2]];
    [self assert:@"{0, 4}" equals:CPStringFromRange([measuringEditor selectedRange]) message:@"right half of the last letter"];

    [measuringEditor mouseDown:[self mouseEvent:CPLeftMouseDown atX:95.0 clickCount:2]];
    [self assert:@"{5, 4}" equals:CPStringFromRange([measuringEditor selectedRange]) message:@"beyond the end of the text"];
}

- (void)testATripleClickSelectsAParagraphAndADragExtendsTheSelectionByParagraphs
{
    var measuringEditor = [self measuringEditor];

    [measuringEditor setString:@"one two\nthree"];

    [measuringEditor mouseDown:[self mouseEvent:CPLeftMouseDown atX:10.0 clickCount:3]];
    [self assert:@"{0, 8}" equals:CPStringFromRange([measuringEditor selectedRange])];

    [measuringEditor mouseDragged:[self mouseEvent:CPLeftMouseDragged atX:110.0]];
    [self assert:@"{0, 13}" equals:CPStringFromRange([measuringEditor selectedRange])];
}

- (CPEvent)pressOnElement:(JSObject)anElement atX:(float)aX modifierFlags:(unsigned)flags
{
    var press = [CPEvent mouseEventWithType:CPLeftMouseDown location:CGPointMake(aX, 5.0) modifierFlags:flags timestamp:0 windowNumber:[theWindow windowNumber] context:nil eventNumber:0 clickCount:1 pressure:0];

    press._DOMEvent = { target: anElement };

    return press;
}

- (void)testADragFromTheInputElementIsTrackedByTheEditor
{
    var measuringEditor = [self measuringEditor],
        element = [self installInputElementInEditor:measuringEditor],
        inputManager = [[_CPInputManagerTestDecisionRecorder alloc] initWithApplication:CPApp adapter:nil],
        drag = [self mouseEvent:CPLeftMouseDragged atX:80.0];

    [_CPInputManager setSharedInputManager:inputManager];

    [measuringEditor mouseDown:[self pressOnElement:element atX:30.0 modifierFlags:0]];
    [self assertTrue:[inputManager leavesCurrentEventToBrowser] message:@"press"];
    [self assert:@"{0, 0}" equals:CPStringFromRange([measuringEditor selectedRange]) message:@"set by the browser"];

    element.setSelectionRange(3, 3);
    drag._DOMEvent = { target: {} };
    [measuringEditor mouseDragged:drag];

    [self assertFalse:[inputManager leavesCurrentEventToBrowser] message:@"drag outside the element"];
    [self assert:@"{3, 5}" equals:CPStringFromRange([measuringEditor selectedRange])];

    [_CPInputManager setSharedInputManager:nil];
}

- (void)testADragOfSelectedTextIsLeftToTheBrowser
{
    var measuringEditor = [self measuringEditor],
        element = [self installInputElementInEditor:measuringEditor];

    element.setSelectionRange(2, 5);

    [measuringEditor mouseDown:[self pressOnElement:element atX:40.0 modifierFlags:0]];
    [measuringEditor mouseDragged:[self mouseEvent:CPLeftMouseDragged atX:90.0]];

    [self assert:@"{2, 3}" equals:CPStringFromRange([measuringEditor selectedRange])];
}

- (void)testAShiftPressOnOrBesideTheTextMovesTheNearerEndOfTheSelection
{
    var measuringEditor = [self measuringEditor],
        element = [self installInputElementInEditor:measuringEditor],
        inputManager = [[_CPInputManagerTestDecisionRecorder alloc] initWithApplication:CPApp adapter:nil],
        targets = [element, {}],
        selections = [
            [90.0, @"{2, 7}"],
            [50.0, @"{2, 3}"],
            [40.0, @"{4, 2}"],
            [30.0, @"{3, 3}"],
            [10.0, @"{1, 5}"]
        ];

    [_CPInputManager setSharedInputManager:inputManager];

    targets.forEach(function(aTarget)
    {
        selections.forEach(function(aSelection)
        {
            element.setSelectionRange(2, 6);
            [inputManager setLeavesCurrentEventToBrowser:YES];

            [measuringEditor mouseDown:[self pressOnElement:aTarget atX:aSelection[0] modifierFlags:CPShiftKeyMask]];

            [self assert:aSelection[1] equals:CPStringFromRange([measuringEditor selectedRange]) message:@"at " + aSelection[0]];
            [self assertFalse:[inputManager leavesCurrentEventToBrowser] message:@"at " + aSelection[0]];
        });
    });

    [_CPInputManager setSharedInputManager:nil];
}

- (void)testADragAfterAShiftPressMovesTheSameEndOfTheSelection
{
    var measuringEditor = [self measuringEditor],
        element = [self installInputElementInEditor:measuringEditor];

    element.setSelectionRange(2, 5);

    [measuringEditor mouseDown:[self pressOnElement:element atX:70.0 modifierFlags:CPShiftKeyMask]];
    [measuringEditor mouseDragged:[self mouseEvent:CPLeftMouseDragged atX:90.0]];
    [self assert:@"{2, 7}" equals:CPStringFromRange([measuringEditor selectedRange])];

    [measuringEditor mouseDragged:[self mouseEvent:CPLeftMouseDragged atX:10.0]];
    [self assert:@"{1, 1}" equals:CPStringFromRange([measuringEditor selectedRange]) message:@"past the other end"];
}

- (void)testAShiftPressThatBeginsEditingPlacesTheInsertionPoint
{
    var measuringEditor = [self measuringEditor];

    [measuringEditor mouseDown:[self pressOnElement:{} atX:70.0 modifierFlags:CPShiftKeyMask]];

    [self assert:@"{7, 0}" equals:CPStringFromRange([measuringEditor selectedRange])];
}

- (void)testAPressOnTheFocusedInputElementIsLeftToTheBrowser
{
    var measuringEditor = [self measuringEditor],
        element = [self installInputElementInEditor:measuringEditor];

    element.selectionStart = 2;
    element.selectionEnd = 5;

    [measuringEditor mouseDown:[self pressOnElement:element atX:70.0 modifierFlags:0]];
    [measuringEditor mouseUp:[self mouseEvent:CPLeftMouseUp atX:70.0]];

    [self assertTrue:CPEqualRanges(CPMakeRange(2, 3), [measuringEditor selectedRange]) message:@"set by the browser"];

    /* A press beside the element is the editor's own. */
    var press = [self mouseEvent:CPLeftMouseDown atX:70.0];

    press._DOMEvent = { target: {} };
    [measuringEditor mouseDown:press];

    [self assertTrue:CPEqualRanges(CPMakeRange(7, 0), [measuringEditor selectedRange])];
}

- (void)testAPressIsMeasuredInAlignedAndInScrolledText
{
    var measuringEditor = [self measuringEditor],
        element = [self installInputElementInEditor:measuringEditor],
        offsets = [
            [CPLeftTextAlignment, 90.0],
            [CPCenterTextAlignment, 70.0],
            [CPRightTextAlignment, 50.0]
        ];

    offsets.forEach(function(anOffset)
    {
        [measuringEditor setAlignment:anOffset[0]];

        element.scrollLeft = 0;
        [self assert:anOffset[1] equals:[measuringEditor _offsetOfX:90.0 inLineOfWidth:60.0] message:@"narrower than the editor"];
        [self assert:30.0 equals:[measuringEditor _offsetOfX:30.0 inLineOfWidth:160.0] message:@"wider than the editor"];

        element.scrollLeft = 40;
        [self assert:70.0 equals:[measuringEditor _offsetOfX:30.0 inLineOfWidth:160.0] message:@"scrolled"];
    });
}

- (void)testADragScrollsTheTextToThePointer
{
    var measuringEditor = [self measuringEditor],
        scrollPositions = [
            [150.0, 50.0],
            [300.0, 200.0],
            [250.0, 200.0],
            [120.0, 120.0],
            [0.0, 0.0]
        ];

    [measuringEditor setString:@"012345678901234567890123456789"];

    var element = [self installInputElementInEditor:measuringEditor],
        press = [self mouseEvent:CPLeftMouseDown atX:50.0];

    element.scrollLeft = 0;
    press._DOMEvent = { target: {} };
    [measuringEditor mouseDown:press];

    scrollPositions.forEach(function(aScrollPosition)
    {
        [measuringEditor mouseDragged:[self mouseEvent:CPLeftMouseDragged atX:aScrollPosition[0]]];
        [self assert:aScrollPosition[1] equals:element.scrollLeft message:@"to " + aScrollPosition[0]];
    });
}

- (void)testWrappedTextIsScrolledToARange
{
    var measuringEditor = [self measuringEditor],
        scrollPositions = [
            [CPMakeRange(3, 0), 60.0],
            [CPMakeRange(1, 2), 20.0],
            [CPMakeRange(5, 0), 80.0],
            [CPMakeRange(0, 0), 0.0]
        ];

    [measuringEditor _setWrapsLines:YES];
    [measuringEditor setString:@"abcde"];

    var element = [self installInputElementInEditor:measuringEditor];

    element.scrollTop = 0;

    scrollPositions.forEach(function(aScrollPosition)
    {
        [measuringEditor scrollRangeToVisible:aScrollPosition[0]];
        [self assert:aScrollPosition[1] equals:element.scrollTop message:CPStringFromRange(aScrollPosition[0])];
    });
}

/*
    Three lines of characters 10 points wide and 20 high: "one ", which
    wraps at its space, "two" with a line break after it, and "six".
*/
- (void)testAPointInWrappedTextIsFoundOnItsLine
{
    var string = @"one two\nsix",
        lineStarts = [0, 4, 8],
        frames = [],
        cases = [
            [2.0, 10.0, 0],
            [13.0, 10.0, 1],
            [90.0, 10.0, 3],
            [2.0, 30.0, 4],
            [22.0, 30.0, 6],
            [90.0, 30.0, 7],
            [2.0, 50.0, 8],
            [90.0, 50.0, 11],
            [2.0, 90.0, 11],
            [13.0, -5.0, 1]
        ];

    [editor setString:string];

    for (var i = 0, line = 0; i < string.length; i++)
    {
        if (i === lineStarts[line + 1])
            line++;

        frames.push(CGRectMake((i - lineStarts[line]) * 10.0, line * 20.0, string.charAt(i) === "\n" ? 0.0 : 10.0, 20.0));
    }

    for (var i = 0; i < cases.length; i++)
        [self assert:cases[i][2] equals:[editor _characterIndexAtPoint:CGPointMake(cases[i][0], cases[i][1]) inCharacterFrames:frames] message:cases[i][0] + ", " + cases[i][1]];

    [editor setString:@""];
    [self assert:0 equals:[editor _characterIndexAtPoint:CGPointMake(5.0, 5.0) inCharacterFrames:[]] message:@"no text"];
}

- (void)testTheInputElementCanBeChangedOnlyWhileTheTextIsEditable
{
    var element = [self installInputElement];

    [editor setEditable:NO];
    [self assertTrue:element.readOnly];

    [editor setEditable:YES];
    [self assertFalse:element.readOnly];

    [editor setSelectable:NO];
    [self assertTrue:element.readOnly];

    editor._DOMInputElement = nil;
    editor._isInputFocused = NO;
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

// MARK: - Undo in the browser

- (JSObject)installFocusedInputElement:(CPString)aTagName
{
    [editor setString:@"abcdef"];
    [editor setSelectedRange:CPMakeRange(1, 3)];

    var element = _CPInputElementForTest(aTagName, [editor string], [editor selectedRange]);

    element.onbeforeinput = function(anEvent) { [editor _inputElementWillChange:anEvent]; };
    element.oninput = function(anEvent) { [editor _inputElementDidChange:anEvent]; };
    editor._DOMInputElement = element;
    editor._isInputFocused = YES;

    return element;
}

- (void)assertElement:(JSObject)anElement hasText:(CPString)aString selection:(CPRange)aRange message:(CPString)aMessage
{
    [self assert:aString equals:[editor string] message:aMessage];
    [self assert:aString equals:anElement.value message:aMessage];
    [self assert:CPStringFromRange(aRange) equals:CPStringFromRange([editor selectedRange]) message:aMessage];
    [self assert:aRange.location equals:anElement.selectionStart message:aMessage];
    [self assert:CPMaxRange(aRange) equals:anElement.selectionEnd message:aMessage];
}

- (void)testTheBrowserCanUndoAChangeMadeByTheEditor
{
    var changes = [
            { name: "cut:", string: @"aef", location: 1 },
            { name: "paste:", string: @"axyzef", location: 4 },
            { name: "delete:", string: @"aef", location: 1 },
            { name: "deleteBackward:", string: @"aef", location: 1 },
            { name: "deleteForward:", string: @"aef", location: 1 }
        ];

    changes.forEach(function(aChange)
    {
        var element = [self installFocusedInputElement:"INPUT"];

        [self putOnPasteboard:@"xyz"];
        [delegate reset];
        [editor performSelector:CPSelectorFromString(aChange.name) withObject:nil];

        [self assertElement:element hasText:aChange.string selection:CPMakeRange(aChange.location, 0) message:aChange.name];
        [self assert:1 equals:element.undoableChanges message:aChange.name];
        [self assert:1 equals:[delegate numberOfQuestions] message:aChange.name];
        [self assert:1
              equals:[delegate messages].filter(function(aName) { return aName === @"textDidChange:"; }).length
             message:aChange.name];
    });
}

- (void)testTheBrowserCanUndoTheDeletionOfACharacterWithoutASelection
{
    var element = [self installFocusedInputElement:"INPUT"];

    [editor setSelectedRange:CPMakeRange(2, 0)];
    [editor deleteBackward:nil];
    [self assertElement:element hasText:@"acdef" selection:CPMakeRange(1, 0) message:@"deleteBackward:"];

    [editor deleteForward:nil];
    [self assertElement:element hasText:@"adef" selection:CPMakeRange(1, 0) message:@"deleteForward:"];

    [self assert:2 equals:element.undoableChanges];
}

- (void)testARefusedChangeDoesNotReachTheElement
{
    var element = [self installFocusedInputElement:"INPUT"];

    [self putOnPasteboard:@"xyz"];
    [delegate setRefusedReplacement:@"xyz"];
    [editor paste:nil];

    [self assertElement:element hasText:@"abcdef" selection:CPMakeRange(1, 3) message:@"paste:"];
    [self assert:0 equals:element.undoableChanges];
}

- (void)testTheTextChangesEvenIfTheBrowserRefusesTheCommand
{
    var element = [self installFocusedInputElement:"INPUT"];

    element.refusesCommands = YES;
    [editor cut:nil];

    [self assertElement:element hasText:@"aef" selection:CPMakeRange(1, 0) message:@"cut:"];
}

- (void)testAnElementWithoutTheFocusIsNotChangedByACommand
{
    var element = [self installFocusedInputElement:"INPUT"];

    element.ownerDocument.activeElement = nil;
    [editor cut:nil];

    [self assertElement:element hasText:@"aef" selection:CPMakeRange(1, 0) message:@"cut:"];
    [self assert:0 equals:element.undoableChanges];
}

- (void)testPastedLineBreaksAreConvertedToLineFeeds
{
    [editor _setWrapsLines:YES];

    var element = [self installFocusedInputElement:"TEXTAREA"];

    [self putOnPasteboard:@"one\r\ntwo"];
    [editor paste:nil];

    [self assertElement:element hasText:@"aone\ntwoef" selection:CPMakeRange(8, 0) message:@"paste:"];
    [self assert:1 equals:element.undoableChanges];
}

// MARK: - Keys from the browser

/*
    Stands in for the browser's input element, holding the browser's focus.
*/
- (JSObject)installInputElement
{
    return [self installInputElementInEditor:editor];
}

- (JSObject)installInputElementInEditor:(_CPFieldEditor)anEditor
{
    var range = [anEditor selectedRange],
        element = {
            nodeName: "INPUT",
            value: [anEditor string],
            selectionStart: range.location,
            selectionEnd: CPMaxRange(range),
            style: {},
            parentNode: null,
            ownerDocument: { activeElement: null },
            blur: function() {},
            setSelectionRange: function(start, end) { this.selectionStart = start; this.selectionEnd = end; }
        };

    anEditor._DOMInputElement = element;
    anEditor._isInputFocused = YES;

    return element;
}

- (BOOL)pressReachesInputElement:(CPString)aCharacter flags:(unsigned)flags
{
    var event = [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:flags timestamp:0 windowNumber:0 context:nil characters:aCharacter charactersIgnoringModifiers:aCharacter isARepeat:NO keyCode:0],
        inputManager = [[_CPInputManagerTestDecisionRecorder alloc] initWithApplication:CPApp adapter:nil];

    [_CPInputManager setSharedInputManager:inputManager];

    event._DOMEvent = {};
    [editor keyDown:event];

    return [inputManager leavesCurrentEventToBrowser];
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

- (void)testTheBrowserPastesForCommandV
{
    [self putOnPasteboard:@"new"];
    [editor setString:@"abc"];
    [editor setSelectedRange:CPMakeRange(3, 0)];
    [self installInputElement];

    [self assertTrue:[self pressReachesInputElement:@"v" flags:CPCommandKeyMask]];
    [self assert:@"abc" equals:[editor string]];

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

// MARK: - The kind of input element

/*
    A browser offers to fill in an <input>, and never offers passwords for a <textarea>.
*/
- (void)testTextExcludedFromAutoFillIsEditedInATextarea
{
    [self assert:@"input" equals:[editor _inputElementTagName]];

    [delegate setExcludesText:YES];

    [self assert:@"textarea" equals:[editor _inputElementTagName]];

    [editor setDelegate:nil];

    [self assert:@"input" equals:[editor _inputElementTagName] message:@"the next control decides for itself"];
}

- (void)testWrappedTextIsEditedInATextarea
{
    [editor _setWrapsLines:YES];

    [self assert:@"textarea" equals:[editor _inputElementTagName]];
}

- (void)testAnInputElementOfTheOtherKindIsReplaced
{
    var tagNames = [];

    editor._DOMElement = {
        ownerDocument: {
            createElement: function(aTagName)
            {
                tagNames.push(aTagName);

                return {
                    nodeName: aTagName.toUpperCase(),
                    style: {},
                    addEventListener: function() {},
                    blur: function() {}
                };
            }
        }
    };

    var input = [editor _inputElement];

    [self assert:input same:[editor _inputElement]];
    [self assert:@"text" equals:input.type];

    [delegate setExcludesText:YES];

    var textarea = [editor _inputElement];

    [self assert:[@"input", @"textarea"] equals:tagNames];
    [self assertTrue:textarea.type === undefined message:@"a <textarea> has no type to set"];

    editor._DOMInputElement = nil;
}

/*
    Changes the text of the input element as the browser does, and returns the element.
*/
- (JSObject)changeTextTo:(CPString)aString insertionPoint:(CPInteger)anIndex inputType:(CPString)anInputType data:(CPString)someData
{
    var element = [self installInputElement],
        event = { inputType: anInputType, data: someData, isComposing: false, preventDefault: function() {} };

    [editor _inputElementWillChange:event];

    element.value = aString;
    element.selectionStart = anIndex;
    element.selectionEnd = anIndex;

    [editor _inputElementDidChange:event];

    return element;
}

/*
    An <input> drops the line breaks of a pasted text itself. A <textarea> keeps them.
*/
- (void)testALineBreakPastedInTheBrowserIsLostInOneLine
{
    [editor setString:@"ab"];
    [editor setSelectedRange:CPMakeRange(1, 0)];

    var element = [self changeTextTo:@"aone\ntwo\nb" insertionPoint:9 inputType:@"insertFromPaste" data:nil];

    [self assert:@"aonetwob" equals:[editor string]];
    [self assert:@"aonetwob" equals:element.value];
    [self assertTrue:CPEqualRanges(CPMakeRange(7, 0), [editor selectedRange])];
    [self assert:@"onetwo" equals:[delegate lastReplacementString] message:@"the delegate judges what is inserted"];
    [self assert:@"textDidChange:" equals:[[delegate messages] lastObject]];

    editor._DOMInputElement = nil;
    editor._isInputFocused = NO;
}

- (void)testPastingOnlyALineBreakChangesNothingInOneLine
{
    [editor setString:@"ab"];
    [editor setSelectedRange:CPMakeRange(1, 0)];

    var element = [self changeTextTo:@"a\nb" insertionPoint:2 inputType:@"insertFromPaste" data:nil];

    [self assert:@"ab" equals:[editor string]];
    [self assert:@"ab" equals:element.value];
    [self assertTrue:CPEqualRanges(CPMakeRange(1, 0), [editor selectedRange])];
    [self assertFalse:[[delegate messages] containsObject:@"textDidChange:"]];

    editor._DOMInputElement = nil;
    editor._isInputFocused = NO;
}

- (void)testALineBreakPastedInTheBrowserStaysInWrappedText
{
    [editor _setWrapsLines:YES];
    [editor setString:@"ab"];
    [editor setSelectedRange:CPMakeRange(1, 0)];
    [self changeTextTo:@"aone\ntwob" insertionPoint:8 inputType:@"insertFromPaste" data:nil];

    [self assert:@"aone\ntwob" equals:[editor string]];

    editor._DOMInputElement = nil;
    editor._isInputFocused = NO;
}

- (void)testTypingAndDeletingKeepTheLineBreaksOfTheText
{
    [editor setString:@"one\ntwo"];
    [editor setSelectedRange:CPMakeRange(7, 0)];
    [self changeTextTo:@"one\ntwos" insertionPoint:8 inputType:@"insertText" data:@"s"];

    [self assert:@"one\ntwos" equals:[editor string]];

    [self changeTextTo:@"one\ntwo" insertionPoint:7 inputType:@"deleteContentBackward" data:nil];

    [self assert:@"one\ntwo" equals:[editor string]];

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
    int         _numberOfQuestions @accessors(readonly, property=numberOfQuestions);
    BOOL        _excludesText @accessors(setter=setExcludesText:);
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
    _numberOfQuestions = 0;
}

- (BOOL)_excludesTextFromAutoFill
{
    return !!_excludesText;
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
    _numberOfQuestions++;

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
    Replaces the measurement of text, which requires a DOM. Characters are 10
    points wide. Wrapped text has one character in each line, 20 points high.
*/
@implementation _CPFieldEditorTestMeasuringEditor : _CPFieldEditor

- (CPInteger)_characterIndexForEvent:(CPEvent)anEvent
{
    return MIN(ROUND([anEvent locationInWindow].x / 10.0), [self string].length);
}

- (float)_widthOfTextToIndex:(CPInteger)anIndex
{
    return anIndex * 10.0;
}

- (CPArray)_characterFrames
{
    var scrollTop = _DOMInputElement.scrollTop;

    return [self string].split("").map(function(aCharacter, anIndex)
    {
        return CGRectMake(0.0, anIndex * 20.0 - scrollTop, 10.0, 20.0);
    });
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
