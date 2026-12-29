/*
 *  _CPInputManagerStatechart.js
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
    Statechart of the input manager. Converts keyboard, text, composition,
    clipboard, pointer, and focus events into messages to the text view and the
    application, and decides whether the browser performs their default actions.
    All transitions are pure.

    Regions, in order:

    ClipboardAccess             Holds input while the browser requests clipboard
                                access; replays it in FIFO order.
    Preparation                 Holds an event while the context is activated or
                                the composition is ended.
    Keyboard                    Window with keyboard focus.
    InputContext                Current input context; synchronizes the hidden
                                element with the text view.
    KeyClaim                    Whether a context has claimed the last key as
                                text. Sends key and pointer events, text, and
                                commands.
    Composition                 Text being composed by the browser.
    KeyBinding                  Multi-stroke key binding in progress.
    Paste                       Command-V presses awaiting their paste event.
                                Sends paste, copy, and cut actions; writes the
                                clipboard.
    PasteContents               Clipboard contents while a paste is executed.

    Files:

    _CPInputManagerStatechartCommon.js          Names, predicates, and effects
                                                shared by the regions.
    _CPInputManagerStatechartKeys.js            KeyClaim, KeyBinding
    _CPInputManagerStatechartClipboard.js       ClipboardAccess, Paste,
                                                PasteContents
    _CPInputManagerStatechartContext.js         Preparation, Keyboard,
                                                InputContext
    _CPInputManagerStatechartComposition.js     Composition

    SPECIFICATION.md defines the rules and lists the properties of all states,
    events, and effects.

    Objective-J callers must import _CPInputManagerStatechart.j, which loads
    these files in order.
*/

var {
    BrowserEffects, Messages,
    externalEvents, internalEvents,
    currentSession
} = _CPInputManagerStatechartCommon;

var { keyClaimRegion, keyBindingRegion } = _CPInputManagerStatechartKeys;

var { clipboardAccessRegion, pasteRegion, pasteContentsRegion } = _CPInputManagerStatechartClipboard;

var { preparationRegion, keyboardRegion, inputContextRegion } = _CPInputManagerStatechartContext;

var { compositionRegion } = _CPInputManagerStatechartComposition;

/*
    Returns the description of the input manager's statechart, in the format
    defined in _CPStatechart.js.
*/
_CPInputManagerStatechartDescription = function()
{
    return {
        regions: [
            clipboardAccessRegion(),
            preparationRegion(),
            keyboardRegion(),
            inputContextRegion(),
            keyClaimRegion(),
            compositionRegion(),
            keyBindingRegion(),
            pasteRegion(),
            pasteContentsRegion()
        ],
        events: externalEvents(),
        internalEvents: internalEvents(),
        browserEffects: BrowserEffects,
        messages: Messages,
        isValidMessage: function(aConfiguration, aMessage)
        {
            return !aMessage.session || aMessage.session === currentSession(aConfiguration);
        }
    };
};
