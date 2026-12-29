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

/*
    The platform window turns the browser's key events into events of the application. The tests
    need no DOM: a plain object stands for the browser's event.
*/
@implementation CPPlatformWindowKeyTest : OJTestCase
{
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];
}

/*
    Sends the platform window a press of the key that the browser gives this name, and returns the
    characters of the event that the application receives.
*/
- (CPString)charactersOfKeyNamed:(CPString)aName
{
    var platformWindow = [[CPPlatformWindow alloc] _init],
        browserEvent = {
            type: "keydown",
            key: aName,
            keyCode: 0,
            preventDefault: function() {},
            stopPropagation: function() {}
        };

    [platformWindow keyEvent:browserEvent];

    [self assert:CPKeyDown equals:[[CPApp currentEvent] type]];

    return [[CPApp currentEvent] characters];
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

/*
    2026-12-28: Problem: the Caps Lock state was wrong if the key was pressed
    while another application was active. Cause: the platform window derived the
    state from the release of the key instead of reading it from each event.
*/
- (void)testTheStateOfCapsLockComesFromEachEvent
{
    var platformWindow = [[CPPlatformWindow alloc] _init],
        capsLockIsOn = YES,
        browserEvent = {
            type: "keydown",
            key: @"A",
            keyCode: 65,
            getModifierState: function(aName) { return aName === "CapsLock" && capsLockIsOn; },
            preventDefault: function() {},
            stopPropagation: function() {}
        };

    [platformWindow keyEvent:browserEvent];
    [self assert:CPAlphaShiftKeyMask equals:[[CPApp currentEvent] modifierFlags]];

    capsLockIsOn = NO;
    [platformWindow keyEvent:browserEvent];
    [self assert:0 equals:[[CPApp currentEvent] modifierFlags]];
}

- (void)testAKeyThatIsHeldDownRepeatsUntilItIsReleased
{
    var platformWindow = [[CPPlatformWindow alloc] _init],
        browserEvent = {
            type: "keydown",
            key: @"a",
            keyCode: 65,
            preventDefault: function() {},
            stopPropagation: function() {}
        };

    [platformWindow keyEvent:browserEvent];
    [self assertFalse:[[CPApp currentEvent] isARepeat]];

    [platformWindow keyEvent:browserEvent];
    [self assertTrue:[[CPApp currentEvent] isARepeat]];

    browserEvent.type = "keyup";
    [platformWindow keyEvent:browserEvent];
    [self assert:CPKeyUp equals:[[CPApp currentEvent] type]];

    browserEvent.type = "keydown";
    [platformWindow keyEvent:browserEvent];
    [self assertFalse:[[CPApp currentEvent] isARepeat]];
}

@end
