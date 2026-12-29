/*
 *  CPKeyBindingTest.j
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

@implementation CPKeyBindingTest : OJTestCase

- (void)setUp
{
    /* Initializes the global CPApp. */
    [[CPApplication alloc] init];

    [CPKeyBinding _replaceKeyBindingsWithJSObject:{
        "a": @"moveUp:",
        "$^x": { "a": [@"moveDown:", @"moveLeft:"], "^b": { "c": @"moveRight:" } }
    }];
}

- (void)tearDown
{
    [CPKeyBinding _replaceKeyBindingsWithJSObject:CPStandardKeyBindings];
}

- (void)testAKeystrokeFollowedByOthersHasAChordPrefix
{
    var binding = [CPKeyBinding _keyBindingForKey:@"x" modifierFlags:CPControlKeyMask | CPShiftKeyMask chordPrefix:nil];

    [self assert:@"^$x " equals:[binding _chordPrefix]];
    [self assert:[] equals:[binding selectors]];

    binding = [CPKeyBinding _keyBindingForKey:@"b" modifierFlags:CPControlKeyMask chordPrefix:[binding _chordPrefix]];
    [self assert:@"^$x ^b " equals:[binding _chordPrefix]];

    binding = [CPKeyBinding _keyBindingForKey:@"c" modifierFlags:0 chordPrefix:[binding _chordPrefix]];
    [self assertNull:[binding _chordPrefix]];
    [self assert:[@"moveRight:"] equals:[binding selectors]];
}

- (void)testAKeystrokeThatContinuesTheChordPrecedesItsOwnKeyBinding
{
    [self assert:[@"moveDown:", @"moveLeft:"]
          equals:[[CPKeyBinding _keyBindingForKey:@"a" modifierFlags:0 chordPrefix:@"^$x "] selectors]];
    [self assert:[@"moveUp:"] equals:[[CPKeyBinding _keyBindingForKey:@"a" modifierFlags:0 chordPrefix:nil] selectors]];
}

- (void)testAKeystrokeThatDoesNotContinueTheChordHasItsOwnKeyBinding
{
    [self assert:[@"moveUp:"]
          equals:[[CPKeyBinding _keyBindingForKey:@"a" modifierFlags:0 chordPrefix:@"^$x ^b "] selectors]];
    [self assertNull:[CPKeyBinding _keyBindingForKey:@"z" modifierFlags:0 chordPrefix:@"^$x "]];
}

- (void)testTheKeystrokesOfAChordHaveNoKeyBindingOfTheirOwn
{
    [self assert:[@"moveUp:"] equals:[CPKeyBinding selectorsForKey:@"a" modifierFlags:0]];
    [self assertNull:[CPKeyBinding selectorsForKey:@"c" modifierFlags:0]];
}

@end
