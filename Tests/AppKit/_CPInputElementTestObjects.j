/*
 *  _CPInputElementTestObjects.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-30.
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

function _CPInputElementForTest(aTagName, aString, aRange)
{
    var value = "",
        element = {
            nodeName: aTagName,
            style: {},
            parentNode: null,
            selectionStart: 0,
            selectionEnd: 0,
            undoableChanges: 0,
            refusesCommands: NO,
            onbeforeinput: nil,
            oninput: nil,
            focus: function() {},
            blur: function() {},
            setSelectionRange: function(aStart, anEnd)
            {
                element.selectionStart = aStart;
                element.selectionEnd = anEnd;
            }
        },
        permittedString = function(aValue)
        {
            return aTagName === "TEXTAREA" ? aValue.replace(/\r\n?/g, "\n") : aValue.replace(/[\r\n]/g, "");
        },
        dispatch = function(aHandler, anInputType, someData)
        {
            var event = {
                    inputType: anInputType,
                    data: someData,
                    isComposing: NO,
                    isDefaultPrevented: NO,
                    preventDefault: function() { event.isDefaultPrevented = YES; }
                };

            if (aHandler)
                aHandler(event);

            return !event.isDefaultPrevented;
        };

    Object.defineProperty(element, "value", {
        get: function() { return value; },
        set: function(aValue)
        {
            value = permittedString(aValue);
            element.setSelectionRange(value.length, value.length);
            element.undoableChanges = 0;
        }
    });

    element.ownerDocument = {
        activeElement: element,
        execCommand: function(aCommand, showsUserInterface, aValue)
        {
            var isDeletion = aCommand === "delete",
                inputType = isDeletion ? "deleteContentBackward" : "insertText",
                string = isDeletion ? "" : permittedString(aValue),
                start = element.selectionStart,
                end = element.selectionEnd;

            if (element.refusesCommands || !dispatch(element.onbeforeinput, inputType, string))
                return NO;

            if (isDeletion && start === end)
                start = MAX(start - 1, 0);

            value = value.substring(0, start) + string + value.substring(end);
            element.setSelectionRange(start + string.length, start + string.length);
            element.undoableChanges++;
            dispatch(element.oninput, inputType, string);

            return YES;
        }
    };

    element.value = aString;
    element.setSelectionRange(aRange.location, CPMaxRange(aRange));

    return element;
}

@implementation _CPTokenFieldTestField : CPTokenField
{
    JSObject    _testInputElement;
}

- (DOMElement)_inputElement
{
    return _testInputElement;
}

/*
    Omits the completion menu. The tests of cut: and paste: set CPDOMAvailable to
    YES without a document. In this state, the creation of any view throws an
    exception.
*/
- (void)_delayedShowCompletions
{
}

@end
