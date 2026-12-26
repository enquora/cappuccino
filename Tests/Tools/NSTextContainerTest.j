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

@import <AppKit/CPApplication.j>
@import <AppKit/CPTextView.j>

@import "../../Tools/nib2cib/NSLayoutManager.j"
@import "../../Tools/nib2cib/NSTextContainer.j"
@import "../../Tools/nib2cib/NSTextStorage.j"

/*
    Writes a text storage as a nib holds it, with a text and no attributes. It is read as an NSTextStorage.
*/
@implementation NSTextContainerTestTextStorage : CPObject

- (void)encodeWithCoder:(CPCoder)aCoder
{
    [aCoder encodeObject:@"one two" forKey:@"NSString"];
}

- (Class)classForKeyedArchiver
{
    return [NSTextStorage class];
}

@end

/*
    Writes a layout manager as a nib holds it, with its text storage. It is read as an NSLayoutManager.
*/
@implementation NSTextContainerTestLayoutManager : CPObject

- (void)encodeWithCoder:(CPCoder)aCoder
{
    [aCoder encodeObject:[[NSTextContainerTestTextStorage alloc] init] forKey:@"NSTextStorage"];
}

- (Class)classForKeyedArchiver
{
    return [NSLayoutManager class];
}

@end

/*
    Converts a text container as nib2cib does: it is read from a nib as an NSTextContainer and written to a
    cib as a CPTextContainer.
*/
@implementation NSTextContainerTest : OJTestCase

- (void)setUp
{
    [[CPApplication alloc] init];
}

/*
    Returns a text container that was read from a nib, written to a cib and read again. It is 300 points wide, and
    its width follows the text view.
    @param aLayoutManager writes the layout manager into the nib. May be \c nil.
*/
- (CPTextContainer)textContainerFromNibWithLayoutManager:(NSTextContainerTestLayoutManager)aLayoutManager
{
    var nib = [CPData data],
        archiver = [[CPKeyedArchiver alloc] initForWritingWithMutableData:nib];

    [archiver encodeInt:300 forKey:@"NSWidth"];
    [archiver encodeInt:1 forKey:@"NSTCFlags"];

    if (aLayoutManager)
        [archiver encodeObject:aLayoutManager forKey:@"NSLayoutManager"];

    [archiver finishEncoding];

    var unarchiver = [[CPKeyedUnarchiver alloc] initForReadingWithData:nib],
        converted = [[NSTextContainer alloc] initWithCoder:unarchiver],
        cib = [CPKeyedArchiver archivedDataWithRootObject:converted];

    return [CPKeyedUnarchiver unarchiveObjectWithData:cib];
}

/*
    A text container from a xib comes with a layout manager and a text. They are connected when the cib is read, and
    the text is laid out then.
*/
- (void)testATextContainerFromAXibKeepsItsText
{
    var container = [self textContainerFromNibWithLayoutManager:[[NSTextContainerTestLayoutManager alloc] init]],
        layoutManager = [container layoutManager];

    [self assert:[CPLayoutManager class] same:[layoutManager class]];
    [self assert:@"one two" equals:[[layoutManager textStorage] string]];
    [self assert:1 equals:[[layoutManager textContainers] count]];
    [self assert:container same:[layoutManager textContainers][0]];
    [self assert:@"{0, 7}" equals:CPStringFromRange([layoutManager glyphRangeForTextContainer:container])];
}

/*
    Interface Builder has no setting for the line fragment padding, so a text container from a xib has the
    default of 5 points.
*/
- (void)testATextContainerFromAXibHasTheDefaultPadding
{
    var container = [self textContainerFromNibWithLayoutManager:nil];

    [self assert:[CPTextContainer class] same:[container class]];
    [self assert:5.0 equals:[container lineFragmentPadding]];
    [self assert:@"{300, 10000000}" equals:CPStringFromSize([container size])];
    [self assertTrue:[container widthTracksTextView]];
    [self assertFalse:[container heightTracksTextView]];
}

@end
