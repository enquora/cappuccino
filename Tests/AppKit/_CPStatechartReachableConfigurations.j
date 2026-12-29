/*
 *  _CPStatechartReachableConfigurations.j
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
@import <AppKit/_CPStatechartKernel.js>

/*
    Sentinel thrown to simulate a failed effect. Any other error is recorded as
    a fault.
*/
var SimulatedFailure = new Error("simulated failure");

/*
    Name of the region added to the statechart under test to count the steps of
    each top-level handleEvent call, including steps for events delivered during
    an effect.
*/
var StepCounter = "StepCounter",
    NoSteps = { name: "Counting", count: 0 };

/*
    Compares the properties of aValue with those listed for its name. Returns a
    description of the mismatch, or null. aKind is "state", "event", or
    "effect".
*/
var defectOfProperties = function(aValue, aKind, listedProperties)
{
    var expected = (listedProperties[aValue.name] || []).slice().sort().join(", "),
        actual = Object.keys(aValue).filter(function(aKey) { return aKey !== "name"; }).sort().join(", ");

    if (actual === expected)
        return null;

    return aKind + " " + aValue.name + " has the properties [" + actual + "], but [" + expected + "] are listed";
};

/*
    Returns the StepCounter region. It must be the first region so that it
    responds before all others. Its transitions throw if the properties of an
    event do not match those listed or if a call exceeds maximumSteps steps.
*/
var stepCounterRegion = function(aDescription, eventProperties, maximumSteps)
{
    var checkEvent = function(aConfiguration, anEvent)
        {
            var defect = defectOfProperties(anEvent, "event", eventProperties);

            if (defect)
                throw new Error(defect);

            return {};
        },
        countStep = function(aConfiguration)
        {
            var count = aConfiguration[StepCounter].count;

            if (count === maximumSteps)
                throw new Error("the call does not return within " + maximumSteps + " steps");

            return { state: { name: "Counting", count: count + 1 } };
        },
        checkEventAndCountStep = function(aConfiguration, anEvent)
        {
            checkEvent(aConfiguration, anEvent);

            return countStep(aConfiguration);
        },
        results = _CPStatechartEventNames(aDescription).filter(function(anEventName)
        {
            return aDescription.events.indexOf(anEventName) === -1 &&
                   aDescription.internalEvents.indexOf(anEventName) === -1;
        });

    return {
        name: StepCounter,
        states: ["Counting"],
        initialState: NoSteps,
        responses: [
            { states: ["Counting"], events: aDescription.events, choices: [{ response: checkEventAndCountStep }] },
            { states: ["Counting"], events: results, choices: [{ response: countStep }] },
            { states: ["Counting"], events: aDescription.internalEvents, choices: [{ response: checkEvent }] }
        ]
    };
};

/*
    Tests a statechart exhaustively in every configuration reachable through
    the permitted actions. In each configuration, every permitted event is
    delivered once per combination of permitted effect results.

    Test (aTest, plain object)
        description         Statechart description as defined in
                            _CPStatechart.js.
        properties          { states, events, effects }; each maps names to
                            arrays of property names. A value must have exactly
                            the properties listed for its name, plus "name".
                            Unlisted names permit no additional properties.
        initialHistory      Test-defined data recorded along a path (e.g., the
                            number of delivered events); passed to actions and
                            invariants.
        historyAtRest       Optional function(history) -> history; replaces the
                            history when a top-level call returns (e.g., to
                            restore a limit that applies to each call).
        variant             Optional function(configuration, browserEffects,
                            message) -> array of numbers, evaluated after each
                            step. Must decrease lexicographically with every
                            step caused by a result, unless an event was
                            delivered since the step that emitted the effect.
        redeliveredEvents   Optional array of external event names; steps that
                            follow these events remain subject to the variant
                            check.
        actions             function(history, configuration, effect) -> array
                            of permitted actions. effect is the effect being
                            performed, or null between top-level calls.
        invariants          Array of invariants.
        maximumCalls        Limit on top-level handleEvent calls.
        maximumSteps        Limit on steps per top-level call.

    Action (plain object); an omitted history leaves the history unchanged
        { event, history }  Delivers the event. During an effect, actions is
                            then called again for the same effect. An error
                            thrown by the event does not fail the effect.
        { fails, history }  Fails the effect; fails must be true.
        { value, history }  Completes the effect; value is the value of a
                            message.

    Invariant (plain object)
        name                Label used in fault reports.
        holds               function(configuration, history) -> boolean; false
                            reports a violation.
        isAtRest            If true, checked only after a top-level call
                            returns; if false, also checked after every step.

    Result (object)
        configurations      Reachable configurations at rest; one entry per
                            distinct (configuration, history) pair.
        numberOfCalls       Number of top-level handleEvent calls.
        faults              One string per distinct fault: the first line
                            describes the fault, the remaining lines list the
                            events and effects leading to it.

    Faults are invariant violations, errors, property mismatches, variants that
    do not decrease, and exceeded limits. Only the first fault of each top-level
    call is recorded, and the configuration in which that call ends is not
    visited.

    Configurations and histories are compared as JSON strings and must contain
    only null, booleans, finite numbers, strings, arrays, plain objects, and
    class instances with distinct JSON strings.
*/
function _CPStatechartReachableConfigurations(aTest)
{
    var description = aTest.description,
        visits = [],                    // Reachable configurations, each with its history and path.
        knownKeys = new Set(),
        pathsToFaults = new Map(),
        numberOfCalls = 0,

        /*
            State of the current top-level call. path lists all events and
            effects since the initial configuration. chosenIndices holds the
            index selected from each array that actions returns during an
            effect.
        */
        kernel = null,
        history = aTest.initialHistory,
        path = [],
        chosenIndices = [],
        numberOfChoices = 0,
        hasFault = false;

    var addFault = function(aText)
    {
        if (!hasFault && !pathsToFaults.has(aText))
            pathsToFaults.set(aText, path.slice());

        hasFault = true;
    };

    var addError = function(anError)
    {
        if (anError !== SimulatedFailure)
            addFault(String(anError && anError.message || anError));
    };

    var checkProperties = function(aValue, aKind, listedProperties)
    {
        var defect = defectOfProperties(aValue, aKind, listedProperties);

        if (defect)
            addFault(defect);
    };

    var checkConfiguration = function(aConfiguration, isAtRest)
    {
        description.regions.forEach(function(aRegion)
        {
            checkProperties(aConfiguration[aRegion.name], "state", aTest.properties.states);
        });

        aTest.invariants.forEach(function(anInvariant)
        {
            if ((isAtRest || !anInvariant.isAtRest) && !anInvariant.holds(aConfiguration, history))
                addFault("violated: " + anInvariant.name);
        });
    };

    /*
        Every step is followed by a browser effect, a message validity check,
        or the return of handleEvent. Checking the configuration at each of
        these points covers every step.
    */
    var statechart = _CPStatechartMake({
        regions: [
            stepCounterRegion(description, aTest.properties.events, aTest.maximumSteps)
        ].concat(description.regions),
        events: description.events,
        internalEvents: description.internalEvents,
        browserEffects: description.browserEffects,
        messages: description.messages,
        isValidMessage: function(aConfiguration, aMessage)
        {
            checkConfiguration(aConfiguration, false);
            checkProperties(aMessage, "effect", aTest.properties.effects);

            return description.isValidMessage(aConfiguration, aMessage);
        }
    });

    /*
        Statechart passed to the kernel. Its step function also checks the
        variant. variantsOfEffects maps each emitted effect to the variant of
        its step and the number of events delivered up to that step.
    */
    var redeliveredEvents = aTest.redeliveredEvents || [],
        variantsOfEffects = new WeakMap(),
        numberOfDeliveredEvents = 0;

    var isLess = function(aVariant, otherVariant)
    {
        var index = 0;

        while (index < aVariant.length && aVariant[index] === otherVariant[index])
            index++;

        return index < aVariant.length && aVariant[index] < otherVariant[index];
    };

    var stepWithVariantCheck = function(aConfiguration, anEvent)
    {
        var isExternal = statechart.isEventFromOutside(anEvent),
            step = statechart.step(aConfiguration, anEvent),
            variant = aTest.variant(step.configuration, step.browserEffects, step.message);

        if (isExternal && redeliveredEvents.indexOf(anEvent.name) === -1)
            numberOfDeliveredEvents++;

        if (!isExternal)
        {
            var previous = variantsOfEffects.get(anEvent.effect);

            if (previous.numberOfDeliveredEvents === numberOfDeliveredEvents && !isLess(variant, previous.variant))
                addFault("the variant does not decrease: " + anEvent.name + ", [" + previous.variant.join(", ") +
                         "], [" + variant.join(", ") + "]");
        }

        step.browserEffects.concat(step.message || []).forEach(function(anEffect)
        {
            variantsOfEffects.set(anEffect, { variant: variant, numberOfDeliveredEvents: numberOfDeliveredEvents });
        });

        return step;
    };

    var checkedStatechart = Object.assign({}, statechart, aTest.variant ? { step: stepWithVariantCheck } : {});

    var deliverEvent = function(anAction)
    {
        path.push("event " + anAction.event.name);
        history = anAction.history || history;

        try
        {
            kernel.handleEvent(anAction.event);
        }
        catch (anError)
        {
            addError(anError);
        }
    };

    /*
        Returns the next index in chosenIndices, appending 0 if none remains.
    */
    var nextIndex = function(aCount)
    {
        if (numberOfChoices === chosenIndices.length)
            chosenIndices.push({ index: 0, count: aCount });

        return chosenIndices[numberOfChoices++].index;
    };

    /*
        Advances chosenIndices to the next combination. Returns false if all
        combinations are exhausted.
    */
    var advanceIndices = function()
    {
        var last = chosenIndices.length - 1;

        while (last >= 0 && chosenIndices[last].index + 1 === chosenIndices[last].count)
        {
            chosenIndices.pop();
            last--;
        }

        if (last < 0)
            return false;

        chosenIndices[last].index++;

        return true;
    };

    /*
        Executes actions until one completes or fails the effect. Returns the
        effect's value. After a fault, the effect completes without further
        actions.
    */
    var performEffect = function(anEffect)
    {
        path.push("effect " + anEffect.name);

        while (!hasFault)
        {
            var actions = aTest.actions(history, kernel.configuration(), anEffect);

            if (actions.length === 0)
            {
                addFault("no action is defined for " + anEffect.name);
                break;
            }

            var action = actions[nextIndex(actions.length)];

            if (action.event)
            {
                deliverEvent(action);
                checkConfiguration(kernel.configuration(), false);
                continue;
            }

            history = action.history || history;

            if (action.fails)
            {
                path.push("failure");

                throw SimulatedFailure;
            }

            return action.value;
        }

        return undefined;
    };

    var functions = {
        performBrowserEffect: function(anEffect)
        {
            checkConfiguration(kernel.configuration(), false);
            checkProperties(anEffect, "effect", aTest.properties.effects);
            performEffect(anEffect);
        },
        sendMessage: performEffect,
        reportError: addError
    };

    /*
        Checks a configuration at rest. Appends it to visits if the call has no
        fault and the (configuration, history) pair is new.
    */
    var addVisit = function(aConfiguration)
    {
        checkConfiguration(aConfiguration, true);

        if (aTest.historyAtRest)
            history = aTest.historyAtRest(history);

        var configuration = Object.assign({}, aConfiguration);

        delete configuration[StepCounter];

        var key = JSON.stringify([configuration, history]);

        if (hasFault || knownKeys.has(key))
            return;

        knownKeys.add(key);
        visits.push({ configuration: configuration, history: history, path: path });
    };

    /*
        Delivers the event of anAction in the configuration of aVisit, once per
        combination of effect results. Returns false if maximumCalls is
        reached first.
    */
    var tryAllResults = function(aVisit, anAction)
    {
        var states = Object.assign({}, aVisit.configuration);

        states[StepCounter] = NoSteps;
        chosenIndices = [];

        do
        {
            history = aVisit.history;
            path = aVisit.path.slice();
            numberOfChoices = 0;
            hasFault = false;

            if (numberOfCalls === aTest.maximumCalls)
            {
                addFault("incomplete: the limit of " + aTest.maximumCalls + " calls was reached");

                return false;
            }

            numberOfCalls++;
            kernel = _CPStatechartKernelMake(checkedStatechart, states, functions);

            deliverEvent(anAction);
            addVisit(kernel.configuration());
        }
        while (advanceIndices());

        return true;
    };

    addVisit(statechart.initialConfiguration);

    /*
        tryAllResults appends to visits; the loop must re-evaluate its length
        on each iteration.
    */
    var isComplete = true;

    for (var i = 0; isComplete && i < visits.length; i++)
        isComplete = aTest.actions(visits[i].history, visits[i].configuration, null).every(function(anAction)
        {
            return tryAllResults(visits[i], anAction);
        });

    return {
        configurations: visits.map(function(aVisit) { return aVisit.configuration; }),
        numberOfCalls: numberOfCalls,
        faults: Array.from(pathsToFaults, function(aFault) { return [aFault[0]].concat(aFault[1]).join("\n    "); })
    };
}
