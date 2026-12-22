/*
 *  CPTextViewFocusTest.j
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
    Tests of when a text view takes the browser's keyboard focus. A text view
    types and copies through a hidden element of the page, which all text views
    share, and takes the focus by asking _CPNativeInputManager for it. The tests
    need no DOM: they replace the two messages that ask for the focus, and list
    the selected text that each request puts in the element.
*/

@import <AppKit/AppKit.j>

@class _CPNativeInputManager

@global CPApp

@implementation CPTextViewFocusTest : OJTestCase
{
    CPWindow    theWindow;
    CPTextView  textView;
    CPTextField field;

    /* The selected text at each request for the focus, @"" for an insertion point */
    CPArray     requests;

    BOOL        fieldEndsEditing;
    Function    focusForTextView;
    Function    focusForClipboard;
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];

    /* Titled, so that it can become the key window. */
    theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 300.0) styleMask:CPTitledWindowMask];
    [theWindow makeKeyWindow];

    field = [[CPTextField alloc] initWithFrame:CGRectMake(10.0, 10.0, 200.0, 29.0)];
    [field setEditable:YES];
    [field setStringValue:@"Field"];
    [field setDelegate:self];
    [[theWindow contentView] addSubview:field];

    textView = [[CPTextView alloc] initWithFrame:CGRectMake(10.0, 50.0, 300.0, 200.0)];
    [textView setString:@"Some text to select"];
    [textView setSelectedRange:CPMakeRange(0, 0)];
    [[theWindow contentView] addSubview:textView];

    fieldEndsEditing = YES;
    requests = [];

    var inputManager = objj_getMetaClass("_CPNativeInputManager");

    focusForTextView = class_replaceMethod(inputManager, @selector(focusForTextView:), function(aReceiver, aSelector, aTextView)
    {
        requests.push(@"");
    });

    focusForClipboard = class_replaceMethod(inputManager, @selector(focusForClipboardOfTextView:), function(aReceiver, aSelector, aTextView)
    {
        requests.push([[aTextView string] substringWithRange:[aTextView selectedRange]]);
    });
}

- (void)tearDown
{
    var inputManager = objj_getMetaClass("_CPNativeInputManager");

    class_replaceMethod(inputManager, @selector(focusForTextView:), focusForTextView);
    class_replaceMethod(inputManager, @selector(focusForClipboardOfTextView:), focusForClipboard);

    [[theWindow fieldEditor:NO forObject:field] setDelegate:nil];
}

- (BOOL)control:(CPControl)aControl textShouldEndEditing:(CPText)aFieldEditor
{
    return fieldEndsEditing;
}

/*
    A text view that becomes first responder asks for the focus once the
    current event is over.
*/
- (void)endEvent
{
    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
}

- (void)makeTextViewFirstResponder
{
    [self assertTrue:[theWindow makeFirstResponder:textView]];
    [self endEvent];
    requests = [];
}

- (void)makeAnotherWindowKey
{
    var otherWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 100.0, 100.0) styleMask:CPTitledWindowMask];

    [otherWindow makeKeyWindow];
    [self assertFalse:[theWindow isKeyWindow]];
}

- (CPEvent)mouseEventWithType:(CPEventType)aType
{
    return [CPEvent mouseEventWithType:aType
                              location:[textView convertPoint:CGPointMake(100.0, 150.0) toView:nil]
                         modifierFlags:0
                             timestamp:0
                          windowNumber:[theWindow windowNumber]
                               context:nil
                           eventNumber:0
                            clickCount:1
                              pressure:0];
}

// MARK: - Selection

- (void)testASelectionTakesTheFocusInTheFirstResponder
{
    [self makeTextViewFirstResponder];
    [textView setSelectedRange:CPMakeRange(5, 4)];

    [self assert:["text"] equals:requests];
}

- (void)testASelectionLeavesTheFocusWithAnotherFirstResponder
{
    [theWindow makeFirstResponder:field];

    var editor = [theWindow firstResponder];

    [textView setSelectedRange:CPMakeRange(5, 4)];
    [textView selectAll:nil];
    [self endEvent];

    [self assert:[] equals:requests];
    [self assert:editor same:[theWindow firstResponder]];
    [self assertTrue:CPEqualRanges(CPMakeRange(0, 19), [textView selectedRange]) message:@"the text is selected all the same"];
}

- (void)testASelectionLeavesTheFocusWithTheKeyWindow
{
    [self makeTextViewFirstResponder];
    [self makeAnotherWindowKey];
    [textView setSelectedRange:CPMakeRange(5, 4)];
    [self endEvent];

    [self assert:[] equals:requests];
}

// MARK: - First responder

- (void)testATextViewTakesTheFocusAsItBecomesFirstResponder
{
    [theWindow makeFirstResponder:textView];
    [self endEvent];

    [self assert:[""] equals:requests];
}

/*
    The browser copies only what is selected in the hidden element.
*/
- (void)testAnEarlierSelectionCanBeCopiedOnceTheTextViewIsFirstResponder
{
    [theWindow makeFirstResponder:field];
    [textView setSelectedRange:CPMakeRange(5, 4)];
    [theWindow makeFirstResponder:textView];
    [self endEvent];

    [self assert:["text"] equals:requests];
}

- (void)testATextViewThatIsNoLongerFirstResponderDoesNotTakeTheFocus
{
    [theWindow makeFirstResponder:textView];
    [theWindow makeFirstResponder:field];
    [self endEvent];

    [self assert:[] equals:requests];
}

// MARK: - Key window

- (void)testATextViewTakesTheFocusOnlyOnceItsWindowIsKey
{
    [self makeAnotherWindowKey];
    [theWindow makeFirstResponder:textView];
    [self endEvent];

    [self assert:[] equals:requests];

    [theWindow makeKeyWindow];
    [self endEvent];

    [self assert:[""] equals:requests];
}

- (void)testTheSelectionCanBeCopiedOnceTheWindowIsKeyAgain
{
    [self makeTextViewFirstResponder];
    [textView setSelectedRange:CPMakeRange(5, 4)];
    [self makeAnotherWindowKey];
    requests = [];

    [theWindow makeKeyWindow];
    [self endEvent];

    [self assert:["text"] equals:requests];
}

// MARK: - Presses

/*
    A tablet shows its keyboard only when the focus moves during the press.
*/
- (void)testAPressTakesTheFocusAtOnce
{
    [self makeTextViewFirstResponder];
    [textView mouseDown:[self mouseEventWithType:CPLeftMouseDown]];

    [self assert:[""] equals:requests];

    [textView mouseUp:[self mouseEventWithType:CPLeftMouseUp]];
}

- (void)testAPressLeavesTheFocusWithAFieldThatRefusesToEndEditing
{
    [theWindow makeFirstResponder:field];
    fieldEndsEditing = NO;

    [self assertFalse:[theWindow makeFirstResponder:textView]];

    [textView mouseDown:[self mouseEventWithType:CPLeftMouseDown]];
    [textView mouseUp:[self mouseEventWithType:CPLeftMouseUp]];
    [self endEvent];

    [self assert:[] equals:requests];
}

@end
