/*
 *  _CPNativeInputManager.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-26.
 *  Copyright David Richardson 2026.
 *  Based on original work by
 *  Daniel Boehringer on 27/12/2013.
 *  Copyright Daniel Boehringer 2013.
 *  Extensive code formatting and review by Andrew Hankinson
 *  Emmanuel Maillard on 27/02/2010.
 *  Copyright Emmanuel Maillard 2010.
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

@import "CPCompatibility.j"
@import "CPPlatformPasteboard.j"

@class CPTextView

@global CPApp
@global document

var _CPNativeInputField,
    _isComposing = NO; // Flag to track if an IME/dead key session is active.

var _CPCopyPlaceholder = '-';

/*
    CPTextView draws its own text, so the page contains no editable element to receive keyboard input for it. This class
    maintains a hidden editable element, which has the browser's focus while a text view is the first responder, and
    passes the characters typed into that element to the text view.

    The hidden element also receives the browser's clipboard events, which CPPlatformPasteboard handles.
*/
@implementation _CPNativeInputManager : CPObject

+ (void)cancelCurrentInputSessionIfNeeded
{
    if (!CPDOMAvailable)
        return;

    if (_CPNativeInputField) {
        _CPNativeInputField.innerHTML = '';
    }
    _isComposing = NO;
}

+ (void)initialize
{
    if (!CPDOMAvailable)
        return;

    _CPNativeInputField = document.createElement("div");
    _CPNativeInputField.contentEditable = YES;

    // Style the input field to be invisible but focusable
    _CPNativeInputField.style.position = "absolute";
    _CPNativeInputField.style.top = "-1000px";
    _CPNativeInputField.style.left = "-1000px";
    _CPNativeInputField.style.width = "1px";
    _CPNativeInputField.style.height = "1px";
    _CPNativeInputField.style.opacity = "0";
    _CPNativeInputField.style.overflow = "hidden";
    _CPNativeInputField.style.whiteSpace = "pre";
    _CPNativeInputField.style.zIndex = -1; // Put it behind everything

    document.body.appendChild(_CPNativeInputField);

    // Central function to handle inserting text into the CPTextView
    var handleInput = function(textToInsert)
    {
        if (!textToInsert)
            return;

        var currentFirstResponder = [[CPApp keyWindow] firstResponder];

        if (currentFirstResponder && [currentFirstResponder respondsToSelector:@selector(insertText:)])
            var event = [CPApp currentEvent];

            if (!event._isKeyEquivalent)
                setTimeout(function(){
                    [currentFirstResponder insertText:textToInsert]
                }, 20);

        // Clear the field immediately after grabbing its content.
        _CPNativeInputField.innerHTML = '';
    };

    // Intercept problematic keys before the browser acts.
    _CPNativeInputField.addEventListener('keydown', function(e) {

        if (e.key === 'Tab' || e.key === 'Enter' || (e.key === 'Backspace' && _CPNativeInputField.innerHTML === ''))
        {
            // Prevent browser default action:
            // - 'Tab': Prevents browser focus navigation, allowing Cappuccino key bindings (like option-tab or tab) to work.
            // - 'Enter': Prevents inserting <div><br></div>.
            // - 'Backspace' on empty: Prevents inserting junk characters on iPadOS.
            e.preventDefault();
        }
    });

    // This listener handles all other character input.
    _CPNativeInputField.addEventListener('input', function(e)
    {
        // If we are in a composition (e.g., IME), do nothing yet.
        if (_isComposing)
            return;

        // Safety net: ignore deletion events, as they are handled by keydown.
        if (e.inputType && e.inputType.startsWith('delete'))
        {
            _CPNativeInputField.innerHTML = '';
            return;
        }

        // Prefer e.data to capture the exact inserted character(s) from key entry.
        // This avoids harvesting structural markup or stale carriage returns
        // introduced by the browser's selection layout.
        var textToInsert = (e.data !== undefined && e.data !== null) ? e.data : e.target.textContent;

        handleInput(textToInsert);
    });

    // Fires when a composition session starts (e.g., user presses a dead key or starts an IME).
    _CPNativeInputField.addEventListener('compositionstart', function(e) {
        _isComposing = YES;
    });

    // Fires when the composition is finished.
    _CPNativeInputField.addEventListener('compositionend', function(e) {
        // The composition is over. `e.data` has the final string (e.g., "é").
        handleInput(e.data);
        _isComposing = NO;
    });

    [CPPlatformPasteboard _handleClipboardEventsOfElement:_CPNativeInputField];
}

+ (void)focusForTextView:(CPTextView)currentFirstResponder
{
    if (!CPDOMAvailable)
        return;

    if (_CPNativeInputField && document.activeElement !== _CPNativeInputField)
        _CPNativeInputField.focus();
}

/*
    Puts the selected text of aTextView in anElement, where the browser can
    copy it. If no text is selected, a placeholder is put there instead, so
    that the browser can paste.

    2026-12-22: Problem: selecting text could run a script. Cause: the text
    was given to the browser as HTML, so an image tag with an error handler,
    for example, became part of the page. The text can come from anyone, so it
    must stay text.
*/
+ (void)_putSelectionOfTextView:(CPTextView)aTextView inElement:(DOMElement)anElement
{
    var selectedRange = [aTextView selectedRange];

    if (selectedRange.length > 0)
        anElement.textContent = [[[aTextView textStorage] string] substringWithRange:selectedRange];
    else
        anElement.textContent = _CPCopyPlaceholder;
}

/*
    Clears the hidden element and moves the browser's insertion point into it, so that the element receives the browser's
    next paste event.
*/
+ (void)moveInsertionPointToElement
{
    if (!CPDOMAvailable || !_CPNativeInputField)
        return;

    [self cancelCurrentInputSessionIfNeeded];

    if (window.getSelection)
        window.getSelection().collapse(_CPNativeInputField, 0);
}

+ (void)focusForClipboardOfTextView:(CPTextView)textview
{
    if (!CPDOMAvailable)
        return;

    [self _putSelectionOfTextView:textview inElement:_CPNativeInputField];
    [self focusForTextView:textview];

    // Select the content of the hidden div so copy/cut works.
    if (window.getSelection && document.createRange) {
        var selection = window.getSelection();
        var range = document.createRange();
        range.selectNodeContents(_CPNativeInputField);
        selection.removeAllRanges();
        selection.addRange(range);
    }
}

@end
