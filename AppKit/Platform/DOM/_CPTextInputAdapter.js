/*
 *  _CPTextInputAdapter.js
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
    An adapter connects an input manager to the browser. It translates browser
    events into events of the input manager's statechart, and the statechart's
    requests to the browser, called browser effects, into calls to the browser's
    API.
*/

var {
        WindowTranslations, DocumentTranslations, ElementTranslations,
        changedProperties, contentsOfClipboardItems
    } = _CPTextInputAdapterEvents,

    /*
        By default, the browser enables Copy and Cut only for selected text, and
        Paste only in an editable element. AppKit supports these commands in any
        view, such as a table view with selected rows. The adapter therefore
        cancels the default action of these events, which enables the commands
        everywhere.
    */
    ClipboardValidationEvents = ["beforecopy", "beforecut", "beforepaste"];

function preventDefault(aBrowserEvent)
{
    aBrowserEvent.preventDefault();
}

/*
    Writes contents to the clipboard by means of a copy or cut event. Contents
    without text clear the clipboard, ensuring the next paste cannot insert
    stale text.
*/
function writeContents(contents, aBrowserEvent)
{
    var strings = Object.keys(contents.strings).length ? contents.strings : { "text/plain": "" };

    Object.keys(strings).forEach(function(aType) { aBrowserEvent.clipboardData.setData(aType, strings[aType]); });
    aBrowserEvent.preventDefault();
}

/*
    Identifies events that the adapter triggers itself and the statechart would
    mistake for user input. Writing to the clipboard triggers a copy event, which
    would start another copy. Ending a composition interrupts the keyboard focus,
    which the statechart would try to restore, although the adapter does so
    itself.
*/
function isPartOfEffect(aBrowserEvent, aTarget, anAttachedWindow)
{
    return aBrowserEvent.type === "copy" ||
           (aBrowserEvent.type === "blur" && aTarget === anAttachedWindow.hiddenElement.element);
}

/*
    Adapts browser events to an input manager.

    Each browser tab or window opened by the user hosts an independent
    application instance with its own adapter. Additional browser windows opened by the
    application as CPPlatformWindow instances run no independent code and attach
    to the opening application's adapter.

    aKeyboard                   Keyboard table defined in _CPKeyboard.j.
    someFunctions               Callbacks:

        handleEvents            function(events); receives events of the
                                statechart. All events that result from one
                                browser event are passed in a single call.
        applicationEvent        function(browser event, CPPlatformWindow) ->
                                CPEvent that corresponds to the browser event,
                                or null if there is nothing to send to the
                                application.
        reportRefusal           function(type); receives the type of each refused
                                event or message.

    Adapter (frozen object)
        performBrowserEffect    function(effect); throws if the effect fails.
        applicationEvent        function(event) -> CPEvent that corresponds to an
                                event of the statechart, or null if there is
                                nothing to send to the application.
        attachWindow            function(CPPlatformWindow, browser window);
                                begins to translate the events of the window.
        detachWindow            function(CPPlatformWindow)
*/
_CPTextInputAdapterMake = function(aKeyboard, someFunctions)
{
    var attachedWindows = new Map(),
        isPerformingEffect = false,
        copyEvent = null,               // The copy or cut event in progress, or null.
        contentsToCopy = null;          // Contents for the event of execCommand("copy"), or null.

    // MARK: Events

    function receive(aBrowserEvent, aTarget, aTranslation, anAttachedWindow)
    {
        if (isPerformingEffect && isPartOfEffect(aBrowserEvent, aTarget, anAttachedWindow))
        {
            if (contentsToCopy && aBrowserEvent.type === "copy")
            {
                writeContents(contentsToCopy, aBrowserEvent);
                contentsToCopy = null;
            }

            return;
        }

        var events = aTranslation(aBrowserEvent, anAttachedWindow),
            previousCopyEvent = copyEvent;

        /*
            Must precede handleEvents, because effects caused by the events can
            change the same properties.
        */
        Object.assign(anAttachedWindow, changedProperties(aBrowserEvent, anAttachedWindow));

        if (!events.length)
            return;

        if (aBrowserEvent.type === "copy" || aBrowserEvent.type === "cut")
            copyEvent = aBrowserEvent;

        try
        {
            someFunctions.handleEvents(events);
        }
        finally
        {
            copyEvent = previousCopyEvent;
        }
    }

    // MARK: Windows

    function addListener(anAttachedWindow, aTarget, aType, aFunction)
    {
        var listener = function(aBrowserEvent)
        {
            if (aBrowserEvent.isTrusted)
                aFunction(aBrowserEvent);
        };

        /*
            By default, browsers treat the touch listeners of a document as
            passive and ignore preventDefault().
        */
        aTarget.addEventListener(aType, listener, { passive: false });
        anAttachedWindow.listeners.push({ target: aTarget, type: aType, listener });
    }

    function addTranslations(anAttachedWindow, aTarget, translations)
    {
        Object.keys(translations).forEach(function(aType)
        {
            addListener(anAttachedWindow, aTarget, aType, function(aBrowserEvent)
            {
                receive(aBrowserEvent, aTarget, translations[aType], anAttachedWindow);
            });
        });
    }

    function attachWindow(aWindow, aBrowserWindow)
    {
        var document = aBrowserWindow.document,
            attachedWindow = {
                window: aWindow,
                browserWindow: aBrowserWindow,
                keyboard: aKeyboard,
                hiddenElement: _CPTextInputElementMake(document),
                composition: null,
                reportedSelection: CPMakeRange(0, 0),
                listeners: []
            };

        attachedWindows.set(aWindow, attachedWindow);

        addTranslations(attachedWindow, aBrowserWindow, WindowTranslations);
        addTranslations(attachedWindow, document, DocumentTranslations);
        addTranslations(attachedWindow, attachedWindow.hiddenElement.element, ElementTranslations);

        ClipboardValidationEvents.forEach(function(aType)
        {
            addListener(attachedWindow, document, aType, preventDefault);
        });

        if (document.hasFocus())
            someFunctions.handleEvents([{ name: "KeyboardRegained", window: aWindow }]);
    }

    function detachWindow(aWindow)
    {
        var attachedWindow = attachedWindowFor(aWindow);

        /*
            Must precede the removal, because KeyboardLost can still cause effects
            on this window.
        */
        try
        {
            someFunctions.handleEvents([{ name: "KeyboardLost", window: aWindow }]);
        }
        finally
        {
            attachedWindow.listeners.forEach(function(anEntry)
            {
                anEntry.target.removeEventListener(anEntry.type, anEntry.listener);
            });

            attachedWindow.hiddenElement.remove();
            attachedWindows.delete(aWindow);
        }
    }

    function attachedWindowFor(aWindow)
    {
        var attachedWindow = attachedWindows.get(aWindow);

        if (!attachedWindow)
            throw new Error("The window is not attached to the text input adapter.");

        return attachedWindow;
    }

    /*
        The browser permits access to the clipboard only from the document with
        keyboard focus.
    */
    function browserWindowWithFocus()
    {
        var attachedWindow = Array.from(attachedWindows.values()).find(function(anAttachedWindow)
        {
            return anAttachedWindow.browserWindow.document.hasFocus();
        });

        if (!attachedWindow)
            throw new Error("No window has keyboard focus.");

        return attachedWindow.browserWindow;
    }

    // MARK: Effects

    function hasElementFocus(anAttachedWindow)
    {
        return anAttachedWindow.browserWindow.document.activeElement === anAttachedWindow.hiddenElement.element;
    }

    function takeFocus(anAttachedWindow)
    {
        anAttachedWindow.hiddenElement.element.focus({ preventScroll: true });

        if (!hasElementFocus(anAttachedWindow))
            throw new Error("The browser refused keyboard focus.");
    }

    var browserEffects = {
        AllowDefault: function()
        {
        },

        PreventDefault: function(anEffect)
        {
            if (anEffect.browserEvent)
                anEffect.browserEvent.preventDefault();
        },

        ReportRefusal: function(anEffect)
        {
            someFunctions.reportRefusal(anEffect.type);
        },

        RestoreElement: function(anEffect)
        {
            var attachedWindow = attachedWindowFor(anEffect.window);

            attachedWindow.hiddenElement.restore(anEffect.text, anEffect.selection);
            attachedWindow.reportedSelection = anEffect.selection;
        },

        PositionElement: function(anEffect)
        {
            attachedWindowFor(anEffect.window).hiddenElement.position(anEffect.rect);
        },

        TakeFocus: function(anEffect)
        {
            takeFocus(attachedWindowFor(anEffect.window));
        },

        ReleaseFocus: function(anEffect)
        {
            attachedWindowFor(anEffect.window).hiddenElement.element.blur();
        },

        /*
            No browser offers a method that ends a composition, but a composition
            ends when its element loses the focus.
        */
        EndComposition: function(anEffect)
        {
            var attachedWindow = attachedWindowFor(anEffect.window),
                hasFocus = hasElementFocus(attachedWindow);

            if (hasFocus)
                attachedWindow.hiddenElement.element.blur();

            attachedWindow.composition = null;

            if (hasFocus)
                takeFocus(attachedWindow);
        },

        ReadClipboard: function()
        {
            var clipboard = browserWindowWithFocus().navigator.clipboard;

            if (!clipboard)
                throw new Error("The page has no access to the clipboard.");

            clipboard.read().then(contentsOfClipboardItems).then(
                function(contents) { someFunctions.handleEvents([{ name: "ClipboardRead", contents }]); },
                function() { someFunctions.handleEvents([{ name: "ClipboardRefused" }]); });
        },

        WriteClipboard: function(anEffect)
        {
            if (copyEvent)
            {
                writeContents(anEffect.contents, copyEvent);

                return;
            }

            contentsToCopy = anEffect.contents;

            try
            {
                browserWindowWithFocus().document.execCommand("copy");

                /* A refused command dispatches no copy event. */
                if (contentsToCopy)
                    throw new Error("The browser refused access to the clipboard.");
            }
            finally
            {
                contentsToCopy = null;
            }
        }
    };

    function performBrowserEffect(anEffect)
    {
        var wasPerformingEffect = isPerformingEffect;

        isPerformingEffect = true;

        try
        {
            browserEffects[anEffect.name](anEffect);
        }
        finally
        {
            isPerformingEffect = wasPerformingEffect;
        }
    }

    return Object.freeze({
        performBrowserEffect,
        applicationEvent: function(anEvent)
        {
            return someFunctions.applicationEvent(anEvent.browserEvent, anEvent.window);
        },
        attachWindow,
        detachWindow
    });
};
