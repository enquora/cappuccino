/*
 *  _CPStatechartKernelTest.j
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

@import <Foundation/Foundation.j>
@import <AppKit/_CPStatechart.js>
@import <AppKit/_CPStatechartKernel.js>

@import "_CPStatechartFixture.j"

/*
    Tests event handling against the kernel laws in section 3 of
    AppKit/InputManager/SPECIFICATION.md. _CPStatechartTest covers laws 1 and
    9 and the copying rule of law 11. Law 8 (the kernel has no concept of time)
    and the remainder of law 11 have no tests.
*/
@implementation _CPStatechartKernelTest : OJTestCase
{
    JSObject    kernel;
    CPArray     log;                // Effects in execution order: "<browser effect>" or "send <message>".
    CPArray     reportedErrors;
}

/*
    Creates the kernel from an abbreviated description (see
    _CPStatechartFixture.j). someFunctions maps effect names to handlers,
    function(effect) -> value. An effect without a handler succeeds. The return
    value is used only for messages.
*/
- (void)useStatechart:(JSObject)aDescription effects:(JSObject)someFunctions
{
    var statechart = _CPStatechartMake(_CPStatechartDescriptionForTest(aDescription)),
        perform = function(anEffect)
        {
            return someFunctions[anEffect.name] ? someFunctions[anEffect.name](anEffect) : undefined;
        };

    log = [];
    reportedErrors = [];

    kernel = _CPStatechartKernelMake(statechart, statechart.initialConfiguration, {
        performBrowserEffect: function(anEffect)
        {
            log.push(anEffect.name);
            perform(anEffect);
        },
        sendMessage: function(aMessage)
        {
            log.push(@"send " + aMessage.name);

            return perform(aMessage);
        },
        reportError: function(anError) { reportedErrors.push(anError); }
    });
}

/*
    Delivers anEvent. Returns a one-element array containing the thrown value,
    or an empty array if nothing was thrown. The array distinguishes a thrown
    nil from normal completion.
*/
- (CPArray)errorsOfEvent:(JSObject)anEvent
{
    try
    {
        kernel.handleEvent(anEvent);
    }
    catch (anError)
    {
        return [anError];
    }

    return [];
}

- (void)assertEvent:(JSObject)anEvent causesError:(CPString)aMessage
{
    var errors = [self errorsOfEvent:anEvent];

    [self assert:1 equals:errors.length message:aMessage];
    [self assert:aMessage equals:errors[0].message];
}

// MARK: - Law 2: single source of state

/*
    Push increments the count.
*/
- (JSObject)descriptionOfCounter
{
    return {
        events: [@"Push"],
        regions: [
            {
                name: @"Counter",
                states: [@"Counting"],
                initialState: { name: @"Counting", count: 0 },
                responses: [
                    [@"Counting", @"Push", function(aConfiguration)
                    {
                        return { state: { name: @"Counting", count: aConfiguration.Counter.count + 1 } };
                    }]
                ]
            }
        ]
    };
}

- (void)testAKernelBeginsInAnyConfiguration
{
    var statechart = _CPStatechartMake(_CPStatechartDescriptionForTest([self descriptionOfCounter])),
        other = _CPStatechartKernelMake(statechart, { Counter: { name: @"Counting", count: 7 } }, {});

    other.handleEvent({ name: @"Push" });

    [self assert:8 equals:other.configuration().Counter.count];
    [self assertThrows:function() { _CPStatechartKernelMake(statechart, {}, {}); }];
}

/*
    Fails if the Objective-J compiler processes _CPStatechartKernel.js. The
    compiler rewrites nested function declarations as global assignments, which
    would make the first kernel modify the configuration of the second.
*/
- (void)testKernelsAreIndependentOfEachOther
{
    [self useStatechart:[self descriptionOfCounter] effects:{}];

    var first = kernel;

    [self useStatechart:[self descriptionOfCounter] effects:{}];

    first.handleEvent({ name: @"Push" });

    [self assert:1 equals:first.configuration().Counter.count];
    [self assert:0 equals:kernel.configuration().Counter.count];
}

/*
    The ranges are mutable plain objects, as returned by CPMakeRange.
*/
- (void)testAValueThatChangesLaterDoesNotChangeTheConfiguration
{
    var delivered = { location: 1, length: 0 },
        returned = { location: 2, length: 0 },
        selectRange = function(aConfiguration, anEvent)
        {
            return { state: { name: @"Known", range: anEvent.range || anEvent.value } };
        };

    [self useStatechart:{
        events: [@"Select", @"Ask"],
        messages: [@"Query"],
        regions: [
            {
                name: @"Selection",
                states: [@"Known"],
                responses: [
                    [@"Known", @"Select", selectRange],
                    [@"Known", @"Ask", function() { return { effects: [{ name: @"Query" }] }; }],
                    [@"Known", _CPStatechartCompleted(@"Query"), selectRange]
                ]
            }
        ]
    } effects:{ "Query": function() { return returned; } }];

    kernel.handleEvent({ name: @"Select", range: delivered });
    delivered.location = 9;
    [self assert:1 equals:kernel.configuration().Selection.range.location];

    kernel.handleEvent({ name: @"Ask" });
    returned.location = 9;
    [self assert:2 equals:kernel.configuration().Selection.range.location];
}

- (void)testTheConfigurationCannotBeChanged
{
    [self useStatechart:{
        events: [@"Push"],
        regions: [
            {
                name: @"Door",
                states: [@"Closed", @"Open"],
                responses: [
                    [@"Closed", @"Push", function() { return { state: { name: @"Open", visitors: [@"A"] } }; }]
                ]
            }
        ]
    } effects:{}];

    [self assertTrue:Object.isFrozen(kernel)];
    [self assertTrue:Object.isFrozen(kernel.configuration())];
    [self assertTrue:Object.isFrozen(kernel.configuration().Door)];

    kernel.handleEvent({ name: @"Push" });

    [self assertTrue:Object.isFrozen(kernel.configuration())];
    [self assertTrue:Object.isFrozen(kernel.configuration().Door)];
    [self assertTrue:Object.isFrozen(kernel.configuration().Door.visitors)];
}

// MARK: - Law 3: configuration before effects

/*
    The regions swap values. Both transitions must receive the configuration
    that preceded the event.
*/
- (void)testAllRegionsRespondInTheSameConfiguration
{
    var takeValueOfRegion = function(aRegionName)
    {
        return function(aConfiguration)
        {
            return { state: { name: @"Holding", value: aConfiguration[aRegionName].value } };
        };
    };

    [self useStatechart:{
        events: [@"Exchange"],
        regions: [
            {
                name: @"Left",
                states: [@"Holding"],
                initialState: { name: @"Holding", value: 1 },
                responses: [[@"Holding", @"Exchange", takeValueOfRegion(@"Right")]]
            },
            {
                name: @"Right",
                states: [@"Holding"],
                initialState: { name: @"Holding", value: 2 },
                responses: [[@"Holding", @"Exchange", takeValueOfRegion(@"Left")]]
            }
        ]
    } effects:{}];

    kernel.handleEvent({ name: @"Exchange" });

    [self assert:2 equals:kernel.configuration().Left.value];
    [self assert:1 equals:kernel.configuration().Right.value];
}

- (void)testInternalEventsAreTakenInTheOrderInWhichTheyWereRaised
{
    var record = function(aConfiguration, anEvent)
    {
        return { state: { name: @"Recording", names: aConfiguration.Record.names.concat(anEvent.name) } };
    };

    [self useStatechart:{
        events: [@"Push"],
        internalEvents: [@"First", @"Second", @"Third"],
        regions: [
            {
                name: @"Door",
                states: [@"Closed"],
                responses: [
                    [@"Closed", @"Push", function()
                    {
                        return { raisedEvents: [{ name: @"Second" }, { name: @"First" }] };
                    }],
                    [@"Closed", @"Second", function() { return { raisedEvents: [{ name: @"Third" }] }; }]
                ]
            },
            {
                name: @"Record",
                states: [@"Recording"],
                initialState: { name: @"Recording", names: [] },
                responses: [
                    [@"Recording", @"Push", record],
                    [@"Recording", @"First", record],
                    [@"Recording", @"Second", record],
                    [@"Recording", @"Third", record]
                ]
            }
        ]
    } effects:{}];

    kernel.handleEvent({ name: @"Push" });

    [self assert:[@"Push", @"Second", @"First", @"Third"] equals:kernel.configuration().Record.names];
}

/*
    Push raises the internal event Opened, which turns on the light within the
    same step. The light must be on before Ring is performed.
*/
- (void)testNoEffectIsPerformedBeforeTheStepHasEnded
{
    var lightDuringTheFirstEffect = nil;

    [self useStatechart:{
        events: [@"Push"],
        internalEvents: [@"Opened"],
        browserEffects: [@"Ring", @"Shine"],
        regions: [
            {
                name: @"Door",
                states: [@"Closed", @"Open"],
                responses: [
                    [@"Closed", @"Push", function()
                    {
                        return {
                            state: { name: @"Open" },
                            raisedEvents: [{ name: @"Opened" }],
                            effects: [{ name: @"Ring" }]
                        };
                    }]
                ]
            },
            {
                name: @"Light",
                states: [@"Off", @"On"],
                responses: [
                    [@"Off", @"Opened", function()
                    {
                        return { state: { name: @"On" }, effects: [{ name: @"Shine" }] };
                    }]
                ]
            }
        ]
    } effects:{ "Ring": function() { lightDuringTheFirstEffect = kernel.configuration().Light.name; } }];

    kernel.handleEvent({ name: @"Push" });

    [self assert:@"On" equals:lightDuringTheFirstEffect];
    [self assert:[@"Ring", @"Shine"] equals:log];
}

- (void)testEffectsFollowTheOrderOfTheRegions
{
    var effectsNamed = function(names)
    {
        return function() { return { effects: names.map(function(aName) { return { name: aName }; }) }; };
    };

    [self useStatechart:{
        events: [@"Push"],
        browserEffects: [@"A", @"B", @"C"],
        regions: [
            { name: @"First", states: [@"Only"], responses: [[@"Only", @"Push", effectsNamed([@"C", @"A"])]] },
            { name: @"Second", states: [@"Only"], responses: [[@"Only", @"Push", effectsNamed([@"B"])]] }
        ]
    } effects:{}];

    kernel.handleEvent({ name: @"Push" });

    [self assert:[@"C", @"A", @"B"] equals:log];
}

/*
    Knock is delivered during Ring. Its step, including the effect Echo, must
    complete before Shine is performed.
*/
- (void)testAnEventRaisedDuringAnEffectIsHandledAtOnce
{
    var stateAfterKnock = nil;

    [self useStatechart:{
        events: [@"Push", @"Knock"],
        browserEffects: [@"Ring", @"Shine", @"Echo"],
        regions: [
            {
                name: @"Door",
                states: [@"Closed", @"Open", @"Ajar"],
                responses: [
                    [@"Closed", @"Push", function()
                    {
                        return { state: { name: @"Open" }, effects: [{ name: @"Ring" }, { name: @"Shine" }] };
                    }],
                    [@"Open", @"Knock", function()
                    {
                        return { state: { name: @"Ajar" }, effects: [{ name: @"Echo" }] };
                    }]
                ]
            }
        ]
    } effects:{
        "Ring": function()
        {
            kernel.handleEvent({ name: @"Knock" });
            stateAfterKnock = kernel.configuration().Door.name;
        }
    }];

    kernel.handleEvent({ name: @"Push" });

    [self assert:@"Ajar" equals:stateAfterKnock];
    [self assert:[@"Ring", @"Echo", @"Shine"] equals:log];
}

// MARK: - Law 4: one message for each step

- (void)testBrowserEffectsPrecedeTheMessage
{
    [self useStatechart:{
        events: [@"Push"],
        browserEffects: [@"Ring"],
        messages: [@"Announce"],
        regions: [
            {
                name: @"Door",
                states: [@"Closed"],
                responses: [
                    [@"Closed", @"Push", function() { return { effects: [{ name: @"Announce" }, { name: @"Ring" }] }; }]
                ]
            }
        ]
    } effects:{}];

    kernel.handleEvent({ name: @"Push" });

    [self assert:[@"Ring", @"send Announce"] equals:log];
}

- (void)testASecondMessageInAStepIsAnError
{
    var announce = function() { return { state: { name: @"Done" }, effects: [{ name: @"Announce" }] }; };

    [self useStatechart:{
        events: [@"Push"],
        messages: [@"Announce"],
        regions: [
            { name: @"First", states: [@"Ready", @"Done"], responses: [[@"Ready", @"Push", announce]] },
            { name: @"Second", states: [@"Ready", @"Done"], responses: [[@"Ready", @"Push", announce]] }
        ]
    } effects:{}];

    [self assertEvent:{ name: @"Push" } causesError:@"Second, Ready, Push: a second message: Announce"];

    [self assert:[] equals:log];
    [self assert:@"Ready" equals:kernel.configuration().First.name];
}

// MARK: - Law 5: one result for each message

/*
    Push emits the browser effect Ring and the message Announce. The Door
    region stores the result of Announce in its state. Announce is valid only
    while the House region is in the Open state.
*/
- (JSObject)descriptionOfAnnouncement
{
    var recordResult = function(aConfiguration, anEvent)
    {
        return { state: { name: @"Done", result: anEvent.name, message: anEvent.effect, value: anEvent.value } };
    };

    return {
        events: [@"Push", @"Close"],
        browserEffects: [@"Ring"],
        messages: [@"Announce"],
        isValidMessage: function(aConfiguration, aMessage) { return aConfiguration.House.name === aMessage.validIn; },
        regions: [
            {
                name: @"Door",
                states: [@"Ready", @"Done"],
                responses: [
                    [@"Ready", @"Push", function(aConfiguration, anEvent)
                    {
                        return {
                            effects: [{ name: @"Ring" }, { name: @"Announce", validIn: @"Open", guest: anEvent.guest }]
                        };
                    }],
                    [@"Ready", _CPStatechartCompleted(@"Announce"), recordResult],
                    [@"Ready", _CPStatechartRejected(@"Announce"), recordResult],
                    [@"Ready", _CPStatechartFailed(@"Announce"), recordResult]
                ]
            },
            {
                name: @"House",
                states: [@"Open", @"Closed"],
                responses: [[@"Open", @"Close", function() { return { state: { name: @"Closed" } }; }]]
            }
        ]
    };
}

- (void)testACompletedMessageHasItsValueAsResult
{
    [self useStatechart:[self descriptionOfAnnouncement] effects:{ "Announce": function() { return @"welcome"; } }];

    kernel.handleEvent({ name: @"Push", guest: @"A" });

    var door = kernel.configuration().Door;

    [self assert:@"Completed Announce" equals:door.result];
    [self assert:@"A" equals:door.message.guest];
    [self assert:@"welcome" equals:door.value];
}

- (void)testAnInvalidMessageIsRejectedAndNotSent
{
    [self useStatechart:[self descriptionOfAnnouncement] effects:{}];

    kernel.handleEvent({ name: @"Close" });
    kernel.handleEvent({ name: @"Push", guest: @"A" });

    [self assert:[@"Ring"] equals:log];
    [self assert:@"Rejected Announce" equals:kernel.configuration().Door.result];
    [self assert:@"A" equals:kernel.configuration().Door.message.guest];
}

/*
    Announce is valid when the step begins. Close, delivered during Ring,
    invalidates it.
*/
- (void)testValidityIsCheckedImmediatelyBeforeSending
{
    [self useStatechart:[self descriptionOfAnnouncement]
                effects:{ "Ring": function() { kernel.handleEvent({ name: @"Close" }); } }];

    kernel.handleEvent({ name: @"Push", guest: @"A" });

    [self assert:[@"Ring"] equals:log];
    [self assert:@"Rejected Announce" equals:kernel.configuration().Door.result];
}

// MARK: - Law 6: synchronous completion

- (void)testAllStepsAreFinishedWhenTheEventReturns
{
    var goTo = function(aStateName, anEffectName)
    {
        return function()
        {
            return { state: { name: aStateName }, effects: anEffectName ? [{ name: anEffectName }] : [] };
        };
    };

    [self useStatechart:{
        events: [@"Push"],
        messages: [@"Ask", @"Tell"],
        regions: [
            {
                name: @"Door",
                states: [@"Ready", @"Asking", @"Telling", @"Done"],
                responses: [
                    [@"Ready", @"Push", goTo(@"Asking", @"Ask")],
                    [@"Asking", _CPStatechartCompleted(@"Ask"), goTo(@"Telling", @"Tell")],
                    [@"Telling", _CPStatechartCompleted(@"Tell"), goTo(@"Done", nil)]
                ]
            }
        ]
    } effects:{}];

    kernel.handleEvent({ name: @"Push" });

    [self assert:[@"send Ask", @"send Tell"] equals:log];
    [self assert:@"Done" equals:kernel.configuration().Door.name];
}

// MARK: - Law 7: failures

/*
    Push emits the browser effects Light, Ring, and Shine and the message
    Announce. The Door region stores a failure of Ring or Announce in its
    state. A failure of Ring also emits the browser effect Repair.
*/
- (JSObject)descriptionOfFailure
{
    return {
        events: [@"Push"],
        browserEffects: [@"Light", @"Ring", @"Shine", @"Repair"],
        messages: [@"Announce"],
        regions: [
            {
                name: @"Door",
                states: [@"Ready", @"Broken"],
                responses: [
                    [@"Ready", @"Push", function()
                    {
                        return {
                            effects: [{ name: @"Light" }, { name: @"Ring" }, { name: @"Shine" }, { name: @"Announce" }]
                        };
                    }],
                    [@"Ready", _CPStatechartFailed(@"Ring"), function(aConfiguration, anEvent)
                    {
                        return { state: { name: @"Broken", failure: anEvent }, effects: [{ name: @"Repair" }] };
                    }],
                    [@"Ready", _CPStatechartFailed(@"Announce"), function(aConfiguration, anEvent)
                    {
                        return { state: { name: @"Broken", failure: anEvent } };
                    }]
                ]
            }
        ]
    };
}

- (void)testAFailedBrowserEffectNamesWhatWasNotPerformed
{
    [self useStatechart:[self descriptionOfFailure] effects:{ "Ring": function() { throw @"no bell"; } }];

    [self assert:[@"no bell"] equals:[self errorsOfEvent:{ name: @"Push" }]];
    [self assert:[@"Light", @"Ring", @"Repair"] equals:log];

    var failure = kernel.configuration().Door.failure;

    [self assert:@"Ring" equals:failure.effect.name];
    [self assert:1 equals:failure.unperformedBrowserEffects.length];
    [self assert:@"Shine" equals:failure.unperformedBrowserEffects[0].name];
    [self assert:@"Announce" equals:failure.unsentMessage.name];
}

- (void)testAFailedMessageNamesTheMessage
{
    [self useStatechart:[self descriptionOfFailure] effects:{ "Announce": function() { throw @"no voice"; } }];

    [self assert:[@"no voice"] equals:[self errorsOfEvent:{ name: @"Push" }]];
    [self assert:[@"Light", @"Ring", @"Shine", @"send Announce"] equals:log];

    var failure = kernel.configuration().Door.failure;

    [self assert:@"Announce" equals:failure.effect.name];
    [self assert:0 equals:failure.unperformedBrowserEffects.length];
    [self assert:nil same:failure.unsentMessage];
}

- (void)testTheFirstErrorPropagatesAndTheOthersAreReported
{
    [self useStatechart:[self descriptionOfFailure] effects:{
        "Ring": function() { throw @"no bell"; },
        "Repair": function() { throw @"no tools"; }
    }];

    [self assert:[@"no bell"] equals:[self errorsOfEvent:{ name: @"Push" }]];
    [self assert:[@"no tools"] equals:reportedErrors];
}

/*
    JavaScript permits throwing any value, including null.
*/
- (void)testNilCanBeThrown
{
    [self useStatechart:[self descriptionOfFailure] effects:{ "Ring": function() { throw nil; } }];

    var errors = [self errorsOfEvent:{ name: @"Push" }];

    [self assert:1 equals:errors.length];
    [self assert:nil same:errors[0]];
    [self assert:@"Broken" equals:kernel.configuration().Door.name];
}

/*
    Arrive emits the message Greet. Push is delivered during Greet, and its
    browser effect Ring throws. The error propagates through Greet, which
    therefore also fails. The steps for both events must complete.
*/
- (void)testAnErrorPassesThroughTheEffectThatRaisedTheEvent
{
    var description = [self descriptionOfFailure];

    description.events.push(@"Arrive");
    description.messages.push(@"Greet");
    description.regions.push({
        name: @"Host",
        states: [@"Idle", @"Greeting", @"Upset"],
        responses: [
            [@"Idle", @"Arrive", function()
            {
                return { state: { name: @"Greeting" }, effects: [{ name: @"Greet" }] };
            }],
            [@"Greeting", _CPStatechartFailed(@"Greet"), function() { return { state: { name: @"Upset" } }; }]
        ]
    });

    [self useStatechart:description effects:{
        "Greet": function() { kernel.handleEvent({ name: @"Push" }); },
        "Ring": function() { throw @"no bell"; }
    }];

    [self assert:[@"no bell"] equals:[self errorsOfEvent:{ name: @"Arrive" }]];
    [self assert:@"Broken" equals:kernel.configuration().Door.name];
    [self assert:@"Upset" equals:kernel.configuration().Host.name];
    [self assert:[] equals:reportedErrors];
}

// MARK: - Law 10: errors in a step

/*
    Push opens the door, raises the internal event Opened, and emits the
    browser effect Ring. aResponse is the Alarm region's response to Opened.
*/
- (JSObject)descriptionOfAlarm:(id)aResponse
{
    return {
        events: [@"Push"],
        internalEvents: [@"Opened"],
        browserEffects: [@"Ring"],
        messages: [@"Announce"],
        regions: [
            {
                name: @"Door",
                states: [@"Closed", @"Open"],
                responses: [
                    [@"Closed", @"Push", function()
                    {
                        return {
                            state: { name: @"Open" },
                            raisedEvents: [{ name: @"Opened" }],
                            effects: [{ name: @"Ring" }]
                        };
                    }]
                ]
            },
            { name: @"Alarm", states: [@"Armed"], responses: [[@"Armed", @"Opened", aResponse]] }
        ]
    };
}

- (void)testAStepWithAnErrorIsDiscarded
{
    [self useStatechart:[self descriptionOfAlarm:_CPStatechartImpossible] effects:{}];

    var configuration = kernel.configuration();

    [self assertEvent:{ name: @"Push" } causesError:@"Alarm, Armed, Opened: impossible"];

    [self assertTrue:kernel.configuration() === configuration];
    [self assert:[] equals:log];
}

- (void)testAStepWithAnExceptionInATransitionIsDiscarded
{
    [self useStatechart:[self descriptionOfAlarm:function() { throw @"defect"; }] effects:{}];

    [self assert:[@"defect"] equals:[self errorsOfEvent:{ name: @"Push" }]];

    [self assert:@"Closed" equals:kernel.configuration().Door.name];
    [self assert:[] equals:log];
}

/*
    An error discards only the step in which it occurs; the configuration
    committed by the preceding step is retained.
*/
- (void)testAnErrorInTheStepOfAResultLeavesTheEarlierStep
{
    var description = [self descriptionOfAlarm:function() { return { effects: [{ name: @"Announce" }] }; }];

    description.regions[1].responses.push([@"Armed", _CPStatechartCompleted(@"Announce"), _CPStatechartImpossible]);

    [self useStatechart:description effects:{}];

    [self assertEvent:{ name: @"Push" } causesError:@"Alarm, Armed, Completed Announce: impossible"];

    [self assert:@"Open" equals:kernel.configuration().Door.name];
    [self assert:[@"Ring", @"send Announce"] equals:log];
}

- (void)testAnErrorInAStepAfterAFailureIsReported
{
    var description = [self descriptionOfAlarm:_CPStatechartIgnore];

    description.regions[1].responses.push([@"Armed", _CPStatechartFailed(@"Ring"), _CPStatechartImpossible]);

    [self useStatechart:description effects:{ "Ring": function() { throw @"no bell"; } }];

    [self assert:[@"no bell"] equals:[self errorsOfEvent:{ name: @"Push" }]];
    [self assert:1 equals:reportedErrors.length];
    [self assert:@"Alarm, Armed, Failed Ring: impossible" equals:reportedErrors[0].message];
}

/*
    The kernel must reject an event delivered by a transition and accept
    subsequent events.
*/
- (void)testATransitionCannotDeliverAnEvent
{
    var delivers = YES;

    [self useStatechart:[self descriptionOfAlarm:function()
    {
        if (delivers)
            kernel.handleEvent({ name: @"Push" });

        return {};
    }] effects:{}];

    [self assertEvent:{ name: @"Push" } causesError:@"Push: delivered by a transition"];
    [self assert:@"Closed" equals:kernel.configuration().Door.name];

    delivers = NO;
    kernel.handleEvent({ name: @"Push" });

    [self assert:@"Open" equals:kernel.configuration().Door.name];
}

- (void)testOnlyEventsFromOutsideCanBeDelivered
{
    [self useStatechart:[self descriptionOfAlarm:_CPStatechartIgnore] effects:{}];

    [self assertEvent:{ name: @"Pull" } causesError:@"Pull: not an event from outside"];
    [self assertEvent:{ name: @"Opened" } causesError:@"Opened: not an event from outside"];
    [self assertEvent:{ name: _CPStatechartCompleted(@"Announce") }
          causesError:@"Completed Announce: not an event from outside"];

    [self assert:@"Closed" equals:kernel.configuration().Door.name];
}

@end
