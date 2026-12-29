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

/*
    Firefox-specific key code -> key code used by all other browsers.
*/
var KeyCodesOfFirefox = {
        61: CPKeyCodes.EQUALS,
        59: CPKeyCodes.SEMICOLON
    },

    /*
        Matches the name of a key that produces no text (e.g., "ArrowLeft",
        "F5"): an uppercase ASCII letter followed by at least one ASCII letter
        or digit. Any other value of KeyboardEvent.key is the text that the key
        produces, which can contain multiple characters (e.g., a letter and a
        combining mark).
    */
    KeyNameRegex = /^[A-Z][A-Za-z0-9]+$/,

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
    F1 to F35 have consecutive characters.

    2026-12-23: Problem: F6 was indistinguishable from F7 and from a dead key,
    and F5 did not perform its key binding. Cause: these keys and the last seven
    in the table above had no characters.
*/
for (var number = 1; number <= 35; number++)
    CharactersOfNamedKeys["F" + number] = String.fromCharCode(CPF1FunctionKey.charCodeAt(0) + number - 1);

/* @ignore
    Translates browser keyboard and pointer events into AppKit events and
    modifier flags. Stateless: each result depends only on the arguments.
    aKeyboard is a keyboard table defined in _CPKeyboard.j.
*/
@implementation _CPPlatformKeyTranslation : CPObject
{
}

/*
    Returns the modifier flags of a keyboard, pointer, or scroll event.
    Synthesized touch and momentum-scroll events lack getModifierState().
*/
+ (unsigned)modifierFlagsOfDOMEvent:(DOMEvent)aDOMEvent keyboard:(JSObject)aKeyboard
{
    var modifierMasks = aKeyboard.modifierMasks,
        capsLockIsOn = !!aDOMEvent.getModifierState && aDOMEvent.getModifierState("CapsLock");

    return (aDOMEvent.shiftKey ? modifierMasks["Shift"] : 0) |
           (aDOMEvent.ctrlKey ? modifierMasks["Control"] : 0) |
           (aDOMEvent.altKey ? modifierMasks["Alt"] : 0) |
           (aDOMEvent.metaKey ? modifierMasks["Meta"] : 0) |
           (capsLockIsOn ? modifierMasks["CapsLock"] : 0);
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
    Creates the event for a browser "keydown" or "keyup" event. A modifier key
    yields an event of type CPFlagsChanged.
*/
+ (CPEvent)keyEventFromDOMEvent:(DOMEvent)aDOMEvent
                       keyboard:(JSObject)aKeyboard
                       location:(CGPoint)aLocation
                      timestamp:(CPTimeInterval)aTimestamp
                   windowNumber:(int)aWindowNumber
                      isARepeat:(BOOL)isARepeat
{
    /* Browsers can omit the key name (e.g., in events dispatched by form autofill). */
    var name = aDOMEvent.key || "",
        keyCode = KeyCodesOfFirefox[aDOMEvent.keyCode] || aDOMEvent.keyCode,
        modifierFlags = [self modifierFlagsOfDOMEvent:aDOMEvent keyboard:aKeyboard],
        type = aDOMEvent.type === "keyup" ? CPKeyUp : CPKeyDown,
        characters = nil,
        charactersIgnoringModifiers = nil,
        isActionKey = YES;

    if (name in aKeyboard.modifierMasks)
    {
        type = CPFlagsChanged;
        isARepeat = NO;
    }
    else
    {
        var isNamedKey = KeyNameRegex.test(name),
            characterOfKey = [self _characterOfKeyWithCode:keyCode modifierFlags:modifierFlags],
            commandMask = (CPControlKeyMask | CPAlternateKeyMask | CPCommandKeyMask) & ~aKeyboard.textModifierMask;

        characters = isNamedKey ? CharactersOfNamedKeys[name] || @"" : name;
        charactersIgnoringModifiers = characterOfKey || characters.toLowerCase();
        isActionKey = isNamedKey || !!(modifierFlags & commandMask);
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
