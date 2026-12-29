/*
 *  _CPKeyboardTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-28.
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

/*
    Tests the keyboard table of each operating system. Tables are selected
    explicitly; results are independent of the host operating system.
*/
@implementation _CPKeyboardTest : OJTestCase
{
    JSObject    mac;
    JSObject    windows;
    JSObject    linux;
}

- (void)setUp
{
    /* Initializes the global CPApp. */
    [[CPApplication alloc] init];

    mac = _CPKeyboardForOperatingSystem(CPMacOperatingSystem);
    windows = _CPKeyboardForOperatingSystem(CPWindowsOperatingSystem);
    linux = _CPKeyboardForOperatingSystem(CPOtherOperatingSystem);
}

- (void)tearDown
{
    [CPKeyBinding _replaceKeyBindingsWithJSObject:CPStandardKeyBindings];
}

// MARK: - Modifiers

- (void)testEachModifierHasExactlyOnePhysicalKey
{
    var keyboards = [mac, windows, linux],
        modifierMasks = [CPAlphaShiftKeyMask, CPShiftKeyMask, CPControlKeyMask, CPAlternateKeyMask, CPCommandKeyMask];

    for (var i = 0; i < keyboards.length; i++)
    {
        var masksOfKeys = keyboards[i].modifierMasks;

        for (var j = 0; j < modifierMasks.length; j++)
        {
            var keys = Object.keys(masksOfKeys).filter(function(aKey) { return masksOfKeys[aKey] === modifierMasks[j]; });

            [self assert:1 equals:keys.length message:@"keyboard " + i + @", modifier " + j];
        }
    }
}

- (void)testTheControlKeyIsCommandExceptOnMacOS
{
    [self assert:CPControlKeyMask equals:mac.modifierMasks["Control"]];
    [self assert:CPCommandKeyMask equals:mac.modifierMasks["Meta"]];

    [self assert:CPCommandKeyMask equals:windows.modifierMasks["Control"]];
    [self assert:CPControlKeyMask equals:windows.modifierMasks["Meta"]];

    [self assert:CPCommandKeyMask equals:linux.modifierMasks["Control"]];
    [self assert:CPControlKeyMask equals:linux.modifierMasks["Meta"]];
}

/*
    Applications can use these constants for shortcuts on all operating systems.
*/
- (void)testTheConstantsForShortcutsAreTheCommandModifier
{
    [self assert:CPCommandKeyMask equals:CPPlatformActionKeyMask];
    [self assert:CPCommandKeyMask equals:CPUndoKeyEquivalentModifierMask];
    [self assert:CPCommandKeyMask equals:CPRedoKeyEquivalentModifierMask];
}

// MARK: - Key bindings

/*
    Loads the key bindings of aKeyboard and returns the selectors bound to aKey,
    or an empty array.
*/
- (CPArray)selectorsForKey:(CPString)aKey modifierFlags:(unsigned)someFlags keyboard:(JSObject)aKeyboard
{
    [CPKeyBinding _replaceKeyBindingsWithJSObject:aKeyboard.keyBindings];

    return [CPKeyBinding selectorsForKey:aKey modifierFlags:someFlags] || [];
}

- (void)testControlKeyBindingsExistOnlyOnMacOS
{
    var presses = [
        [@"a", CPControlKeyMask, @"moveToBeginningOfParagraph:"],
        [@"k", CPControlKeyMask, @"deleteToEndOfParagraph:"],
        [@"v", CPControlKeyMask, @"pageDown:"],
        [@"f", CPControlKeyMask | CPAlternateKeyMask, @"moveWordForward:"],
        [CPCarriageReturnCharacter, CPControlKeyMask, @"insertLineBreak:"],
        [CPLeftArrowFunctionKey, CPControlKeyMask | CPCommandKeyMask, @"makeBaseWritingDirectionRightToLeft:"]
    ];

    for (var i = 0; i < presses.length; i++)
    {
        var press = presses[i];

        [self assert:[press[2]] equals:[self selectorsForKey:press[0] modifierFlags:press[1] keyboard:mac]];
        [self assert:[] equals:[self selectorsForKey:press[0] modifierFlags:press[1] keyboard:windows] message:press[2]];
        [self assert:[] equals:[self selectorsForKey:press[0] modifierFlags:press[1] keyboard:linux] message:press[2]];
    }
}

- (void)testCommonKeyBindingsExistOnAllOperatingSystems
{
    var keyboards = [mac, windows, linux],
        presses = [
            [@"a", CPCommandKeyMask, @"selectAll:"],
            [CPDeleteCharacter, 0, @"deleteBackward:"],
            [CPDeleteCharacter, CPAlternateKeyMask, @"deleteWordBackward:"],
            [CPLeftArrowFunctionKey, 0, @"moveLeft:"],
            [CPLeftArrowFunctionKey, CPCommandKeyMask, @"moveToLeftEndOfLine:"],
            [CPLeftArrowFunctionKey, CPAlternateKeyMask | CPShiftKeyMask, @"moveWordLeftAndModifySelection:"],
            [CPTabCharacter, CPShiftKeyMask, @"insertBacktab:"],
            [CPEscapeFunctionKey, 0, @"cancelOperation:"]
        ];

    for (var i = 0; i < keyboards.length; i++)
        for (var j = 0; j < presses.length; j++)
            [self assert:[presses[j][2]]
                  equals:[self selectorsForKey:presses[j][0] modifierFlags:presses[j][1] keyboard:keyboards[i]]
                 message:@"keyboard " + i];
}

/*
    On macOS, every function key has a key binding, as in AppKit; delegates can
    intercept noop:. On Windows and Linux, the browser handles function keys.
*/
- (void)testFunctionKeyBindingsExistOnlyOnMacOS
{
    var presses = [
        [CPF5FunctionKey, 0, @"complete:"],
        [CPF6FunctionKey, 0, @"noop:"],
        [CPF6FunctionKey, CPAlternateKeyMask, @"noop:"],
        [CPInsertFunctionKey, 0, @"noop:"],
        [CPModeSwitchFunctionKey, 0, @"noop:"],
        [CPClearLineFunctionKey, 0, @"delete:"],
        [CPClearLineFunctionKey, CPAlternateKeyMask, @"noop:"]
    ];

    for (var i = 0; i < presses.length; i++)
    {
        var press = presses[i];

        [self assert:[press[2]] equals:[self selectorsForKey:press[0] modifierFlags:press[1] keyboard:mac]];
        [self assert:[] equals:[self selectorsForKey:press[0] modifierFlags:press[1] keyboard:windows] message:@"press " + i];
        [self assert:[] equals:[self selectorsForKey:press[0] modifierFlags:press[1] keyboard:linux] message:@"press " + i];
    }

    [self assert:[@"deleteForward:"] equals:[self selectorsForKey:CPDeleteFunctionKey modifierFlags:0 keyboard:mac]];
    [self assert:[@"scrollPageUp:"] equals:[self selectorsForKey:CPPageUpFunctionKey modifierFlags:0 keyboard:mac]];
}

/*
    AppKit defines no key binding for Option-Shift-Command-V. The browser
    dispatches a paste event for it; a key binding would paste twice.
*/
- (void)testTheBrowserShortcutForPlainTextPasteHasNoKeyBinding
{
    var keyboards = [mac, windows, linux],
        modifierFlags = CPCommandKeyMask | CPAlternateKeyMask | CPShiftKeyMask;

    for (var i = 0; i < keyboards.length; i++)
        [self assert:[] equals:[self selectorsForKey:@"v" modifierFlags:modifierFlags keyboard:keyboards[i]]];
}

- (void)testTheStandardKeyBindingsAreThoseOfTheCurrentKeyboard
{
    [self assertTrue:CPStandardKeyBindings === _CPCurrentKeyboard().keyBindings];
    [self assertTrue:_CPCurrentKeyboard() === _CPKeyboardForOperatingSystem(_CPBrowserOperatingSystem())];
}

// MARK: - Labels

- (void)testTheLabelOfAShortcutInAMenu
{
    var shortcuts = [
        [@"s", CPCommandKeyMask, @"\u2318S", @"Ctrl-S", @"Ctrl-S"],
        [@"S", CPCommandKeyMask, @"\u21E7\u2318S", @"Ctrl-Shift-S", @"Ctrl-Shift-S"],
        [@"s", CPCommandKeyMask | CPShiftKeyMask, @"\u21E7\u2318S", @"Ctrl-Shift-S", @"Ctrl-Shift-S"],
        [@"c", CPCommandKeyMask | CPControlKeyMask, @"\u2303\u2318C", @"Ctrl-Win-C", @"Ctrl-Super-C"],
        [
            @"s", CPCommandKeyMask | CPControlKeyMask | CPAlternateKeyMask | CPShiftKeyMask,
            @"\u2303\u2325\u21E7\u2318S", @"Ctrl-Win-Alt-Shift-S", @"Ctrl-Super-Alt-Shift-S"
        ],
        [CPLeftArrowFunctionKey, CPAlternateKeyMask, @"\u2325\u2190", @"Alt-\u2190", @"Alt-\u2190"],
        [@"", CPCommandKeyMask, @"", @"", @""]
    ];

    for (var i = 0; i < shortcuts.length; i++)
    {
        var item = [[CPMenuItem alloc] initWithTitle:@"Command" action:nil keyEquivalent:shortcuts[i][0]];

        [item setKeyEquivalentModifierMask:shortcuts[i][1]];

        [self assert:shortcuts[i][2] equals:[item _keyEquivalentStringForKeyboard:mac]];
        [self assert:shortcuts[i][3] equals:[item _keyEquivalentStringForKeyboard:windows]];
        [self assert:shortcuts[i][4] equals:[item _keyEquivalentStringForKeyboard:linux]];
        [self assert:[item _keyEquivalentStringForKeyboard:_CPCurrentKeyboard()] equals:[item keyEquivalentStringRepresentation]];
    }
}

@end
