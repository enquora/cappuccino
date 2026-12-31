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

@import "_CPInputManagerTestCase.j"

@implementation CPTextViewFocusTest : _CPInputManagerTestCase
{
    CPTextField     field;
    BOOL            fieldEndsEditing;

    BOOL            textViewEndsEditing;
    CPArray         textsAtEndOfEditing;    // Array of [string, hasMarkedText].
}

- (void)setUp
{
    [super setUp];
    [self setUpWindow];

    field = [[CPTextField alloc] initWithFrame:CGRectMake(10.0, 10.0, 200.0, 29.0)];
    [field setEditable:YES];
    [field setStringValue:@"Field"];
    [field setDelegate:self];
    [[keyWindow contentView] addSubview:field];

    textView = [[CPTextView alloc] initWithFrame:CGRectMake(10.0, 50.0, 300.0, 200.0)];
    [textView setString:@"Some text to select"];
    [textView setSelectedRange:CPMakeRange(0, 0)];
    [[keyWindow contentView] addSubview:textView];

    fieldEndsEditing = YES;
    textViewEndsEditing = YES;
    textsAtEndOfEditing = [];

    [self startWithFirstResponder:nil];
}

- (void)tearDown
{
    [[keyWindow fieldEditor:NO forObject:field] setDelegate:nil];

    [super tearDown];
}

- (BOOL)control:(CPControl)aControl textShouldEndEditing:(CPText)aFieldEditor
{
    return fieldEndsEditing;
}

- (BOOL)textShouldEndEditing:(CPText)aText
{
    textsAtEndOfEditing.push([[aText string], [aText hasMarkedText]]);

    return textViewEndsEditing;
}

- (id)focusedView
{
    return [[CPTextInputContext currentInputContext] client];
}

- (CPWindow)makeAnotherWindowKey
{
    var otherWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 100.0, 100.0) styleMask:CPTitledWindowMask];

    [otherWindow setPlatformWindow:platformWindow];
    [otherWindow makeKeyWindow];
    [self assertFalse:[keyWindow isKeyWindow]];

    return otherWindow;
}

- (CPEvent)mouseEventWithType:(CPEventType)aType
{
    return [CPEvent mouseEventWithType:aType
                              location:[textView convertPoint:CGPointMake(100.0, 150.0) toView:nil]
                         modifierFlags:0
                             timestamp:0
                          windowNumber:[keyWindow windowNumber]
                               context:nil
                           eventNumber:0
                            clickCount:1
                              pressure:0];
}

- (void)clickInTextView
{
    [self deliver:@"PointerPress" forEvent:[self mouseEventWithType:CPLeftMouseDown] with:{}];
    [self deliver:@"PointerRelease" forEvent:[self mouseEventWithType:CPLeftMouseUp] with:{}];
}

// MARK: - First responder

- (void)testATextViewHasTheFocusWhileItIsFirstResponder
{
    [keyWindow makeFirstResponder:textView];
    [self assert:textView same:[self focusedView]];
    [self assert:[@"TakeFocus", @"RestoreElement", @"PositionElement"] equals:[self effectNames]];

    effects = [];
    [keyWindow makeFirstResponder:field];
    [self assertNull:[self focusedView]];
    [self assert:@"ContextNative" equals:[self stateOf:@"InputContext"].name];
    [self assert:[@"ReleaseFocus"] equals:[self effectNames]];

    [keyWindow makeFirstResponder:textView];
    [self assert:textView same:[self focusedView]];

    [textView removeFromSuperview];
    [self assertNull:[self focusedView]];
}

- (void)testAFieldWhoseEditingIsForcedToEndLosesTheFocus
{
    [keyWindow makeFirstResponder:field];
    [self assert:@"ContextNative" equals:[self stateOf:@"InputContext"].name];

    fieldEndsEditing = NO;
    [keyWindow endEditingFor:nil];

    [self assert:@"NoContext" equals:[self stateOf:@"InputContext"].name];
}

- (void)testASelectionInCodeLeavesTheFocusUnchanged
{
    [keyWindow makeFirstResponder:field];

    var editor = [keyWindow firstResponder];

    effects = [];
    [textView setSelectedRange:CPMakeRange(5, 4)];
    [textView selectAll:nil];
    [self endRunLoopPass];

    [self assert:[] equals:effects];
    [self assert:editor same:[keyWindow firstResponder]];
    [self assertTrue:CPEqualRanges(CPMakeRange(0, 19), [textView selectedRange])];
}

// MARK: - Key window

- (void)testATextViewHasTheFocusOnlyWhileItsWindowIsKey
{
    [keyWindow makeFirstResponder:textView];
    [self makeAnotherWindowKey];
    [self assertNull:[self focusedView]];

    effects = [];
    [textView setSelectedRange:CPMakeRange(5, 4)];
    [self endRunLoopPass];
    [self assert:[] equals:effects];

    [keyWindow makeKeyWindow];
    [self assert:textView same:[self focusedView]];

    var element = [self effectsNamed:@"RestoreElement"].pop();

    [self assert:@"Some text" equals:element.text];
    [self assertTrue:CPEqualRanges(CPMakeRange(5, 4), element.selection)];
}

- (void)testAFirstResponderOfAnotherWindowHasNoFocus
{
    [self makeAnotherWindowKey];
    [keyWindow makeFirstResponder:textView];
    [self assertNull:[self focusedView]];

    [keyWindow makeKeyWindow];
    [self assert:textView same:[self focusedView]];
}

- (void)testAChangeInAnotherWindowDoesNotEndTheComposition
{
    var otherWindow = [self makeAnotherWindowKey];

    [keyWindow makeKeyWindow];
    [keyWindow makeFirstResponder:textView];
    [self compose:@"か"];

    var otherTextView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 100.0, 100.0)];

    [[otherWindow contentView] addSubview:otherTextView];
    [otherWindow makeFirstResponder:otherTextView];

    [self assert:textView same:[self focusedView]];
    [self assertTrue:[textView hasMarkedText]];
}

// MARK: - End of editing

- (void)testACompositionIsCompleteBeforeTheDelegateDecidesOnTheEndOfEditing
{
    [textView setDelegate:self];
    [keyWindow makeFirstResponder:textView];
    [self compose:@"か"];
    [keyWindow makeFirstResponder:field];

    [self assertValue:[[@"かSome text to select", false]] equals:textsAtEndOfEditing];
}

- (void)testATextViewThatRefusesToEndEditingRetainsTheFocus
{
    [textView setDelegate:self];
    [keyWindow makeFirstResponder:textView];
    [self compose:@"か"];
    textViewEndsEditing = NO;

    [self assertFalse:[keyWindow makeFirstResponder:field]];
    [self assert:textView same:[keyWindow firstResponder]];
    [self assert:textView same:[self focusedView]];

    [self deliver:@"Text" with:{ text: @"x" }];
    [self assert:@"かxSome text to select" equals:[textView string]];
}

// MARK: - Editability

- (void)testATextViewHasTheFocusOnlyWhileItsTextCanBeEdited
{
    var layoutManager = [textView layoutManager],
        textStorage = [textView textStorage];

    [keyWindow makeFirstResponder:textView];

    [textView setEditable:NO];
    [self assertNull:[self focusedView] message:@"read-only"];
    [textView setEditable:YES];
    [self assert:textView same:[self focusedView]];

    [textStorage removeLayoutManager:layoutManager];
    [self assertNull:[self focusedView] message:@"no text storage"];
    [textStorage addLayoutManager:layoutManager];
    [self assert:textView same:[self focusedView]];

    [textView _setPlaceholderString:@"Placeholder"];
    [self assertNull:[self focusedView] message:@"placeholder"];
    [textView _setPlaceholderString:nil];
    [self assert:textView same:[self focusedView]];

    [textView setSelectable:NO];
    [self assertNull:[self focusedView] message:@"not selectable"];
}

// MARK: - Presses

- (void)testAPressTakesTheFocusBeforeItsEventEnds
{
    [keyWindow makeFirstResponder:field];
    effects = [];

    [self deliver:@"PointerPress" forEvent:[self mouseEventWithType:CPLeftMouseDown] with:{}];

    [self assert:textView same:[self focusedView]];
    [self assert:[@"TakeFocus", @"RestoreElement", @"PositionElement", @"PreventDefault"] equals:[self effectNames]];

    [self deliver:@"PointerRelease" forEvent:[self mouseEventWithType:CPLeftMouseUp] with:{}];
}

- (void)testAPressLeavesTheFocusWithAFieldThatRefusesToEndEditing
{
    [keyWindow makeFirstResponder:field];
    fieldEndsEditing = NO;

    [self clickInTextView];
    [self endRunLoopPass];

    [self assert:@"ContextNative" equals:[self stateOf:@"InputContext"].name];
    [self assert:[] equals:[self effectsNamed:@"TakeFocus"]];
}

@end
