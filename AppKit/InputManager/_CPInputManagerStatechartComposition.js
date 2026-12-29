/*
 *  _CPInputManagerStatechartComposition.js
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
    Region of the input manager's statechart:

    Composition                 Text being composed by the browser.
*/

var {
    ForwardedEvents, Edits, ApplicationMessages,
    forwarded, namesWithout, completed, failed,
    responseSet, regionMake,
    currentSession, isContextActive, isComposing, hasEnded,
    isFromContextWindow,
    decide, refusal, refuse, refusalOfComposition, cleanupMessage,
    concernsCurrentContext, leadsToUnmarkText
} = _CPInputManagerStatechartCommon;

// MARK: - Composition

function endedComposition(effects)
{
    return { state: { name: "None" }, effects: effects };
}

function endCompositionEffect(aConfiguration)
{
    return { name: "EndComposition", window: currentSession(aConfiguration).window };
}

/*
    Returns the transition that ends a composition with EndComposition and
    unmarkText.
*/
function endComposition(isPreparation)
{
    return function(aConfiguration)
    {
        return endedComposition([
            endCompositionEffect(aConfiguration),
            cleanupMessage(aConfiguration, "UnmarkText", isPreparation)
        ]);
    };
}

function canBeginComposition(aConfiguration, anArrival)
{
    var claim = aConfiguration.KeyClaim;

    return isContextActive(aConfiguration) &&
           isFromContextWindow(aConfiguration, anArrival) &&
           claim.name !== "Declined" &&
           !(claim.name === "Claimed" && hasEnded(aConfiguration, claim.session));
}

/*
    Begins a composition. Sends unmarkText for a previous composition, which the
    browser has already ended.
*/
function beginComposition(aConfiguration)
{
    return {
        state: {
            name: "Composing",
            text: "",
            selection: null,
            replacementRange: aConfiguration.Composition.range || null
        },
        effects: isComposing(aConfiguration) ? [cleanupMessage(aConfiguration, "UnmarkText", false)] : []
    };
}

/*
    Sends the marked text. The range is replaced by the first message only.
*/
function setMarkedText(aConfiguration, aText, aSelection)
{
    return {
        state: { name: "Composing", text: aText, selection: aSelection, replacementRange: null },
        effects: [
            {
                name: "SetMarkedText",
                session: currentSession(aConfiguration),
                text: aText,
                selection: aSelection,
                replacementRange: aConfiguration.Composition.replacementRange
            }
        ]
    };
}

function finishComposition(aConfiguration, anArrival)
{
    return endedComposition([
        {
            name: "InsertText",
            session: currentSession(aConfiguration),
            text: anArrival.event.text,
            replacementRange: aConfiguration.Composition.replacementRange
        }
    ]);
}

/*
    Refuses text from outside the current composition. Sends the comparison if
    the context is active.
*/
function refuseCompositionText(aConfiguration, anArrival)
{
    var effects = refusal(anArrival);

    if (isContextActive(aConfiguration))
        effects.push(cleanupMessage(aConfiguration, "Comparison", false));

    return { effects: effects };
}

function compositionRegion()
{
    var ignore = _CPStatechartIgnore,
        impossible = _CPStatechartImpossible,
        notComposing = ["None", "Announced"],
        canAnnounce = function(aConfiguration, anArrival)
        {
            return isContextActive(aConfiguration) && isFromContextWindow(aConfiguration, anArrival);
        },
        announce = function(aConfiguration, anArrival)
        {
            return {
                state: { name: "Announced", range: anArrival.event.range },
                effects: decide(anArrival, "PreventDefault")
            };
        },
        refuseComposition = function(aConfiguration, anArrival)
        {
            return { effects: refusalOfComposition(anArrival.event) };
        },
        endAnnouncement = function() { return { state: { name: "None" } }; },
        endAnnouncementAnd = function(aTransition)
        {
            return function(aConfiguration, anArrival)
            {
                return Object.assign(aTransition(aConfiguration, anArrival), { state: { name: "None" } });
            };
        },
        changeText = function(aConfiguration, anArrival)
        {
            return setMarkedText(aConfiguration, anArrival.event.text, anArrival.event.selection);
        },
        changeSelection = function(aConfiguration, anArrival)
        {
            return setMarkedText(aConfiguration, aConfiguration.Composition.text, anArrival.event.selection);
        },
        discard = function(aConfiguration)
        {
            return endedComposition([
                endCompositionEffect(aConfiguration),
                cleanupMessage(aConfiguration, "Comparison", false)
            ]);
        },
        endInBrowser = function(aConfiguration) { return endedComposition([endCompositionEffect(aConfiguration)]); },
        unmarkText = function(aConfiguration)
        {
            return endedComposition([cleanupMessage(aConfiguration, "UnmarkText", false)]);
        },
        compositionEvents = ["Recompose", "CompositionStart", "CompositionText", "CompositionSelection",
                             "CompositionEnd", "CompositionDiscarded"];

    return regionMake("Composition", ["None", "Announced", "Composing"], { name: "None" }, [
        responseSet(notComposing, [forwarded("Recompose")], [
            { when: canAnnounce, response: announce },
            { response: endAnnouncementAnd(refuse) }
        ]),
        responseSet(["Composing"], [forwarded("Recompose")], [
            { when: isFromContextWindow, response: impossible },
            { response: refuse }
        ]),

        responseSet(notComposing, [forwarded("CompositionStart")], [
            { when: canBeginComposition, response: beginComposition },
            { response: endAnnouncementAnd(refuseComposition) }
        ]),
        responseSet(["Composing"], [forwarded("CompositionStart")], [
            { when: canBeginComposition, response: beginComposition },
            { when: isFromContextWindow, response: impossible },
            { response: refuseComposition }
        ]),

        responseSet(notComposing, [forwarded("CompositionText"), forwarded("CompositionEnd")],
                    [{ response: endAnnouncementAnd(refuseCompositionText) }]),
        responseSet(["Composing"], [forwarded("CompositionText")], [
            { when: isFromContextWindow, response: changeText },
            { response: refuseCompositionText }
        ]),
        responseSet(["Composing"], [forwarded("CompositionEnd")], [
            { when: isFromContextWindow, response: finishComposition },
            { response: refuseCompositionText }
        ]),

        responseSet(notComposing, [forwarded("CompositionSelection")], [{ response: ignore }]),
        responseSet(["Composing"], [forwarded("CompositionSelection")], [
            { when: isFromContextWindow, response: changeSelection },
            { response: ignore }
        ]),

        responseSet(["None"], [forwarded("CompositionDiscarded")], [{ response: ignore }]),
        responseSet(["Announced"], [forwarded("CompositionDiscarded")], [{ response: endAnnouncement }]),
        responseSet(["Composing"], [forwarded("CompositionDiscarded")], [{ response: discard }]),

        responseSet(["Announced"], namesWithout(ForwardedEvents, compositionEvents).map(forwarded),
                    [{ response: endAnnouncement }]),
        responseSet(["None", "Composing"], namesWithout(ForwardedEvents, compositionEvents).map(forwarded),
                    [{ response: ignore }]),

        responseSet(notComposing, ["CompositionEndRequired"], [{ response: impossible }]),
        responseSet(["Composing"], ["CompositionEndRequired"], [{ response: endComposition(true) }]),

        responseSet(["None"], ["ContextSuspended"], [{ response: ignore }]),
        responseSet(["Announced"], ["ContextSuspended"], [{ response: endAnnouncement }]),
        responseSet(["Composing"], ["ContextSuspended"], [{ response: unmarkText }]),

        // MARK: Cleanup

        responseSet(["Composing"], completed(["Comparison"]), [
            { when: leadsToUnmarkText, response: endInBrowser },
            { response: ignore }
        ]),
        responseSet(["Composing"], failed(Edits.concat(ApplicationMessages)), [
            { when: concernsCurrentContext, response: endComposition(false) },
            { response: ignore }
        ]),
        responseSet(notComposing, completed(["Comparison"]).concat(failed(Edits), failed(ApplicationMessages)),
                    [{ response: ignore }])
    ]);
}

// MARK: - Shared names

_CPInputManagerStatechartComposition = Object.freeze({ compositionRegion });
