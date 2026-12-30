/*
 *  _CPPlatformKeys.js
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-29.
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

/*
    Pure functions that classify the key and the modifiers of a browser event.
    aKeyboard is a keyboard table defined in _CPKeyboard.j.
*/

/*
    Matches the name of a key that produces no text (e.g., "ArrowLeft", "F5"): an
    uppercase ASCII letter followed by at least one ASCII letter or digit. Any
    other value of KeyboardEvent.key is the text that the key produces, which can
    contain multiple characters (e.g., a letter and a combining mark).
*/
var KeyNameRegex = /^[A-Z][A-Za-z0-9]+$/;

function nameOfKey(aBrowserEvent)
{
    /* Browsers can omit the key name (e.g., in events dispatched by form autofill). */
    return aBrowserEvent.key || "";
}

/*
    Returns the modifier flags (e.g., CPShiftKeyMask) for the modifier keys held
    down during a browser event, and for Caps Lock if it is on; 0 if there are
    none. The keyboard table determines which flag a key sets; for example,
    Control sets CPCommandKeyMask on Windows.
*/
function modifierFlags(aBrowserEvent, aKeyboard)
{
    /* Synthesized touch and momentum-scroll events lack getModifierState(). */
    var modifierMasks = aKeyboard.modifierMasks,
        capsLockIsOn = !!aBrowserEvent.getModifierState && aBrowserEvent.getModifierState("CapsLock");

    return (aBrowserEvent.shiftKey ? modifierMasks.Shift : 0) |
           (aBrowserEvent.ctrlKey ? modifierMasks.Control : 0) |
           (aBrowserEvent.altKey ? modifierMasks.Alt : 0) |
           (aBrowserEvent.metaKey ? modifierMasks.Meta : 0) |
           (capsLockIsOn ? modifierMasks.CapsLock : 0);
}

function isModifierKey(aBrowserEvent, aKeyboard)
{
    return nameOfKey(aBrowserEvent) in aKeyboard.modifierMasks;
}

function isNamedKey(aBrowserEvent)
{
    return KeyNameRegex.test(nameOfKey(aBrowserEvent));
}

/*
    Returns true if the key performs an action instead of producing text.
*/
function isActionKey(aBrowserEvent, aKeyboard)
{
    var actionMask = (CPControlKeyMask | CPAlternateKeyMask | CPCommandKeyMask) & ~aKeyboard.textModifierMask;

    return isNamedKey(aBrowserEvent) || (modifierFlags(aBrowserEvent, aKeyboard) & actionMask) !== 0;
}

_CPPlatformKeys = Object.freeze({ nameOfKey, modifierFlags, isModifierKey, isNamedKey, isActionKey });
