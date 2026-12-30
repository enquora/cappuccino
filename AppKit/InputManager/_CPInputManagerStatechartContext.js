/*
 *  _CPInputManagerStatechartContext.js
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

    Preparation                 Holds an event while the context is activated or
                                the composition is ended.
    Keyboard                    Window with keyboard focus.
    InputContext                Current input context; synchronizes the hidden
                                element with the CPTextInputClient.
*/

var {
    ForwardedEvents, ActivatingEvents, ElementEffects, InfallibleEffects, Edits, ApplicationMessages,
    admitted, forwarded, namesWithout, completed, rejected, failed, resultsOf,
    responseSet, regionMake,
    currentSession, isContextOfTextView, hasKeyboardFocus, isComposing, isPasteUnavailable,
    isFromContextWindow, isSameContext,
    reportRefusal, refusal, cleanupMessage,
    concernsCurrentContext, leadsToUnmarkText, leadsToQuery, suspendsContext, remainingMessage
} = _CPInputManagerStatechartCommon;

var { insertsCharacters } = _CPInputManagerStatechartKeys;

var { isPasteRefused, isAnswerRefused } = _CPInputManagerStatechartClipboard;

// MARK: - Preparation

function always()
{
    return true;
}

/*
    Event name -> function(configuration, arrival) -> boolean; true if the event
    requires the end of an existing composition.
*/
var EndsComposition = {
    Text: isFromContextWindow,
    Command: isFromContextWindow,
    Recompose: isFromContextWindow,
    ContextChanged: function(aConfiguration, anArrival) { return !isSameContext(aConfiguration, anArrival); },
    Paste: function(aConfiguration, anArrival) { return !isPasteRefused(aConfiguration, anArrival); },
    PasteAnswered: function(aConfiguration, anArrival) { return !isAnswerRefused(aConfiguration, anArrival); },
    PasteRequested: isPasteUnavailable,
    ChordBegan: always,
    Claim: insertsCharacters
};

function requiresActivation(aConfiguration, anArrival)
{
    return aConfiguration.InputContext.name === "ContextSuspended" &&
           hasKeyboardFocus(aConfiguration, currentSession(aConfiguration)) &&
           ActivatingEvents.indexOf(anArrival.event.name) !== -1 &&
           !anArrival.isMarked;
}

function requiresCompositionEnd(aConfiguration, anArrival)
{
    var endsComposition = EndsComposition[anArrival.event.name];

    return isComposing(aConfiguration) &&
           endsComposition !== undefined &&
           !anArrival.isMarked &&
           endsComposition(aConfiguration, anArrival);
}

function requiresPreparation(aConfiguration, anArrival)
{
    return requiresActivation(aConfiguration, anArrival) || requiresCompositionEnd(aConfiguration, anArrival);
}

function forward(aConfiguration, anArrival)
{
    return {
        raisedEvents: [
            {
                name: forwarded(anArrival.event.name),
                event: anArrival.event,
                isMarked: anArrival.isMarked,
                decision: anArrival.decision
            }
        ]
    };
}

function holdDuringPreparation(aConfiguration, anArrival)
{
    return {
        state: {
            name: "Holding",
            event: anArrival.event,
            isMarked: anArrival.isMarked,
            decision: anArrival.decision
        }
    };
}

/*
    Returns the transition that holds an event and raises the internal event
    aName, which starts the preparation.
*/
function prepareBy(aName)
{
    return function(aConfiguration, anArrival)
    {
        return Object.assign(holdDuringPreparation(aConfiguration, anArrival), { raisedEvents: [{ name: aName }] });
    };
}

function endPreparation(aConfiguration)
{
    var change = forward(aConfiguration, aConfiguration.Preparation);

    change.state = { name: "Ready" };

    return change;
}

function preparationRegion()
{
    var ignore = _CPStatechartIgnore,
        admittedEvents = ForwardedEvents.map(admitted),
        holdsContextChange = function(aConfiguration)
        {
            return aConfiguration.Preparation.event.name === "ContextChanged";
        },
        isOutsidePreparation = function(aConfiguration, aResult) { return !aResult.effect.isPreparation; },
        hasNoUnsentPreparation = function(aConfiguration, aResult)
        {
            return aResult.unsentMessage === null || !aResult.unsentMessage.isPreparation;
        },
        hasRemainingMessage = function(aConfiguration, aResult)
        {
            return remainingMessage(aConfiguration, aResult) !== null;
        };

    return regionMake("Preparation", ["Ready", "Holding"], { name: "Ready" }, [
        responseSet(["Ready"], admittedEvents, [
            { when: requiresActivation, response: prepareBy("ActivationRequired") },
            { when: requiresCompositionEnd, response: prepareBy("CompositionEndRequired") },
            { response: forward }
        ]),
        responseSet(["Holding"], [admitted("ContextChanged")], [
            { when: holdsContextChange, response: holdDuringPreparation },
            { when: requiresPreparation, response: _CPStatechartImpossible },
            { response: forward }
        ]),
        responseSet(["Holding"], namesWithout(admittedEvents, [admitted("ContextChanged")]), [
            { when: requiresPreparation, response: _CPStatechartImpossible },
            { response: forward }
        ]),

        responseSet(["Holding"], resultsOf(["Comparison"]), [
            { when: isOutsidePreparation, response: ignore },
            { when: leadsToUnmarkText, response: ignore },
            { response: endPreparation }
        ]),
        responseSet(["Holding"], resultsOf(["UnmarkText"]), [
            { when: isOutsidePreparation, response: ignore },
            { when: leadsToQuery, response: ignore },
            { response: endPreparation }
        ]),
        responseSet(["Holding"], resultsOf(["Query"]), [
            { when: isOutsidePreparation, response: ignore },
            { response: endPreparation }
        ]),
        responseSet(["Holding"], failed(ElementEffects), [
            { when: hasNoUnsentPreparation, response: ignore },
            { when: hasRemainingMessage, response: ignore },
            { response: endPreparation }
        ]),
        responseSet(["Ready"], resultsOf(["Comparison", "UnmarkText", "Query"]).concat(failed(ElementEffects)),
                    [{ response: ignore }])
    ]);
}

// MARK: - Keyboard

function keyboardRegion()
{
    var isOfOtherWindow = function(aConfiguration, anArrival)
    {
        return aConfiguration.Keyboard.window !== anArrival.event.window;
    };

    return regionMake("Keyboard", ["Absent", "Present"], { name: "Absent" }, [
        responseSet(["Absent", "Present"], [forwarded("KeyboardRegained")], [
            {
                response: function(aConfiguration, anArrival)
                {
                    return { state: { name: "Present", window: anArrival.event.window } };
                }
            }
        ]),
        responseSet(["Present"], [forwarded("KeyboardLost")], [
            { when: isOfOtherWindow, response: _CPStatechartIgnore },
            { response: function() { return { state: { name: "Absent" } }; } }
        ]),
        responseSet(["Absent"], [forwarded("KeyboardLost")], [{ response: _CPStatechartIgnore }])
    ]);
}

// MARK: - InputContext

function activate(aSession, isPreparation)
{
    return {
        state: { name: "ContextActivating", session: aSession },
        effects: [
            { name: "TakeFocus", window: aSession.window },
            { name: "Comparison", session: aSession, isPreparation: isPreparation }
        ]
    };
}

function suspend(aConfiguration)
{
    return {
        state: { name: "ContextSuspended", session: currentSession(aConfiguration) },
        raisedEvents: [{ name: "ContextSuspended" }]
    };
}

function changeContext(aConfiguration, anArrival)
{
    var event = anArrival.event,
        session = event.session;

    if (event.context === "None")
        return {
            state: { name: "NoContext" },
            effects: isContextOfTextView(aConfiguration) ?
                         [{ name: "ReleaseFocus", window: currentSession(aConfiguration).window }] : []
        };

    if (event.context === "Native")
        return { state: { name: "ContextNative", session: session } };

    if (hasKeyboardFocus(aConfiguration, session))
        return activate(session, false);

    return { state: { name: "ContextSuspended", session: session } };
}

function compare(aConfiguration)
{
    return { effects: [cleanupMessage(aConfiguration, "Comparison", false)] };
}

/*
    Returns the effects that synchronize the element with the value of a
    comparison or query: position only during a composition; otherwise text,
    selection, and position.
*/
function synchronization(aConfiguration, aResult)
{
    var session = currentSession(aConfiguration),
        value = aResult.value,
        position = { name: "PositionElement", window: session.window, rect: value.rect };

    if (isComposing(aConfiguration))
        return [position];

    return [
        { name: "RestoreElement", window: session.window, text: value.text, selection: value.selection },
        position
    ];
}

function synchronize(aConfiguration, aResult)
{
    return { effects: synchronization(aConfiguration, aResult) };
}

/*
    Continues the cleanup with the message aName, which belongs to a preparation
    if the message of aResult does.
*/
function continueWith(aName)
{
    return function(aConfiguration, aResult)
    {
        return { effects: [cleanupMessage(aConfiguration, aName, aResult.effect.isPreparation)] };
    };
}

/*
    Returns a transition with the effects of aTransition that enters
    ContextActive.
*/
function activeAfter(aTransition)
{
    return function(aConfiguration, aResult)
    {
        var change = aTransition(aConfiguration, aResult);

        change.state = { name: "ContextActive", session: currentSession(aConfiguration) };

        return change;
    };
}

/*
    Suspends the context and sends unmarkText. During a composition, the
    Composition region sends unmarkText in response to ContextSuspended.
*/
function suspendAfterComparison(aConfiguration, aResult)
{
    var change = suspend(aConfiguration);

    if (!isComposing(aConfiguration))
        change.effects = [cleanupMessage(aConfiguration, "UnmarkText", aResult.effect.isPreparation)];

    return change;
}

function performRemainingEffects(aConfiguration, aResult)
{
    var message = remainingMessage(aConfiguration, aResult),
        effects = aResult.unperformedBrowserEffects.filter(function(anEffect)
        {
            return ElementEffects.indexOf(anEffect.name) === -1;
        });

    return { effects: message ? effects.concat(message) : effects };
}

function suspendAndPerformRemainingEffects(aConfiguration, aResult)
{
    return Object.assign(suspend(aConfiguration), performRemainingEffects(aConfiguration, aResult));
}

function inputContextRegion()
{
    var ignore = _CPStatechartIgnore,
        states = ["NoContext", "ContextNative", "ContextSuspended", "ContextActivating", "ContextActive"],
        inactive = ["NoContext", "ContextNative", "ContextSuspended", "ContextActivating"],
        isOfEndedSession = function(aConfiguration, aResult)
        {
            return !concernsCurrentContext(aConfiguration, aResult);
        },
        isWithoutComposition = function(aConfiguration, aResult)
        {
            return concernsCurrentContext(aConfiguration, aResult) && !isComposing(aConfiguration);
        },
        isChangedElement = function(aConfiguration, anArrival)
        {
            return isFromContextWindow(aConfiguration, anArrival) && !isComposing(aConfiguration);
        },
        activateContext = function(aConfiguration) { return activate(currentSession(aConfiguration), false); },
        prepareContext = function(aConfiguration) { return activate(currentSession(aConfiguration), true); },
        takeFocus = function(aConfiguration, anArrival)
        {
            return { effects: [{ name: "TakeFocus", window: anArrival.event.window }] };
        },
        refuseAndCompare = function(aConfiguration, anArrival)
        {
            return { effects: refusal(anArrival).concat(compare(aConfiguration).effects) };
        },
        reportRejection = function(aConfiguration, aResult) { return { effects: [reportRefusal(aResult.effect)] }; };

    return regionMake("InputContext", states, { name: "NoContext" }, [
        responseSet(states, [forwarded("ContextChanged")], [
            { when: isSameContext, response: ignore },
            { response: changeContext }
        ]),

        responseSet(["ContextSuspended"], ["ActivationRequired"], [{ response: prepareContext }]),
        responseSet(namesWithout(states, ["ContextSuspended"]), ["ActivationRequired"],
                    [{ response: _CPStatechartImpossible }]),

        responseSet(["ContextSuspended"], [forwarded("KeyboardRegained")], [
            { when: isFromContextWindow, response: activateContext },
            { response: ignore }
        ]),
        responseSet(["ContextActivating", "ContextActive"], [forwarded("KeyboardRegained")], [
            { when: isFromContextWindow, response: ignore },
            { response: suspend }
        ]),
        responseSet(["NoContext", "ContextNative"], [forwarded("KeyboardRegained")], [{ response: ignore }]),

        responseSet(["ContextActivating", "ContextActive"], [forwarded("KeyboardLost")], [
            { when: isFromContextWindow, response: suspend },
            { response: ignore }
        ]),
        responseSet(["NoContext", "ContextNative", "ContextSuspended"], [forwarded("KeyboardLost")],
                    [{ response: ignore }]),

        responseSet(["ContextActive"], [forwarded("TextViewChanged")], [{ response: compare }]),
        responseSet(["ContextActive"], [forwarded("ElementLostFocus")], [
            { when: isFromContextWindow, response: takeFocus },
            { response: ignore }
        ]),
        responseSet(["ContextActive"], [forwarded("ElementChanged")], [
            { when: isChangedElement, response: refuseAndCompare },
            { response: ignore }
        ]),
        responseSet(inactive, ["TextViewChanged", "ElementLostFocus", "ElementChanged"].map(forwarded),
                    [{ response: ignore }]),

        // MARK: Cleanup

        responseSet(["ContextActive"], completed(["InsertText", "SetMarkedText"]), [
            { when: isOfEndedSession, response: ignore },
            { response: compare }
        ]),
        responseSet(["ContextActive"], failed(Edits.concat(ApplicationMessages)), [
            { when: isWithoutComposition, response: compare },
            { response: ignore }
        ]),
        responseSet(inactive,
                    completed(["InsertText", "SetMarkedText"]).concat(failed(Edits), failed(ApplicationMessages)),
                    [{ response: ignore }]),
        responseSet(states, rejected(Edits), [{ response: reportRejection }]),

        responseSet(["ContextActivating"], completed(["Comparison"]), [
            { when: isOfEndedSession, response: ignore },
            { when: leadsToUnmarkText, response: activeAfter(continueWith("UnmarkText")) },
            { response: activeAfter(synchronize) }
        ]),
        responseSet(["ContextActive"], completed(["Comparison"]), [
            { when: isOfEndedSession, response: ignore },
            { when: leadsToUnmarkText, response: continueWith("UnmarkText") },
            { response: synchronize }
        ]),
        responseSet(["ContextActivating", "ContextActive"], failed(["Comparison"]), [
            { when: isOfEndedSession, response: ignore },
            { response: suspendAfterComparison }
        ]),
        responseSet(["ContextSuspended"], completed(["Comparison"]).concat(failed(["Comparison"])), [
            { when: leadsToUnmarkText, response: continueWith("UnmarkText") },
            { response: ignore }
        ]),
        responseSet(["NoContext", "ContextNative"], completed(["Comparison"]).concat(failed(["Comparison"])),
                    [{ response: ignore }]),

        responseSet(["ContextActive"], resultsOf(["UnmarkText"]), [
            { when: leadsToQuery, response: continueWith("Query") },
            { response: ignore }
        ]),
        responseSet(["ContextActive"], completed(["Query"]), [
            { when: isOfEndedSession, response: ignore },
            { response: synchronize }
        ]),
        responseSet(["ContextActive"], failed(["Query"]), [
            { when: isOfEndedSession, response: ignore },
            { response: suspend }
        ]),
        responseSet(inactive, resultsOf(["UnmarkText"]).concat(completed(["Query"]), failed(["Query"])),
                    [{ response: ignore }]),

        responseSet(states, failed(ElementEffects), [
            { when: suspendsContext, response: suspendAndPerformRemainingEffects },
            { response: performRemainingEffects }
        ]),
        responseSet(states, failed(InfallibleEffects), [{ response: _CPStatechartImpossible }])
    ]);
}

// MARK: - Shared names

_CPInputManagerStatechartContext = Object.freeze({ preparationRegion, keyboardRegion, inputContextRegion });
