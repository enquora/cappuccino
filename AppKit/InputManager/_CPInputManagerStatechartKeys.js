/*
 *  _CPInputManagerStatechartKeys.js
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
    Regions of the input manager's statechart:

    KeyClaim                    Context for which the text of the last key press
                                is reserved. Sends key and pointer events, text,
                                and commands.
    KeyBinding                  Multi-stroke key binding in progress.
*/

var {
    forwarded, resultsOf, isCompleted,
    responseSet, regionMake,
    currentSession, isContextActive, isContextNative, isContextOfTextView, hasEnded,
    isMarked, isFromContextWindow, isSameContext,
    decide, leaveToBrowser, refusal, refuse
} = _CPInputManagerStatechartCommon;

// MARK: - KeyClaim

function eventMessage(anArrival, aPrefix)
{
    return {
        name: "SendEvent",
        session: null,
        event: anArrival.event,
        prefix: aPrefix,
        cause: null,
        decision: anArrival.decision
    };
}

function sendEvent(aConfiguration, anArrival)
{
    return { effects: [eventMessage(anArrival, null)] };
}

function allowAndSendEvent(aConfiguration, anArrival)
{
    return { effects: decide(anArrival, "AllowDefault").concat(eventMessage(anArrival, null)) };
}

function offerKey(aConfiguration, anArrival)
{
    return {
        state: {
            name: "Offered",
            key: anArrival.event,
            session: currentSession(aConfiguration),
            decision: anArrival.decision
        },
        effects: [eventMessage(anArrival, aConfiguration.KeyBinding.prefix || null)]
    };
}

function claimTakenKey(aConfiguration, anArrival)
{
    return {
        state: { name: "Claimed", key: anArrival.event, session: currentSession(aConfiguration) },
        effects: decide(anArrival, "AllowDefault")
    };
}

/*
    Refuses a key. Enters Declined if the browser can still deliver its text;
    enters Unclaimed if its default action was prevented on arrival.
*/
function refuseKey(aConfiguration, anArrival)
{
    return {
        state: anArrival.decision === "PreventDefault" ?
                   { name: "Unclaimed" } : { name: "Declined", key: anArrival.event },
        effects: refusal(anArrival)
    };
}

/*
    Decides a key press after the result of its message. The message carries the
    event and its arrival decision.
*/
function decideKey(aConfiguration, aResult)
{
    var message = aResult.effect,
        key = message.event,
        state = aConfiguration.KeyClaim,
        isCurrentKey = state.key === key;

    if (isCompleted(aResult) && isCurrentKey && state.name === "Claimed")
        return { effects: decide(message, "AllowDefault") };

    var isLeftToBrowser = isCompleted(aResult) && !aResult.value &&
                          (key.kind === "shortcut" || key.kind === "copyOrCut"),
        change = { effects: isLeftToBrowser ? leaveToBrowser(message) : decide(message, "PreventDefault") };

    if (isCurrentKey)
        change.state = message.decision === "AllowDefault" ? { name: "Declined", key: key } : { name: "Unclaimed" };

    return change;
}

function decidePointerEvent(aConfiguration, aResult)
{
    var message = aResult.effect,
        isHandled = isCompleted(aResult) && aResult.value;

    return { effects: isHandled ? decide(message, "PreventDefault") : leaveToBrowser(message) };
}

/*
    Returns the session that receives the text or command of anArrival, or null
    if the event is refused.
*/
function recipient(aConfiguration, anArrival)
{
    var claim = aConfiguration.KeyClaim;

    if (anArrival.isMarked || claim.name === "Declined" || !isFromContextWindow(aConfiguration, anArrival))
        return null;

    if (claim.name === "Claimed" ?
            hasEnded(aConfiguration, claim.session) || isContextNative(aConfiguration) :
            !isContextActive(aConfiguration))
        return null;

    return currentSession(aConfiguration);
}

function hasNoRecipient(aConfiguration, anArrival)
{
    return recipient(aConfiguration, anArrival) === null;
}

function insertText(aConfiguration, anArrival)
{
    return {
        effects: decide(anArrival, "PreventDefault").concat({
            name: "InsertText",
            session: recipient(aConfiguration, anArrival),
            text: anArrival.event.text,
            replacementRange: anArrival.event.range
        })
    };
}

function doCommand(aConfiguration, anArrival)
{
    return {
        effects: decide(anArrival, "PreventDefault").concat({
            name: "DoCommand",
            session: recipient(aConfiguration, anArrival),
            selector: anArrival.event.selector
        })
    };
}

function isClaimOfCurrentContext(aConfiguration, anArrival)
{
    return anArrival.event.session !== null && isSameContext(aConfiguration, anArrival);
}

function claimsOfferedKey(aConfiguration, anArrival)
{
    var state = aConfiguration.KeyClaim;

    return state.name === "Offered" &&
           state.key.browserEvent === anArrival.event.browserEvent &&
           state.decision !== "PreventDefault" &&
           isClaimOfCurrentContext(aConfiguration, anArrival) &&
           state.session === anArrival.event.session &&
           (isContextActive(aConfiguration) || isContextNative(aConfiguration));
}

/*
    Returns true if a Claim results in insertText:.
*/
function insertsCharacters(aConfiguration, anArrival)
{
    return !claimsOfferedKey(aConfiguration, anArrival) &&
           isClaimOfCurrentContext(aConfiguration, anArrival) &&
           isContextOfTextView(aConfiguration) &&
           !!anArrival.event.characters;
}

function claimOfferedKey(aConfiguration)
{
    var state = aConfiguration.KeyClaim;

    return { state: { name: "Claimed", key: state.key, session: state.session } };
}

function insertCharacters(aConfiguration, anArrival)
{
    return {
        effects: [
            {
                name: "InsertText",
                session: anArrival.event.session,
                text: anArrival.event.characters,
                replacementRange: null
            }
        ]
    };
}

function keyClaimRegion()
{
    var ignore = _CPStatechartIgnore,
        states = ["Unclaimed", "Offered", "Claimed", "Declined"],
        named = ["Offered", "Claimed", "Declined"],
        hasNoContext = function(aConfiguration) { return currentSession(aConfiguration) === null; },
        canClaimTakenKey = function(aConfiguration)
        {
            return isContextActive(aConfiguration) || isContextNative(aConfiguration);
        },
        namesOtherKey = function(aConfiguration, anArrival)
        {
            return aConfiguration.KeyClaim.key.code !== anArrival.event.code;
        },
        hasCause = function(aConfiguration, aResult) { return aResult.effect.cause !== null; },
        isOfKey = function(aConfiguration, aResult)
        {
            return aResult.effect.event.name === "KeyPress" || aResult.effect.event.name === "KeyTaken";
        },
        isOfPointer = function(aConfiguration, aResult)
        {
            return ["PointerPress", "PointerDrag", "PointerRelease"].indexOf(aResult.effect.event.name) !== -1;
        },
        unclaim = function(aTransition)
        {
            return function(aConfiguration, anArrival)
            {
                return Object.assign(aTransition(aConfiguration, anArrival), { state: { name: "Unclaimed" } });
            };
        },
        allow = function(aConfiguration, anArrival) { return { effects: decide(anArrival, "AllowDefault") }; };

    return regionMake("KeyClaim", states, { name: "Unclaimed" }, [
        responseSet(states, [forwarded("KeyPress")], [
            { when: isMarked, response: refuseKey },
            { response: offerKey }
        ]),
        responseSet(states, [forwarded("KeyTaken")], [
            { when: isMarked, response: refuseKey },
            { when: hasNoContext, response: offerKey },
            { when: canClaimTakenKey, response: claimTakenKey },
            { response: refuseKey }
        ]),
        responseSet(states, [forwarded("PasteKey")], [{ response: unclaim(allow) }]),
        responseSet(["Unclaimed"], [forwarded("KeyRelease")], [{ response: allowAndSendEvent }]),
        responseSet(named, [forwarded("KeyRelease")], [
            { when: namesOtherKey, response: allowAndSendEvent },
            { response: unclaim(allowAndSendEvent) }
        ]),
        responseSet(states, [forwarded("ModifierChanged")], [{ response: allowAndSendEvent }]),
        responseSet(states, [forwarded("PointerPress")], [{ response: unclaim(sendEvent) }]),
        responseSet(states, [forwarded("PointerDrag"), forwarded("PointerRelease")], [{ response: sendEvent }]),

        responseSet(states, resultsOf(["SendEvent"]), [
            { when: hasCause, response: ignore },
            { when: isOfKey, response: decideKey },
            { when: isOfPointer, response: decidePointerEvent },
            { response: ignore }
        ]),

        responseSet(states, [forwarded("Claim")], [
            { when: claimsOfferedKey, response: claimOfferedKey },
            { when: insertsCharacters, response: insertCharacters },
            { response: refuse }
        ]),

        responseSet(states, [forwarded("Text")], [
            { when: hasNoRecipient, response: refuse },
            { response: insertText }
        ]),
        responseSet(states, [forwarded("Command")], [
            { when: hasNoRecipient, response: refuse },
            { response: doCommand }
        ]),
        responseSet(states, [forwarded("Unknown")], [{ response: refuse }])
    ]);
}

// MARK: - KeyBinding

function keyBindingRegion()
{
    var ignore = _CPStatechartIgnore,
        endingEvents = ["KeyPress", "KeyTaken", "PasteKey", "PointerPress", "KeyboardLost", "CompositionStart"]
            .map(forwarded).concat("ContextSuspended"),
        endChord = function() { return { state: { name: "Direct" } }; },
        canBeginChord = function(aConfiguration)
        {
            return aConfiguration.KeyClaim.name === "Offered" &&
                   (isContextActive(aConfiguration) || isContextNative(aConfiguration));
        },
        beginChord = function(aConfiguration, anArrival)
        {
            return { state: { name: "ChordPending", prefix: anArrival.event.prefix } };
        };

    return regionMake("KeyBinding", ["Direct", "ChordPending"], { name: "Direct" }, [
        responseSet(["Direct"], endingEvents.concat(forwarded("ContextChanged")), [{ response: ignore }]),
        responseSet(["ChordPending"], endingEvents, [{ response: endChord }]),
        responseSet(["ChordPending"], [forwarded("ContextChanged")], [
            { when: isSameContext, response: ignore },
            { response: endChord }
        ]),
        responseSet(["Direct", "ChordPending"], [forwarded("ChordBegan")], [
            { when: canBeginChord, response: beginChord },
            { response: ignore }
        ])
    ]);
}

// MARK: - Shared names

_CPInputManagerStatechartKeys = Object.freeze({ keyClaimRegion, keyBindingRegion, insertsCharacters });
