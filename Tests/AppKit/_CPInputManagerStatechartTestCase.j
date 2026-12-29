/*
 *  _CPInputManagerStatechartTestCase.j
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

/*
    The input manager's statechart; created once, because it is immutable.
*/
var Statechart = nil;

/*
    Superclass of the tests of the input manager's statechart. The kernel
    executes the statechart; effects are recorded and return the values of a
    cooperative text view and application.
*/
@implementation _CPInputManagerStatechartTestCase : OJTestCase
{
    JSObject    kernel;
    CPArray     effects;            // Performed browser effects and sent messages, in execution order.
    JSObject    handlers;           // Effect name -> function(effect) -> value; overrides the default value.

    JSObject    session;            // Text view in window A.
    JSObject    otherSession;       // Another text view in window A.
    JSObject    sessionInB;         // Text view in window B.
    JSObject    nativeSession;      // Native field in window A.
}

- (void)setUp
{
    session = _CPInputManagerSessionForTest(1, @"A");
    otherSession = _CPInputManagerSessionForTest(2, @"A");
    sessionInB = _CPInputManagerSessionForTest(3, @"B");
    nativeSession = _CPInputManagerSessionForTest(4, @"A");

    handlers = {};
}

// MARK: - Execution

/*
    Returns the default value of anEffect. Replay delivers its event.
*/
- (id)defaultValueOfEffect:(JSObject)anEffect
{
    switch (anEffect.name)
    {
        case @"Comparison":
            return {
                text: @"text",
                selection: 4,
                rect: @"rect",
                markedText: kernel.configuration().Composition.text || @""
            };

        case @"Query":
            return { text: @"text", selection: 4, rect: @"rect" };

        case @"SendEvent":
        case @"SendAction":
            return YES;

        case @"Replay":
            kernel.handleEvent({
                name: @"Replayed",
                event: anEffect.event,
                isMarked: anEffect.isMarked,
                decision: anEffect.decision
            });
    }

    return undefined;
}

/*
    Creates the kernel. states replaces the initial states of the regions it
    names.
*/
- (void)startIn:(JSObject)states
{
    if (!Statechart)
        Statechart = _CPStatechartMake(_CPInputManagerStatechartDescription());

    var perform = function(anEffect)
    {
        effects.push(anEffect);

        return handlers[anEffect.name] ? handlers[anEffect.name](anEffect) : [self defaultValueOfEffect:anEffect];
    };

    effects = [];
    kernel = _CPStatechartKernelMake(Statechart, Object.assign({}, Statechart.initialConfiguration, states), {
        performBrowserEffect: perform,
        sendMessage: perform,
        reportError: function() {}
    });
}

/*
    Returns the states for aContext, merged with otherStates. aContext is a state
    of InputContext, or "Composing": ContextActive with a composition. Window A
    has keyboard focus.
*/
- (JSObject)statesOfContext:(CPString)aContext with:(JSObject)otherStates
{
    var states = { Keyboard: { name: @"Present", window: @"A" } };

    if (aContext === @"Composing")
    {
        states.InputContext = { name: @"ContextActive", session: session };
        states.Composition = { name: @"Composing", text: @"x", selection: 1, replacementRange: null };
    }
    else if (aContext === @"ContextNative")
        states.InputContext = { name: aContext, session: nativeSession };
    else if (aContext !== @"NoContext")
        states.InputContext = { name: aContext, session: session };

    return Object.assign(states, otherStates);
}

- (void)startInContext:(CPString)aContext
{
    [self startIn:[self statesOfContext:aContext with:{}]];
}

- (JSObject)stateOf:(CPString)aRegion
{
    return kernel.configuration()[aRegion];
}

/*
    Delivers anEvent and returns the names of the effects it causes.
*/
- (CPArray)effectsOfEvent:(JSObject)anEvent
{
    effects = [];
    kernel.handleEvent(anEvent);

    return effects.map(function(anEffect) { return anEffect.name; });
}

/*
    Delivers anEvent while the first KeyPress is sent.
*/
- (void)deliverDuringKeyPress:(JSObject)anEvent
{
    handlers.SendEvent = function(aMessage)
    {
        if (aMessage.event.name === @"KeyPress")
        {
            delete handlers.SendEvent;
            kernel.handleEvent(anEvent);
        }

        return YES;
    };
}

// MARK: - Assertions

/*
    Asserts that two flat plain objects have equal properties, in any order.
*/
- (void)assertObject:(JSObject)expected equals:(JSObject)actual
{
    [self assert:JSON.stringify(expected, Object.keys(expected).sort())
          equals:JSON.stringify(actual, Object.keys(actual).sort())];
}

- (void)assertEvent:(JSObject)anEvent performs:(CPArray)names
{
    [self assert:names equals:[self effectsOfEvent:anEvent] message:anEvent.name];
}

/*
    Delivers anEvent. The first performance of the effect aName fails.
*/
- (void)assertEvent:(JSObject)anEvent withFailureOf:(CPString)aName performs:(CPArray)names
{
    handlers[aName] = function()
    {
        delete handlers[aName];

        throw new Error("simulated failure");
    };

    effects = [];

    [self assertThrows:function() { kernel.handleEvent(anEvent); }];
    [self assert:names
          equals:effects.map(function(anEffect) { return anEffect.name; })
         message:anEvent.name + @", failure of " + aName];
}

@end
