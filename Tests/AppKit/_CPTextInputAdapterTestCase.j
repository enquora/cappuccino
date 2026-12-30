/*
 *  _CPTextInputAdapterTestCase.j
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

@import <AppKit/AppKit.j>
@import <AppKit/_CPTextInputAdapter.j>

@import "_CPTextInputAdapterTestObjects.j"

@implementation _CPTextInputAdapterTestCase : OJTestCase
{
    JSObject    adapter;
    JSObject    browserWindow;
    JSObject    page;               // Document of the browser window.
    CPString    platformWindow;

    CPArray     events;             // Events of the statechart.
    CPArray     refusals;
    int         callCount;          // Number of calls of handleEvents.
    Function    eventHandler;       // function(event); called for each event of the statechart.
}

- (void)setUp
{
    [self useKeyboard:_CPKeyboardForOperatingSystem(CPMacOperatingSystem)];
}

- (void)useKeyboard:(JSObject)aKeyboard
{
    events = [];
    refusals = [];
    eventHandler = nil;

    adapter = _CPTextInputAdapterMake(aKeyboard, {
        handleEvents: function(someEvents)
        {
            callCount++;
            events = events.concat(someEvents);

            if (eventHandler)
                someEvents.forEach(eventHandler);
        },
        applicationEvent: function(aBrowserEvent, aWindow) { return [aBrowserEvent, aWindow]; },
        reportRefusal: function(aType) { refusals.push(aType); }
    });

    browserWindow = new _CPTextInputAdapterTestBrowserWindow();
    page = browserWindow.document;
    platformWindow = @"A";

    adapter.attachWindow(platformWindow, browserWindow);
    events = [];
    callCount = 0;
}

// MARK: - Execution

- (JSObject)dispatch:(CPString)aType to:(JSObject)aTarget with:(JSObject)someProperties
{
    return aTarget.dispatchEvent(new _CPTextInputAdapterTestEvent(aType, someProperties));
}

/*
    Returns the events raised since the last call, without their browser event
    and window.
*/
- (CPArray)takeEvents
{
    var takenEvents = events;

    events = [];

    return takenEvents.map(function(anEvent)
    {
        var copy = Object.assign({}, anEvent);

        delete copy.browserEvent;
        delete copy.window;

        return copy;
    });
}

- (void)perform:(CPString)anEffectName with:(JSObject)someProperties
{
    adapter.performBrowserEffect(Object.assign({ name: anEffectName, window: platformWindow }, someProperties));
}

- (void)restoreText:(CPString)aString selection:(CPRange)aRange
{
    [self perform:@"RestoreElement" with:{ text: aString, selection: aRange }];
}

// MARK: - Element

- (JSObject)element
{
    return page.body.firstChild.firstChild;
}

- (void)changeElementToText:(CPString)aString selection:(CPRange)aRange
{
    [self element].firstChild.data = aString;
    [self selectRange:aRange];
}

- (void)selectRange:(CPRange)aRange
{
    var node = [self element].firstChild;

    page.selection.setBaseAndExtent(node, aRange.location, node, CPMaxRange(aRange));
}

- (JSObject)browserRange:(CPRange)aRange
{
    var node = [self element].firstChild;

    return _CPTextInputAdapterTestRange(node, aRange.location, node, CPMaxRange(aRange));
}

// MARK: - Assertions

/*
    Replaces assert:equals:, which throws on plain objects.
*/
- (void)assertValue:(JSObject)expected equals:(JSObject)actual
{
    [self assert:JSON.stringify(expected) equals:JSON.stringify(actual)];
}

- (void)assertEvents:(CPArray)expected
{
    [self assertValue:expected equals:[self takeEvents]];
}

@end
