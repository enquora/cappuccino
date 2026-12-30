/*
 *  _CPTextInputAdapterKeysTest.j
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

@import "_CPTextInputAdapterTestCase.j"

/*
    [key, modifiers, event and kind on macOS, event and kind on Windows]
*/
var KeyPresses = [
    [@"a", [], @"KeyPress text", @"KeyPress text"],
    [@"A", [@"Shift"], @"KeyPress text", @"KeyPress text"],
    [@" ", [], @"KeyPress text", @"KeyPress text"],
    [@"å", [@"Alt"], @"KeyPress text", @"KeyPress other"],
    [@"a", [@"Control"], @"KeyPress shortcut", @"KeyPress shortcut"],
    [@"a", [@"Meta"], @"KeyPress shortcut", @"KeyPress shortcut"],
    [@"c", [@"Meta"], @"KeyPress copyOrCut", @"KeyPress shortcut"],
    [@"x", [@"Meta"], @"KeyPress copyOrCut", @"KeyPress shortcut"],
    [@"c", [@"Control"], @"KeyPress shortcut", @"KeyPress copyOrCut"],
    [@"x", [@"Control"], @"KeyPress shortcut", @"KeyPress copyOrCut"],
    [@"C", [@"Meta", @"Shift"], @"KeyPress shortcut", @"KeyPress shortcut"],
    [@"v", [@"Meta"], @"PasteKey", @"KeyPress shortcut"],
    [@"v", [@"Control"], @"KeyPress shortcut", @"PasteKey"],
    [@"V", [@"Meta", @"CapsLock"], @"PasteKey", @"KeyPress shortcut"],
    [@"V", [@"Meta", @"Shift"], @"KeyPress shortcut", @"KeyPress shortcut"],
    [@"v", [@"Meta", @"Alt"], @"KeyPress shortcut", @"KeyPress shortcut"],
    [@"F5", [], @"KeyPress shortcut", @"KeyPress shortcut"],
    [@"ArrowLeft", [], @"KeyPress other", @"KeyPress other"],
    [@"Backspace", [], @"KeyPress other", @"KeyPress other"],
    [@"Enter", [], @"KeyPress other", @"KeyPress other"],
    [@"Unidentified", [], @"KeyPress other", @"KeyPress other"],
    [@"", [], @"KeyPress other", @"KeyPress other"]
];

@implementation _CPTextInputAdapterKeysTest : _CPTextInputAdapterTestCase

- (JSObject)propertiesOfKey:(CPString)aKey modifiers:(CPArray)someModifiers
{
    return {
        key: aKey,
        code: @"Key",
        keyCode: 0,
        shiftKey: someModifiers.indexOf("Shift") !== -1,
        ctrlKey: someModifiers.indexOf("Control") !== -1,
        altKey: someModifiers.indexOf("Alt") !== -1,
        metaKey: someModifiers.indexOf("Meta") !== -1,
        getModifierState: function(aName) { return someModifiers.indexOf(aName) !== -1; }
    };
}

/*
    Returns the name of the event and, for a key press, its kind.
*/
- (CPString)eventForKey:(CPString)aKey modifiers:(CPArray)someModifiers
{
    [self dispatch:@"keydown" to:page with:[self propertiesOfKey:aKey modifiers:someModifiers]];

    var event = [self takeEvents][0];

    return event.kind ? event.name + @" " + event.kind : event.name;
}

- (void)testAKeyPressIsClassifiedByItsKeyAndModifiers
{
    var systems = [CPMacOperatingSystem, CPWindowsOperatingSystem];

    for (var i = 0; i < systems.length; i++)
    {
        [self useKeyboard:_CPKeyboardForOperatingSystem(systems[i])];

        for (var j = 0; j < KeyPresses.length; j++)
        {
            var key = KeyPresses[j][0],
                modifiers = KeyPresses[j][1];

            [self assert:KeyPresses[j][2 + i]
                  equals:[self eventForKey:key modifiers:modifiers]
                 message:modifiers.concat(key).join(@"-")];
        }
    }
}

/*
    Key presses are queued while the browser asks the user for access to the
    clipboard. Whether a key produces text is therefore determined twice: by the
    adapter on arrival, when the default action must be allowed or canceled, and
    by the CPEvent, which is created once the key press is processed. If the two
    disagreed, a typed character could be lost.
*/
- (void)testAKeyProducesTextExactlyIfItsApplicationEventDoes
{
    var systems = [CPMacOperatingSystem, CPWindowsOperatingSystem];

    for (var i = 0; i < systems.length; i++)
    {
        var keyboard = _CPKeyboardForOperatingSystem(systems[i]);

        [self useKeyboard:keyboard];

        for (var j = 0; j < KeyPresses.length; j++)
        {
            var key = KeyPresses[j][0],
                modifiers = KeyPresses[j][1],
                properties = [self propertiesOfKey:key modifiers:modifiers],
                browserEvent = new _CPTextInputAdapterTestEvent("keydown", properties),
                applicationEvent = [_CPPlatformKeyTranslation keyEventFromDOMEvent:browserEvent
                                                                          keyboard:keyboard
                                                                          location:CGPointMakeZero()
                                                                         timestamp:0
                                                                      windowNumber:0
                                                                         isARepeat:NO],
                name = [self eventForKey:key modifiers:modifiers],
                producesText = name === @"KeyPress text";

            [self assert:[applicationEvent _hasText] equals:producesText message:modifiers.concat(key).join(@"-")];
        }
    }
}

- (void)testAModifierKeyIsNoKeyPress
{
    var names = [@"Shift", @"Control", @"Alt", @"Meta", @"CapsLock"];

    for (var i = 0; i < names.length; i++)
    {
        var properties = [self propertiesOfKey:names[i] modifiers:[]];

        [self dispatch:@"keydown" to:page with:properties];
        [self dispatch:@"keyup" to:page with:properties];

        [self assertEvents:[{ name: @"ModifierChanged" }, { name: @"ModifierChanged" }]];
    }
}

- (void)testAKeyTakenByAnInputMethodIsDistinguished
{
    var properties = [self propertiesOfKey:@"a" modifiers:[]];

    properties.keyCode = 229;
    [self dispatch:@"keydown" to:page with:properties];

    [self assertEvents:[{ name: @"KeyTaken", code: @"Key", kind: @"text" }]];
    [self assert:@"KeyTaken other" equals:[self eventForKey:@"Process" modifiers:[]]];
    [self assert:@"KeyTaken other" equals:[self eventForKey:@"Dead" modifiers:[@"Alt"]]];
}

- (void)testAnAccentKeyPressedWithCommandOrControlIsAShortcut
{
    [self assert:@"KeyPress shortcut" equals:[self eventForKey:@"Dead" modifiers:[@"Meta"]]];
    [self assert:@"KeyPress shortcut" equals:[self eventForKey:@"Dead" modifiers:[@"Control"]]];
}

- (void)testAKeyReleaseIdentifiesItsKey
{
    [self dispatch:@"keyup" to:page with:[self propertiesOfKey:@"a" modifiers:[]]];

    [self assertEvents:[{ name: @"KeyRelease", code: @"Key" }]];
}

- (void)testAnEventCarriesItsBrowserEventAndWindow
{
    var browserEvent = [self dispatch:@"keydown" to:page with:[self propertiesOfKey:@"a" modifiers:[]]];

    [self assert:browserEvent same:events[0].browserEvent];
    [self assert:platformWindow same:events[0].window];
}

- (void)testTheApplicationEventIsRequestedForTheBrowserEventAndItsWindow
{
    var browserEvent = [self dispatch:@"keydown" to:page with:[self propertiesOfKey:@"a" modifiers:[]]],
        values = adapter.applicationEvent(events[0]);

    [self assert:browserEvent same:values[0]];
    [self assert:platformWindow same:values[1]];
}

@end
