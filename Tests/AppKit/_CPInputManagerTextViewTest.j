/*
 *  _CPInputManagerTextViewTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-30.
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

@class _CPInputManagerTextViewTestContainer
@class _CPInputManagerTextViewTestDelegate

@implementation _CPInputManagerTextViewTest : _CPInputManagerTestCase
{
    CPUndoManager   undoManager;
}

- (void)setUp
{
    [super setUp];
    [self setUpWindow];

    textView = [[CPTextView alloc] initWithFrame:CGRectMake(10.0, 10.0, 300.0, 200.0)];
    [[keyWindow contentView] addSubview:textView];
    [textView setString:@"one two"];
    [textView setSelectedRange:CPMakeRange(3, 0)];

    [self startWithFirstResponder:textView];
    [self endRunLoopPass];
    effects = [];

    undoManager = [keyWindow undoManager];
    [undoManager removeAllActions];
}

// MARK: - Keys

- (void)testTypedTextIsInsertedWhenTheBrowserDeliversIt
{
    [self assert:[@"AllowDefault"] equals:[self pressKey:@"x" modifierFlags:0 kind:@"text"]];
    [self assert:@"one two" equals:[textView string]];

    [self deliver:@"Text" with:{ text: @"x" }];

    [self assert:@"onex two" equals:[textView string]];
    [self assert:@"{4, 0}" equals:CPStringFromRange([textView selectedRange])];
    [self assert:@"onex" equals:[self effectsNamed:@"RestoreElement"].pop().text];
}

- (void)testAKeyWithAKeyBindingIsPerformedImmediately
{
    var presses = [
            [CPDeleteCharacter, @"on two"],
            [CPCarriageReturnCharacter, @"on\n two"],
            [CPTabCharacter, @"on\n\t two"]
        ];

    for (var i = 0; i < presses.length; i++)
    {
        [self assert:[@"PreventDefault"] equals:[self pressKey:presses[i][0] modifierFlags:0 kind:@"other"]];
        [self assert:presses[i][1] equals:[textView string]];
    }
}

- (void)testAShortcutWithoutAKeyBindingIsLeftToTheBrowser
{
    [self assert:[@"AllowDefault"] equals:[self pressKey:@"r" modifierFlags:CPCommandKeyMask kind:@"shortcut"]];
    [self assert:@"one two" equals:[textView string]];
}

- (void)testReadOnlyTextPerformsCommandsAndRefusesText
{
    var delegate = [[_CPInputManagerTextViewTestDelegate alloc] init];

    [textView setDelegate:delegate];
    [textView setEditable:NO];

    [self assert:[@"PreventDefault"] equals:[self pressKey:@"x" modifierFlags:0 kind:@"text"]];
    [self assert:[@"PreventDefault"] equals:[self pressKey:CPDeleteCharacter modifierFlags:0 kind:@"other"]];
    [self assert:@"one two" equals:[textView string]];
    [self assert:0 equals:[delegate beginningCount] message:@"the delegate is not asked whether editing may begin"];

    [self pressKey:CPLeftArrowFunctionKey modifierFlags:CPShiftKeyMask kind:@"other"];
    [self assert:@"{2, 1}" equals:CPStringFromRange([textView selectedRange])];
}

- (void)testEscapeReachesTheViewThatContainsTheTextView
{
    var container = [[_CPInputManagerTextViewTestContainer alloc] initWithFrame:CGRectMake(0.0, 0.0, 400.0, 300.0)];

    [[keyWindow contentView] addSubview:container];
    [container addSubview:textView];
    [keyWindow makeFirstResponder:textView];

    [self assert:[@"PreventDefault"] equals:[self pressKey:CPEscapeFunctionKey modifierFlags:0 kind:@"other"]];
    [self assert:1 equals:[container cancelCount]];
}

// MARK: - Compositions

- (void)testACompositionIsOneUndoStep
{
    [self compose:@"k"];
    [self endRunLoopPass];
    [self compose:@"か"];
    [self endRunLoopPass];

    [self assert:@"oneか two" equals:[textView string]];
    [self assertTrue:[textView hasMarkedText]];
    [self assert:[] equals:[self effectsNamed:@"RestoreElement"]];
    [self assert:[] equals:[self effectsNamed:@"EndComposition"]];

    [self deliver:@"CompositionEnd" with:{ text: @"か" }];
    [self endRunLoopPass];

    [self assert:@"oneか two" equals:[textView string]];
    [self assertFalse:[textView hasMarkedText]];
    [self assert:@"oneか" equals:[self effectsNamed:@"RestoreElement"].pop().text];

    [undoManager undo];
    [self assert:@"one two" equals:[textView string]];
    [self assertFalse:[undoManager canUndo]];
}

- (void)testAChangeOfTheMarkedTextEndsTheComposition
{
    [self compose:@"k"];

    [[textView textStorage] replaceCharactersInRange:CPMakeRange(3, 1) withString:@"new"];
    [textView layoutIfNeeded];
    [self endRunLoopPass];

    [self assert:1 equals:[self effectsNamed:@"EndComposition"].length];
    [self assert:@"None" equals:[self stateOf:@"Composition"].name];
    [self assert:@"onenew two" equals:[textView string]];
    [self assertFalse:[textView hasMarkedText]];
}

- (void)testARefusedChangeEndsTheComposition
{
    var delegate = [[_CPInputManagerTextViewTestDelegate alloc] init];

    [textView setDelegate:delegate];
    [self compose:@"k"];

    [self assert:1 equals:[self effectsNamed:@"EndComposition"].length];
    [self assert:@"None" equals:[self stateOf:@"Composition"].name];
    [self assert:@"one two" equals:[textView string]];
}

- (void)testTheEndOfTheInputContextAcceptsTheMarkedText
{
    [self compose:@"か"];
    [inputManager endContext];

    [self assert:@"oneか two" equals:[textView string]];
    [self assertFalse:[textView hasMarkedText]];
}

@end

@implementation _CPInputManagerTextViewTestDelegate : CPObject
{
    int     beginningCount  @accessors(readonly);
}

- (id)init
{
    if (self = [super init])
        beginningCount = 0;

    return self;
}

- (BOOL)textShouldBeginEditing:(CPText)aText
{
    beginningCount++;

    return YES;
}

- (BOOL)textView:(CPTextView)aTextView shouldChangeTextInRange:(CPRange)aRange replacementString:(CPString)aString
{
    return NO;
}

@end

@implementation _CPInputManagerTextViewTestContainer : CPView
{
    int     cancelCount     @accessors(readonly);
}

- (id)initWithFrame:(CGRect)aFrame
{
    if (self = [super initWithFrame:aFrame])
        cancelCount = 0;

    return self;
}

- (void)cancelOperation:(id)sender
{
    cancelCount++;
}

@end
