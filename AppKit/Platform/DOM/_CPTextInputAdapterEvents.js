/*
 *  _CPTextInputAdapterEvents.js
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

/*
    Pure functions that translate browser events into events of the input
    manager's statechart.

    Attached window (plain object)
        window                  CPPlatformWindow that represents browserWindow;
                                identifies the origin of an event.
        browserWindow           Window object of the browser.
        keyboard                Keyboard table defined in _CPKeyboard.j.
        hiddenElement           Invisible element that receives text input
                                events; see _CPTextInputElement.js.
        composition             Location and length of the composition in
                                progress in the text of the hidden element, or
                                null.
        reportedSelection       Selection of the hidden element that was last set
                                or reported.

    A translation is a function(browser event, attached window) that returns an
    array of events. The array is empty if the browser event has no meaning for
    text input.
*/

var { nameOfKey, modifierFlags, isModifierKey, isActionKey } = _CPPlatformKeys,

    /*
        KeyboardEvent.keyCode of a key that the browser uses to compose a
        character.
    */
    InputMethodKeyCode = 229,

    FunctionKeyRegex = /^F[0-9]+$/,

    /*
        InputEvent.inputType -> selector
    */
    Selectors = {
        insertParagraph: "insertNewline:",
        insertLineBreak: "insertLineBreak:",
        deleteContentBackward: "deleteBackward:",
        deleteContentForward: "deleteForward:",
        deleteWordBackward: "deleteWordBackward:",
        deleteWordForward: "deleteWordForward:",
        deleteSoftLineBackward: "deleteToBeginningOfLine:",
        deleteSoftLineForward: "deleteToEndOfLine:",
        deleteHardLineBackward: "deleteToBeginningOfParagraph:",
        deleteHardLineForward: "deleteToEndOfParagraph:",
        deleteContent: "delete:",
        insertTranspose: "transpose:",
        insertFromYank: "yank:",
        historyUndo: "undo:",
        historyRedo: "redo:"
    },

    /*
        Values of InputEvent.inputType ignored in beforeinput and input,
        respectively, because a later event reports the same change.
    */
    AnnouncementsReportedLater = ["insertCompositionText", "insertFromComposition", "deleteCompositionText"],
    ChangesReportedLater = ["insertFromComposition", "deleteCompositionText", "deleteByComposition"],

    TextTypes = ["text/plain", "text/rtf", "text/html"];

/*
    Returns a translation that produces one event, which consists of its name and
    window.
*/
function eventNamed(aName)
{
    return function(aBrowserEvent, anAttachedWindow)
    {
        return [{ name: aName, window: anAttachedWindow.window }];
    };
}

/*
    Returns a translation that produces one event, which also contains the browser
    event. The statechart permits or prevents the default action of the latter.
*/
function cancelableEventNamed(aName)
{
    return function(aBrowserEvent, anAttachedWindow)
    {
        return [cancelableEvent(aName, aBrowserEvent, anAttachedWindow, {})];
    };
}

function cancelableEvent(aName, aBrowserEvent, anAttachedWindow, someProperties)
{
    return Object.assign({ name: aName, browserEvent: aBrowserEvent, window: anAttachedWindow.window }, someProperties);
}

function onlyIf(aPredicate, aTranslation)
{
    return function(aBrowserEvent, anAttachedWindow)
    {
        return aPredicate(aBrowserEvent, anAttachedWindow) ? aTranslation(aBrowserEvent, anAttachedWindow) : [];
    };
}

// MARK: - Keys

function hasCommandOrControl(aBrowserEvent, aKeyboard)
{
    return (modifierFlags(aBrowserEvent, aKeyboard) & (CPCommandKeyMask | CPControlKeyMask)) !== 0;
}

/*
    Returns true if one of the letters is pressed with Command alone, regardless
    of Caps Lock.
*/
function isCommandWithLetter(aBrowserEvent, aKeyboard, letters)
{
    return (modifierFlags(aBrowserEvent, aKeyboard) & ~CPAlphaShiftKeyMask) === CPCommandKeyMask &&
           letters.indexOf(nameOfKey(aBrowserEvent).toLowerCase()) !== -1;
}

function kindOfKey(aBrowserEvent, aKeyboard)
{
    var name = nameOfKey(aBrowserEvent);

    if (isCommandWithLetter(aBrowserEvent, aKeyboard, ["c", "x"]))
        return "copyOrCut";

    if (hasCommandOrControl(aBrowserEvent, aKeyboard) || FunctionKeyRegex.test(name))
        return "shortcut";

    return name && !isActionKey(aBrowserEvent, aKeyboard) ? "text" : "other";
}

function isTakenByInputMethod(aBrowserEvent, aKeyboard)
{
    var name = nameOfKey(aBrowserEvent);

    return aBrowserEvent.keyCode === InputMethodKeyCode ||
           name === "Process" ||
           (name === "Dead" && !hasCommandOrControl(aBrowserEvent, aKeyboard));
}

function keyDown(aBrowserEvent, anAttachedWindow)
{
    var keyboard = anAttachedWindow.keyboard,
        code = aBrowserEvent.code;

    if (isModifierKey(aBrowserEvent, keyboard))
        return [cancelableEvent("ModifierChanged", aBrowserEvent, anAttachedWindow, {})];

    var isTaken = isTakenByInputMethod(aBrowserEvent, keyboard);

    if (!isTaken && isCommandWithLetter(aBrowserEvent, keyboard, ["v"]))
        return [cancelableEvent("PasteKey", aBrowserEvent, anAttachedWindow, { code })];

    return [
        cancelableEvent(isTaken ? "KeyTaken" : "KeyPress", aBrowserEvent, anAttachedWindow, {
            code,
            kind: kindOfKey(aBrowserEvent, keyboard)
        })
    ];
}

function keyUp(aBrowserEvent, anAttachedWindow)
{
    if (isModifierKey(aBrowserEvent, anAttachedWindow.keyboard))
        return [cancelableEvent("ModifierChanged", aBrowserEvent, anAttachedWindow, {})];

    return [cancelableEvent("KeyRelease", aBrowserEvent, anAttachedWindow, { code: aBrowserEvent.code })];
}

// MARK: - Text

/*
    Returns the range that the browser is about to replace, or null if it is the
    selection set by RestoreElement, which is also that of the CPView.
*/
function replacedRange(aBrowserEvent, anAttachedWindow)
{
    var hiddenElement = anAttachedWindow.hiddenElement,
        targetRanges = aBrowserEvent.getTargetRanges(),
        range = targetRanges.length ? hiddenElement.rangeInText(targetRanges[0]) : null;

    return range && !CPEqualRanges(range, hiddenElement.restoredSelection()) ? range : null;
}

/*
    Returns the text of aBrowserEvent, or an empty string if it carries none.
    Replacement text (e.g., a corrected word) can arrive as a DataTransfer.
*/
function textOfInput(aBrowserEvent)
{
    if (aBrowserEvent.data)
        return aBrowserEvent.data;

    return aBrowserEvent.dataTransfer ? aBrowserEvent.dataTransfer.getData("text/plain") : "";
}

function beforeInput(aBrowserEvent, anAttachedWindow)
{
    var type = aBrowserEvent.inputType,
        selector = Selectors[type],
        text = type === "insertText" || type === "insertReplacementText" ? textOfInput(aBrowserEvent) : "";

    if (AnnouncementsReportedLater.indexOf(type) !== -1)
        return [];

    if (text)
        return [
            cancelableEvent("Text", aBrowserEvent, anAttachedWindow, {
                text,
                range: replacedRange(aBrowserEvent, anAttachedWindow)
            })
        ];

    if (selector)
        return [cancelableEvent("Command", aBrowserEvent, anAttachedWindow, { selector })];

    if (type === "deleteByComposition")
        return [
            cancelableEvent("Recompose", aBrowserEvent, anAttachedWindow, {
                range: replacedRange(aBrowserEvent, anAttachedWindow)
            })
        ];

    return [cancelableEvent("Unknown", aBrowserEvent, anAttachedWindow, { type })];
}

// MARK: - Compositions and selection

/*
    Returns the selection of the hidden element, or the one last set or reported
    if the document's selection is outside the element.
*/
function currentSelection(anAttachedWindow)
{
    return anAttachedWindow.hiddenElement.selectedRange() || anAttachedWindow.reportedSelection;
}

/*
    Returns aRange relative to a composition at aLocation that contains aLength
    characters. A part of the range outside the composition is omitted.
*/
function rangeInComposition(aRange, aLocation, aLength)
{
    var start = Math.min(Math.max(aRange.location - aLocation, 0), aLength),
        end = Math.min(Math.max(CPMaxRange(aRange) - aLocation, 0), aLength);

    return CPMakeRange(start, end - start);
}

function locationOfComposition(anAttachedWindow)
{
    return anAttachedWindow.composition ? anAttachedWindow.composition.location : 0;
}

/*
    A composition normally replaces the selection set by RestoreElement. It can
    also replace text that the browser has selected: if an accent is chosen from a
    popup, Firefox selects the letter before the insertion point and composes the
    accent in its place. Recompose reports the range of this text.
*/
function compositionStart(aBrowserEvent, anAttachedWindow)
{
    var events = eventNamed("CompositionStart")(aBrowserEvent, anAttachedWindow),
        selection = currentSelection(anAttachedWindow);

    if (anAttachedWindow.composition || CPEqualRanges(selection, anAttachedWindow.hiddenElement.restoredSelection()))
        return events;

    return [cancelableEvent("Recompose", null, anAttachedWindow, { range: selection })].concat(events);
}

function compositionEnd(aBrowserEvent, anAttachedWindow)
{
    return [{ name: "CompositionEnd", window: anAttachedWindow.window, text: aBrowserEvent.data || "" }];
}

function input(aBrowserEvent, anAttachedWindow)
{
    var type = aBrowserEvent.inputType;

    if (ChangesReportedLater.indexOf(type) !== -1)
        return [];

    if (type !== "insertCompositionText")
        return [{ name: "ElementChanged", window: anAttachedWindow.window }];

    var text = aBrowserEvent.data || "",
        location = locationOfComposition(anAttachedWindow);

    return [
        {
            name: "CompositionText",
            window: anAttachedWindow.window,
            text,
            selection: rangeInComposition(currentSelection(anAttachedWindow), location, text.length)
        }
    ];
}

function selectionChange(aBrowserEvent, anAttachedWindow)
{
    var composition = anAttachedWindow.composition,
        selection = currentSelection(anAttachedWindow);

    if (CPEqualRanges(selection, anAttachedWindow.reportedSelection))
        return [];

    return [
        {
            name: "CompositionSelection",
            window: anAttachedWindow.window,
            selection: composition ?
                           rangeInComposition(selection, composition.location, composition.length) : selection
        }
    ];
}

function changedProperties(aBrowserEvent, anAttachedWindow)
{
    var selection;

    switch (aBrowserEvent.type)
    {
        case "compositionstart":
            selection = currentSelection(anAttachedWindow);

            return { composition: CPMakeRange(selection.location, 0), reportedSelection: selection };

        case "input":
            if (aBrowserEvent.inputType !== "insertCompositionText")
                return {};

            return {
                composition: CPMakeRange(locationOfComposition(anAttachedWindow), (aBrowserEvent.data || "").length),
                reportedSelection: currentSelection(anAttachedWindow)
            };

        case "compositionend":
            return { composition: null };

        case "selectionchange":
            return { reportedSelection: currentSelection(anAttachedWindow) };

        default:
            return {};
    }
}

// MARK: - Clipboard

/*
    Combines values, an array of [MIME type, text or file], into the contents of
    the clipboard: the first text of each type, and all files.
*/
function contentsOfClipboardValues(values)
{
    var contents = { strings: {}, files: [] };

    values.forEach(function([type, value])
    {
        if (TextTypes.indexOf(type) === -1)
            contents.files.push(value);
        else if (value && !contents.strings[type])
            contents.strings[type] = value;
    });

    return contents;
}

function paste(aBrowserEvent, anAttachedWindow)
{
    var clipboardData = aBrowserEvent.clipboardData,
        values = TextTypes.map(function(aType) { return [aType, clipboardData.getData(aType)]; }),
        contents = contentsOfClipboardValues(values);

    contents.files = Array.from(clipboardData.files);

    return [cancelableEvent("Paste", aBrowserEvent, anAttachedWindow, { contents })];
}

function textValue(aBlob, aType)
{
    return aBlob.text().then(function(aString) { return [aType, aString]; });
}

/*
    Returns [MIME type, file]. The file name is generated, because the clipboard
    supplies none.
*/
function imageValue(aBlob, aType)
{
    var extension = aType.replace(/^image\/(\w+).*$/, "$1");

    return [aType, new File([aBlob], "image." + extension, { type: aType })];
}

/*
    Returns a promise of the contents of the clipboard for items, an array of
    ClipboardItem.
*/
function contentsOfClipboardItems(items)
{
    var values = [];

    items.forEach(function(anItem)
    {
        anItem.types.forEach(function(aType)
        {
            var valueOfBlob = TextTypes.indexOf(aType) !== -1 ? textValue :
                              aType.indexOf("image/") === 0 ? imageValue : null;

            if (valueOfBlob)
                values.push(anItem.getType(aType).then(function(aBlob) { return valueOfBlob(aBlob, aType); }));
        });
    });

    return Promise.all(values).then(contentsOfClipboardValues);
}

// MARK: - Windows

function isPageHidden(aBrowserEvent, anAttachedWindow)
{
    return anAttachedWindow.browserWindow.document.visibilityState === "hidden";
}

/*
    Returns true if the hidden element has lost the focus and no other element
    receives it. An <iframe> that receives the focus is the active element of the
    document, but is not named by the event.
*/
function isFocusLost(aBrowserEvent, anAttachedWindow)
{
    var document = anAttachedWindow.browserWindow.document,
        activeElement = document.activeElement;

    return !aBrowserEvent.relatedTarget &&
           document.hasFocus() &&
           (!activeElement || activeElement === document.body);
}

function isButtonPressed(aBrowserEvent)
{
    return aBrowserEvent.buttons !== 0;
}

function isTouchWithOneFinger(aBrowserEvent)
{
    return aBrowserEvent.touches.length === 1;
}

function isLastFingerLifted(aBrowserEvent)
{
    return aBrowserEvent.touches.length === 0;
}

// MARK: - Translations

/*
    Browser event type -> translation, for each object that dispatches the
    events.
*/
var WindowTranslations = {
        focus: eventNamed("KeyboardRegained"),
        blur: eventNamed("KeyboardLost"),
        pagehide: eventNamed("KeyboardLost")
    },

    DocumentTranslations = {
        keydown: keyDown,
        keyup: keyUp,
        copy: cancelableEventNamed("Copy"),
        cut: cancelableEventNamed("Cut"),
        paste: paste,
        selectionchange: selectionChange,
        visibilitychange: onlyIf(isPageHidden, eventNamed("KeyboardLost")),
        mousedown: cancelableEventNamed("PointerPress"),
        mousemove: onlyIf(isButtonPressed, cancelableEventNamed("PointerDrag")),
        mouseup: cancelableEventNamed("PointerRelease"),
        touchstart: onlyIf(isTouchWithOneFinger, cancelableEventNamed("PointerPress")),
        touchmove: onlyIf(isTouchWithOneFinger, cancelableEventNamed("PointerDrag")),
        touchend: onlyIf(isLastFingerLifted, cancelableEventNamed("PointerRelease")),
        touchcancel: cancelableEventNamed("PointerRelease")
    },

    ElementTranslations = {
        beforeinput: beforeInput,
        input: input,
        compositionstart: compositionStart,
        compositionend: compositionEnd,
        blur: onlyIf(isFocusLost, eventNamed("ElementLostFocus"))
    };

_CPTextInputAdapterEvents = Object.freeze({
    WindowTranslations,
    DocumentTranslations,
    ElementTranslations,
    changedProperties,
    contentsOfClipboardValues,
    contentsOfClipboardItems
});
