/*
 *  _CPPlatformKeyTranslation.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-28.
 *  Copyright David Richardson 2026.
 *  Based on original work by
 *  Francisco Tolmasky.
 *  Copyright 2008, 280 North, Inc.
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

@import <Foundation/CPObject.j>

@import "CPEvent.j"
@import "CPEvent_Constants.j"
@import "CPPlatformWindow+DOMKeys.j"
@import "CPText.j"
@import "_CPPlatformKeys.js"

/*
 All browsers except Firefox use Windows virtual key codes (no matter the host OS) as defined in CPKeyCodes.
 This table maps those outliers to their canonical CPKeyCodes values.
 */
var FirefoxKeyCodeVariances = {
        61: CPKeyCodes.EQUALS,
        59: CPKeyCodes.SEMICOLON,
        173: CPKeyCodes.DASH
    },

    CharactersOfNamedKeys = {
        "Backspace":    CPDeleteCharacter,
        "Delete":       CPDeleteFunctionKey,
        "Tab":          CPTabCharacter,
        "Enter":        CPCarriageReturnCharacter,
        "Escape":       CPEscapeFunctionKey,
        "PageUp":       CPPageUpFunctionKey,
        "PageDown":     CPPageDownFunctionKey,
        "ArrowLeft":    CPLeftArrowFunctionKey,
        "ArrowUp":      CPUpArrowFunctionKey,
        "ArrowRight":   CPRightArrowFunctionKey,
        "ArrowDown":    CPDownArrowFunctionKey,
        "Home":         CPHomeFunctionKey,
        "End":          CPEndFunctionKey,
        "Insert":       CPInsertFunctionKey,
        "Help":         CPHelpFunctionKey,
        "Clear":        CPClearLineFunctionKey,
        "PrintScreen":  CPPrintScreenFunctionKey,
        "ScrollLock":   CPScrollLockFunctionKey,
        "Pause":        CPPauseFunctionKey,
        "ContextMenu":  CPMenuFunctionKey
    };

/*
    Adds the function keys F1 to F35. AppKit assigns them consecutive Unicode
    characters, from CPF1FunctionKey to CPF35FunctionKey.
*/
for (var number = 1; number <= 35; number++)
    CharactersOfNamedKeys["F" + number] = String.fromCharCode(CPF1FunctionKey.charCodeAt(0) + number - 1);

/* @ignore
    Translates keyboard events of the browser into CPEvents. For pointer events,
    determines only the modifier flags and whether a click is a secondary click.

    Stateless: each result depends only on the arguments. aKeyboard is a keyboard
    table defined in _CPKeyboard.j.
*/
@implementation _CPPlatformKeyTranslation : CPObject
{
}

/*
    Returns the modifier flags (e.g., CPShiftKeyMask) for the modifier keys held
    down during a browser event, and for Caps Lock if it is on; 0 if there are
    none.
*/
+ (unsigned)modifierFlagsFromDOMEvent:(DOMEvent)aDOMEvent keyboard:(JSObject)aKeyboard
{
    return _CPPlatformKeys.modifierFlags(aDOMEvent, aKeyboard);
}

/*
    Returns YES if a pointer event is a secondary click, which opens a context
    menu.
*/
+ (BOOL)isSecondaryClick:(DOMEvent)aDOMEvent keyboard:(JSObject)aKeyboard
{
    if (aDOMEvent.button === 2)
        return YES;

    return aDOMEvent.button === 0 && !!aDOMEvent.ctrlKey && aKeyboard.controlClickIsSecondaryClick;
}

/*
    Translates a keyboard event, received from the browser, into the equivalent CPEvent.
    Every keyboard event is either "keydown" or "keyup", except for the now obsolete
    "keypress", which is not supported here.
*/
+ (CPEvent)keyEventFromDOMEvent:(DOMEvent)aDOMEvent
                       keyboard:(JSObject)aKeyboard
                       location:(CGPoint)aLocation
                      timestamp:(CPTimeInterval)aTimestamp
                   windowNumber:(int)aWindowNumber
                      isARepeat:(BOOL)isARepeat
{
    var name = _CPPlatformKeys.nameOfKey(aDOMEvent),
        keyCode = aDOMEvent.keyCode,
        modifierFlags = [self modifierFlagsFromDOMEvent:aDOMEvent keyboard:aKeyboard],
        type = aDOMEvent.type === "keyup" ? CPKeyUp : CPKeyDown,
        characters = nil,
        charactersIgnoringModifiers = nil,
        isActionKey = YES;

    /* 173 is the minus key in Firefox, but the mute key in all other browsers. */
    if (name !== "AudioVolumeMute")
        keyCode = FirefoxKeyCodeVariances[keyCode] || keyCode;

    if (_CPPlatformKeys.isModifierKey(aDOMEvent, aKeyboard))
    {
        type = CPFlagsChanged;
        isARepeat = NO;
    }
    else
    {
        var characterOfKey = [self _characterOfKeyWithCode:keyCode modifierFlags:modifierFlags];

        characters = _CPPlatformKeys.isNamedKey(aDOMEvent) ? CharactersOfNamedKeys[name] || @"" : name;
        charactersIgnoringModifiers = characterOfKey || characters.toLowerCase();
        isActionKey = _CPPlatformKeys.isActionKey(aDOMEvent, aKeyboard);
    }

    var event = [CPEvent keyEventWithType:type
                                 location:aLocation
                            modifierFlags:modifierFlags
                                timestamp:aTimestamp
                             windowNumber:aWindowNumber
                                  context:nil
                               characters:characters
              charactersIgnoringModifiers:charactersIgnoringModifiers
                                isARepeat:isARepeat
                                  keyCode:keyCode
                              isActionKey:isActionKey];

    event._DOMEvent = aDOMEvent;

    return event;
}

/*
    Returns the letter or digit of a key pressed with Option, or nil for any
    other key press.

    2026-12-28: Problem: on macOS, key equivalents and key bindings with Option
    and a letter had no effect. Cause: charactersIgnoringModifiers contained the
    character produced with Option (e.g., "ƒ" for "f"). The key code of a letter
    or digit key is the character code of the key itself.
*/
+ (CPString)_characterOfKeyWithCode:(int)aKeyCode modifierFlags:(unsigned)modifierFlags
{
    var isLetter = aKeyCode >= CPKeyCodes.A && aKeyCode <= CPKeyCodes.Z,
        isDigit = aKeyCode >= CPKeyCodes.ZERO && aKeyCode <= CPKeyCodes.NINE;

    if (!(modifierFlags & CPAlternateKeyMask) || !(isLetter || isDigit))
        return nil;

    return String.fromCharCode(aKeyCode).toLowerCase();
}

@end
