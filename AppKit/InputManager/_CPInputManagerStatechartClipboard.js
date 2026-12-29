/*
 *  _CPInputManagerStatechartClipboard.js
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

    ClipboardAccess             Holds input while the browser requests clipboard
                                access; replays it in FIFO order.
    Paste                       Command-V presses awaiting their paste event.
                                Sends paste, copy, and cut actions; writes the
                                clipboard.
    PasteContents               Clipboard contents while a paste is executed.
*/

var {
    InputEvents, CancelableEvents, UnmarkedEvents, ApplicationMessages,
    admitted, forwarded, completed, rejected, failed, resultsOf, isCompleted, isFailed,
    responseSet, regionMake,
    currentSession, isContextActive, isContextNative, isContextOfTextView, isPasteUnavailable, hasEnded,
    isMarked,
    decide, refusal, refuse, refusalOfComposition
} = _CPInputManagerStatechartCommon;

// MARK: - ClipboardAccess

function admit(aConfiguration, anEvent)
{
    return {
        raisedEvents: [{ name: admitted(anEvent.name), event: anEvent, isMarked: false, decision: null }]
    };
}

function admitReplayed(aConfiguration, anEvent)
{
    return {
        raisedEvents: [
            {
                name: admitted(anEvent.event.name),
                event: anEvent.event,
                isMarked: anEvent.isMarked,
                decision: anEvent.decision
            }
        ]
    };
}

function decisionOnArrival(aConfiguration, anEvent)
{
    if (CancelableEvents.indexOf(anEvent.name) === -1)
        return null;

    if (anEvent.name === "KeyTaken" || anEvent.name === "PasteKey")
        return "AllowDefault";

    if (anEvent.name === "KeyPress" && anEvent.kind === "text" && isContextActive(aConfiguration))
        return "AllowDefault";

    return "PreventDefault";
}

function stateWithHeld(aState, held)
{
    return Object.assign({}, aState, { held: held });
}

function hold(aConfiguration, anEvent)
{
    var state = aConfiguration.ClipboardAccess,
        decision = decisionOnArrival(aConfiguration, anEvent),
        arrival = { event: anEvent, isMarked: false, decision: decision };

    return {
        state: stateWithHeld(state, state.held.concat(arrival)),
        effects: decide({ event: anEvent, decision: null }, decision)
    };
}

function refuseOnArrival(aConfiguration, anEvent)
{
    return { effects: refusal({ event: anEvent, decision: null }) };
}

function refuseCompositionOnArrival(aConfiguration, anEvent)
{
    return { effects: refusalOfComposition(anEvent) };
}

function markHeldAndAdmit(aConfiguration, anEvent)
{
    var state = aConfiguration.ClipboardAccess,
        change = admit(aConfiguration, anEvent);

    change.state = stateWithHeld(state, state.held.map(function(anArrival)
    {
        if (UnmarkedEvents.indexOf(anArrival.event.name) !== -1)
            return anArrival;

        return Object.assign({}, anArrival, { isMarked: true });
    }));

    return change;
}

/*
    Sends the first element of held, or returns to Handling if held is empty.
*/
function replayFirst(held)
{
    if (held.length === 0)
        return { state: { name: "Handling" }, effects: [] };

    return {
        state: { name: "Draining", held: held.slice(1) },
        effects: [{ name: "Replay", event: held[0].event, isMarked: held[0].isMarked, decision: held[0].decision }]
    };
}

function replayNext(aConfiguration)
{
    return replayFirst(aConfiguration.ClipboardAccess.held);
}

/*
    Exits Waiting. The result of a pending Replay sends the first element of
    held.
*/
function resolveAccess(aConfiguration, held)
{
    if (aConfiguration.ClipboardAccess.replaying)
        return { state: { name: "Draining", held: held }, effects: [] };

    return replayFirst(held);
}

function answerPaste(aConfiguration, anEvent)
{
    var state = aConfiguration.ClipboardAccess,
        answer = { name: "PasteAnswered", contents: anEvent.contents, action: state.action, session: state.session };

    return resolveAccess(aConfiguration, [{ event: answer, isMarked: false, decision: null }].concat(state.held));
}

function refusePaste(aConfiguration)
{
    var change = resolveAccess(aConfiguration, aConfiguration.ClipboardAccess.held);

    change.effects.unshift({ name: "ReportRefusal", type: "PasteRequested" });

    return change;
}

function requiresAccess(aConfiguration, anArrival)
{
    return !anArrival.isMarked && isPasteUnavailable(aConfiguration);
}

function requestAccess(aConfiguration, anArrival)
{
    var state = aConfiguration.ClipboardAccess;

    return {
        state: {
            name: "Waiting",
            action: anArrival.event.action,
            session: anArrival.event.session,
            held: state.held || [],
            replaying: state.name === "Draining"
        },
        effects: [{ name: "ReadClipboard" }]
    };
}

function holdRequest(aConfiguration, anArrival)
{
    return hold(aConfiguration, anArrival.event);
}

function endReplay(aConfiguration)
{
    return { state: Object.assign({}, aConfiguration.ClipboardAccess, { replaying: false }) };
}

function clipboardAccessRegion()
{
    var isCopyOrCut = function(aConfiguration, anEvent) { return anEvent.kind === "copyOrCut"; },
        hasRange = function(aConfiguration, anEvent) { return anEvent.range !== null; },
        changesContext = function(aConfiguration, anEvent)
        {
            return anEvent.session !== currentSession(aConfiguration);
        },
        queuing = ["Waiting", "Draining"],
        impossible = [{ response: _CPStatechartImpossible }];

    return regionMake("ClipboardAccess", ["Handling", "Waiting", "Draining"], { name: "Handling" }, [
        responseSet(["Handling"], InputEvents, [{ response: admit }]),

        responseSet(queuing,
                    ["KeyTaken", "PasteKey", "KeyRelease", "ModifierChanged",
                     "PointerPress", "PointerDrag", "PointerRelease", "Command", "Paste"],
                    [{ response: hold }]),
        responseSet(queuing, ["KeyPress"],
                    [{ when: isCopyOrCut, response: refuseOnArrival }, { response: hold }]),
        responseSet(queuing, ["Text"],
                    [{ when: hasRange, response: refuseOnArrival }, { response: hold }]),
        responseSet(queuing, ["Copy", "Cut", "Recompose"], [{ response: refuseOnArrival }]),
        responseSet(queuing, ["CompositionStart"], [{ response: refuseCompositionOnArrival }]),
        responseSet(queuing,
                    ["Unknown", "CompositionText", "CompositionSelection", "CompositionEnd", "CompositionDiscarded",
                     "PasteboardChanged", "TextViewChanged", "ElementChanged", "ElementLostFocus",
                     "KeyboardRegained", "KeyboardLost", "Claim", "ChordBegan"],
                    [{ response: admit }]),

        responseSet(["Waiting"], ["PasteRequested"],
                    [{ when: isPasteUnavailable, response: hold }, { response: admit }]),
        responseSet(["Waiting"], ["ContextChanged"],
                    [{ when: changesContext, response: markHeldAndAdmit }, { response: admit }]),
        responseSet(["Draining"], ["PasteRequested", "ContextChanged"], [{ response: admit }]),

        responseSet(["Waiting"], ["ClipboardRead"], [{ response: answerPaste }]),
        responseSet(["Waiting"], ["ClipboardRefused"].concat(failed(["ReadClipboard"])), [{ response: refusePaste }]),
        responseSet(["Handling", "Draining"], ["ClipboardRead", "ClipboardRefused"].concat(failed(["ReadClipboard"])),
                    impossible),

        responseSet(["Handling", "Draining"], [forwarded("PasteRequested")],
                    [{ when: requiresAccess, response: requestAccess }, { response: _CPStatechartIgnore }]),
        responseSet(["Waiting"], [forwarded("PasteRequested")],
                    [{ when: requiresAccess, response: holdRequest }, { response: _CPStatechartIgnore }]),

        responseSet(["Draining"], ["Replayed"], [{ response: admitReplayed }]),
        responseSet(["Handling", "Waiting"], ["Replayed"], impossible),

        responseSet(["Draining"], completed(["Replay"]).concat(failed(["Replay"])), [{ response: replayNext }]),
        responseSet(["Waiting"], completed(["Replay"]).concat(failed(["Replay"])), [{ response: endReplay }]),
        responseSet(["Handling"], completed(["Replay"]).concat(failed(["Replay"])), impossible),
        responseSet(["Handling", "Waiting", "Draining"], rejected(["Replay"]), impossible)
    ]);
}

// MARK: - Paste

function recordedPresses(aConfiguration)
{
    return aConfiguration.Paste.presses || [];
}

function isPasteRefused(aConfiguration, anArrival)
{
    var press = recordedPresses(aConfiguration)[0];

    return anArrival.isMarked || press !== undefined && (press.isMarked || hasEnded(aConfiguration, press.session));
}

function isAnswerRefused(aConfiguration, anArrival)
{
    return anArrival.isMarked || hasEnded(aConfiguration, anArrival.event.session);
}

function isCausedByPaste(aConfiguration, aResult)
{
    var cause = aResult.effect.cause;

    return cause !== null && (cause.name === "Paste" || cause.name === "PasteAnswered");
}

/*
    Returns a transition with the effects of aTransition that also removes the
    oldest press.
*/
function removePressAnd(aTransition)
{
    return function(aConfiguration, anArrival)
    {
        var presses = recordedPresses(aConfiguration).slice(1),
            state = presses.length > 0 ? { name: "PasteAwaited", presses: presses } : { name: "Idle" };

        return Object.assign(aTransition(aConfiguration, anArrival), { state: state });
    };
}

function sendPress(aConfiguration, anArrival)
{
    var press = recordedPresses(aConfiguration)[0];

    return {
        effects: [
            {
                name: "SendEvent",
                session: press.session,
                event: press.event,
                prefix: null,
                cause: anArrival.event,
                decision: anArrival.decision
            }
        ]
    };
}

/*
    Returns the transition that sends anAction, or the action of the event if
    anAction is null.
*/
function sendAction(anAction)
{
    return function(aConfiguration, anArrival)
    {
        return {
            effects: [
                {
                    name: "SendAction",
                    session: anArrival.event.session || null,
                    action: anAction || anArrival.event.action,
                    cause: anArrival.event,
                    decision: anArrival.decision
                }
            ]
        };
    };
}

/*
    Returns the event that caused the message of aResult, as an arrival.
*/
function causeOfMessage(aResult)
{
    return { event: aResult.effect.cause, isMarked: false, decision: aResult.effect.decision };
}

function decidePaste(aConfiguration, aResult)
{
    var arrival = causeOfMessage(aResult);

    if (isCompleted(aResult) && aResult.value)
        return { effects: decide(arrival, "PreventDefault") };

    if (isCompleted(aResult) && isContextNative(aConfiguration) &&
        arrival.event.name === "Paste" && arrival.decision === null)
        return { effects: decide(arrival, "AllowDefault") };

    return { effects: refusal(arrival) };
}

function decideCopy(aConfiguration, aResult)
{
    var isLeftToBrowser = isCompleted(aResult) && !aResult.value && !isContextOfTextView(aConfiguration);

    return { effects: decide(causeOfMessage(aResult), isLeftToBrowser ? "AllowDefault" : "PreventDefault") };
}

function pasteRegion()
{
    var ignore = _CPStatechartIgnore,
        states = ["Idle", "PasteAwaited"],
        isCausedByCopy = function(aConfiguration, aResult)
        {
            var cause = aResult.effect.cause;

            return cause !== null && (cause.name === "Copy" || cause.name === "Cut");
        },
        isRejectedRequest = function(aConfiguration, aResult)
        {
            var cause = aResult.effect.cause;

            return cause !== null && cause.name === "PasteRequested" && !isCompleted(aResult) && !isFailed(aResult);
        },
        recordPress = function(aConfiguration, anArrival)
        {
            var press = {
                    event: anArrival.event,
                    session: currentSession(aConfiguration),
                    isMarked: anArrival.isMarked
                };

            return { state: { name: "PasteAwaited", presses: recordedPresses(aConfiguration).concat(press) } };
        },
        refuseCause = function(aConfiguration, aResult) { return { effects: refusal(causeOfMessage(aResult)) }; },
        writeClipboard = function() { return { effects: [{ name: "WriteClipboard" }] }; };

    return regionMake("Paste", states, { name: "Idle" }, [
        responseSet(states, [forwarded("PasteKey")], [{ response: recordPress }]),
        responseSet(["Idle"], [forwarded("Paste")], [
            { when: isPasteRefused, response: refuse },
            { response: sendAction("paste:") }
        ]),
        responseSet(["PasteAwaited"], [forwarded("Paste")], [
            { when: isPasteRefused, response: removePressAnd(refuse) },
            { response: removePressAnd(sendPress) }
        ]),
        responseSet(states, [forwarded("PasteAnswered")], [
            { when: isAnswerRefused, response: refuse },
            { response: sendAction(null) }
        ]),
        responseSet(states, [forwarded("PasteRequested")], [
            { when: isMarked, response: refuse },
            { when: isPasteUnavailable, response: ignore },
            { response: sendAction(null) }
        ]),
        responseSet(states, [forwarded("Copy")], [{ response: sendAction("copy:") }]),
        responseSet(states, [forwarded("Cut")], [{ response: sendAction("cut:") }]),
        responseSet(states, [forwarded("PasteboardChanged")], [{ response: writeClipboard }]),

        responseSet(states, resultsOf(ApplicationMessages), [
            { when: isCausedByPaste, response: decidePaste },
            { when: isCausedByCopy, response: decideCopy },
            { when: isRejectedRequest, response: refuseCause },
            { response: ignore }
        ])
    ]);
}

// MARK: - PasteContents

function pasteContentsRegion()
{
    var ignore = _CPStatechartIgnore,
        states = ["Unavailable", "Available"],
        provideContents = function(aConfiguration, anArrival)
        {
            return { state: { name: "Available", contents: anArrival.event.contents } };
        },
        withdrawContents = function() { return { state: { name: "Unavailable" } }; };

    return regionMake("PasteContents", states, { name: "Unavailable" }, [
        responseSet(states, [forwarded("Paste")], [
            { when: isPasteRefused, response: ignore },
            { response: provideContents }
        ]),
        responseSet(states, [forwarded("PasteAnswered")], [
            { when: isAnswerRefused, response: ignore },
            { response: provideContents }
        ]),
        responseSet(["Available"], resultsOf(ApplicationMessages), [
            { when: isCausedByPaste, response: withdrawContents },
            { response: ignore }
        ]),
        responseSet(["Unavailable"], resultsOf(ApplicationMessages), [{ response: ignore }])
    ]);
}

// MARK: - Shared names

_CPInputManagerStatechartClipboard = Object.freeze({
    clipboardAccessRegion, pasteRegion, pasteContentsRegion,
    isPasteRefused, isAnswerRefused
});
