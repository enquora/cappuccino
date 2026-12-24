/*
 *  NSTextContainerTest.j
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

@import <AppKit/CPTextView.j>

@import "../../Tools/nib2cib/NSTextContainer.j"

/*
    Converts a text container as nib2cib does: it is read from a nib as an NSTextContainer and written to a
    cib as a CPTextContainer.
*/
@implementation NSTextContainerTest : OJTestCase

/*
    Interface Builder has no setting for the line fragment padding, so a text container from a xib has the
    default of 5 points.
*/
- (void)testATextContainerFromAXibHasTheDefaultPadding
{
    var nib = [CPData data],
        archiver = [[CPKeyedArchiver alloc] initForWritingWithMutableData:nib];

    // A text container that is 300 points wide. The flag means that its width follows the text view.
    [archiver encodeInt:300 forKey:@"NSWidth"];
    [archiver encodeInt:1 forKey:@"NSTCFlags"];
    [archiver finishEncoding];

    var unarchiver = [[CPKeyedUnarchiver alloc] initForReadingWithData:nib],
        converted = [[NSTextContainer alloc] initWithCoder:unarchiver],
        cib = [CPKeyedArchiver archivedDataWithRootObject:converted],
        container = [CPKeyedUnarchiver unarchiveObjectWithData:cib];

    [self assert:[CPTextContainer class] same:[container class]];
    [self assert:5.0 equals:[container lineFragmentPadding]];
    [self assert:@"{300, 10000000}" equals:CPStringFromSize([container size])];
    [self assertTrue:[container widthTracksTextView]];
    [self assertFalse:[container heightTracksTextView]];
}

@end
