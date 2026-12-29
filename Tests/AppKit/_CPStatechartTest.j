/*
 *  _CPStatechartTest.j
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

/*
    Tests description validation, region responses, step computation, and value
    copying.
*/
@implementation _CPStatechartTest : OJTestCase
{
    JSObject    door;
}

/*
    Creates a valid single-region description for the tests to modify.
*/
- (void)setUp
{
    door = {
        regions: [
            {
                name: @"Door",
                states: [@"Closed", @"Open"],
                initialState: { name: @"Closed" },
                responses: [
                    {
                        states: [@"Closed"],
                        events: [@"Push"],
                        choices: [{ response: function() { return { state: { name: @"Open" } }; } }]
                    },
                    {
                        states: [@"Open"],
                        events: [@"Push"],
                        choices: [{ response: function() { return { state: { name: @"Closed" } }; } }]
                    }
                ]
            }
        ],
        events: [@"Push"],
        internalEvents: [],
        browserEffects: [],
        messages: [],
        isValidMessage: function() { return YES; }
    };
}

/*
    Replaces all response sets with one that applies choices to Push in both
    states.
*/
- (void)setChoices:(CPArray)choices
{
    door.regions[0].responses = [{ states: [@"Closed", @"Open"], events: [@"Push"], choices: choices }];
}

/*
    Computes the step for anEvent from the initial configuration.
*/
- (JSObject)stepForEvent:(JSObject)anEvent
{
    var statechart = _CPStatechartMake(door);

    return statechart.step(statechart.initialConfiguration, anEvent);
}

- (void)assertEvent:(JSObject)anEvent causesError:(CPString)aMessage
{
    var error = [self assertThrows:function() { [self stepForEvent:anEvent]; }];

    [self assert:aMessage equals:error.message];
}

/*
    Installs aResponse as the response to Push and asserts that Push throws in
    the Closed state.
*/
- (void)assertResponse:(id)aResponse causesError:(CPString)aMessage
{
    [self setChoices:[{ response: aResponse }]];
    [self assertEvent:{ name: @"Push" } causesError:@"Door, Closed, Push: " + aMessage];
}

// MARK: - Law 1: completeness

- (void)testACompleteStatechartIsAccepted
{
    [self assert:[] equals:_CPStatechartDefects(door)];
    [self assert:@"Closed" equals:_CPStatechartMake(door).initialConfiguration.Door.name];
}

- (void)testAStatechartWithDefectsCannotBeCreated
{
    door.events.push(@"Lock");

    var error = [self assertThrows:function() { _CPStatechartMake(door); }];

    [self assert:@"The statechart has defects:\nDoor, Closed, Lock: no response\nDoor, Open, Lock: no response"
          equals:error.message];
}

- (void)testEveryEventNeedsAResponseInEveryState
{
    door.regions[0].responses.pop();
    door.events.push(@"Lock");

    [self assert:[
              @"Door, Closed, Lock: no response",
              @"Door, Open, Push: no response",
              @"Door, Open, Lock: no response"
          ]
          equals:_CPStatechartDefects(door)];
}

- (void)testEveryResultOfAnEffectNeedsAResponse
{
    door.browserEffects.push(@"Ring");
    door.messages.push(@"Announce");
    door.regions[0].states = [@"Closed"];
    door.regions[0].responses.pop();

    [self assert:[
              @"Door, Closed, Completed Announce: no response",
              @"Door, Closed, Rejected Announce: no response",
              @"Door, Closed, Failed Announce: no response",
              @"Door, Closed, Failed Ring: no response"
          ]
          equals:_CPStatechartDefects(door)];
}

- (void)testEveryInternalEventNeedsAResponse
{
    door.internalEvents.push(@"Opened");

    [self assert:[
              @"Door, Closed, Opened: no response",
              @"Door, Open, Opened: no response"
          ]
          equals:_CPStatechartDefects(door)];
}

- (void)testTheLastChoiceHasNoGuard
{
    var guard = function() { return YES; };

    [self setChoices:[{ when: guard, response: _CPStatechartIgnore }]];
    [self assert:[@"Door, Closed/Open, Push: the last choice has a guard"] equals:_CPStatechartDefects(door)];

    [self setChoices:[]];
    [self assert:[@"Door, Closed/Open, Push: no choices"] equals:_CPStatechartDefects(door)];
}

- (void)testOnlyTheLastChoiceHasNoGuard
{
    [self setChoices:[{ response: _CPStatechartIgnore }, { response: _CPStatechartImpossible }]];

    [self assert:[@"Door, Closed/Open, Push: a choice without a guard precedes another"]
          equals:_CPStatechartDefects(door)];
}

- (void)testEveryChoiceHasAResponse
{
    [self setChoices:[{ response: @"nothing" }]];

    [self assert:[@"Door, Closed/Open, Push: a choice has no response"] equals:_CPStatechartDefects(door)];
}

- (void)testTheStatechartDefinesTheValidityOfMessages
{
    delete door.isValidMessage;

    [self assert:[@"isValidMessage: not a function"] equals:_CPStatechartDefects(door)];
}

- (void)testTwoSetsForTheSameEventAreRejected
{
    door.regions[0].responses.push({
        states: [@"Closed", @"Open"],
        events: [@"Push"],
        choices: [{ response: _CPStatechartIgnore }]
    });

    [self assert:[@"Door, Closed, Push: two sets", @"Door, Open, Push: two sets"] equals:_CPStatechartDefects(door)];
}

- (void)testEachNameHasOneMeaning
{
    door.events.push(@"Push");
    [self assert:[@"Push: defined twice"] equals:_CPStatechartDefects(door)];

    [self setUp];
    door.internalEvents.push(@"Push");
    [self assert:[@"Push: defined twice"] equals:_CPStatechartDefects(door)];

    [self setUp];
    door.regions[0].states.push(@"Open");
    [self assert:[@"Door, Open: defined twice"] equals:_CPStatechartDefects(door)];

    [self setUp];
    door.regions.push(door.regions[0]);
    [self assert:[@"Door: defined twice"] equals:_CPStatechartDefects(door)];
}

/*
    A message and a browser effect sharing the name Ring would make the result
    event "Failed Ring" ambiguous.
*/
- (void)testAMessageAndABrowserEffectHaveDifferentNames
{
    door.browserEffects.push(@"Ring");
    door.messages.push(@"Ring");

    [self assertTrue:[_CPStatechartDefects(door) containsObject:@"Failed Ring: defined twice"]];
}

- (void)testUnknownNamesAreRejected
{
    door.regions[0].responses[0].states.push(@"Ajar");
    door.regions[0].responses[1].events.push(@"Pull");
    door.regions[0].initialState = { name: @"Locked" };

    [self assert:[
              @"Door, Locked: unknown initial state",
              @"Door, Ajar: unknown state",
              @"Door, Pull: unknown event"
          ]
          equals:_CPStatechartDefects(door)];
}

- (void)testAChangeOfTheDescriptionDoesNotChangeTheStatechart
{
    var statechart = _CPStatechartMake(door);

    door.regions[0].responses[0].choices[0].response = _CPStatechartImpossible;
    door.regions[0].initialState.name = @"Open";

    [self assert:@"Closed" equals:statechart.initialConfiguration.Door.name];
    [self assert:@"Open"
          equals:statechart.step(statechart.initialConfiguration, { name: @"Push" }).configuration.Door.name];
}

/*
    Fails if the Objective-J compiler processes _CPStatechart.js. The compiler
    rewrites nested function declarations as global assignments, which would
    make the first statechart use the functions of the second.
*/
- (void)testStatechartsAreIndependentOfEachOther
{
    var first = _CPStatechartMake(door);

    [self setChoices:[{ response: _CPStatechartImpossible }]];
    _CPStatechartMake(door);

    [self assert:@"Open" equals:first.step(first.initialConfiguration, { name: @"Push" }).configuration.Door.name];
}

// MARK: - Definition 2: responses

- (void)testTheFirstGuardThatHoldsDecides
{
    var isStrong = function(aConfiguration, anEvent) { return anEvent.force > 10; },
        isClosed = function(aConfiguration) { return aConfiguration.Door.name === @"Closed"; },
        openWithForce = function(aConfiguration, anEvent)
        {
            return { state: { name: @"Open", force: anEvent.force } };
        },
        open = function() { return { state: { name: @"Open", force: 0 } }; };

    [self setChoices:[
        { when: isStrong, response: openWithForce },
        { when: isClosed, response: open },
        { response: _CPStatechartImpossible }
    ]];

    [self assert:20 equals:[self stepForEvent:{ name: @"Push", force: 20 }].configuration.Door.force];
    [self assert:0 equals:[self stepForEvent:{ name: @"Push", force: 5 }].configuration.Door.force];
}

- (void)testAGuardCanDecideThatAnEventIsIgnored
{
    [self setChoices:[
        { when: function(aConfiguration, anEvent) { return anEvent.force < 1; }, response: _CPStatechartIgnore },
        { response: function() { return { state: { name: @"Open" } }; } }
    ]];

    [self assert:@"Closed" equals:[self stepForEvent:{ name: @"Push", force: 0 }].configuration.Door.name];
    [self assert:@"Open" equals:[self stepForEvent:{ name: @"Push", force: 5 }].configuration.Door.name];
}

- (void)testAnIgnoredEventChangesNothing
{
    [self setChoices:[{ response: _CPStatechartIgnore }]];

    var statechart = _CPStatechartMake(door),
        step = statechart.step(statechart.initialConfiguration, { name: @"Push" });

    [self assertTrue:step.configuration === statechart.initialConfiguration];
    [self assert:0 equals:step.browserEffects.length];
    [self assert:nil same:step.message];
}

- (void)testAPartThatATransitionOmitsChangesNothing
{
    [self setChoices:[{ response: function() { return {}; } }]];

    var statechart = _CPStatechartMake(door),
        step = statechart.step(statechart.initialConfiguration, { name: @"Push" });

    [self assertTrue:step.configuration === statechart.initialConfiguration];
    [self assert:0 equals:step.browserEffects.length];
    [self assert:nil same:step.message];
}

- (void)testAnImpossibleEventIsAnError
{
    [self assertResponse:_CPStatechartImpossible causesError:@"impossible"];
}

- (void)testATransitionReturnsOnlyWhatTheStatechartDefines
{
    [self assertResponse:function() { } causesError:@"the transition does not return a plain object"];
    [self assertResponse:function() { return { effect: { name: @"Ring" } }; } causesError:@"unknown part: effect"];
    [self assertResponse:function() { return { state: { name: @"Ajar" } }; } causesError:@"unknown state: Ajar"];
    [self assertResponse:function() { return { effects: [{ name: @"Ring" }] }; } causesError:@"unknown effect: Ring"];

    [self assertResponse:function() { return { effects: { name: @"Ring" } }; }
             causesError:@"effects is not an array"];
    [self assertResponse:function() { return { raisedEvents: { name: @"Opened" } }; }
             causesError:@"raisedEvents is not an array"];
}

// MARK: - Law 2: single source of state

/*
    Class instances are not copied and remain mutable. They are therefore
    rejected as states, events, and effects, even with a valid name.
*/
- (void)testStatesEventsAndEffectsArePlainObjects
{
    var instance = [CPObject new],
        notPlain = @"a value that is not a plain object";

    instance.name = @"Open";
    [self assertResponse:function() { return { state: instance }; } causesError:@"unknown state: " + notPlain];
    [self assertResponse:function() { return { state: @"Open" }; } causesError:@"unknown state: " + notPlain];
    [self assertResponse:function() { return { state: nil }; } causesError:@"unknown state: " + notPlain];

    door.internalEvents.push(@"Opened");
    door.browserEffects.push(@"Ring");

    var responsesToOtherEvents = {
            states: [@"Closed", @"Open"],
            events: [@"Opened", @"Failed Ring"],
            choices: [{ response: _CPStatechartIgnore }]
        },
        respondToPush = function(aChange)
        {
            [self setChoices:[{ response: function() { return aChange; } }]];
            door.regions[0].responses.push(responsesToOtherEvents);
        };

    instance.name = @"Opened";
    respondToPush({ raisedEvents: [instance] });
    [self assertEvent:{ name: @"Push" }
          causesError:@"Door, Closed, Push: raises an event that does not come later: " + notPlain];

    instance.name = @"Ring";
    respondToPush({ effects: [instance] });
    [self assertEvent:{ name: @"Push" } causesError:@"Door, Closed, Push: unknown effect: " + notPlain];

    instance.name = @"Push";
    [self assertFalse:_CPStatechartMake(door).isEventFromOutside(instance)];
    [self assertTrue:_CPStatechartMake(door).isEventFromOutside({ name: @"Push" })];
}

- (void)testAConfigurationIsMadeOfOneStateForEachRegion
{
    var statechart = _CPStatechartMake(door),
        state = { name: @"Open", visitors: [@"A"] },
        configuration = statechart.configurationWithStates({ Door: state });

    state.visitors.push(@"B");

    [self assert:[@"A"] equals:configuration.Door.visitors];
    [self assertTrue:Object.isFrozen(configuration)];

    var missing = [self assertThrows:function() { statechart.configurationWithStates({}); }],
        unknown = [self assertThrows:function() { statechart.configurationWithStates({ Door: { name: @"Ajar" } }); }];

    [self assert:@"Door: unknown state: a value that is not a plain object" equals:missing.message];
    [self assert:@"Door: unknown state: Ajar" equals:unknown.message];
}

- (void)testAValueIsCopiedAndCannotBeChanged
{
    var range = { location: 1, length: 2 },
        copy = _CPStatechartImmutableCopy({ ranges: [range] });

    range.location = 5;

    [self assert:1 equals:copy.ranges[0].location];
    [self assert:2 equals:copy.ranges[0].length];

    [self assertTrue:Object.isFrozen(copy)];
    [self assertTrue:Object.isFrozen(copy.ranges)];
    [self assertTrue:Object.isFrozen(copy.ranges[0])];
    [self assertFalse:Object.isFrozen(range)];
}

/*
    Object.freeze is shallow: a frozen object can contain mutable objects.
*/
- (void)testAFrozenValueIsCopied
{
    var range = { location: 1, length: 2 },
        copy = _CPStatechartImmutableCopy(Object.freeze({ ranges: Object.freeze([range]) }));

    range.location = 5;

    [self assert:1 equals:copy.ranges[0].location];
}

- (void)testAnInstanceIsNotCopied
{
    var object = [CPObject new],
        copy = _CPStatechartImmutableCopy({ session: object });

    [self assertTrue:copy.session === object];
    [self assertFalse:Object.isFrozen(object)];
}

/*
    Successive configurations share existing immutable copies.
*/
- (void)testACopyIsNotCopiedAgain
{
    var copy = _CPStatechartImmutableCopy({ held: [{ name: @"Push" }] });

    [self assertTrue:_CPStatechartImmutableCopy(copy) === copy];
    [self assertTrue:_CPStatechartImmutableCopy({ held: copy.held }).held === copy.held];
}

// MARK: - Law 9: termination of a step

- (void)testATransitionRaisesOnlyLaterInternalEvents
{
    var raise = function(aName)
        {
            return function() { return { raisedEvents: [{ name: aName }] }; };
        },
        setResponses = function(responseToFirst, responseToSecond)
        {
            door.internalEvents = [@"First", @"Second"];
            door.regions[0].states = [@"Closed"];
            door.regions[0].responses = [
                { states: [@"Closed"], events: [@"Push"], choices: [{ response: raise(@"First") }] },
                { states: [@"Closed"], events: [@"First"], choices: [{ response: responseToFirst }] },
                { states: [@"Closed"], events: [@"Second"], choices: [{ response: responseToSecond }] }
            ];
        };

    setResponses(raise(@"Second"), _CPStatechartIgnore);
    [self assertNoThrow:function() { [self stepForEvent:{ name: @"Push" }]; }];

    setResponses(raise(@"First"), _CPStatechartIgnore);
    [self assertEvent:{ name: @"Push" }
          causesError:@"Door, Closed, First: raises an event that does not come later: First"];

    setResponses(raise(@"Second"), raise(@"First"));
    [self assertEvent:{ name: @"Push" }
          causesError:@"Door, Closed, Second: raises an event that does not come later: First"];
}

- (void)testATransitionRaisesOnlyInternalEvents
{
    [self assertResponse:function() { return { raisedEvents: [{ name: @"Push" }] }; }
             causesError:@"raises an event that does not come later: Push"];

    [self assertResponse:function() { return { raisedEvents: [{ name: @"Pull" }] }; }
             causesError:@"raises an event that does not come later: Pull"];
}

@end
