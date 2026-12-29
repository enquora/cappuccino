/*
 *  CPTextInputContextTest.j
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

@import "_CPInputManagerTestObjects.j"

@implementation CPTextInputContextTestView : CPView

/*
    -[CPView inputContext] requires conformance to CPTextInputClient. Adding the
    protocol at run time avoids a compiler warning for each required method that
    the class omits.
*/
+ (void)initialize
{
    if (self === [CPTextInputContextTestView class])
        class_addProtocol(self, @protocol(CPTextInputClient));
}

@end

@implementation CPTextInputContextTestSubview : CPTextInputContextTestView
@end

@implementation CPTextInputContextTest : OJTestCase

- (void)setUp
{
    /* Initializes the global CPApp. */
    [[CPApplication alloc] init];
}

- (void)testAViewThatAdoptsTheProtocolHasOneInputContext
{
    var view = [[CPTextInputContextTestView alloc] initWithFrame:CGRectMakeZero()],
        otherView = [[CPTextInputContextTestSubview alloc] initWithFrame:CGRectMakeZero()];

    [self assert:view same:[[view inputContext] client]];
    [self assert:[view inputContext] same:[view inputContext]];
    [self assert:otherView same:[[otherView inputContext] client]];
}

- (void)testAnyOtherViewHasNoInputContext
{
    [self assertNull:[[[CPView alloc] initWithFrame:CGRectMakeZero()] inputContext]];
}

- (void)testAResponderUsesNoNativeTextInputByDefault
{
    [self assertFalse:[[[CPResponder alloc] init] _usesNativeTextInput]];
}

- (void)testThereIsNoCurrentContextWithoutAnInputManager
{
    [_CPInputManager setSharedInputManager:nil];

    [self assertNull:[CPTextInputContext currentInputContext]];
}

@end
