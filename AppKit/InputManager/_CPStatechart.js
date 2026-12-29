/*
 *  _CPStatechart.js
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-28.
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
    Defines the statechart constants, description validator, and constructor.
    _CPStatechartKernel.js contains the execution engine.

    The framework loader evaluates this file as a function body: undeclared
    assignments bind to globals; declared bindings remain file-local.

    States, events, and effects are plain objects (Object.prototype) carrying
    a "name" property declared in the statechart description plus optional
    payload fields (e.g., { name: "Push", force: 2 }).

    A configuration is a plain object mapping each region name to its current
    state object.

    A region's response to an event is a transition function or a sentinel:

    _CPStatechartIgnore         No-op.
    _CPStatechartImpossible     Invalid event; aborts the step as an error.

    A transition, function(configuration, event), is pure and returns a plain
    object with optional fields:

        state               Replacement state object for the region.
        raisedEvents        Array of internal events to enqueue.
        effects             Array of browser effects and messages.

    Description (plain object)
        regions             Regions in event-dispatch order.
        events              External event names.
        internalEvents      Internal event names; a handler for entry i may
                            raise only events at index > i.
        browserEffects      Browser effect names.
        messages            Message names.
        isValidMessage      function(configuration, message) -> boolean; false
                            rejects the message.

    Region
        name                Region name.
        states              State names.
        initialState        Initial state object (not a name).
        responses           Response sets partitioning (state, event) pairs.

    Response set
        states              Applicable state names.
        events              Applicable event names.
        choices             Ordered choices; first truthy guard wins.

    Choice
        when                Guard function(configuration, event); required on
                            all choices except the final default.
        response            Transition or sentinel.
*/
_CPStatechartIgnore = "ignore";
_CPStatechartImpossible = "impossible";

/*
    Return the names of result events. A message completes, is rejected, or
    fails; a browser effect produces a result only on failure.
*/
_CPStatechartCompleted = function(aMessageName)
{
    return "Completed " + aMessageName;
};

_CPStatechartRejected = function(aMessageName)
{
    return "Rejected " + aMessageName;
};

_CPStatechartFailed = function(anEffectName)
{
    return "Failed " + anEffectName;
};

/*
    Returns all event names of a description: external, result, and internal
    events. Every region must define a response to each of them in every state.
*/
_CPStatechartEventNames = function(aDescription)
{
    return aDescription.events.concat(
        aDescription.messages.map(_CPStatechartCompleted),
        aDescription.messages.map(_CPStatechartRejected),
        aDescription.messages.map(_CPStatechartFailed),
        aDescription.browserEffects.map(_CPStatechartFailed),
        aDescription.internalEvents);
};

// MARK: - Values

/*
    Registry of the copies created by _CPStatechartImmutableCopy.
*/
var ImmutableCopies = new WeakSet();

function isPlainObject(aValue)
{
    return aValue !== null && typeof aValue === "object" && Object.getPrototypeOf(aValue) === Object.prototype;
}

/*
    Recursively copies and freezes arrays and plain objects. Returns all other
    values, including class instances, unchanged. Copies registered in
    ImmutableCopies are immutable and are also returned unchanged.
*/
_CPStatechartImmutableCopy = function(aValue)
{
    var isArray = Array.isArray(aValue),
        copy;

    if (!isArray && !isPlainObject(aValue) || ImmutableCopies.has(aValue))
        return aValue;

    if (isArray)
        copy = aValue.map(function(anElement) { return _CPStatechartImmutableCopy(anElement); });
    else
    {
        copy = {};

        Object.keys(aValue).forEach(function(aKey)
        {
            copy[aKey] = _CPStatechartImmutableCopy(aValue[aKey]);
        });
    }

    ImmutableCopies.add(Object.freeze(copy));

    return copy;
};

/*
    Returns the label for aValue in error messages.
*/
function nameOfValue(aValue)
{
    return isPlainObject(aValue) ? aValue.name : "a value that is not a plain object";
}

// MARK: - Defects of a description

function addRepeatedNames(names, aPlace, defects)
{
    names.forEach(function(aName, anIndex)
    {
        if (names.indexOf(aName) !== anIndex)
            defects.push(aPlace + aName + ": defined twice");
    });
}

function hasResponse(aChoice)
{
    return typeof aChoice.response === "function" ||
           aChoice.response === _CPStatechartIgnore ||
           aChoice.response === _CPStatechartImpossible;
}

function addDefectsOfChoices(choices, aPlace, defects)
{
    var lastIndex = choices.length - 1;

    if (choices.length === 0)
    {
        defects.push(aPlace + ": no choices");
        return;
    }

    if (choices[lastIndex].when)
        defects.push(aPlace + ": the last choice has a guard");

    if (choices.some(function(aChoice, anIndex) { return !aChoice.when && anIndex < lastIndex; }))
        defects.push(aPlace + ": a choice without a guard precedes another");

    if (!choices.every(hasResponse))
        defects.push(aPlace + ": a choice has no response");
}

function addDefectsOfRegion(aRegion, eventNames, defects)
{
    var place = aRegion.name + ", ",
        eventsOfStates = new Map();     // State name -> set of event names with a response.

    aRegion.states.forEach(function(aStateName) { eventsOfStates.set(aStateName, new Set()); });

    addRepeatedNames(aRegion.states, place, defects);

    if (!eventsOfStates.has(aRegion.initialState.name))
        defects.push(place + aRegion.initialState.name + ": unknown initial state");

    aRegion.responses.forEach(function(aSet)
    {
        addDefectsOfChoices(aSet.choices, place + aSet.states.join("/") + ", " + aSet.events.join("/"), defects);

        aSet.events.forEach(function(anEventName)
        {
            if (eventNames.indexOf(anEventName) === -1)
                defects.push(place + anEventName + ": unknown event");
        });

        aSet.states.forEach(function(aStateName)
        {
            var eventsOfState = eventsOfStates.get(aStateName);

            if (!eventsOfState)
            {
                defects.push(place + aStateName + ": unknown state");
                return;
            }

            aSet.events.forEach(function(anEventName)
            {
                if (eventsOfState.has(anEventName))
                    defects.push(place + aStateName + ", " + anEventName + ": two sets");

                eventsOfState.add(anEventName);
            });
        });
    });

    eventsOfStates.forEach(function(eventsOfState, aStateName)
    {
        eventNames.forEach(function(anEventName)
        {
            if (!eventsOfState.has(anEventName))
                defects.push(place + aStateName + ", " + anEventName + ": no response");
        });
    });
}

/*
    Validates a description. Returns an array with one string per defect; the
    array is empty if the description is complete, unambiguous, and free of
    undeclared or duplicate names.
*/
_CPStatechartDefects = function(aDescription)
{
    var defects = [],
        eventNames = _CPStatechartEventNames(aDescription);

    addRepeatedNames(eventNames, "", defects);
    addRepeatedNames(aDescription.regions.map(function(aRegion) { return aRegion.name; }), "", defects);

    if (typeof aDescription.isValidMessage !== "function")
        defects.push("isValidMessage: not a function");

    aDescription.regions.forEach(function(aRegion) { addDefectsOfRegion(aRegion, eventNames, defects); });

    return defects;
};

// MARK: - Statechart

/*
    Shared immutable defaults: NoChange is the result of an ignored event;
    NoValues replaces an omitted raisedEvents or effects array.
*/
var NoChange = Object.freeze({}),
    NoValues = Object.freeze([]);

/*
    Creates a statechart from a description. Throws an error listing all
    defects if the description is invalid.

    Statechart (frozen object; all functions are pure)
        initialConfiguration        Initial configuration.
        configurationWithStates     function(states) -> configuration; states
                                    maps each region name to a state object.
                                    Throws on an undeclared state.
        isEventFromOutside          function(value) -> boolean; true if value
                                    is an external event.
        isValidMessage              function(configuration, message) ->
                                    boolean; false rejects the message.
        step                        function(configuration, event) -> step;
                                    event is an external or result event.
                                    Throws on any error in the step.

    Step (object)
        configuration               Resulting configuration.
        browserEffects              Browser effects in execution order.
        message                     Message, or null.
*/
_CPStatechartMake = function(aDescription)
{
    var description = _CPStatechartImmutableCopy(aDescription),
        defects = _CPStatechartDefects(description);

    if (defects.length > 0)
        throw new Error("The statechart has defects:\n" + defects.join("\n"));

    var eventsFromOutside = new Set(description.events),
        browserEffectNames = new Set(description.browserEffects),
        messageNames = new Set(description.messages),
        stateNames = new Map(),     // Region name -> set of state names.
        positions = new Map(),      // Event name -> 1-based position in internalEvents; 0 for all other events.
        responders = new Map(),     // Event name -> regions that do not ignore the event in every state.
        initialStates = {};

    _CPStatechartEventNames(description).forEach(function(anEventName)
    {
        positions.set(anEventName, description.internalEvents.indexOf(anEventName) + 1);
        responders.set(anEventName, []);
    });

    description.regions.forEach(function(aRegion)
    {
        stateNames.set(aRegion.name, new Set(aRegion.states));
        initialStates[aRegion.name] = aRegion.initialState;

        aRegion.responses.forEach(function(aSet)
        {
            if (aSet.choices.length === 1 && aSet.choices[0].response === _CPStatechartIgnore)
                return;

            aSet.events.forEach(function(anEventName)
            {
                var respondersToEvent = responders.get(anEventName),
                    responder = respondersToEvent[respondersToEvent.length - 1];

                if (!responder || responder.regionName !== aRegion.name)
                {
                    responder = { regionName: aRegion.name, choices: new Map() };   // State name -> choices.
                    respondersToEvent.push(responder);
                }

                aSet.states.forEach(function(aStateName) { responder.choices.set(aStateName, aSet.choices); });
            });
        });
    });

    function hasName(aValue, names)
    {
        return isPlainObject(aValue) && names.has(aValue.name);
    }

    function throwError(aRegionName, aConfiguration, anEvent, aText)
    {
        throw new Error(aRegionName + ", " + aConfiguration[aRegionName].name + ", " + anEvent.name + ": " + aText);
    }

    /*
        Returns the result of the selected transition, or NoChange if the
        region ignores anEvent.
    */
    function changeByResponder(aResponder, aConfiguration, anEvent)
    {
        var regionName = aResponder.regionName,
            choices = aResponder.choices.get(aConfiguration[regionName].name),
            index = 0;

        if (!choices)
            return NoChange;

        while (choices[index].when && !choices[index].when(aConfiguration, anEvent))
            index++;

        var response = choices[index].response;

        if (response === _CPStatechartIgnore)
            return NoChange;

        if (response === _CPStatechartImpossible)
            throwError(regionName, aConfiguration, anEvent, "impossible");

        var change = response(aConfiguration, anEvent);

        if (!isPlainObject(change))
            throwError(regionName, aConfiguration, anEvent, "the transition does not return a plain object");

        Object.keys(change).forEach(function(aPart)
        {
            if (aPart === "state")
                return;

            if (aPart !== "raisedEvents" && aPart !== "effects")
                throwError(regionName, aConfiguration, anEvent, "unknown part: " + aPart);

            if (!Array.isArray(change[aPart]))
                throwError(regionName, aConfiguration, anEvent, aPart + " is not an array");
        });

        return change;
    }

    function configurationWithStates(states)
    {
        var configuration = {};

        description.regions.forEach(function(aRegion)
        {
            var state = states[aRegion.name];

            if (!hasName(state, stateNames.get(aRegion.name)))
                throw new Error(aRegion.name + ": unknown state: " + nameOfValue(state));

            configuration[aRegion.name] = _CPStatechartImmutableCopy(state);
        });

        return Object.freeze(configuration);
    }

    function step(aConfiguration, anEvent)
    {
        var configuration = aConfiguration,
            events = [_CPStatechartImmutableCopy(anEvent)],
            browserEffects = [],
            message = null;

        /*
            Raised events are enqueued during iteration. The loop terminates
            because a handler for an internal event may raise only events at a
            higher index in internalEvents.
        */
        for (var i = 0; i < events.length; i++)
        {
            var event = events[i],
                respondersToEvent = responders.get(event.name),
                nextConfiguration = null;

            for (var j = 0; j < respondersToEvent.length; j++)
            {
                var regionName = respondersToEvent[j].regionName,
                    change = changeByResponder(respondersToEvent[j], configuration, event),
                    raisedEvents = change.raisedEvents || NoValues,
                    effects = change.effects || NoValues,
                    k;

                if (change.state !== undefined)
                {
                    if (!hasName(change.state, stateNames.get(regionName)))
                        throwError(regionName, configuration, event, "unknown state: " + nameOfValue(change.state));

                    if (!nextConfiguration)
                        nextConfiguration = Object.assign({}, configuration);

                    nextConfiguration[regionName] = _CPStatechartImmutableCopy(change.state);
                }

                for (k = 0; k < raisedEvents.length; k++)
                {
                    /*
                        Position 0 denotes external and result events, which
                        cannot be raised.
                    */
                    if (!hasName(raisedEvents[k], positions) ||
                        !(positions.get(raisedEvents[k].name) > positions.get(event.name)))
                        throwError(regionName, configuration, event,
                                   "raises an event that does not come later: " + nameOfValue(raisedEvents[k]));

                    events.push(_CPStatechartImmutableCopy(raisedEvents[k]));
                }

                for (k = 0; k < effects.length; k++)
                {
                    if (hasName(effects[k], browserEffectNames))
                        browserEffects.push(_CPStatechartImmutableCopy(effects[k]));
                    else if (!hasName(effects[k], messageNames))
                        throwError(regionName, configuration, event, "unknown effect: " + nameOfValue(effects[k]));
                    else if (message)
                        throwError(regionName, configuration, event, "a second message: " + effects[k].name);
                    else
                        message = _CPStatechartImmutableCopy(effects[k]);
                }
            }

            if (nextConfiguration)
                configuration = Object.freeze(nextConfiguration);
        }

        return { configuration: configuration, browserEffects: browserEffects, message: message };
    }

    return Object.freeze({
        initialConfiguration: configurationWithStates(initialStates),
        configurationWithStates: configurationWithStates,
        isEventFromOutside: function(aValue) { return hasName(aValue, eventsFromOutside); },
        isValidMessage: description.isValidMessage,
        step: step
    });
};
