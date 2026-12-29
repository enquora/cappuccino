/*
 *  _CPStatechartKernel.js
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
    Creates a kernel, the execution engine that holds the current configuration
    of a statechart. For each event, the kernel computes the step, commits the
    new configuration, and performs the effects. The result event of an effect
    starts the next step.

    Depends on _CPStatechart.js. Objective-J callers must import both files.

    aStatechart                 Statechart created by _CPStatechartMake.
    states                      Initial states keyed by region name (e.g.,
                                aStatechart.initialConfiguration). Throws on an
                                undeclared state.
    someFunctions               Callbacks:

        performBrowserEffect    function(effect); performs a browser effect. An
                                exception marks the effect as failed.
        sendMessage             function(message) -> value; sends a message.
                                The value is included in the completion event.
                                An exception marks the message as failed.
        reportError             function(error); receives each error that
                                handleEvent does not throw. Must not throw.

    performBrowserEffect and sendMessage may call handleEvent reentrantly. The
    nested event is processed to completion before the effect resumes.

    Kernel (frozen object)
        configuration           function() -> current configuration.
        handleEvent             function(event); processes an external event
                                and all subsequent steps synchronously. Throws
                                the first error after the last step and passes
                                all others to reportError. Rejects undeclared
                                external events and calls made by a transition
                                or guard.
*/
_CPStatechartKernelMake = function(aStatechart, states, someFunctions)
{
    var configuration = aStatechart.configurationWithStates(states),
        isTakingStep = false;

    function failure(anEffect, unperformedBrowserEffects, unsentMessage)
    {
        return {
            name: _CPStatechartFailed(anEffect.name),
            effect: anEffect,
            unperformedBrowserEffects: unperformedBrowserEffects,
            unsentMessage: unsentMessage
        };
    }

    /*
        Sends aMessage if it is valid in the current configuration. Returns the
        result event.
    */
    function resultOfMessage(aMessage, errors)
    {
        try
        {
            if (!aStatechart.isValidMessage(configuration, aMessage))
                return { name: _CPStatechartRejected(aMessage.name), effect: aMessage };

            return {
                name: _CPStatechartCompleted(aMessage.name),
                effect: aMessage,
                value: someFunctions.sendMessage(aMessage)
            };
        }
        catch (anError)
        {
            errors.push(anError);

            return failure(aMessage, [], null);
        }
    }

    /*
        Performs the effects of a step, stopping at the first failure. Returns
        the result event, or null if there is none.
    */
    function resultOfEffects(browserEffects, aMessage, errors)
    {
        for (var i = 0; i < browserEffects.length; i++)
        {
            try
            {
                someFunctions.performBrowserEffect(browserEffects[i]);
            }
            catch (anError)
            {
                errors.push(anError);

                return failure(browserEffects[i], browserEffects.slice(i + 1), aMessage);
            }
        }

        return aMessage ? resultOfMessage(aMessage, errors) : null;
    }

    /*
        Computes the step for anEvent, commits its configuration, and performs
        its effects. Returns the result event, or null if there is none. A step
        that throws is discarded and its error recorded in errors.
    */
    function resultOfStep(anEvent, errors)
    {
        var step;

        isTakingStep = true;

        try
        {
            step = aStatechart.step(configuration, anEvent);
        }
        catch (anError)
        {
            errors.push(anError);

            return null;
        }
        finally
        {
            isTakingStep = false;
        }

        configuration = step.configuration;

        return resultOfEffects(step.browserEffects, step.message, errors);
    }

    function handleEvent(anEvent)
    {
        if (isTakingStep)
            throw new Error(anEvent.name + ": delivered by a transition");

        if (!aStatechart.isEventFromOutside(anEvent))
            throw new Error(anEvent.name + ": not an event from outside");

        var errors = [],
            event = anEvent;

        while (event)
            event = resultOfStep(event, errors);

        for (var i = 1; i < errors.length; i++)
            someFunctions.reportError(errors[i]);

        if (errors.length > 0)
            throw errors[0];
    }

    return Object.freeze({
        configuration: function() { return configuration; },
        handleEvent: handleEvent
    });
};
