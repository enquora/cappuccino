/*
 *  _CPPlatformKeyTranslationTest.j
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

@implementation _CPPlatformKeyTranslationTest : OJTestCase
{
    JSObject    mac;
    JSObject    windows;
}

- (void)setUp
{
    /* Initializes the global CPApp. */
    [[CPApplication alloc] init];

    mac = _CPKeyboardForOperatingSystem(CPMacOperatingSystem);
    windows = _CPKeyboardForOperatingSystem(CPWindowsOperatingSystem);
}

- (JSObject)browserEventWithKey:(CPString)aKey keyCode:(int)aKeyCode modifiers:(CPArray)someModifiers
{
    return {
        type: "keydown",
        key: aKey,
        keyCode: aKeyCode,
        shiftKey: someModifiers.indexOf("Shift") !== -1,
        ctrlKey: someModifiers.indexOf("Control") !== -1,
        altKey: someModifiers.indexOf("Alt") !== -1,
        metaKey: someModifiers.indexOf("Meta") !== -1,
        getModifierState: function(aName) { return someModifiers.indexOf(aName) !== -1; }
    };
}

- (CPEvent)eventFromBrowserEvent:(JSObject)aBrowserEvent keyboard:(JSObject)aKeyboard
{
    return [_CPPlatformKeyTranslation keyEventFromDOMEvent:aBrowserEvent
                                                  keyboard:aKeyboard
                                                  location:CGPointMake(3.0, 4.0)
                                                 timestamp:5.0
                                              windowNumber:6
                                                 isARepeat:NO];
}

- (CPEvent)eventWithKey:(CPString)aKey keyCode:(int)aKeyCode modifiers:(CPArray)someModifiers keyboard:(JSObject)aKeyboard
{
    return [self eventFromBrowserEvent:[self browserEventWithKey:aKey keyCode:aKeyCode modifiers:someModifiers] keyboard:aKeyboard];
}

// MARK: - Modifiers

- (void)testTheModifiersFollowTheKeyboardTable
{
    var states = [
        [[], 0, 0],
        [["Shift"], CPShiftKeyMask, CPShiftKeyMask],
        [["Control"], CPControlKeyMask, CPCommandKeyMask],
        [["Alt"], CPAlternateKeyMask, CPAlternateKeyMask],
        [["Meta"], CPCommandKeyMask, CPControlKeyMask],
        [["CapsLock"], CPAlphaShiftKeyMask, CPAlphaShiftKeyMask],
        [["Control", "Shift"], CPControlKeyMask | CPShiftKeyMask, CPCommandKeyMask | CPShiftKeyMask]
    ];

    for (var i = 0; i < states.length; i++)
    {
        var browserEvent = [self browserEventWithKey:@"a" keyCode:65 modifiers:states[i][0]],
            message = states[i][0].join(@" ");

        [self assert:states[i][1] equals:[_CPPlatformKeyTranslation modifierFlagsFromDOMEvent:browserEvent keyboard:mac] message:message];
        [self assert:states[i][2] equals:[_CPPlatformKeyTranslation modifierFlagsFromDOMEvent:browserEvent keyboard:windows] message:message];
    }
}

- (void)testAnEventWithoutGetModifierStateHasNoCapsLock
{
    var touch = { shiftKey: NO, ctrlKey: NO, altKey: NO, metaKey: NO };

    [self assert:0 equals:[_CPPlatformKeyTranslation modifierFlagsFromDOMEvent:touch keyboard:mac]];
}

- (void)testAModifierKeyChangesTheFlagsAndIsNoKeyPress
{
    var names = [@"Shift", @"Control", @"Alt", @"AltGraph", @"Meta", @"CapsLock"],
        types = [@"keydown", @"keyup"];

    for (var i = 0; i < names.length; i++)
    {
        for (var j = 0; j < types.length; j++)
        {
            var browserEvent = [self browserEventWithKey:names[i] keyCode:0 modifiers:[]];

            browserEvent.type = types[j];

            var event = [self eventFromBrowserEvent:browserEvent keyboard:windows];

            [self assert:CPFlagsChanged equals:[event type] message:names[i]];
            [self assertNull:[event characters]];
            [self assertNull:[event charactersIgnoringModifiers]];
        }
    }
}

/*
    Key code 93 denotes the right Command key in WebKit and the Menu key on
    Windows.
*/
- (void)testTheMenuKeyIsNoModifier
{
    var event = [self eventWithKey:@"ContextMenu" keyCode:93 modifiers:[] keyboard:windows];

    [self assert:CPKeyDown equals:[event type]];
    [self assert:CPMenuFunctionKey equals:[event characters]];
    [self assert:CPFlagsChanged equals:[[self eventWithKey:@"Meta" keyCode:93 modifiers:["Meta"] keyboard:mac] type]];
}

// MARK: - Characters

- (void)testTheEventContainsTheValuesOfTheBrowserEvent
{
    var browserEvent = [self browserEventWithKey:@"A" keyCode:65 modifiers:["Shift"]],
        event = [self eventFromBrowserEvent:browserEvent keyboard:mac];

    [self assert:CPKeyDown equals:[event type]];
    [self assert:@"A" equals:[event characters]];
    [self assert:@"a" equals:[event charactersIgnoringModifiers]];
    [self assert:CPShiftKeyMask equals:[event modifierFlags]];
    [self assert:65 equals:[event keyCode]];
    [self assert:@"{3, 4}" equals:CGStringFromPoint([event locationInWindow])];
    [self assert:5.0 equals:[event timestamp]];
    [self assertTrue:event._DOMEvent === browserEvent];

    browserEvent.type = "keyup";
    [self assert:CPKeyUp equals:[[self eventFromBrowserEvent:browserEvent keyboard:mac] type]];
}

- (void)testFirefoxKeyCodeVariancesAreMapped
{
    [self assert:187 equals:[[self eventWithKey:@"=" keyCode:61 modifiers:[] keyboard:mac] keyCode]];
    [self assert:186 equals:[[self eventWithKey:@";" keyCode:59 modifiers:[] keyboard:mac] keyCode]];
    [self assert:189 equals:[[self eventWithKey:@"-" keyCode:173 modifiers:[] keyboard:mac] keyCode]];
}

- (void)testTheMuteKeyIsDistinguishedFromTheMinusKeyOfFirefox
{
    var event = [self eventWithKey:@"AudioVolumeMute" keyCode:173 modifiers:[] keyboard:windows];

    [self assert:173 equals:[event keyCode]];
}

- (void)testOptionWithALetterOrADigitKeepsTheCharacterOfTheKey
{
    var presses = [
        [@"ƒ", 70, ["Alt"], @"ƒ", @"f"],
        [@"Ï", 70, ["Alt", "Shift"], @"Ï", @"f"],
        [@"ƒ", 70, ["Alt", "Meta"], @"ƒ", @"f"],
        [@"f", 70, ["Alt", "Control"], @"f", @"f"],
        [@"¡", 49, ["Alt"], @"¡", @"1"],
        [@"Dead", 69, ["Alt", "Meta"], @"", @"e"],
        [@"≥", 190, ["Alt"], @"≥", @"≥"],
        [@"ArrowLeft", 37, ["Alt"], CPLeftArrowFunctionKey, CPLeftArrowFunctionKey],
        [@"Dead", 229, ["Alt"], @"", @""]
    ];

    for (var i = 0; i < presses.length; i++)
    {
        var event = [self eventWithKey:presses[i][0] keyCode:presses[i][1] modifiers:presses[i][2] keyboard:mac];

        [self assert:presses[i][3] equals:[event characters] message:@"press " + i];
        [self assert:presses[i][4] equals:[event charactersIgnoringModifiers] message:@"press " + i];
    }
}

- (void)testWithoutOptionTheCharacterOfTheKeyComesFromItsName
{
    var presses = [
        [@"&", 49, [], @"&"],
        [@"!", 49, ["Shift"], @"!"],
        [@"É", 50, ["Shift"], @"é"],
        [@"v", 86, ["Meta"], @"v"]
    ];

    for (var i = 0; i < presses.length; i++)
        [self assert:presses[i][3]
              equals:[[self eventWithKey:presses[i][0] keyCode:presses[i][1] modifiers:presses[i][2] keyboard:mac] charactersIgnoringModifiers]
             message:@"press " + i];
}

- (CPEvent)eventWithKey:(CPString)aKey code:(CPString)aCode modifiers:(CPArray)someModifiers
{
    var browserEvent = [self browserEventWithKey:aKey keyCode:0 modifiers:someModifiers];

    browserEvent.code = aCode;

    return [self eventFromBrowserEvent:browserEvent keyboard:mac];
}

- (void)testASymbolReportedWithoutShiftIsReplacedByTheSymbolWithShift
{
    var presses = [
        [@"[", @"BracketLeft", ["Meta", "Shift"], @"{"],
        [@"{", @"BracketLeft", ["Meta", "Shift"], @"{"],
        [@"[", @"BracketLeft", ["Meta"], @"["],
        [@"\\", @"Backslash", ["Meta", "Shift"], @"|"],
        [@"=", @"Equal", ["Meta", "Shift"], @"+"],
        [@"/", @"Slash", ["Meta", "Shift"], @"?"],
        [@"ü", @"BracketLeft", ["Meta", "Shift"], @"ü"],
        [@"-", @"NumpadSubtract", ["Meta", "Shift"], @"-"]
    ];

    for (var i = 0; i < presses.length; i++)
        [self assert:presses[i][3]
              equals:[[self eventWithKey:presses[i][0] code:presses[i][1] modifiers:presses[i][2]] charactersIgnoringModifiers]
             message:@"press " + i];
}

- (void)testAKeyEquivalentWithASymbolRespondsToEitherReportOfTheBrowser
{
    var keys = [
        [@"BracketLeft", @"[", @"{"],
        [@"Comma", @",", @"<"],
        [@"Period", @".", @">"]
    ];

    for (var i = 0; i < keys.length; i++)
    {
        var symbolWithoutShift = keys[i][1],
            symbolWithShift = keys[i][2],
            reports = [symbolWithoutShift, symbolWithShift];

        for (var j = 0; j < reports.length; j++)
        {
            var press = [self eventWithKey:reports[j] code:keys[i][0] modifiers:["Meta", "Shift"]];

            [self assertTrue:[press _triggersKeyEquivalent:symbolWithShift withModifierMask:CPCommandKeyMask] message:reports[j]];
            [self assertTrue:[press _triggersKeyEquivalent:symbolWithoutShift withModifierMask:CPCommandKeyMask | CPShiftKeyMask] message:reports[j]];
            [self assertFalse:[press _triggersKeyEquivalent:symbolWithoutShift withModifierMask:CPCommandKeyMask] message:reports[j]];
        }
    }
}

- (void)testAKeyEquivalentWithADigitAndShiftRespondsToEitherReportOfTheBrowser
{
    var reports = [@"0", @")"];

    for (var i = 0; i < reports.length; i++)
    {
        var press = [self eventWithKey:reports[i] keyCode:CPKeyCodes.ZERO modifiers:["Meta", "Shift"] keyboard:mac];

        [self assertTrue:[press _triggersKeyEquivalent:@"0" withModifierMask:CPCommandKeyMask | CPShiftKeyMask] message:reports[i]];
        [self assertFalse:[press _triggersKeyEquivalent:@"0" withModifierMask:CPCommandKeyMask] message:reports[i]];
    }
}

/*
    A single key can produce a letter with a combining mark, or a character
    outside the Basic Multilingual Plane (two UTF-16 code units).
*/
- (void)testAKeyCanTypeSeveralCharacters
{
    var texts = [@"\u05D9\u05B4", @"\uD835\uDC65"];

    for (var i = 0; i < texts.length; i++)
    {
        var event = [self eventWithKey:texts[i] keyCode:0 modifiers:[] keyboard:mac];

        [self assert:texts[i] equals:[event characters]];
        [self assertTrue:[event _hasText]];
    }
}

/*
    Browsers can dispatch key events without a key name (e.g., during form
    autofill).
*/
- (void)testAnEventWithoutAKeyNameHasNoCharacters
{
    var event = [self eventFromBrowserEvent:{ type: "keydown" } keyboard:mac];

    [self assert:CPKeyDown equals:[event type]];
    [self assert:@"" equals:[event characters]];
    [self assert:@"" equals:[event charactersIgnoringModifiers]];
    [self assertFalse:[event _hasText]];
}

// MARK: - Text

- (void)testWhichKeysTypeText
{
    var presses = [
        [@"a", 65, [], YES, YES],
        [@"A", 65, ["Shift"], YES, YES],
        [@"A", 65, ["CapsLock"], YES, YES],
        [@" ", 32, [], YES, YES],
        [@"@", 81, ["AltGraph"], YES, YES],
        [@"œ", 81, ["Alt"], YES, NO],
        [@"q", 81, ["Alt"], YES, NO],
        [@"q", 81, ["Control"], NO, NO],
        [@"q", 81, ["Meta"], NO, NO],
        [@"Enter", 13, [], NO, NO],
        [@"F6", 117, [], NO, NO],
        [@"Dead", 69, ["Alt"], NO, NO],
        [@"AudioVolumeUp", 0, [], NO, NO]
    ];

    for (var i = 0; i < presses.length; i++)
    {
        var browserEvent = [self browserEventWithKey:presses[i][0] keyCode:presses[i][1] modifiers:presses[i][2]];

        [self assert:presses[i][3] equals:[[self eventFromBrowserEvent:browserEvent keyboard:mac] _hasText] message:@"Mac, press " + i];
        [self assert:presses[i][4] equals:[[self eventFromBrowserEvent:browserEvent keyboard:windows] _hasText] message:@"Windows, press " + i];
    }
}

// MARK: - The pointer

- (void)testControlClickIsASecondaryClickOnlyOnMacOS
{
    var clicks = [
        [0, [], NO, NO],
        [0, ["Control"], YES, NO],
        [0, ["Meta"], NO, NO],
        [1, ["Control"], NO, NO],
        [2, [], YES, YES],
        [2, ["Control"], YES, YES]
    ];

    for (var i = 0; i < clicks.length; i++)
    {
        var browserEvent = [self browserEventWithKey:nil keyCode:0 modifiers:clicks[i][1]];

        browserEvent.type = "mousedown";
        browserEvent.button = clicks[i][0];

        [self assert:clicks[i][2] equals:[_CPPlatformKeyTranslation isSecondaryClick:browserEvent keyboard:mac] message:@"Mac, click " + i];
        [self assert:clicks[i][3] equals:[_CPPlatformKeyTranslation isSecondaryClick:browserEvent keyboard:windows] message:@"Windows, click " + i];
    }
}

@end
