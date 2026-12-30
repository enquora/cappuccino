/*
 *  _CPInputManagerStatechartExplorationTest.j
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

@import <Foundation/Foundation.j>
@import <AppKit/_CPStatechart.js>
@import <AppKit/_CPStatechartKernel.js>
@import <AppKit/_CPInputManagerStatechart.j>

@import "_CPInputManagerStatechartFixture.j"
@import "_CPStatechartReachableConfigurations.j"

/*
    Model of the browser, each CPTextInputClient, and the application, recorded as
    the history of an exploration:

        disturbances        Number of failures, vetoes, and events during an
                            effect still permitted in the current call.
        lastSession         Number of the last session created.
        context             Session number of the last ContextChanged, or 0.
        marked              Session number -> non-empty marked text of its
                            CPTextInputClient.
        isElementCurrent    YES if the element holds the text and selection of
                            the CPTextInputClient.
        undecided           Cancelable events awaiting their decision.
        outstanding         Accounted events still to be sent or refused.
        unhandled           Sent event whose message failed or was left
                            unhandled; a refusal is also valid.
        isReplayPending     YES during a Replay.
        violation           Entry of Violations, or null.
*/
var InitialHistory = {
    disturbances: 0,
    lastSession: 0,
    context: 0,
    marked: {},
    isElementCurrent: NO,
    undecided: [],
    outstanding: [],
    unhandled: null,
    isReplayPending: NO,
    violation: null
};

var SentTwice = @"an event is sent twice",
    DecidedTwice = @"an event is decided twice",
    WrongSession = @"text of a key reaches a session that did not claim it",
    OverlappingReplays = @"a Replay is sent while another is pending",
    Violations = [SentTwice, DecidedTwice, WrongSession, OverlappingReplays];

/*
    Events that must be sent exactly once or refused.
*/
var AccountedEvents = [@"Text", @"CompositionText", @"CompositionEnd", @"KeyPress", @"Paste", @"PasteRequested"];

/*
    Texts identify the event from which a message originates.
*/
var EventsOfTexts = { t: @"Text", e: @"CompositionEnd" },
    PropertiesOfEvents = {
        Text: { text: @"t" },
        CompositionText: { text: @"m" },
        CompositionEnd: { text: @"e" },
        Claim: { characters: @"c" }
    };

var InfallibleEffects = [@"AllowDefault", @"PreventDefault", @"ReportRefusal"];

var RanksOfMessages = {
    InsertText: 4,
    SetMarkedText: 4,
    DoCommand: 4,
    SendEvent: 4,
    SendAction: 4,
    Comparison: 3,
    UnmarkText: 2,
    Query: 1,
    Replay: 0
};

// MARK: - Events

var eventNamed = function(aName, someProperties)
{
    return _CPInputManagerEventForTest(aName, Object.assign({}, PropertiesOfEvents[aName], someProperties));
};

var eventsNamed = function(names)
{
    return names.map(function(aName) { return eventNamed(aName); });
};

var currentSession = function(aConfiguration)
{
    return aConfiguration.InputContext.session || null;
};

/*
    Returns the possible context changes: to no context and to the next element
    of contexts, an array of { context, window }. Each session is used once.
*/
var contextChanges = function(aHistory, contexts)
{
    var next = contexts[aHistory.lastSession],
        changes = aHistory.context === 0 ? [] : [eventNamed(@"ContextChanged")];

    if (next)
        changes.push(eventNamed(@"ContextChanged", {
            context: next.context,
            session: _CPInputManagerSessionForTest(aHistory.lastSession + 1, next.window)
        }));

    return changes;
};

/*
    Returns the events that the browser, the CPTextInputClient, or the application
    can raise during anEffect.
*/
var eventsDuringEffect = function(aHistory, aConfiguration, anEffect, contexts)
{
    var changes = contextChanges(aHistory, contexts),
        session = currentSession(aConfiguration),
        request = eventNamed(@"PasteRequested", { session: session });

    switch (anEffect.name)
    {
        case @"EndComposition":
            return eventsNamed([@"CompositionText", @"CompositionEnd", @"Text"]);

        case @"TakeFocus":
            return [eventNamed(@"ElementLostFocus", { window: @"B" })];

        case @"ReadClipboard":
            return [eventNamed(@"KeyboardLost")];

        case @"Comparison":
        case @"Query":
            return changes;

        case @"InsertText":
        case @"SetMarkedText":
        case @"UnmarkText":
        case @"SendAction":
            return changes.concat(request);

        case @"SendEvent":
            var events = changes.concat(request, eventNamed(@"CompositionDiscarded"));

            if (anEffect.event.name === @"KeyPress" && session)
                events.push(eventNamed(@"Claim", { session: session }), eventNamed(@"ChordBegan"));

            return events;
    }

    return [];
};

// MARK: - Model

var changed = function(aHistory, someProperties)
{
    return Object.assign({}, aHistory, someProperties);
};

/*
    Returns a copy of names without the first occurrence of aName.
*/
var withoutName = function(names, aName)
{
    var index = names.indexOf(aName);

    return names.filter(function(anElement, anIndex) { return anIndex !== index; });
};

var withMarkedText = function(aHistory, aSession, aText)
{
    var marked = Object.assign({}, aHistory.marked);

    delete marked[aSession.number];

    if (aText)
        marked[aSession.number] = aText;

    return changed(aHistory, { marked: marked });
};

/*
    Records that the event aName was sent or refused.
*/
var settled = function(aHistory, aName, isSent)
{
    if (aHistory.outstanding.indexOf(aName) !== -1)
        return changed(aHistory, { outstanding: withoutName(aHistory.outstanding, aName) });

    return isSent ? changed(aHistory, { violation: SentTwice }) : aHistory;
};

/*
    PasteAnswered executes a PasteRequested.
*/
var accountedName = function(aName)
{
    return aName === @"PasteAnswered" ? @"PasteRequested" : aName;
};

var eventOfMessage = function(aMessage)
{
    return accountedName((aMessage.cause || aMessage.event).name);
};

var isAccounted = function(aName)
{
    return AccountedEvents.indexOf(aName) !== -1;
};

/*
    Returns the history after the delivery of anEvent.
*/
var historyAfterEvent = function(aHistory, anEvent)
{
    var history = changed(aHistory, {});

    if (anEvent.browserEvent !== undefined && anEvent.name !== @"Claim")
        history.undecided = history.undecided.concat(anEvent.name).sort();

    if (isAccounted(anEvent.name))
        history.outstanding = history.outstanding.concat(anEvent.name).sort();

    switch (anEvent.name)
    {
        case @"ContextChanged":
            history.context = anEvent.session ? anEvent.session.number : 0;
            history.lastSession = Math.max(history.lastSession, history.context);
            history.isElementCurrent = NO;
            break;

        case @"CompositionText":
        case @"CompositionEnd":
        case @"ElementChanged":
            history.isElementCurrent = NO;
            break;

        case @"CompositionDiscarded":
            history.marked = {};
            break;
    }

    return history;
};

/*
    Returns the history after the beginning of anEffect. Effects on a
    CPTextInputClient or the element precede the events that arise during them.
*/
var historyAfterStart = function(aHistory, aConfiguration, anEffect)
{
    var history = aHistory;

    switch (anEffect.name)
    {
        case @"AllowDefault":
        case @"PreventDefault":
            if (history.undecided.indexOf(anEffect.browserEvent) === -1)
                return changed(history, { violation: DecidedTwice });

            return changed(history, { undecided: withoutName(history.undecided, anEffect.browserEvent) });

        case @"ReportRefusal":
            var name = accountedName(anEffect.type);

            return name === history.unhandled ? changed(history, { unhandled: null }) : settled(history, name, NO);

        case @"RestoreElement":
            return changed(history, { isElementCurrent: YES });

        case @"UnmarkText":
            return changed(withMarkedText(history, anEffect.session, @""), { isElementCurrent: NO });

        case @"SetMarkedText":
            history = withMarkedText(settled(history, @"CompositionText", NO), anEffect.session, anEffect.text);

            return changed(history, { isElementCurrent: NO });

        case @"InsertText":
            var origin = EventsOfTexts[anEffect.text],
                claim = aConfiguration.KeyClaim;

            history = changed(withMarkedText(history, anEffect.session, @""), { isElementCurrent: NO });

            if (origin)
                history = settled(history, origin, YES);

            if (origin === @"Text" &&
                (claim.name === @"Declined" || claim.name === @"Claimed" && claim.session !== anEffect.session))
                history = changed(history, { violation: WrongSession });

            return history;

        case @"SendEvent":
        case @"SendAction":
            history = changed(history, { unhandled: null });

            return isAccounted(eventOfMessage(anEffect)) ? settled(history, eventOfMessage(anEffect), YES) : history;

        case @"Replay":
            if (history.isReplayPending)
                return changed(history, { violation: OverlappingReplays });

            return changed(history, { isReplayPending: YES, unhandled: null });
    }

    return history;
};

/*
    Returns the actions that complete anEffect. Messages to the application
    return YES and, if anExploration.canBeUnhandled is YES, also NO.
*/
var completionsOfEffect = function(aHistory, anEffect, anExploration)
{
    var value = { text: @"text", selection: 4, rect: @"rect" };

    switch (anEffect.name)
    {
        case @"Comparison":
            value.markedText = aHistory.marked[anEffect.session.number] || @"";

            return [{ value: value, history: aHistory }];

        case @"Query":
            return [{ value: value, history: aHistory }];

        case @"SendEvent":
        case @"SendAction":
            var completions = [{ value: YES, history: aHistory }];

            if (anExploration.canBeUnhandled)
                completions.push({ value: NO, history: changed(aHistory, { unhandled: eventOfMessage(anEffect) }) });

            return completions;

        case @"Replay":
            return [{ history: changed(aHistory, { isReplayPending: NO }) }];
    }

    return [{ history: aHistory }];
};

/*
    Returns the actions that disturb anEffect: a failure, a veto of the marked
    text, and the events that arise during it.
*/
var disturbancesOfEffect = function(aHistory, aConfiguration, anEffect, anExploration)
{
    if (aHistory.disturbances === 0)
        return [];

    var history = changed(aHistory, { disturbances: aHistory.disturbances - 1 }),
        actions = [];

    if (InfallibleEffects.indexOf(anEffect.name) === -1)
    {
        var historyAfterFailure = history;

        if (anEffect.name === @"SendEvent" || anEffect.name === @"SendAction")
            historyAfterFailure = changed(history, { unhandled: eventOfMessage(anEffect) });
        else if (anEffect.name === @"Replay")
            historyAfterFailure = changed(history, { isReplayPending: NO });

        actions.push({ fails: YES, history: historyAfterFailure });
    }

    if (anEffect.name === @"SetMarkedText")
        actions.push({ history: withMarkedText(history, anEffect.session, @"") });

    eventsDuringEffect(history, aConfiguration, anEffect, anExploration.contexts).forEach(function(anEvent)
    {
        if (anExploration.eventsDuringEffects.indexOf(anEvent.name) === -1)
            return;

        /*
            A context change during a query ends the cleanup. The previous
            CPTextInputClient can then retain marked text.
        */
        var isExempt = anEvent.name === @"ContextChanged" &&
                       (anEffect.name === @"Comparison" || anEffect.name === @"Query");

        actions.push({
            event: anEvent,
            history: historyAfterEvent(isExempt ? changed(history, { marked: {} }) : history, anEvent)
        });
    });

    return actions;
};

/*
    Returns the function actions(history, configuration, effect) of an
    exploration. startedEffects distinguishes the first call for an effect from
    those that follow an event during it.
*/
var actionsOfExploration = function(anExploration)
{
    var startedEffects = new WeakSet();

    return function(aHistory, aConfiguration, anEffect)
    {
        if (!anEffect)
            return anExploration.events(aHistory, aConfiguration).map(function(anEvent)
            {
                return { event: anEvent, history: historyAfterEvent(aHistory, anEvent) };
            });

        var isStart = !startedEffects.has(anEffect),
            history = isStart ? historyAfterStart(aHistory, aConfiguration, anEffect) : aHistory;

        startedEffects.add(anEffect);

        if (anEffect.name === @"Replay" && isStart)
        {
            var event = {
                    name: @"Replayed",
                    event: anEffect.event,
                    isMarked: anEffect.isMarked,
                    decision: anEffect.decision
                };

            return [{ event: event, history: history }];
        }

        return completionsOfEffect(history, anEffect, anExploration)
            .concat(disturbancesOfEffect(history, aConfiguration, anEffect, anExploration));
    };
};

// MARK: - Invariants and variant

var isComposing = function(aConfiguration)
{
    return aConfiguration.Composition.name === @"Composing";
};

/*
    Returns the invariants that apply after every step.
*/
var invariantsOfSteps = function()
{
    var invariants = [
        {
            name: @"a composition exists only in an active context and not during clipboard access",
            holds: function(aConfiguration)
            {
                return !isComposing(aConfiguration) ||
                       aConfiguration.InputContext.name === @"ContextActive" &&
                       aConfiguration.ClipboardAccess.name === @"Handling";
            }
        },
        {
            name: @"a chord exists only in an active or native context",
            holds: function(aConfiguration)
            {
                return aConfiguration.KeyBinding.name === @"Direct" ||
                       aConfiguration.InputContext.name === @"ContextActive" ||
                       aConfiguration.InputContext.name === @"ContextNative";
            }
        },
        {
            name: @"a composition and a chord are mutually exclusive",
            holds: function(aConfiguration)
            {
                return !isComposing(aConfiguration) || aConfiguration.KeyBinding.name === @"Direct";
            }
        }
    ];

    return invariants.concat(Violations.map(function(aViolation)
    {
        return {
            name: @"never: " + aViolation,
            holds: function(aConfiguration, aHistory) { return aHistory.violation !== aViolation; }
        };
    }));
};

/*
    Returns the invariants that apply when all steps have completed.
*/
var invariantsAtRest = function()
{
    var invariants = {
        "no message is pending": function(aConfiguration)
        {
            return aConfiguration.Preparation.name === @"Ready" &&
                   aConfiguration.KeyClaim.name !== @"Offered" &&
                   aConfiguration.InputContext.name !== @"ContextActivating" &&
                   aConfiguration.PasteContents.name === @"Unavailable" &&
                   aConfiguration.ClipboardAccess.name !== @"Draining";
        },

        "the context is that of the last ContextChanged": function(aConfiguration, aHistory)
        {
            var session = currentSession(aConfiguration);

            return (session ? session.number : 0) === aHistory.context;
        },

        "every cancelable event is decided": function(aConfiguration, aHistory)
        {
            return aHistory.undecided.length === 0;
        },

        "every event is sent, refused, or held": function(aConfiguration, aHistory)
        {
            var access = aConfiguration.ClipboardAccess,
                names = (access.held || []).map(function(anArrival) { return anArrival.event.name; })
                    .filter(isAccounted);

            if (access.name === @"Waiting")
                names.push(@"PasteRequested");

            return names.sort().join() === aHistory.outstanding.join();
        },

        "only the composing CPTextInputClient has marked text": function(aConfiguration, aHistory)
        {
            return Object.keys(aHistory.marked).every(function(aNumber)
            {
                return isComposing(aConfiguration) && aNumber === String(currentSession(aConfiguration).number);
            });
        },

        "the element of an active context is current": function(aConfiguration, aHistory)
        {
            return aConfiguration.InputContext.name !== @"ContextActive" ||
                   isComposing(aConfiguration) ||
                   aHistory.isElementCurrent;
        }
    };

    return Object.keys(invariants).map(function(aName)
    {
        return { name: aName, holds: invariants[aName], isAtRest: YES };
    });
};

/*
    Returns the variant: preparation, queue, context, message, and effects. The
    exploration procedure accounts for events raised during effects.
*/
var variant = function(aConfiguration, browserEffects, aMessage)
{
    var held = aConfiguration.ClipboardAccess.held || [],
        contextName = aConfiguration.InputContext.name;

    return [
        aConfiguration.Preparation.name === @"Holding" ? 1 : 0,
        held.length + (aMessage && aMessage.name === @"Replay" ? 1 : 0),
        contextName === @"ContextActivating" || contextName === @"ContextActive" ? 1 : 0,
        aMessage ? RanksOfMessages[aMessage.name] : 0,
        browserEffects.filter(function(anEffect) { return InfallibleEffects.indexOf(anEffect.name) === -1; }).length
    ];
};

/*
    Verifies by bounded reachability exploration that every cancelable event is
    decided once; that all input is sent, refused, or held; that compositions
    and chords exist only in a context that permits them; that the hidden
    element is current at rest; and that every chain of steps terminates. Each
    exploration permits a subset of the events in any order.
    _CPInputManagerStatechartClipboardTest tests the FIFO order of held input.
*/
@implementation _CPInputManagerStatechartExplorationTest : OJTestCase
{
    JSObject    result;
}

/*
    Exploration (plain object)
        contexts                Contexts in the order of their sessions: array
                                of { context, window }.
        events                  function(history, configuration) -> array of
                                events permitted between top-level calls.
        eventsDuringEffects     Names of the events permitted during effects.
        disturbances            Number of failures, vetoes, and events during
                                effects permitted in each top-level call.
        canBeUnhandled          YES if messages to the application can also
                                return NO.
*/
- (void)explore:(JSObject)anExploration
{
    var description = _CPInputManagerStatechartDescription(),
        limit = { disturbances: anExploration.disturbances };

    result = _CPStatechartReachableConfigurations({
        description: description,
        properties: _CPInputManagerPropertiesForTest(description),
        initialHistory: changed(InitialHistory, limit),
        historyAtRest: function(aHistory) { return changed(aHistory, Object.assign({ unhandled: null }, limit)); },
        variant: variant,
        redeliveredEvents: [@"Replayed"],
        actions: actionsOfExploration(anExploration),
        invariants: invariantsOfSteps().concat(invariantsAtRest()),
        maximumCalls: 200000,
        maximumSteps: 100
    });

    [self assert:0 equals:result.faults.length message:result.faults.slice(0, 3).join("\n\n")];
}

/*
    Asserts the names of all states of aRegion reached at rest; guards against a
    vacuous exploration.
*/
- (void)assertStatesOf:(CPString)aRegion reached:(CPArray)names
{
    var reached = new Set(result.configurations.map(function(aConfiguration)
        {
            return aConfiguration[aRegion].name;
        }));

    [self assert:names equals:Array.from(reached).sort() message:aRegion];
}

/*
    Two disturbances per call include every failure during the cleanup of
    another failure.
*/
- (void)testContextsAndCompositions
{
    var contexts = [{ context: @"TextView", window: @"A" }, { context: @"TextView", window: @"A" }];

    [self explore:{
        contexts: contexts,
        events: function(aHistory)
        {
            return contextChanges(aHistory, contexts).concat(eventsNamed([
                @"KeyboardRegained", @"KeyboardLost", @"TextViewChanged", @"ElementChanged", @"ElementLostFocus",
                @"Recompose", @"CompositionStart", @"CompositionText", @"CompositionSelection", @"CompositionEnd",
                @"CompositionDiscarded", @"Text"
            ]));
        },
        eventsDuringEffects: [@"ContextChanged", @"ElementLostFocus", @"CompositionText", @"CompositionEnd", @"Text"],
        disturbances: 2,
        canBeUnhandled: NO
    }];

    [self assertStatesOf:@"InputContext" reached:[@"ContextActive", @"ContextSuspended", @"NoContext"]];
    [self assertStatesOf:@"Composition" reached:[@"Announced", @"Composing", @"None"]];
}

- (void)testKeysAndChords
{
    var contexts = [{ context: @"TextView", window: @"A" }, { context: @"Native", window: @"A" }];

    [self explore:{
        contexts: contexts,
        events: function(aHistory, aConfiguration)
        {
            var events = contextChanges(aHistory, contexts).concat(eventsNamed([
                    @"KeyboardRegained", @"KeyboardLost", @"KeyPress", @"KeyTaken", @"KeyRelease", @"Text",
                    @"CompositionStart", @"CompositionEnd"
                ])),
                session = currentSession(aConfiguration);

            if (session)
                events.push(eventNamed(@"Claim", { session: session, browserEvent: @"earlier" }));

            return events;
        },
        eventsDuringEffects: [@"ContextChanged", @"Claim", @"ChordBegan", @"CompositionDiscarded"],
        disturbances: 1,
        canBeUnhandled: NO
    }];

    [self assertStatesOf:@"InputContext"
                 reached:[@"ContextActive", @"ContextNative", @"ContextSuspended", @"NoContext"]];
    [self assertStatesOf:@"KeyClaim" reached:[@"Claimed", @"Declined", @"Unclaimed"]];
    [self assertStatesOf:@"KeyBinding" reached:[@"ChordPending", @"Direct"]];
}

/*
    At most two events are held. The keyboard focus and the first context
    precede all other events.
*/
- (void)testClipboardAccessAndHeldInput
{
    var contexts = [{ context: @"TextView", window: @"A" }, { context: @"TextView", window: @"A" }];

    [self explore:{
        contexts: contexts,
        events: function(aHistory, aConfiguration)
        {
            var access = aConfiguration.ClipboardAccess,
                isWaiting = access.name === @"Waiting",
                answers = isWaiting ? eventsNamed([@"ClipboardRead", @"ClipboardRefused"]) : [];

            if (aConfiguration.Keyboard.name === @"Absent")
                return answers.concat(eventNamed(@"KeyboardRegained"));

            var changes = contextChanges(aHistory, contexts).filter(function(anEvent)
                {
                    return anEvent.session !== null;
                });

            if (aHistory.context === 0)
                return changes;

            if (isWaiting && access.held.length === 2)
                return answers.concat(changes);

            return answers.concat(
                changes,
                eventsNamed([@"KeyPress", @"Text"]),
                eventNamed(@"PasteRequested", { session: currentSession(aConfiguration) }));
        },
        eventsDuringEffects: [@"Claim", @"PasteRequested", @"KeyboardLost"],
        disturbances: 1,
        canBeUnhandled: NO
    }];

    [self assertStatesOf:@"ClipboardAccess" reached:[@"Handling", @"Waiting"]];
    [self assertStatesOf:@"KeyClaim" reached:[@"Claimed", @"Declined", @"Unclaimed"]];
}

/*
    At most one press is recorded, and at most one event is held.
*/
- (void)testPasteEvents
{
    var contexts = [{ context: @"TextView", window: @"A" }, { context: @"Native", window: @"A" }];

    [self explore:{
        contexts: contexts,
        events: function(aHistory, aConfiguration)
        {
            var access = aConfiguration.ClipboardAccess,
                isWaiting = access.name === @"Waiting",
                answers = isWaiting ? eventsNamed([@"ClipboardRead", @"ClipboardRefused"]) : [];

            if (aConfiguration.Keyboard.name === @"Absent")
                return answers.concat(eventNamed(@"KeyboardRegained"));

            var events = answers.concat(contextChanges(aHistory, contexts), eventNamed(@"CompositionStart"));

            if (isWaiting && access.held.length === 1)
                return events;

            if (aConfiguration.Paste.name === @"Idle")
                events.push(eventNamed(@"PasteKey"));

            return events.concat(eventNamed(@"Paste"));
        },
        eventsDuringEffects: [@"ContextChanged", @"PasteRequested"],
        disturbances: 1,
        canBeUnhandled: YES
    }];

    [self assertStatesOf:@"ClipboardAccess" reached:[@"Handling", @"Waiting"]];
    [self assertStatesOf:@"Paste" reached:[@"Idle", @"PasteAwaited"]];
}

@end
