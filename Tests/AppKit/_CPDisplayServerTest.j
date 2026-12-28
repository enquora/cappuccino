/*
 *  _CPDisplayServerTest.j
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

@import <AppKit/CPView.j>

/*
    Stands in for a view. Each time the display server lays it out or displays it, it adds an entry to _turns, an
    array that all objects of a test share. The entries show the order in which the display server proceeded.
*/
@implementation _CPDisplayServerTestObject : CPObject
{
    CPString    _name;
    CPArray     _turns;
    Function    _layoutCallback     @accessors(property=layoutCallback);
    Function    _displayCallback    @accessors(property=displayCallback);
}

- (id)initWithName:(CPString)aName turns:(CPArray)someTurns
{
    if (self = [super init])
    {
        _name = aName;
        _turns = someTurns;
    }

    return self;
}

- (void)layoutIfNeeded
{
    _turns.push("layout " + _name);

    if (_layoutCallback)
        _layoutCallback();
}

- (void)displayIfNeeded
{
    _turns.push("display " + _name);

    if (_displayCallback)
        _displayCallback();
}

@end

@implementation _CPDisplayServerTest : OJTestCase
{
    CPArray     _turns;
    id          _first;
    id          _second;
    id          _third;
}

- (void)setUp
{
    // Process any layout or display requests left over from earlier tests.
    [self runOnePass];

    _turns = [];
    _first = [[_CPDisplayServerTestObject alloc] initWithName:"1" turns:_turns];
    _second = [[_CPDisplayServerTestObject alloc] initWithName:"2" turns:_turns];
    _third = [[_CPDisplayServerTestObject alloc] initWithName:"3" turns:_turns];
}

- (void)runOnePass
{
    [[CPRunLoop mainRunLoop] limitDateForMode:CPDefaultRunLoopMode];
}

// MARK: -
// MARK: Order

- (void)testLayoutComesBeforeDisplay
{
    _CPDisplayServerAddDisplayObject(_first);
    _CPDisplayServerAddDisplayObject(_second);
    _CPDisplayServerAddLayoutObject(_second);

    // Displaying the first object requests layout of the third.
    [_first setDisplayCallback:function() { _CPDisplayServerAddLayoutObject(_third); }];

    [self runOnePass];

    [self assert:["layout 2", "display 1", "layout 3", "display 2"] equals:_turns];
}

- (void)testAnObjectThatIsAddedTwiceHasOneTurn
{
    _CPDisplayServerAddLayoutObject(_first);
    _CPDisplayServerAddLayoutObject(_second);
    _CPDisplayServerAddLayoutObject(_first);

    [self runOnePass];
    [self assert:["layout 1", "layout 2"] equals:_turns];

    [self runOnePass];
    [self assert:["layout 1", "layout 2"] equals:_turns];
}

- (void)testAnObjectThatIsAddedDuringItsTurnHasAnotherOne
{
    _CPDisplayServerAddLayoutObject(_first);
    _CPDisplayServerAddLayoutObject(_second);

    [_first setLayoutCallback:function()
    {
        [_first setLayoutCallback:nil];
        _CPDisplayServerAddLayoutObject(_first);
    }];

    [self runOnePass];

    [self assert:["layout 1", "layout 2", "layout 1"] equals:_turns];
}

// MARK: -
// MARK: Exceptions

- (void)testAnExceptionInTheLayoutOfAnObjectDoesNotStopTheOthers
{
    _CPDisplayServerAddLayoutObject(_first);
    _CPDisplayServerAddLayoutObject(_second);
    _CPDisplayServerAddDisplayObject(_third);

    [_first setLayoutCallback:function() { throw new Error("layout"); }];

    [self assertThrows:function() { [self runOnePass]; }];
    [self assert:["layout 1"] equals:_turns];

    [self runOnePass];
    [self assert:["layout 1", "layout 2", "display 3"] equals:_turns];
}

- (void)testAnExceptionInTheDisplayOfAnObjectDoesNotStopTheOthers
{
    _CPDisplayServerAddDisplayObject(_first);
    _CPDisplayServerAddDisplayObject(_second);

    [_first setDisplayCallback:function() { throw new Error("display"); }];

    [self assertThrows:function() { [self runOnePass]; }];
    [self assert:["display 1"] equals:_turns];

    [self runOnePass];
    [self assert:["display 1", "display 2"] equals:_turns];

    // An object that has raised an exception can be queued and displayed again.
    [_first setDisplayCallback:nil];
    _CPDisplayServerAddDisplayObject(_first);

    [self runOnePass];
    [self assert:["display 1", "display 2", "display 1"] equals:_turns];
}

@end
