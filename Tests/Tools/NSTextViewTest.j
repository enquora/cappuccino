/*
 *  NSTextViewTest.j
 *  Tools
 *
 *  Created by David Richardson on 2026-12-24.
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

@import <AppKit/CPApplication.j>
@import <AppKit/CPTextView.j>

@import "../../Tools/nib2cib/NSResponder.j"
@import "../../Tools/nib2cib/NSView.j"
@import "../../Tools/nib2cib/NSText.j"
@import "../../Tools/nib2cib/NSTextContainer.j"
@import "../../Tools/nib2cib/NSTextView.j"

/*
    Writes a text container as a nib holds it: its width, and a flag for each direction in which it tracks
    the size of its text view, 1 for the width and 2 for the height. It is read as an NSTextContainer.
*/
@implementation NSTextViewTestContainer : CPObject
{
    int _flags;
}

- (id)initWithFlags:(int)flags
{
    self = [super init];

    if (self)
        _flags = flags;

    return self;
}

- (void)encodeWithCoder:(CPCoder)aCoder
{
    [aCoder encodeInt:500 forKey:@"NSWidth"];
    [aCoder encodeInt:_flags forKey:@"NSTCFlags"];
}

- (Class)classForKeyedArchiver
{
    return [NSTextContainer class];
}

@end

/*
    Converts a text view as nib2cib does, up to the point where it is written to the cib.
*/
@implementation NSTextViewTest : OJTestCase

- (void)setUp
{
    [[CPApplication alloc] init];
}

/*
    The nib says in which directions the text container tracks the size of its text view.
*/
- (void)testATextViewFromAXibKeepsTheTrackingOfItsTextContainer
{
    for (var flags = 0; flags < 4; flags++)
    {
        var nib = [CPData data],
            archiver = [[CPKeyedArchiver alloc] initForWritingWithMutableData:nib];

        [archiver encodeRect:CGRectMake(0.0, 0.0, 300.0, 200.0) forKey:@"NSFrame"];
        [archiver encodeObject:[[NSTextViewTestContainer alloc] initWithFlags:flags] forKey:@"NSTextContainer"];
        [archiver finishEncoding];

        var unarchiver = [[CPKeyedUnarchiver alloc] initForReadingWithData:nib],
            textView = [[NSTextView alloc] initWithCoder:unarchiver],
            container = [textView textContainer];

        [self assert:500.0 equals:[container size].width message:@"width, flags " + flags];
        [self assert:(flags === 1 || flags === 3) equals:[container widthTracksTextView] message:@"width tracking, flags " + flags];
        [self assert:(flags >= 2) equals:[container heightTracksTextView] message:@"height tracking, flags " + flags];
    }
}

@end
