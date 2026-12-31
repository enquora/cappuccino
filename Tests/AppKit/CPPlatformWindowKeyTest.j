/*
 *  CPPlatformWindowKeyTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-23.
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

@import <AppKit/AppKit.j>

@global CPApp

@implementation CPPlatformWindowKeyTest : OJTestCase
{
}

- (void)setUp
{
    [[CPApplication alloc] init];
}

- (CPEvent)eventForBrowserEvent:(JSObject)aBrowserEvent
{
    return [[[CPPlatformWindow alloc] _init] _applicationEventForBrowserEvent:aBrowserEvent];
}

- (CPString)charactersOfKeyNamed:(CPString)aName
{
    var event = [self eventForBrowserEvent:{ type: "keydown", key: aName, keyCode: 0 }];

    [self assert:CPKeyDown equals:[event type]];

    return [event characters];
}

- (void)testAFunctionKeyHasTheCharacterThatNamesIt
{
    var keys = [
        [@"F1", CPF1FunctionKey],
        [@"F6", CPF6FunctionKey],
        [@"F12", CPF12FunctionKey],
        [@"F13", CPF13FunctionKey],
        [@"F35", CPF35FunctionKey],
        [@"Insert", CPInsertFunctionKey],
        [@"Help", CPHelpFunctionKey],
        [@"Clear", CPClearLineFunctionKey],
        [@"PrintScreen", CPPrintScreenFunctionKey],
        [@"ScrollLock", CPScrollLockFunctionKey],
        [@"Pause", CPPauseFunctionKey],
        [@"ContextMenu", CPMenuFunctionKey]
    ];

    for (var i = 0; i < keys.length; i++)
        [self assert:keys[i][1] equals:[self charactersOfKeyNamed:keys[i][0]] message:keys[i][0]];
}

- (void)testAKeyWithoutACharacterHasNone
{
    var names = [@"Dead", @"Process", @"Unidentified", @"AudioVolumeUp"];

    for (var i = 0; i < names.length; i++)
        [self assert:@"" equals:[self charactersOfKeyNamed:names[i]] message:names[i]];
}

- (void)testALetterHasItsOwnCharacter
{
    [self assert:@"a" equals:[self charactersOfKeyNamed:@"a"]];
    [self assert:@"É" equals:[self charactersOfKeyNamed:@"É"]];
}

- (void)testTheStateOfCapsLockComesFromEachEvent
{
    var capsLockIsOn = YES,
        browserEvent = {
            type: "keydown",
            key: @"A",
            keyCode: 65,
            getModifierState: function(aName) { return aName === "CapsLock" && capsLockIsOn; }
        };

    [self assert:CPAlphaShiftKeyMask equals:[[self eventForBrowserEvent:browserEvent] modifierFlags]];

    capsLockIsOn = NO;
    [self assert:0 equals:[[self eventForBrowserEvent:browserEvent] modifierFlags]];
}

- (void)testTheBrowserReportsWhetherAKeyIsRepeated
{
    var platformWindow = [[CPPlatformWindow alloc] _init],
        eventOfType = function(aType, isRepeated)
        {
            var browserEvent = { type: aType, key: @"s", keyCode: 83, metaKey: YES, repeat: isRepeated };

            return [platformWindow _applicationEventForBrowserEvent:browserEvent];
        };

    [self assertFalse:[eventOfType("keydown", NO) isARepeat]];
    [self assertTrue:[eventOfType("keydown", YES) isARepeat]];
    [self assertFalse:[eventOfType("keydown", NO) isARepeat]];

    var release = eventOfType("keyup", NO);

    [self assert:CPKeyUp equals:[release type]];
    [self assertFalse:[release isARepeat]];
}

// MARK: - Reserved keys

- (void)testTheApplicationCanReserveKeys
{
    var isReserved = function(aCharacter, aKeyCode)
        {
            return [CPPlatformWindow _preventsKeyOfEvent:[CPEvent keyEventWithType:CPKeyDown
                location:CGPointMakeZero() modifierFlags:CPCommandKeyMask timestamp:0 windowNumber:0 context:nil
                characters:aCharacter charactersIgnoringModifiers:aCharacter isARepeat:NO keyCode:aKeyCode]];
        };

    [self assertTrue:isReserved(@"a", CPKeyCodes.A) message:@"by default"];
    [self assertFalse:isReserved(@"b", CPKeyCodes.B)];

    try
    {
        [CPPlatformWindow preventCharacterKeyFromPropagating:@"B"];
        [CPPlatformWindow preventCharacterKeysFromPropagating:[@"c", @"-"]];
        [CPPlatformWindow preventKeyCodeFromPropagating:CPKeyCodes.D];
        [CPPlatformWindow preventKeyCodesFromPropagating:[CPKeyCodes.E, CPKeyCodes.F5]];

        [self assertTrue:isReserved(@"b", CPKeyCodes.B)];
        [self assertTrue:isReserved(@"c", CPKeyCodes.C)];
        [self assertTrue:isReserved(@"-", CPKeyCodes.DASH)];
        [self assertTrue:isReserved(@"d", CPKeyCodes.D)];
        [self assertTrue:isReserved(@"e", CPKeyCodes.E)];
        [self assertTrue:isReserved(CPF5FunctionKey, CPKeyCodes.F5)];
        [self assertTrue:isReserved(@"с", CPKeyCodes.C) message:@"with a Russian keyboard layout"];

        [CPPlatformWindow clearCharacterKeysToPreventFromPropagating];
        [CPPlatformWindow clearKeyCodesToPreventFromPropagating];

        [self assertFalse:isReserved(@"a", CPKeyCodes.A)];
        [self assertFalse:isReserved(@"b", CPKeyCodes.B)];
        [self assertFalse:isReserved(@"d", CPKeyCodes.D)];

        /*
            F5 and forward delete remain available to the browser. Their key codes,
            116 and 46, are also the character codes of "t" and ".".
        */
        [CPPlatformWindow preventCharacterKeysFromPropagating:[@"t", @"."]];

        [self assertFalse:isReserved(CPF5FunctionKey, CPKeyCodes.F5)];
        [self assertFalse:isReserved(CPDeleteFunctionKey, CPKeyCodes.DELETE)];
    }
    finally
    {
        [CPPlatformWindow clearCharacterKeysToPreventFromPropagating];
        [CPPlatformWindow clearKeyCodesToPreventFromPropagating];
        [CPPlatformWindow preventKeyCodeFromPropagating:CPKeyCodes.A];
    }
}

@end
