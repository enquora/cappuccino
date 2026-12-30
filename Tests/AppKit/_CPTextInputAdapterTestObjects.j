/*
 *  _CPTextInputAdapterTestObjects.j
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
    The tests run without a browser. These objects implement the part of the
    browser's interface that the adapter uses.
*/

// MARK: - Events

/*
    A class instance, because the kernel of the statechart copies plain objects.
*/
function _CPTextInputAdapterTestEvent(aType, someProperties)
{
    this.type = aType;
    this.isTrusted = true;
    this.isDefaultPrevented = false;

    Object.assign(this, someProperties);
}

_CPTextInputAdapterTestEvent.prototype.preventDefault = function()
{
    this.isDefaultPrevented = true;
};

_CPTextInputAdapterTestEvent.prototype.getModifierState = function()
{
    return false;
};

function _CPTextInputAdapterTestClipboardData(strings, files)
{
    this.strings = strings;
    this.files = files;
}

_CPTextInputAdapterTestClipboardData.prototype.getData = function(aType)
{
    return this.strings[aType] || "";
};

_CPTextInputAdapterTestClipboardData.prototype.setData = function(aType, aString)
{
    this.strings[aType] = aString;
};

var EventTargetMethods = {
    addEventListener: function(aType, aListener)
    {
        this.listeners.push({ type: aType, listener: aListener });
    },

    removeEventListener: function(aType, aListener)
    {
        this.listeners = this.listeners.filter(function(anEntry)
        {
            return anEntry.type !== aType || anEntry.listener !== aListener;
        });
    },

    dispatchEvent: function(anEvent)
    {
        this.listeners.forEach(function(anEntry)
        {
            if (anEntry.type === anEvent.type)
                anEntry.listener(anEvent);
        });

        return anEvent;
    }
};

// MARK: - Nodes

var ElementNodeType = 1,
    TextNodeType = 3;

var Element = function(aDocument)
{
    this.nodeType = ElementNodeType;
    this.ownerDocument = aDocument;
    this.parentNode = null;
    this.childNodes = [];
    this.attributes = {};
    this.style = {};
    this.listeners = [];
};

Object.assign(Element.prototype, EventTargetMethods, {
    appendChild: function(aNode)
    {
        aNode.parentNode = this;
        this.childNodes.push(aNode);

        return aNode;
    },

    replaceChildren: function(aNode)
    {
        this.childNodes = [];
        this.appendChild(aNode);
    },

    remove: function()
    {
        this.parentNode.childNodes.splice(this.parentNode.childNodes.indexOf(this), 1);
        this.parentNode = null;
    },

    contains: function(aNode)
    {
        while (aNode && aNode !== this)
            aNode = aNode.parentNode;

        return aNode === this;
    },

    setAttribute: function(aName, aValue)
    {
        this.attributes[aName] = aValue;
    },

    focus: function()
    {
        this.ownerDocument.moveFocus(this);
    },

    blur: function()
    {
        if (this.ownerDocument.activeElement === this)
            this.ownerDocument.moveFocus(this.ownerDocument.body);
    }
});

Object.defineProperty(Element.prototype, "firstChild", {
    get: function() { return this.childNodes[0] || null; }
});

/*
    changes                     Array of [offset, count, string], the arguments
                                of replaceData.
*/
var Text = function(aString)
{
    this.nodeType = TextNodeType;
    this.parentNode = null;
    this.data = aString;
    this.changes = [];
};

Text.prototype.replaceData = function(anOffset, aCount, aString)
{
    this.changes.push([anOffset, aCount, aString]);
    this.data = this.data.substring(0, anOffset) + aString + this.data.substring(anOffset + aCount);
};

// MARK: - Selection

var Selection = function()
{
    this.rangeCount = 0;
    this.changeCount = 0;
};

Selection.prototype.setBaseAndExtent = function(anAnchorNode, anAnchorOffset, aFocusNode, aFocusOffset)
{
    this.rangeCount = 1;
    this.changeCount++;
    this.anchorNode = anAnchorNode;
    this.anchorOffset = anAnchorOffset;
    this.focusNode = aFocusNode;
    this.focusOffset = aFocusOffset;
};

Selection.prototype.getRangeAt = function()
{
    return _CPTextInputAdapterTestRange(this.anchorNode, this.anchorOffset, this.focusNode, this.focusOffset);
};

function _CPTextInputAdapterTestRange(aStartContainer, aStartOffset, anEndContainer, anEndOffset)
{
    return {
        startContainer: aStartContainer,
        startOffset: aStartOffset,
        endContainer: anEndContainer,
        endOffset: anEndOffset
    };
}

/*
    Range that begins at the start of an element whose children are text nodes.
*/
var RangeInElement = function()
{
};

RangeInElement.prototype.setStart = function(anElement)
{
    this.element = anElement;
};

RangeInElement.prototype.setEnd = function(aNode, anOffset)
{
    this.endNode = aNode;
    this.endOffset = anOffset;
};

RangeInElement.prototype.toString = function()
{
    var nodes = this.element.childNodes,
        isInText = this.endNode !== this.element,
        precedingNodes = nodes.slice(0, isInText ? nodes.indexOf(this.endNode) : this.endOffset),
        text = precedingNodes.map(function(aNode) { return aNode.data; }).join("");

    return isInText ? text + this.endNode.data.substring(0, this.endOffset) : text;
};

// MARK: - Document and window

/*
    isFocused                   Value of hasFocus().
    refusesFocus                If true, no element receives the focus.
    refusesCopy                 If true, execCommand("copy") has no effect.
    copyEvent                   Last event dispatched by execCommand("copy").
*/
function _CPTextInputAdapterTestDocument()
{
    this.listeners = [];
    this.body = new Element(this);
    this.activeElement = this.body;
    this.visibilityState = "visible";
    this.isFocused = true;
    this.refusesFocus = false;
    this.refusesCopy = false;
    this.copyEvent = null;
    this.selection = new Selection();
}

Object.assign(_CPTextInputAdapterTestDocument.prototype, EventTargetMethods, {
    createElement: function()
    {
        return new Element(this);
    },

    createTextNode: function(aString)
    {
        return new Text(aString);
    },

    createRange: function()
    {
        return new RangeInElement();
    },

    getSelection: function()
    {
        return this.selection;
    },

    hasFocus: function()
    {
        return this.isFocused;
    },

    /*
        During the blur event, no element has the focus.
    */
    moveFocus: function(anElement)
    {
        var previousElement = this.activeElement;

        if (previousElement === anElement || (this.refusesFocus && anElement !== this.body))
            return;

        this.activeElement = this.body;

        previousElement.dispatchEvent(new _CPTextInputAdapterTestEvent("blur", {
            relatedTarget: anElement === this.body ? null : anElement
        }));

        if (this.activeElement === this.body)
            this.activeElement = anElement;
    },

    execCommand: function(aCommand)
    {
        if (this.refusesCopy)
            return false;

        this.copyEvent = this.dispatchEvent(new _CPTextInputAdapterTestEvent(aCommand, {
            clipboardData: new _CPTextInputAdapterTestClipboardData({}, [])
        }));

        return true;
    }
});

function _CPTextInputAdapterTestBrowserWindow()
{
    this.listeners = [];
    this.document = new _CPTextInputAdapterTestDocument();
    this.navigator = {};
}

Object.assign(_CPTextInputAdapterTestBrowserWindow.prototype, EventTargetMethods);

/*
    Stand-in for navigator.clipboard. In the browser, read() returns a promise,
    which would respond only after the test has ended. The promises defined here
    respond immediately.

    contents                    Contents of the clipboard, as converted by the
                                adapter from the browser's ClipboardItem objects,
                                or null if the browser refuses access.
*/
function _CPTextInputAdapterTestClipboard(contents)
{
    var promiseOfContents = {
            then: function(anAnswerFunction, aRefusalFunction)
            {
                if (contents)
                    anAnswerFunction(contents);
                else
                    aRefusalFunction(new Error("refused"));
            }
        },

        promiseOfItems = {
            then: function(aConversionFunction) { return promiseOfContents; }
        };

    this.read = function() { return promiseOfItems; };
}
