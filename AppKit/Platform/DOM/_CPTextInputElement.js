/*
 *  _CPTextInputElement.js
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
 Browsers dispatch text input events (beforeinput, input, and composition
 events) only to an editable DOM element that has the focus. The DOM elements
 of a CPView that adopts the CPTextInputClient protocol are not editable. Each
 browser window of the application therefore contains a hidden element: an
 invisible, editable DOM element that receives the browser input events while
 such a CPView is first responder.

 The protocol is intended for views that draw and edit their own text.
 Examples are CPTextView, and custom views of an application, such as a source
 code editor, a terminal, or an equation editor. A CPControl does not usually
 adopt it: CPTextField, for example, leaves editing to the field editor.
 */

/*
    Value of Node.TEXT_NODE.
*/
var TextNodeType = 3,

    /*
        The browser reports the text that it is about to replace (see
        getTargetRanges()) for a contenteditable element, but not for an <input>
        or a <textarea>.
    */
    Attributes = {
        contenteditable: "true",
        tabindex: "-1",
        autocorrect: "off",
        autocapitalize: "off",
        spellcheck: "false",
        writingsuggestions: "false"
    },

    ContainerStyle = {
        position: "fixed",
        zIndex: "-1",
        opacity: "0",
        pointerEvents: "none"
    },

    ElementStyle = {
        position: "absolute",
        right: "0px",
        bottom: "0px",
        minHeight: "100%",
        whiteSpace: "pre",
        textAlign: "right",
        direction: "ltr",
        unicodeBidi: "bidi-override",   // Hebrew and Arabic text also ends on the right.
        webkitUserSelect: "text",
        userSelect: "text"
    };

function commonPrefixLength(aString, anotherString)
{
    var maximum = Math.min(aString.length, anotherString.length),
        length = 0;

    while (length < maximum && aString[length] === anotherString[length])
        length++;

    return length;
}

/*
    aMaximum excludes the common prefix, which the suffix could otherwise overlap
    (e.g., if "aa" is changed to "aaa").
*/
function commonSuffixLength(aString, anotherString, aMaximum)
{
    var end = aString.length - 1,
        otherEnd = anotherString.length - 1,
        length = 0;

    while (length < aMaximum && aString[end - length] === anotherString[otherEnd - length])
        length++;

    return length;
}

/*
    Sets the text of aTextNode to aString by replacing only the part that differs.
    The cost of a typed character is therefore one insertion, regardless of the
    length of the text.
*/
function changeText(aTextNode, aString)
{
    var data = aTextNode.data;

    if (data === aString)
        return;

    var start = commonPrefixLength(data, aString),
        suffixLength = commonSuffixLength(data, aString, Math.min(data.length, aString.length) - start);

    aTextNode.replaceData(start, data.length - suffixLength - start,
                          aString.substring(start, aString.length - suffixLength));
}

/*
    Creates a hidden element and adds it to aDocument.

    Hidden element (frozen object)
        element                 The editable DOM element.
        restore                 function(string, range); sets the text and the
                                selection.
        restoredSelection       function() -> range last set by restore.
        selectedRange           function() -> selected range, or null if the
                                selection is outside the element.
        rangeInText             function(DOM range) -> range in the text of the
                                element, or null if the DOM range is outside it.
        position                function(rect); places the end of the text at the
                                lower right corner of rect, in the coordinate
                                system of the browser window.
        remove                  function(); removes the element from the
                                document.
*/
_CPTextInputElementMake = function(aDocument)
{
    var container = aDocument.createElement("div"),
        element = aDocument.createElement("div"),
        restoredSelection = CPMakeRange(0, 0);

    Object.assign(container.style, ContainerStyle);
    Object.assign(element.style, ElementStyle);
    Object.keys(Attributes).forEach(function(aName) { element.setAttribute(aName, Attributes[aName]); });

    /*
        Keeps the element in the page. CPPlatform removes every element without this
        class when the first window is ordered in.
    */
    container.className = "cpdontremove";

    element.appendChild(aDocument.createTextNode(""));
    container.appendChild(element);
    aDocument.body.appendChild(container);

    function hasSingleTextNode()
    {
        return element.childNodes.length === 1 && element.firstChild.nodeType === TextNodeType;
    }

    /*
        Returns the offset in the text of the element that corresponds to
        anOffset in aNode, which is the element or one of its descendants.
    */
    function offsetInText(aNode, anOffset)
    {
        if (aNode === element.firstChild && aNode.nodeType === TextNodeType)
            return anOffset;

        var range = aDocument.createRange();

        range.setStart(element, 0);
        range.setEnd(aNode, anOffset);

        return range.toString().length;
    }

    function rangeInText(aRange)
    {
        if (!element.contains(aRange.startContainer) || !element.contains(aRange.endContainer))
            return null;

        var start = offsetInText(aRange.startContainer, aRange.startOffset);

        return CPMakeRange(start, offsetInText(aRange.endContainer, aRange.endOffset) - start);
    }

    function selectedRange()
    {
        var selection = aDocument.getSelection();

        return selection && selection.rangeCount > 0 ? rangeInText(selection.getRangeAt(0)) : null;
    }

    function restore(aString, aRange)
    {
        /* The browser can divide, replace, or remove the text node during a composition. */
        var isDamaged = !hasSingleTextNode();

        if (isDamaged)
            element.replaceChildren(aDocument.createTextNode(""));

        var textNode = element.firstChild;

        changeText(textNode, aString);
        restoredSelection = CPMakeRangeCopy(aRange);

        var currentRange = isDamaged ? null : selectedRange();

        if (!currentRange || !CPEqualRanges(currentRange, aRange))
            aDocument.getSelection().setBaseAndExtent(textNode, aRange.location, textNode, CPMaxRange(aRange));
    }

    /*
     Synchronizes the insertion point of the hidden element with that of the
     CPView. The browser opens its own popup for composed characters
     (e.g., accented letters or ideograms such as those used in Japanese).
    */
    function position(aRect)
    {
        Object.assign(container.style, {
            left: aRect.origin.x + "px",
            top: aRect.origin.y + "px",
            width: aRect.size.width + "px",
            height: aRect.size.height + "px"
        });

        element.style.lineHeight = aRect.size.height + "px";
    }

    return Object.freeze({
        element,
        restore,
        restoredSelection: function() { return restoredSelection; },
        selectedRange,
        rangeInText,
        position,
        remove: function() { container.remove(); }
    });
};
