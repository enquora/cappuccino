/*
 *  _CPKeyboard.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-28.
 *  Copyright David Richardson 2026.
 *  Based on original work by
 *  Nicholas Small.
 *  Copyright 2010, 280 North, Inc.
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

@import "CPCompatibility.j"
@import "CPEvent_Constants.j"
@import "CPText.j"

/*
    Defines platform-specific keyboard behavior as data: one keyboard table per
    operating system.

    Keyboard (plain object)
        modifierMasks                   KeyboardEvent.key name of each modifier
                                        key -> modifier mask; 0 for a modifier
                                        key that sets no modifier.
        textModifierMask                Modifiers that permit text input.
        controlClickIsSecondaryClick    YES if a Control-click is a secondary
                                        click.
        modifierLabels                  Menu labels of the modifiers, in display
                                        order.
        keyBindings                     Key string -> selector or array of
                                        selectors, in CPKeyBinding notation:
                                        @ Command, ^ Control, ~ Option, $ Shift.

    On Windows and Linux, the physical Control key maps to the Command modifier.
    Key equivalents therefore use identical modifier masks on all operating
    systems.
*/

/*
    Key bindings common to all operating systems.

    Copy, Cut, and Paste also work in applications without an Edit menu. The input
    manager converts the browser's copy and cut events into actions. It delivers
    Command-V as a key press. Only Command-V therefore requires a key binding.
*/
function _CPKeyboardCommonKeyBindings()
{
    var keyBindings = {
        @"@.": @"cancelOperation:",
        @"@a": @"selectAll:",
        @"@v": @"paste:"
    };

    keyBindings[CPNewlineCharacter] = @"insertNewline:";
    keyBindings[CPCarriageReturnCharacter] = @"insertNewline:";
    keyBindings[CPEnterCharacter] = @"insertNewline:";
    keyBindings[@"~" + CPNewlineCharacter] = @"insertNewlineIgnoringFieldEditor:";
    keyBindings[@"~" + CPCarriageReturnCharacter] = @"insertNewlineIgnoringFieldEditor:";
    keyBindings[@"~" + CPEnterCharacter] = @"insertNewlineIgnoringFieldEditor:";

    /* Shift does not alter the behavior of these keys. */
    keyBindings[@"$" + CPNewlineCharacter] = @"insertNewline:";
    keyBindings[@"$" + CPCarriageReturnCharacter] = @"insertNewline:";
    keyBindings[@"$" + CPEnterCharacter] = @"insertNewline:";
    keyBindings[@"$" + CPBackspaceCharacter] = @"deleteBackward:";
    keyBindings[@"$" + CPDeleteCharacter] = @"deleteBackward:";

    keyBindings[CPBackspaceCharacter] = @"deleteBackward:";
    keyBindings[@"~" + CPBackspaceCharacter] = @"deleteWordBackward:";
    keyBindings[CPDeleteCharacter] = @"deleteBackward:";
    keyBindings[@"@" + CPDeleteCharacter] = @"deleteToBeginningOfLine:";
    keyBindings[@"~" + CPDeleteCharacter] = @"deleteWordBackward:";

    keyBindings[CPDeleteFunctionKey] = @"deleteForward:";
    keyBindings[@"~" + CPDeleteFunctionKey] = @"deleteWordForward:";

    keyBindings[CPTabCharacter] = @"insertTab:";
    keyBindings[@"~" + CPTabCharacter] = @"insertTabIgnoringFieldEditor:";
    keyBindings[@"$" + CPTabCharacter] = @"insertBacktab:";
    keyBindings[CPBackTabCharacter] = @"insertBacktab:";

    keyBindings[CPEscapeFunctionKey] = @"cancelOperation:";
    keyBindings[@"~" + CPEscapeFunctionKey] = @"complete:";

    keyBindings[CPLeftArrowFunctionKey] = @"moveLeft:";
    keyBindings[@"~" + CPLeftArrowFunctionKey] = @"moveWordLeft:";
    keyBindings[@"@" + CPLeftArrowFunctionKey] = @"moveToLeftEndOfLine:";
    keyBindings[@"$" + CPLeftArrowFunctionKey] = @"moveLeftAndModifySelection:";
    keyBindings[@"$~" + CPLeftArrowFunctionKey] = @"moveWordLeftAndModifySelection:";
    keyBindings[@"$@" + CPLeftArrowFunctionKey] = @"moveToLeftEndOfLineAndModifySelection:";

    keyBindings[CPRightArrowFunctionKey] = @"moveRight:";
    keyBindings[@"~" + CPRightArrowFunctionKey] = @"moveWordRight:";
    keyBindings[@"@" + CPRightArrowFunctionKey] = @"moveToRightEndOfLine:";
    keyBindings[@"$" + CPRightArrowFunctionKey] = @"moveRightAndModifySelection:";
    keyBindings[@"$~" + CPRightArrowFunctionKey] = @"moveWordRightAndModifySelection:";
    keyBindings[@"$@" + CPRightArrowFunctionKey] = @"moveToRightEndOfLineAndModifySelection:";

    keyBindings[CPUpArrowFunctionKey] = @"moveUp:";
    keyBindings[@"~" + CPUpArrowFunctionKey] = [@"moveBackward:", @"moveToBeginningOfParagraph:"];
    keyBindings[@"@" + CPUpArrowFunctionKey] = @"moveToBeginningOfDocument:";
    keyBindings[@"$" + CPUpArrowFunctionKey] = @"moveUpAndModifySelection:";
    keyBindings[@"$~" + CPUpArrowFunctionKey] = @"moveParagraphBackwardAndModifySelection:";
    keyBindings[@"$@" + CPUpArrowFunctionKey] = @"moveToBeginningOfDocumentAndModifySelection:";

    keyBindings[CPDownArrowFunctionKey] = @"moveDown:";
    keyBindings[@"~" + CPDownArrowFunctionKey] = [@"moveForward:", @"moveToEndOfParagraph:"];
    keyBindings[@"@" + CPDownArrowFunctionKey] = @"moveToEndOfDocument:";
    keyBindings[@"$" + CPDownArrowFunctionKey] = @"moveDownAndModifySelection:";
    keyBindings[@"$~" + CPDownArrowFunctionKey] = @"moveParagraphForwardAndModifySelection:";
    keyBindings[@"$@" + CPDownArrowFunctionKey] = @"moveToEndOfDocumentAndModifySelection:";

    keyBindings[CPHomeFunctionKey] = @"scrollToBeginningOfDocument:";
    keyBindings[@"$" + CPHomeFunctionKey] = @"moveToBeginningOfDocumentAndModifySelection:";
    keyBindings[CPEndFunctionKey] = @"scrollToEndOfDocument:";
    keyBindings[@"$" + CPEndFunctionKey] = @"moveToEndOfDocumentAndModifySelection:";

    keyBindings[CPPageUpFunctionKey] = @"scrollPageUp:";
    keyBindings[@"~" + CPPageUpFunctionKey] = @"pageUp:";
    keyBindings[@"$" + CPPageUpFunctionKey] = @"pageUpAndModifySelection:";
    keyBindings[CPPageDownFunctionKey] = @"scrollPageDown:";
    keyBindings[@"~" + CPPageDownFunctionKey] = @"pageDown:";
    keyBindings[@"$" + CPPageDownFunctionKey] = @"pageDownAndModifySelection:";

    return keyBindings;
}

/*
    macOS key bindings: common, Control, and function-key bindings.
*/
function _CPKeyboardMacKeyBindings()
{
    var keyBindings = Object.assign(_CPKeyboardCommonKeyBindings(), {
        @"^a": @"moveToBeginningOfParagraph:",
        @"^$a": @"moveToBeginningOfParagraphAndModifySelection:",
        @"^b": @"moveBackward:",
        @"^$b": @"moveBackwardAndModifySelection:",
        @"^~b": @"moveWordBackward:",
        @"^~$b": @"moveWordBackwardAndModifySelection:",
        @"^d": @"deleteForward:",
        @"^e": @"moveToEndOfParagraph:",
        @"^$e": @"moveToEndOfParagraphAndModifySelection:",
        @"^f": @"moveForward:",
        @"^$f": @"moveForwardAndModifySelection:",
        @"^~f": @"moveWordForward:",
        @"^~$f": @"moveWordForwardAndModifySelection:",
        @"^h": @"deleteBackward:",
        @"^k": @"deleteToEndOfParagraph:",
        @"^l": @"centerSelectionInVisibleArea:",
        @"^n": @"moveDown:",
        @"^$n": @"moveDownAndModifySelection:",
        @"^o": [@"insertNewlineIgnoringFieldEditor:", @"moveBackward:"],
        @"^p": @"moveUp:",
        @"^$p": @"moveUpAndModifySelection:",
        @"^t": @"transpose:",
        @"^v": @"pageDown:",
        @"^$v": @"pageDownAndModifySelection:",
        @"^y": @"yank:"
    });

    keyBindings[@"^" + CPNewlineCharacter] = @"insertLineBreak:";
    keyBindings[@"^" + CPCarriageReturnCharacter] = @"insertLineBreak:";
    keyBindings[@"^" + CPEnterCharacter] = @"insertLineBreak:";

    keyBindings[@"^" + CPDeleteCharacter] = @"deleteBackwardByDecomposingPreviousCharacter:";
    keyBindings[@"^~" + CPDeleteCharacter] = @"deleteWordBackward:";

    keyBindings[@"^" + CPTabCharacter] = @"selectNextKeyView:";
    keyBindings[@"^" + CPBackTabCharacter] = @"selectPreviousKeyView:";

    keyBindings[@"^" + CPLeftArrowFunctionKey] = @"moveToLeftEndOfLine:";
    keyBindings[@"$^" + CPLeftArrowFunctionKey] = @"moveToLeftEndOfLineAndModifySelection:";
    keyBindings[@"@^" + CPLeftArrowFunctionKey] = @"makeBaseWritingDirectionRightToLeft:";
    keyBindings[@"@^~" + CPLeftArrowFunctionKey] = @"makeTextWritingDirectionRightToLeft:";

    keyBindings[@"^" + CPRightArrowFunctionKey] = @"moveToRightEndOfLine:";
    keyBindings[@"$^" + CPRightArrowFunctionKey] = @"moveToRightEndOfLineAndModifySelection:";
    keyBindings[@"@^" + CPRightArrowFunctionKey] = @"makeBaseWritingDirectionLeftToRight:";
    keyBindings[@"@^~" + CPRightArrowFunctionKey] = @"makeTextWritingDirectionLeftToRight:";

    keyBindings[@"^" + CPUpArrowFunctionKey] = @"scrollPageUp:";

    keyBindings[@"^" + CPDownArrowFunctionKey] = @"scrollPageDown:";
    keyBindings[@"@^" + CPDownArrowFunctionKey] = @"makeBaseWritingDirectionNatural:";
    keyBindings[@"@^~" + CPDownArrowFunctionKey] = @"makeTextWritingDirectionNatural:";

    keyBindings[CPF5FunctionKey] = @"complete:";
    keyBindings[CPClearLineFunctionKey] = @"delete:";

    /*
        The remaining function keys send noop:, alone and with Option. On Windows
        and Linux, these keys are left to the browser. F5, for example, reloads the
        page.
    */
    for (var code = CPF1FunctionKey.charCodeAt(0); code <= CPModeSwitchFunctionKey.charCodeAt(0); code++)
    {
        var key = String.fromCharCode(code);

        keyBindings[key] = keyBindings[key] || @"noop:";
        keyBindings[@"~" + key] = keyBindings[@"~" + key] || @"noop:";
    }

    return keyBindings;
}

function _CPKeyboardForMac()
{
    return {
        modifierMasks: {
            "Shift": CPShiftKeyMask,
            "Control": CPControlKeyMask,
            "Alt": CPAlternateKeyMask,
            "Meta": CPCommandKeyMask,
            "CapsLock": CPAlphaShiftKeyMask
        },
        textModifierMask: CPShiftKeyMask | CPAlternateKeyMask,
        controlClickIsSecondaryClick: YES,
        modifierLabels: [
            { modifierMask: CPControlKeyMask, label: @"\u2303" },
            { modifierMask: CPAlternateKeyMask, label: @"\u2325" },
            { modifierMask: CPShiftKeyMask, label: @"\u21E7" },
            { modifierMask: CPCommandKeyMask, label: @"\u2318" }
        ],
        keyBindings: _CPKeyboardMacKeyBindings()
    };
}

/*
    Returns the keyboard table for Windows or Linux. The two differ only in
    aMetaKeyLabel, the menu label of the key that browsers report as "Meta".

    AltGraph sets no modifier. It selects another character of a key, such as "€".
    The browser reports this character directly.
*/
function _CPKeyboardForWindowsOrLinux(aMetaKeyLabel)
{
    return {
        modifierMasks: {
            "Shift": CPShiftKeyMask,
            "Control": CPCommandKeyMask,
            "Alt": CPAlternateKeyMask,
            "AltGraph": 0,
            "Meta": CPControlKeyMask,
            "CapsLock": CPAlphaShiftKeyMask
        },
        textModifierMask: CPShiftKeyMask,
        controlClickIsSecondaryClick: NO,
        modifierLabels: [
            { modifierMask: CPCommandKeyMask, label: @"Ctrl-" },
            { modifierMask: CPControlKeyMask, label: aMetaKeyLabel },
            { modifierMask: CPAlternateKeyMask, label: @"Alt-" },
            { modifierMask: CPShiftKeyMask, label: @"Shift-" }
        ],
        keyBindings: _CPKeyboardCommonKeyBindings()
    };
}

var Keyboards = {};

/*
    Returns the keyboard table for anOperatingSystem, an operating system
    constant from CPCompatibility.j. Tables are created lazily and cached.
*/
function _CPKeyboardForOperatingSystem(anOperatingSystem)
{
    if (!Keyboards[anOperatingSystem])
    {
        if (anOperatingSystem === CPMacOperatingSystem)
            Keyboards[anOperatingSystem] = _CPKeyboardForMac();
        else if (anOperatingSystem === CPWindowsOperatingSystem)
            Keyboards[anOperatingSystem] = _CPKeyboardForWindowsOrLinux(@"Win-");
        else
            Keyboards[anOperatingSystem] = _CPKeyboardForWindowsOrLinux(@"Super-");
    }

    return Keyboards[anOperatingSystem];
}

/*
    Returns the keyboard table for the host operating system of the browser.
*/
function _CPCurrentKeyboard()
{
    return _CPKeyboardForOperatingSystem(_CPBrowserOperatingSystem());
}
