/*
 *  _CPInputManagerStatechartCommon.js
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
    Names, predicates, and effects shared by the regions of the input manager's
    statechart.

    Parameter types of guards and transitions:

    anEvent                     External event.
    anArrival                   "Admitted" or "Forwarded" event, or any other
                                object that carries an external event as event
                                and its arrival decision as decision.
    aResult                     Result event.
*/

// MARK: - Names

/*
    External events that ClipboardAccess forwards.
*/
var InputEvents = [
        "KeyPress", "KeyTaken", "PasteKey", "KeyRelease", "ModifierChanged",
        "PointerPress", "PointerDrag", "PointerRelease",
        "Text", "Command", "Unknown",
        "Recompose", "CompositionStart", "CompositionText", "CompositionSelection", "CompositionEnd",
        "CompositionDiscarded",
        "Copy", "Cut", "Paste", "PasteRequested", "PasteboardChanged",
        "ContextChanged", "TextViewChanged", "ElementChanged", "ElementLostFocus",
        "KeyboardRegained", "KeyboardLost",
        "Claim", "ChordBegan"
    ],
    ForwardedEvents = InputEvents.concat("PasteAnswered"),
    CancelableEvents = [
        "KeyPress", "KeyTaken", "PasteKey", "KeyRelease", "ModifierChanged",
        "PointerPress", "PointerDrag", "PointerRelease",
        "Text", "Command", "Unknown", "Recompose",
        "Copy", "Cut", "Paste"
    ],

    /*
        Held events that remain valid after a context change.
    */
    UnmarkedEvents = ["KeyRelease", "ModifierChanged", "PointerPress", "PointerDrag", "PointerRelease"],

    ActivatingEvents = ["KeyPress", "KeyTaken", "PasteKey", "PointerPress"],

    ElementEffects = ["RestoreElement", "PositionElement", "EndComposition", "TakeFocus", "ReleaseFocus"],
    InfallibleEffects = ["AllowDefault", "PreventDefault", "ReportRefusal"],
    BrowserEffects = InfallibleEffects.concat(ElementEffects, "ReadClipboard", "WriteClipboard"),

    Edits = ["InsertText", "SetMarkedText", "DoCommand"],
    ApplicationMessages = ["SendEvent", "SendAction"],
    Messages = Edits.concat(ApplicationMessages, "UnmarkText", "Comparison", "Query", "Replay");

function admitted(anEventName)
{
    return "Admitted " + anEventName;
}

function forwarded(anEventName)
{
    return "Forwarded " + anEventName;
}

function namesWithout(names, excludedNames)
{
    return names.filter(function(aName) { return excludedNames.indexOf(aName) === -1; });
}

function completed(messageNames)
{
    return messageNames.map(_CPStatechartCompleted);
}

function rejected(messageNames)
{
    return messageNames.map(_CPStatechartRejected);
}

function failed(effectNames)
{
    return effectNames.map(_CPStatechartFailed);
}

function resultsOf(messageNames)
{
    return completed(messageNames).concat(rejected(messageNames), failed(messageNames));
}

function isCompleted(aResult)
{
    return aResult.name === _CPStatechartCompleted(aResult.effect.name);
}

function isFailed(aResult)
{
    return aResult.name === _CPStatechartFailed(aResult.effect.name);
}

// MARK: - Regions

function responseSet(states, eventNames, choices)
{
    return { states: states, events: eventNames, choices: choices };
}

/*
    Creates a region. Events not named in responses are ignored in every state.
    For each event named there, responses must cover every state; otherwise,
    _CPStatechartMake rejects the statechart.
*/
function regionMake(aName, states, anInitialState, responses)
{
    var namedEvents = new Set(),
        eventNames = _CPStatechartEventNames({
            events: externalEvents(),
            internalEvents: internalEvents(),
            browserEffects: BrowserEffects,
            messages: Messages
        });

    responses.forEach(function(aSet)
    {
        aSet.events.forEach(function(anEventName) { namedEvents.add(anEventName); });
    });

    var ignoredEvents = eventNames.filter(function(anEventName) { return !namedEvents.has(anEventName); });

    return {
        name: aName,
        states: states,
        initialState: anInitialState,
        responses: responses.concat(responseSet(states, ignoredEvents, [{ response: _CPStatechartIgnore }]))
    };
}

function externalEvents()
{
    return InputEvents.concat("ClipboardRead", "ClipboardRefused", "Replayed");
}

function internalEvents()
{
    return ForwardedEvents.map(admitted).concat(
        "ActivationRequired",
        "CompositionEndRequired",
        ForwardedEvents.map(forwarded),
        "ContextSuspended");
}

// MARK: - Configuration

function currentSession(aConfiguration)
{
    return aConfiguration.InputContext.session || null;
}

function isContextActive(aConfiguration)
{
    return aConfiguration.InputContext.name === "ContextActive";
}

function isContextNative(aConfiguration)
{
    return aConfiguration.InputContext.name === "ContextNative";
}

function isContextOfTextView(aConfiguration)
{
    return currentSession(aConfiguration) !== null && !isContextNative(aConfiguration);
}

function hasKeyboardFocus(aConfiguration, aSession)
{
    return aConfiguration.Keyboard.window === aSession.window;
}

function isComposing(aConfiguration)
{
    return aConfiguration.Composition.name === "Composing";
}

function isPasteUnavailable(aConfiguration)
{
    return aConfiguration.PasteContents.name === "Unavailable";
}

/*
    Returns true if aSession belongs to a previous context; false for null.
*/
function hasEnded(aConfiguration, aSession)
{
    return aSession !== null && aSession !== currentSession(aConfiguration);
}

// MARK: - Arrivals

function isMarked(aConfiguration, anArrival)
{
    return anArrival.isMarked;
}

function isFromContextWindow(aConfiguration, anArrival)
{
    var session = currentSession(aConfiguration);

    return session !== null && session.window === anArrival.event.window;
}

function isSameContext(aConfiguration, anArrival)
{
    return anArrival.event.session === currentSession(aConfiguration);
}

// MARK: - Effects

function reportRefusal(anEvent)
{
    return { name: "ReportRefusal", type: anEvent.name === "Unknown" ? anEvent.type : anEvent.name };
}

/*
    Returns an array with the effect aDecision ("AllowDefault" or
    "PreventDefault") for anArrival. The array is empty if the event has no
    default action or was decided on arrival.
*/
function decide(anArrival, aDecision)
{
    if (anArrival.decision !== null || CancelableEvents.indexOf(anArrival.event.name) === -1)
        return [];

    return [{ name: aDecision, browserEvent: anArrival.event.browserEvent }];
}

/*
    Returns the effects for an event left unhandled by the application:
    ReportRefusal if the event was decided on arrival, otherwise AllowDefault.
*/
function leaveToBrowser(anArrival)
{
    return anArrival.decision !== null ? [reportRefusal(anArrival.event)] : decide(anArrival, "AllowDefault");
}

function refusal(anArrival)
{
    return [reportRefusal(anArrival.event)].concat(decide(anArrival, "PreventDefault"));
}

function refuse(aConfiguration, anArrival)
{
    return { effects: refusal(anArrival) };
}

/*
    Returns the effects for a refused CompositionStart.
*/
function refusalOfComposition(anEvent)
{
    return [reportRefusal(anEvent), { name: "EndComposition", window: anEvent.window }];
}

/*
    Returns the message aName ("UnmarkText", "Comparison", or "Query") to the
    current session.
*/
function cleanupMessage(aConfiguration, aName, isPreparation)
{
    return { name: aName, session: currentSession(aConfiguration), isPreparation: isPreparation };
}

// MARK: - Cleanup

/*
    Returns true if the message of aResult had no session or was sent to the
    current one.
*/
function concernsCurrentContext(aConfiguration, aResult)
{
    return !hasEnded(aConfiguration, aResult.effect.session);
}

/*
    Applies to all results of the comparison.
*/
function leadsToUnmarkText(aConfiguration, aResult)
{
    if (!concernsCurrentContext(aConfiguration, aResult))
        return false;

    if (isCompleted(aResult))
        return aResult.value.markedText !== (isComposing(aConfiguration) ? aConfiguration.Composition.text : "");

    return isFailed(aResult);
}

/*
    Applies to all results of unmarkText.
*/
function leadsToQuery(aConfiguration, aResult)
{
    return isContextActive(aConfiguration) && concernsCurrentContext(aConfiguration, aResult);
}

/*
    Applies to the failure of an effect on an element. Returns true if the
    failure suspends the context.
*/
function suspendsContext(aConfiguration, aResult)
{
    var stateName = aConfiguration.InputContext.name;

    return (stateName === "ContextActive" || stateName === "ContextActivating") &&
           aResult.effect.window === currentSession(aConfiguration).window;
}

/*
    Applies to the failure of an effect on an element. Returns the unsent
    message if it is still to be sent, otherwise null. A suspension that ends a
    composition sends unmarkText in its place.
*/
function remainingMessage(aConfiguration, aResult)
{
    var message = aResult.unsentMessage;

    if (!message || message.name === "Comparison" || message.name === "Query")
        return null;

    return isComposing(aConfiguration) && suspendsContext(aConfiguration, aResult) ? null : message;
}

// MARK: - Shared names

_CPInputManagerStatechartCommon = Object.freeze({
    InputEvents, ForwardedEvents, CancelableEvents, UnmarkedEvents, ActivatingEvents,
    ElementEffects, InfallibleEffects, BrowserEffects, Edits, ApplicationMessages, Messages,
    admitted, forwarded, namesWithout, completed, rejected, failed, resultsOf, isCompleted, isFailed,
    responseSet, regionMake, externalEvents, internalEvents,
    currentSession, isContextActive, isContextNative, isContextOfTextView, hasKeyboardFocus, isComposing,
    isPasteUnavailable, hasEnded,
    isMarked, isFromContextWindow, isSameContext,
    reportRefusal, decide, leaveToBrowser, refusal, refuse, refusalOfComposition, cleanupMessage,
    concernsCurrentContext, leadsToUnmarkText, leadsToQuery, suspendsContext, remainingMessage
});
