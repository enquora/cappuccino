/*
 *  _CPInputManagerKeysTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-29.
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

@implementation _CPInputManagerKeysTest : _CPInputManagerTestCase

- (void)setUp
{
    [super setUp];

    [CPKeyBinding _replaceKeyBindingsWithJSObject:{
        "^d": @"deleteForward:",
        "^o": [@"insertNewline:", @"moveBackward:"],
        "^x": { "^s": @"save:", "4": { "f": @"open:" } }
    }];

    [self interpretEventsInTextView:textView];
    [self startWithFirstResponder:textView];
}

- (void)tearDown
{
    [CPKeyBinding _replaceKeyBindingsWithJSObject:CPStandardKeyBindings];

    [super tearDown];
}

- (CPArray)pressKey:(CPString)someCharacters modifierFlags:(unsigned)someFlags kind:(CPString)aKind
{
    effects = [];

    [self deliver:@"KeyPress"
         forEvent:[self keyEventWithCharacters:someCharacters modifierFlags:someFlags]
             with:{ kind: aKind }];

    return [self effectNames];
}

- (CPArray)pressControlKey:(CPString)someCharacters
{
    return [self pressKey:someCharacters modifierFlags:CPControlKeyMask kind:@"shortcut"];
}

// MARK: - Commands and text

- (void)testAKeyWithAKeyBindingSendsItsCommands
{
    [self assert:[@"PreventDefault"] equals:[self pressControlKey:@"d"]];
    [self assertValue:[[@selector(doCommandBySelector:), @"deleteForward:"]] equals:[textView messages]];

    [textView setMessages:[]];

    [self assert:[@"PreventDefault"] equals:[self pressControlKey:@"o"]];
    [self assertValue:[
                          [@selector(doCommandBySelector:), @"insertNewline:"],
                          [@selector(doCommandBySelector:), @"moveBackward:"]
                      ]
               equals:[textView messages]];
}

- (void)testAKeyThatProducesTextIsClaimed
{
    [self assert:[@"AllowDefault"] equals:[self pressKey:@"a" modifierFlags:0 kind:@"text"]];
    [self assert:@"Claimed" equals:[self stateOf:@"KeyClaim"].name];
    [self assert:[] equals:[textView messages]];
}

- (void)testHandleEventReturnsWhetherTheEventWasConsumed
{
    var context = [textView inputContext];

    [self assertTrue:[context handleEvent:[self keyEventWithCharacters:@"d" modifierFlags:CPControlKeyMask]]];
    [self assertTrue:[context handleEvent:[self keyEventWithCharacters:@"x" modifierFlags:CPControlKeyMask]]];
    [self assertTrue:[context handleEvent:[self keyEventWithCharacters:@"a" modifierFlags:0]]];

    [self assertFalse:[context handleEvent:[self keyEventWithCharacters:@"k" modifierFlags:CPControlKeyMask]]];
    [self assertFalse:[context handleEvent:[self keyEventWithCharacters:CPF6FunctionKey modifierFlags:0]]];
    [self assertFalse:[context handleEvent:[self mouseEvent]]];
}

/*
    An application can remap a key by interpreting a substitute event in place of
    the key press, for example to enter a decimal comma with the period key of
    the numeric keypad. The browser would insert the original character; the
    input manager prevents this and inserts that of the substitute.
*/
- (void)testTheTextOfAnEventOfTheApplicationIsInserted
{
    [application setEventHandler:function()
    {
        [[textView inputContext] handleEvent:[self keyEventWithCharacters:@"b" modifierFlags:0]];
    }];

    [self assert:[@"RestoreElement", @"PositionElement", @"PreventDefault"]
          equals:[self pressKey:@"a" modifierFlags:0 kind:@"text"]];
    [self assert:@"b" equals:[textView string]];
}

- (void)testOnlyTheCurrentContextCanClaimAKey
{
    var otherTextView = [[_CPInputManagerTestTextView alloc] init];

    [self interpretEventsInTextView:otherTextView];

    [self assert:[@"ReportRefusal", @"PreventDefault"] equals:[self pressKey:@"a" modifierFlags:0 kind:@"text"]];
    [self assert:[] equals:[textView messages].concat([otherTextView messages])];
}

/*
    The CPTextInputClient can change its text or selection in response to an
    interpreted event, and the hidden element must then match it. A key that
    produces text leaves both unchanged until the browser delivers the text.
*/
- (void)testEachInterpretedEventExceptTextCountsAsAChange
{
    var events = [
            [self keyEventWithCharacters:@"d" modifierFlags:CPControlKeyMask],
            [self keyEventWithCharacters:CPF6FunctionKey modifierFlags:0],
            [self mouseEvent]
        ];

    events.forEach(function(anEvent)
    {
        effects = [];
        [[textView inputContext] handleEvent:anEvent];
        [self endRunLoopPass];
        [self assert:1 equals:[self effectsNamed:@"RestoreElement"].length message:[anEvent description]];
    });

    [self pressKey:@"a" modifierFlags:0 kind:@"text"];
    [self endRunLoopPass];
    [self assert:0 equals:[self effectsNamed:@"RestoreElement"].length];
}

// MARK: - Multi-stroke key bindings

- (void)testAMultiStrokeKeyBinding
{
    [self assert:[@"PreventDefault"] equals:[self pressControlKey:@"x"]];
    [self assert:@"ChordPending" equals:[self stateOf:@"KeyBinding"].name];
    [self assert:[] equals:[textView messages]];

    [self assert:[@"PreventDefault"] equals:[self pressControlKey:@"s"]];
    [self assert:@"Direct" equals:[self stateOf:@"KeyBinding"].name];
    [self assertValue:[[@selector(doCommandBySelector:), @"save:"]] equals:[textView messages]];
}

- (void)testAKeyBindingOfThreeStrokes
{
    [self pressControlKey:@"x"];
    [self pressKey:@"4" modifierFlags:0 kind:@"text"];
    [self assert:@"ChordPending" equals:[self stateOf:@"KeyBinding"].name];

    [self pressKey:@"f" modifierFlags:0 kind:@"text"];
    [self assertValue:[[@selector(doCommandBySelector:), @"open:"]] equals:[textView messages]];
}

- (void)testAKeyThatDoesNotContinueTheChordIsInterpretedIndependently
{
    [self pressControlKey:@"x"];
    [self pressControlKey:@"d"];
    [self assertValue:[[@selector(doCommandBySelector:), @"deleteForward:"]] equals:[textView messages]];

    [self pressControlKey:@"x"];
    [self assert:[@"AllowDefault"] equals:[self pressKey:@"a" modifierFlags:0 kind:@"text"]];

    [self assert:[@"AllowDefault"] equals:[self pressKey:@"f" modifierFlags:0 kind:@"text"]];
}

- (void)testOnlyTheCurrentContextCanBeginAChord
{
    [self interpretEventsInTextView:[[_CPInputManagerTestTextView alloc] init]];
    [self pressControlKey:@"x"];

    [self assert:@"Direct" equals:[self stateOf:@"KeyBinding"].name];
}

// MARK: - Unhandled events

- (void)testAKeyWithoutAResponderIsLeftToTheBrowserOnlyIfItIsAShortcut
{
    [application setEventHandler:function() { [inputManager noResponderForCurrentEvent]; }];

    [self assert:[@"AllowDefault"] equals:[self pressKey:@"r" modifierFlags:CPCommandKeyMask kind:@"shortcut"]];
    [self assert:[@"PreventDefault"] equals:[self pressKey:CPDeleteCharacter modifierFlags:0 kind:@"other"]];
}

- (void)testAnEventThatTheApplicationDoesNotReceiveIsLeftToTheBrowser
{
    [self deliver:@"PointerPress" forEvent:nil with:{}];

    [self assert:[] equals:[application sentEvents]];
    [self assert:[@"AllowDefault"] equals:[self effectNames]];
}

// MARK: - Native context

- (void)startWithNativeField
{
    [self startWithFirstResponder:[[_CPInputManagerTestNativeField alloc] init]];
}

- (void)testANativeFieldClaimsAKeyItLeavesToTheBrowser
{
    [self startWithNativeField];
    [application setEventHandler:function() { [inputManager setLeavesCurrentEventToBrowser:YES]; }];

    [self assert:[@"AllowDefault"] equals:[self pressKey:@"a" modifierFlags:0 kind:@"text"]];
    [self assert:@"Claimed" equals:[self stateOf:@"KeyClaim"].name];

    [self assert:[@"AllowDefault"] equals:[self pressKey:CPDeleteCharacter modifierFlags:0 kind:@"other"]];
}

- (void)testANativeFieldCanRevokeItsDecision
{
    [self startWithNativeField];
    [application setEventHandler:function()
    {
        [inputManager setLeavesCurrentEventToBrowser:YES];
        [inputManager setLeavesCurrentEventToBrowser:NO];
    }];

    [self assert:[@"PreventDefault"] equals:[self pressKey:CPCarriageReturnCharacter modifierFlags:0 kind:@"other"]];
    [self assert:@"Unclaimed" equals:[self stateOf:@"KeyClaim"].name];
}

/*
    Processing a key press can change the first responder, for example by opening
    a panel. The text was typed for the previous first responder, so the input
    manager refuses it; otherwise, the browser would deliver it to the new one.
*/
- (void)testAKeyOfANativeFieldIsRefusedIfItsContextHasEnded
{
    [self startWithNativeField];
    [application setEventHandler:function()
    {
        [inputManager setLeavesCurrentEventToBrowser:YES];
        [self makeFirstResponder:textView];
    }];

    [self pressKey:@"a" modifierFlags:0 kind:@"text"];

    [self assert:0 equals:[self effectsNamed:@"AllowDefault"].length];
    [self assert:1 equals:[self effectsNamed:@"PreventDefault"].length];
    [self assert:[] equals:[textView messages]];
}

- (void)testAPointerEventIsLeftToTheBrowserIfTheViewDecidesSo
{
    [application setEventHandler:nil];
    [self deliver:@"PointerPress" forEvent:[self mouseEvent] with:{}];
    [self assert:[@"PreventDefault"] equals:[self effectNames]];

    effects = [];
    [application setEventHandler:function() { [inputManager setLeavesCurrentEventToBrowser:YES]; }];
    [self deliver:@"PointerPress" forEvent:[self mouseEvent] with:{}];
    [self assert:[@"AllowDefault"] equals:[self effectNames]];
}

- (void)testDecisionsOutsideAnEventHaveNoEffect
{
    [inputManager noResponderForCurrentEvent];
    [inputManager setLeavesCurrentEventToBrowser:YES];

    [self deliver:@"PointerPress" forEvent:[self mouseEvent] with:{}];
    [self assert:[@"PreventDefault"] equals:[self effectNames]];
}

@end
