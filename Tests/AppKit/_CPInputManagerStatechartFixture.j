/*
 *  _CPInputManagerStatechartFixture.j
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

@import <AppKit/_CPStatechart.js>
@import <AppKit/_CPInputManagerStatechart.j>

/*
    Input context session, compared by identity.
*/
var Session = function(aNumber, aWindow)
{
    this.number = aNumber;
    this.window = aWindow;
};

var Sessions = new Map();

/*
    Returns the session with aNumber and aWindow. Equal arguments yield the same
    instance.
*/
function _CPInputManagerSessionForTest(aNumber, aWindow)
{
    var key = aNumber + aWindow;

    if (!Sessions.has(key))
        Sessions.set(key, new Session(aNumber, aWindow));

    return Sessions.get(key);
}

/*
    Default properties of each external event. All events originate from window
    "A"; browserEvent equals the event name.
*/
var DefaultProperties = {
    KeyPress: { browserEvent: @"KeyPress", window: @"A", code: @"KeyA", kind: @"text" },
    KeyTaken: { browserEvent: @"KeyTaken", window: @"A", code: @"KeyA", kind: @"text" },
    PasteKey: { browserEvent: @"PasteKey", window: @"A", code: @"KeyV" },
    KeyRelease: { browserEvent: @"KeyRelease", window: @"A", code: @"KeyA" },
    ModifierChanged: { browserEvent: @"ModifierChanged", window: @"A" },
    PointerPress: { browserEvent: @"PointerPress", window: @"A" },
    PointerDrag: { browserEvent: @"PointerDrag", window: @"A" },
    PointerRelease: { browserEvent: @"PointerRelease", window: @"A" },
    Text: { browserEvent: @"Text", window: @"A", text: @"a", range: null },
    Command: { browserEvent: @"Command", window: @"A", selector: @"deleteBackward:" },
    Recompose: { browserEvent: @"Recompose", window: @"A", range: @"range" },
    CompositionStart: { window: @"A" },
    CompositionText: { window: @"A", text: @"x", selection: 1 },
    CompositionSelection: { window: @"A", selection: 0 },
    CompositionEnd: { window: @"A", text: @"x" },
    CompositionDiscarded: {},
    Copy: { browserEvent: @"Copy", window: @"A" },
    Cut: { browserEvent: @"Cut", window: @"A" },
    Paste: { browserEvent: @"Paste", window: @"A", contents: @"contents" },
    PasteRequested: { action: @"paste:", session: null },
    PasteboardChanged: {},
    ClipboardRead: { contents: @"contents" },
    ClipboardRefused: {},
    Unknown: { browserEvent: @"Unknown", window: @"A", type: @"formatBold" },
    ContextChanged: { context: @"None", session: null },
    TextViewChanged: {},
    ElementChanged: { window: @"A" },
    ElementLostFocus: { window: @"A" },
    KeyboardRegained: { window: @"A" },
    KeyboardLost: { window: @"A" },
    Claim: { browserEvent: @"KeyPress", characters: @"c", session: null },
    ChordBegan: { prefix: @"^x" },
    Replayed: { event: null, isMarked: NO, decision: null }
};

/*
    Returns the event aName with its default properties, replaced by those of
    someProperties.
*/
function _CPInputManagerEventForTest(aName, someProperties)
{
    return Object.assign({ name: aName }, DefaultProperties[aName], someProperties);
}

/*
    Returns the specified property names of all states, events, and effects, in
    the format required by _CPStatechartReachableConfigurations.
*/
function _CPInputManagerPropertiesForTest(aDescription)
{
    var events = {};

    Object.keys(DefaultProperties).forEach(function(aName)
    {
        events[aName] = Object.keys(DefaultProperties[aName]);
    });

    aDescription.internalEvents.forEach(function(aName)
    {
        if (aName.indexOf("Admitted ") === 0 || aName.indexOf("Forwarded ") === 0)
            events[aName] = [@"event", @"isMarked", @"decision"];
    });

    return {
        states: {
            Waiting: [@"action", @"session", @"held", @"replaying"],
            Draining: [@"held"],
            Holding: [@"event", @"isMarked", @"decision"],
            Present: [@"window"],
            ContextNative: [@"session"],
            ContextSuspended: [@"session"],
            ContextActivating: [@"session"],
            ContextActive: [@"session"],
            Offered: [@"key", @"session", @"decision"],
            Claimed: [@"key", @"session"],
            Declined: [@"key"],
            Announced: [@"range"],
            Composing: [@"text", @"selection", @"replacementRange"],
            ChordPending: [@"prefix"],
            PasteAwaited: [@"presses"],
            Available: [@"contents"]
        },
        events: events,
        effects: {
            AllowDefault: [@"browserEvent"],
            PreventDefault: [@"browserEvent"],
            RestoreElement: [@"window", @"text", @"selection"],
            PositionElement: [@"window", @"rect"],
            EndComposition: [@"window"],
            TakeFocus: [@"window"],
            ReleaseFocus: [@"window"],
            ReportRefusal: [@"type"],
            InsertText: [@"session", @"text", @"replacementRange"],
            SetMarkedText: [@"session", @"text", @"selection", @"replacementRange"],
            DoCommand: [@"session", @"selector"],
            UnmarkText: [@"session", @"isPreparation"],
            Comparison: [@"session", @"isPreparation"],
            Query: [@"session", @"isPreparation"],
            SendEvent: [@"session", @"event", @"prefix", @"cause", @"decision"],
            SendAction: [@"session", @"action", @"cause", @"decision"],
            Replay: [@"event", @"isMarked", @"decision"]
        }
    };
}
