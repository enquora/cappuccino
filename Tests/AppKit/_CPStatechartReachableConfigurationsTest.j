/*
 *  _CPStatechartReachableConfigurationsTest.j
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

@import "_CPStatechartFixture.j"
@import "_CPStatechartReachableConfigurations.j"

/*
    Tests _CPStatechartReachableConfigurations against statecharts with known
    faults.
*/
@implementation _CPStatechartReachableConfigurationsTest : OJTestCase
{
    JSObject    result;
}

/*
    Visits the reachable configurations of an abbreviated description (see
    _CPStatechartFixture.j), limited to 50 calls and 20 steps per call.
*/
- (void)visit:(JSObject)aDescription
      actions:(Function)actions
   invariants:(CPArray)invariants
   properties:(JSObject)properties
{
    result = _CPStatechartReachableConfigurations({
        description: _CPStatechartDescriptionForTest(aDescription),
        properties: properties,
        initialHistory: {},
        actions: actions,
        invariants: invariants,
        maximumCalls: 50,
        maximumSteps: 20
    });
}

/*
    Asserts that the first lines of all faults equal descriptions, in order.
*/
- (void)assertFaults:(CPArray)descriptions
{
    [self assert:descriptions
          equals:result.faults.map(function(aFault) { return aFault.split("\n")[0]; })
         message:result.faults.join("\n")];
}

- (void)assertPathToFirstFault:(CPArray)lines
{
    [self assert:lines
          equals:result.faults[0].split("\n").slice(1).map(function(aLine) { return aLine.trim(); })];
}

/*
    Push increments the count up to aLimit.
*/
- (JSObject)descriptionOfCounterWithLimit:(int)aLimit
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
                        var count = Math.min(aConfiguration.Counter.count + 1, aLimit);

                        return { state: { name: @"Counting", count: count } };
                    }]
                ]
            }
        ]
    };
}

- (JSObject)propertiesOfCounter
{
    return { states: { Counting: [@"count"] }, events: {}, effects: {} };
}

- (JSObject)noProperties
{
    return { states: {}, events: {}, effects: {} };
}

/*
    Permits Push between top-level calls. All effects succeed.
*/
- (Function)push
{
    return function(aHistory, aConfiguration, anEffect)
    {
        return anEffect ? [{}] : [{ event: { name: @"Push" } }];
    };
}

// MARK: - What is visited

- (void)testEveryReachableConfigurationIsVisitedOnce
{
    [self visit:[self descriptionOfCounterWithLimit:3]
        actions:[self push]
     invariants:[]
     properties:[self propertiesOfCounter]];

    [self assertFaults:[]];
    [self assert:4 equals:result.numberOfCalls];
    [self assert:[0, 1, 2, 3]
          equals:result.configurations.map(function(aConfiguration) { return aConfiguration.Counter.count; })];
}

/*
    Ring succeeds or fails. On success, Ask returns 1, returns 2, or fails.
    This requires four calls, each ending in a distinct configuration.
*/
- (void)testEveryCombinationOfResultsIsTried
{
    var finish = function(aConfiguration, anEvent)
    {
        return { state: { name: @"Done", result: anEvent.name, value: anEvent.value || 0 } };
    };

    [self visit:{
        events: [@"Push"],
        browserEffects: [@"Ring"],
        messages: [@"Ask"],
        regions: [
            {
                name: @"Door",
                states: [@"Ready", @"Done"],
                responses: [
                    [@"Ready", @"Push", function() { return { effects: [{ name: @"Ring" }, { name: @"Ask" }] }; }],
                    [@"Ready", _CPStatechartFailed(@"Ring"), finish],
                    [@"Ready", _CPStatechartFailed(@"Ask"), finish],
                    [@"Ready", _CPStatechartCompleted(@"Ask"), finish]
                ]
            }
        ]
    } actions:function(aHistory, aConfiguration, anEffect)
    {
        if (!anEffect)
            return aConfiguration.Door.name === @"Ready" ? [{ event: { name: @"Push" } }] : [];

        return anEffect.name === @"Ring" ? [{}, { fails: YES }] : [{ value: 1 }, { value: 2 }, { fails: YES }];
    }
     invariants:[]
     properties:{ states: { Done: [@"result", @"value"] }, events: {}, effects: {} }];

    [self assertFaults:[]];
    [self assert:4 equals:result.numberOfCalls];
    [self assert:5 equals:result.configurations.length];
}

/*
    Each Push consumes one coin. Push is permitted until two coins are used.
*/
- (void)testTheHistoryLimitsTheEvents
{
    [self visit:[self descriptionOfCounterWithLimit:9]
        actions:function(aHistory)
        {
            var usedCoins = aHistory.usedCoins || 0;

            return usedCoins < 2 ? [{ event: { name: @"Push" }, history: { usedCoins: usedCoins + 1 } }] : [];
        }
     invariants:[]
     properties:[self propertiesOfCounter]];

    [self assertFaults:[]];
    [self assert:3 equals:result.configurations.length];
}

/*
    Each Push consumes one of two coins. historyAtRest restores the coins, so
    that every call reaches a visited (configuration, history) pair.
*/
- (void)testTheHistoryIsReplacedAtRest
{
    result = _CPStatechartReachableConfigurations({
        description: _CPStatechartDescriptionForTest([self descriptionOfCounterWithLimit:1]),
        properties: [self propertiesOfCounter],
        initialHistory: { coins: 2 },
        historyAtRest: function(aHistory) { return { coins: 2 }; },
        actions: function(aHistory)
        {
            return [{ event: { name: @"Push" }, history: { coins: aHistory.coins - 1 } }];
        },
        invariants: [],
        maximumCalls: 50,
        maximumSteps: 20
    });

    [self assertFaults:[]];
    [self assert:2 equals:result.configurations.length];
    [self assert:2 equals:result.numberOfCalls];
}

// MARK: - Variant

/*
    Push emits Ask with count 3. Each result decrements count and emits Ask again
    until count reaches 0. At aRepeatedCount, Ask is emitted twice, and
    eventsDuringAsk are delivered during the first.
*/
- (void)visitCountdownThatRepeatsAt:(int)aRepeatedCount
                    eventsDuringAsk:(CPArray)eventsDuringAsk
                  redeliveredEvents:(CPArray)redeliveredEvents
{
    var ask = function(aCount) { return { state: { name: @"Asking", count: aCount }, effects: [{ name: @"Ask" }] }; },
        hasRepeated = NO,
        numberOfEvents = 0;

    result = _CPStatechartReachableConfigurations({
        description: _CPStatechartDescriptionForTest({
            events: [@"Push", @"Ring"],
            messages: [@"Ask"],
            regions: [
                {
                    name: @"Counter",
                    states: [@"Asking"],
                    initialState: { name: @"Asking", count: 0 },
                    responses: [
                        [@"Asking", @"Push", function() { return ask(3); }],
                        [@"Asking", _CPStatechartCompleted(@"Ask"), function(aConfiguration)
                        {
                            var count = aConfiguration.Counter.count;

                            if (count === aRepeatedCount && !hasRepeated)
                            {
                                hasRepeated = YES;

                                return ask(count);
                            }

                            return count > 1 ? ask(count - 1) : { state: { name: @"Asking", count: 0 } };
                        }]
                    ]
                }
            ]
        }),
        properties: { states: { Asking: [@"count"] }, events: {}, effects: {} },
        initialHistory: {},
        variant: function(aConfiguration, browserEffects, aMessage)
        {
            return [aConfiguration.Counter.count, aMessage ? 1 : 0];
        },
        redeliveredEvents: redeliveredEvents,
        actions: function(aHistory, aConfiguration, anEffect)
        {
            if (!anEffect)
                return [{ event: { name: @"Push" } }];

            if (numberOfEvents < eventsDuringAsk.length && aConfiguration.Counter.count === aRepeatedCount)
                return [{ event: { name: eventsDuringAsk[numberOfEvents++] } }];

            return [{}];
        },
        invariants: [],
        maximumCalls: 50,
        maximumSteps: 20
    });
}

- (void)testAVariantThatDecreasesIsNoFault
{
    [self visitCountdownThatRepeatsAt:0 eventsDuringAsk:[] redeliveredEvents:[]];

    [self assertFaults:[]];
}

- (void)testAVariantThatDoesNotDecreaseIsReported
{
    [self visitCountdownThatRepeatsAt:2 eventsDuringAsk:[] redeliveredEvents:[]];

    [self assertFaults:[@"the variant does not decrease: Completed Ask, [2, 1], [2, 1]"]];
}

/*
    An event delivered during Ask exempts the next step, unless it is listed as
    redelivered.
*/
- (void)testAnEventDuringAnEffectExemptsTheNextStep
{
    [self visitCountdownThatRepeatsAt:2 eventsDuringAsk:[@"Ring"] redeliveredEvents:[]];
    [self assertFaults:[]];

    [self visitCountdownThatRepeatsAt:2 eventsDuringAsk:[@"Ring"] redeliveredEvents:[@"Ring"]];
    [self assertFaults:[@"the variant does not decrease: Completed Ask, [2, 1], [2, 1]"]];
}

// MARK: - Faults

- (void)testAViolatedInvariantIsReportedWithThePathToIt
{
    [self visit:[self descriptionOfCounterWithLimit:3]
        actions:[self push]
     invariants:[{
                    name: @"the count is less than 2",
                    isAtRest: NO,
                    holds: function(aConfiguration) { return aConfiguration.Counter.count < 2; }
                }]
     properties:[self propertiesOfCounter]];

    [self assertFaults:[@"violated: the count is less than 2"]];
    [self assertPathToFirstFault:[@"event Push", @"event Push"]];
}

/*
    The Door region is in the Opening state only during Ask. The invariant must
    be checked before Ask is performed as a browser effect, before it is sent
    as a message, and when it is rejected as a message.
*/
- (void)testAnInvariantIsCheckedAfterEveryStep
{
    var invariant = {
            name: @"the door is not opening",
            isAtRest: NO,
            holds: function(aConfiguration) { return aConfiguration.Door.name !== @"Opening"; }
        },
        open = function() { return { state: { name: @"Open" } }; },
        visit = function(browserEffects, messages, isValid)
        {
            var results = browserEffects.map(_CPStatechartFailed).concat(
                messages.map(_CPStatechartCompleted),
                messages.map(_CPStatechartRejected));

            [self visit:{
                events: [@"Push"],
                browserEffects: browserEffects,
                messages: messages,
                isValidMessage: function() { return isValid; },
                regions: [
                    {
                        name: @"Door",
                        states: [@"Closed", @"Opening", @"Open"],
                        responses: [
                            [@"Closed", @"Push", function()
                            {
                                return { state: { name: @"Opening" }, effects: [{ name: @"Ask" }] };
                            }]
                        ].concat(results.map(function(aName) { return [@"Opening", aName, open]; }))
                    }
                ]
            } actions:function(aHistory, aConfiguration, anEffect)
            {
                return anEffect ? [browserEffects.length > 0 ? { fails: YES } : {}] : [{ event: { name: @"Push" } }];
            } invariants:[invariant] properties:[self noProperties]];
        };

    visit([@"Ask"], [], YES);
    [self assertFaults:[@"violated: the door is not opening"]];

    visit([], [@"Ask"], YES);
    [self assertFaults:[@"violated: the door is not opening"]];

    visit([], [@"Ask"], NO);
    [self assertFaults:[@"violated: the door is not opening"]];

    invariant.isAtRest = YES;

    visit([], [@"Ask"], YES);
    [self assertFaults:[]];
}

/*
    Push is invalid while the door is open. The test delivers it in that state
    only during Ring.
*/
- (void)testAnImpossibleEventDuringAnEffectIsReported
{
    [self visit:{
        events: [@"Push"],
        browserEffects: [@"Ring"],
        regions: [
            {
                name: @"Door",
                states: [@"Closed", @"Open"],
                responses: [
                    [@"Closed", @"Push", function()
                    {
                        return { state: { name: @"Open" }, effects: [{ name: @"Ring" }] };
                    }],
                    [@"Open", @"Push", _CPStatechartImpossible]
                ]
            }
        ]
    } actions:function(aHistory, aConfiguration, anEffect)
    {
        var push = { event: { name: @"Push" } };

        if (anEffect)
            return [{}, push];

        return aConfiguration.Door.name === @"Closed" ? [push] : [];
    } invariants:[] properties:[self noProperties]];

    [self assertFaults:[@"Door, Open, Push: impossible"]];
    [self assertPathToFirstFault:[@"event Push", @"effect Ring", @"event Push"]];
}

/*
    A failure of Ring causes both regions to emit a message in the same step,
    which is an error.
*/
- (void)testASecondMessageIsReported
{
    var apologize = function() { return { effects: [{ name: @"Apologize" }] }; };

    [self visit:{
        events: [@"Push"],
        browserEffects: [@"Ring"],
        messages: [@"Apologize"],
        regions: [
            {
                name: @"First",
                states: [@"Only"],
                responses: [
                    [@"Only", @"Push", function() { return { effects: [{ name: @"Ring" }] }; }],
                    [@"Only", _CPStatechartFailed(@"Ring"), apologize]
                ]
            },
            { name: @"Second", states: [@"Only"], responses: [[@"Only", _CPStatechartFailed(@"Ring"), apologize]] }
        ]
    } actions:function(aHistory, aConfiguration, anEffect)
    {
        return anEffect ? [{}, { fails: YES }] : [{ event: { name: @"Push" } }];
    } invariants:[] properties:[self noProperties]];

    [self assertFaults:[@"Second, Only, Failed Ring: a second message: Apologize"]];
    [self assertPathToFirstFault:[@"event Push", @"effect Ring", @"failure"]];
}

/*
    Ask always fails, and each failure emits Ask again, producing an infinite
    chain of steps.
*/
- (void)testACallThatDoesNotReturnIsReported
{
    var ask = function() { return { effects: [{ name: @"Ask" }] }; };

    [self visit:{
        events: [@"Push"],
        messages: [@"Ask"],
        regions: [
            {
                name: @"Door",
                states: [@"Only"],
                responses: [[@"Only", @"Push", ask], [@"Only", _CPStatechartFailed(@"Ask"), ask]]
            }
        ]
    } actions:function(aHistory, aConfiguration, anEffect)
    {
        return anEffect ? [{ fails: YES }] : [{ event: { name: @"Push" } }];
    } invariants:[] properties:[self noProperties]];

    [self assertFaults:[@"the call does not return within 20 steps"]];
}

- (void)testATestThatReachesTheLimitOfCallsIsIncomplete
{
    [self visit:[self descriptionOfCounterWithLimit:1000]
        actions:[self push]
     invariants:[]
     properties:[self propertiesOfCounter]];

    [self assertFaults:[@"incomplete: the limit of 50 calls was reached"]];
    [self assert:50 equals:result.numberOfCalls];
}

- (void)testAnExceptionInATransitionIsReported
{
    [self visit:{
        events: [@"Push"],
        regions: [
            {
                name: @"Door",
                states: [@"Only"],
                responses: [[@"Only", @"Push", function() { throw new Error("defect"); }]]
            }
        ]
    } actions:[self push] invariants:[] properties:[self noProperties]];

    [self assertFaults:[@"defect"]];
}

- (void)testAnEffectWithoutAnActionIsReported
{
    [self visit:{
        events: [@"Push"],
        browserEffects: [@"Ring"],
        regions: [
            {
                name: @"Door",
                states: [@"Only"],
                responses: [[@"Only", @"Push", function() { return { effects: [{ name: @"Ring" }] }; }]]
            }
        ]
    } actions:function(aHistory, aConfiguration, anEffect)
    {
        return anEffect ? [] : [{ event: { name: @"Push" } }];
    } invariants:[] properties:[self noProperties]];

    [self assertFaults:[@"no action is defined for Ring"]];
}

// MARK: - Properties

/*
    The test lists the missing properties one value at a time. Each fault names
    the first value whose properties are still unlisted.
*/
- (void)testAValueWithOtherPropertiesThanThoseListedIsReported
{
    var properties = [self noProperties],
        description = {
            events: [@"Push"],
            internalEvents: [@"Opened"],
            browserEffects: [@"Ring"],
            messages: [@"Ask"],
            regions: [
                {
                    name: @"Door",
                    states: [@"Closed", @"Open"],
                    responses: [
                        [@"Closed", @"Push", function(aConfiguration, anEvent)
                        {
                            return {
                                state: { name: @"Open", angle: 90 },
                                raisedEvents: [{ name: @"Opened", force: anEvent.force }],
                                effects: [{ name: @"Ring", volume: 1 }, { name: @"Ask", guest: @"A" }]
                            };
                        }]
                    ]
                }
            ]
        },
        actions = function(aHistory, aConfiguration, anEffect)
        {
            return anEffect ? [{}] : [{ event: { name: @"Push", force: 5 } }];
        };

    [self visit:description actions:actions invariants:[] properties:properties];
    [self assertFaults:[@"event Push has the properties [force], but [] are listed"]];

    properties.events.Push = [@"force"];
    [self visit:description actions:actions invariants:[] properties:properties];
    [self assertFaults:[@"event Opened has the properties [force], but [] are listed"]];

    properties.events.Opened = [@"force"];
    [self visit:description actions:actions invariants:[] properties:properties];
    [self assertFaults:[@"state Open has the properties [angle], but [] are listed"]];

    properties.states.Open = [@"angle"];
    [self visit:description actions:actions invariants:[] properties:properties];
    [self assertFaults:[@"effect Ring has the properties [volume], but [] are listed"]];

    properties.effects.Ring = [@"volume"];
    [self visit:description actions:actions invariants:[] properties:properties];
    [self assertFaults:[@"effect Ask has the properties [guest], but [] are listed"]];

    properties.effects.Ask = [@"guest"];
    [self visit:description actions:actions invariants:[] properties:properties];
    [self assertFaults:[]];
}

@end
