/*
 *  _CPStatechartFixture.j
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

@import <AppKit/_CPStatechart.js>

/*
    Expands an abbreviated statechart description to the full format defined
    in _CPStatechart.js. The abbreviated format differs as follows:

    Description
        regions             The only required field. Omitted arrays default to
                            empty; isValidMessage defaults to accepting every
                            message.

    Region
        initialState        Optional; defaults to the first state listed.
        responses           Optional array of [state name, event name,
                            response]. Unlisted (state, event) pairs are
                            ignored.
*/
function _CPStatechartDescriptionForTest(aDescription)
{
    var description = {
            events: aDescription.events || [],
            internalEvents: aDescription.internalEvents || [],
            browserEffects: aDescription.browserEffects || [],
            messages: aDescription.messages || [],
            isValidMessage: aDescription.isValidMessage || function() { return true; }
        },
        eventNames = _CPStatechartEventNames(description);

    description.regions = aDescription.regions.map(function(aRegion)
    {
        var definedResponses = aRegion.responses || [],
            responses = definedResponses.map(function(aResponse)
            {
                return {
                    states: [aResponse[0]],
                    events: [aResponse[1]],
                    choices: [{ response: aResponse[2] }]
                };
            });

        aRegion.states.forEach(function(aStateName)
        {
            responses.push({
                states: [aStateName],
                events: eventNames.filter(function(anEventName)
                {
                    return !definedResponses.some(function(aResponse)
                    {
                        return aResponse[0] === aStateName && aResponse[1] === anEventName;
                    });
                }),
                choices: [{ response: _CPStatechartIgnore }]
            });
        });

        return {
            name: aRegion.name,
            states: aRegion.states,
            initialState: aRegion.initialState || { name: aRegion.states[0] },
            responses: responses
        };
    });

    return description;
}
