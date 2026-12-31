/*
 *  _CPInputManagerTestCase.j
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

@import "_CPInputManagerStatechartFixture.j"
@import "_CPInputManagerTestObjects.j"

/*
    Represents a browser event by an instance of a class. The kernel copies plain
    objects, and the statechart compares browser events by identity.
*/
var BrowserEvent = function(anApplicationEvent)
{
    this.applicationEvent = anApplicationEvent;
};

@implementation _CPInputManagerTestCase : OJTestCase
{
    _CPInputManager                     inputManager;
    _CPInputManagerTestApplication      application;
    _CPInputManagerTestWindow           keyWindow;
    _CPInputManagerTestPlatformWindow   platformWindow;
    _CPInputManagerTestTextView         textView;

    CPArray                             effects;
}

- (void)setUp
{
    /* Initializes the global CPApp. */
    [[CPApplication alloc] init];

    [[CPPasteboard generalPasteboard] declareTypes:[] owner:nil];

    effects = [];
    platformWindow = [[_CPInputManagerTestPlatformWindow alloc] init];
    textView = [[_CPInputManagerTestTextView alloc] init];

    keyWindow = [[_CPInputManagerTestWindow alloc] init];
    [keyWindow setPlatformWindow:platformWindow];

    application = [[_CPInputManagerTestApplication alloc] init];
    [application setKeyWindow:keyWindow];

    [self setInputManagerWithApplication:application];
}

- (void)setInputManagerWithApplication:(id)anApplication
{
    inputManager = [[_CPInputManager alloc] initWithApplication:anApplication adapter:{
        performBrowserEffect: function(anEffect) { effects.push(anEffect); },
        applicationEvent: function(anEvent) { return anEvent.browserEvent.applicationEvent; }
    }];

    [_CPInputManager setSharedInputManager:inputManager];
}

- (void)setUpWindow
{
    platformWindow = [[CPPlatformWindow alloc] initWithContentRect:CGRectMake(20.0, 30.0, 800.0, 600.0)];

    keyWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 300.0) styleMask:CPTitledWindowMask];
    [keyWindow setPlatformWindow:platformWindow];

    [self setInputManagerWithApplication:CPApp];
    [keyWindow makeKeyWindow];
}

- (void)tearDown
{
    [_CPInputManager setSharedInputManager:nil];
}

// MARK: - Execution

- (void)startWithFirstResponder:(id)aResponder
{
    [self deliver:@"KeyboardRegained" with:{}];
    [self makeFirstResponder:aResponder];
    effects = [];
}

- (void)makeFirstResponder:(id)aResponder
{
    [keyWindow makeFirstResponder:aResponder];
}

- (void)deliver:(CPString)aName with:(JSObject)someProperties
{
    var properties = Object.assign({ window: platformWindow }, someProperties);

    [inputManager handleEvent:_CPInputManagerEventForTest(aName, properties)];
}

- (void)deliver:(CPString)aName forEvent:(CPEvent)anApplicationEvent with:(JSObject)someProperties
{
    [self deliver:aName with:Object.assign({ browserEvent: new BrowserEvent(anApplicationEvent) }, someProperties)];
}

- (CPArray)pressKey:(CPString)someCharacters modifierFlags:(unsigned)someFlags kind:(CPString)aKind
{
    effects = [];

    [self deliver:@"KeyPress"
         forEvent:[self keyEventWithCharacters:someCharacters modifierFlags:someFlags]
             with:{ kind: aKind }];

    return [self effectNames];
}

- (void)compose:(CPString)aString
{
    if ([self stateOf:@"Composition"].name !== @"Composing")
        [self deliver:@"CompositionStart" with:{}];

    [self deliver:@"CompositionText" with:{ text: aString, selection: CPMakeRange(aString.length, 0) }];
}

- (void)endRunLoopPass
{
    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
}

- (JSObject)stateOf:(CPString)aRegion
{
    return [inputManager configuration][aRegion];
}

- (CPArray)effectNames
{
    return effects.map(function(anEffect) { return anEffect.name; });
}

- (CPArray)effectsNamed:(CPString)aName
{
    return effects.filter(function(anEffect) { return anEffect.name === aName; });
}

// MARK: - Events

- (CPEvent)keyEventWithCharacters:(CPString)someCharacters modifierFlags:(unsigned)someFlags
{
    return [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:someFlags
        timestamp:0 windowNumber:[[CPApp keyWindow] windowNumber] || 0 context:nil
        characters:someCharacters charactersIgnoringModifiers:someCharacters isARepeat:NO keyCode:0 isActionKey:NO];
}

- (CPEvent)mouseEvent
{
    return [CPEvent mouseEventWithType:CPLeftMouseDown location:CGPointMakeZero() modifierFlags:0
        timestamp:0 windowNumber:0 context:nil eventNumber:0 clickCount:1 pressure:0];
}

- (void)interpretEventsInTextView:(id)aTextView
{
    [application setEventHandler:function(anEvent)
    {
        [[aTextView inputContext] handleEvent:anEvent];
    }];
}

// MARK: - Assertions

- (void)assertValue:(JSObject)expected equals:(JSObject)actual
{
    [self assert:JSON.stringify(expected) equals:JSON.stringify(actual)];
}

@end
