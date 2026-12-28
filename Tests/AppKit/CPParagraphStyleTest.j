/*
 *  CPParagraphStyleTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-25.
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
@import <AppKit/CPTextList.j>
@import <AppKit/CPTextView.j>

@implementation CPParagraphStyleTest : OJTestCase
{
    // A value for each setting of a paragraph style. None of them is the default.
    JSObject settings;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    settings = {
        alignment: CPRightTextAlignment,
        baseWritingDirection: CPWritingDirectionRightToLeft,
        defaultTabInterval: 3.0,
        firstLineHeadIndent: 3.0,
        headIndent: 3.0,
        lineBreakMode: CPLineBreakByCharWrapping,
        lineHeightMultiple: 3.0,
        lineSpacing: 3.0,
        maximumLineHeight: 3.0,
        minimumLineHeight: 3.0,
        paragraphSpacing: 3.0,
        paragraphSpacingBefore: 3.0,
        tabStops: [[[CPTextTab alloc] initWithTextAlignment:CPRightTextAlignment location:3.0 options:nil]],
        tailIndent: 3.0,
        textLists: [[[CPTextList alloc] initWithMarkerFormat:CPTextListMarkerDisc options:0]]
    };
}

// MARK: Helpers

/*
    Returns the default style with other values for the settings that are named.
*/
- (CPMutableParagraphStyle)styleWithSettings:(CPArray)someNames
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    for (var i = 0; i < someNames.length; i++)
        [style setValue:settings[someNames[i]] forKey:someNames[i]];

    return style;
}

// MARK: Equality

/*
    The other tests go through the settings above. This one fails if a paragraph style gets a new setting that is
    missing there.
*/
- (void)testTheTestsKnowEverySetting
{
    var names = class_copyIvarList([CPParagraphStyle class]).map(function(anIvar) { return ivar_getName(anIvar).substr(1); });

    [self assert:Object.keys(settings).sort() equals:names.sort()];
}

- (void)testStylesWithOneDifferentSettingAreNotEqual
{
    var names = Object.keys(settings),
        defaultStyle = [self styleWithSettings:[]];

    for (var i = 0; i < names.length; i++)
    {
        var style = [self styleWithSettings:[names[i]]];

        [self assertFalse:[style isEqual:defaultStyle] message:names[i]];
        [self assertFalse:[defaultStyle isEqual:style] message:names[i]];
        [self assertTrue:[style isEqual:[self styleWithSettings:[names[i]]]] message:names[i]];
    }
}

- (void)testACopyIsEqual
{
    var style = [self styleWithSettings:Object.keys(settings)];

    [self assertTrue:[[style copy] isEqual:style]];
    [self assertTrue:[[style mutableCopy] isEqual:style]];
}

/*
    Text lists are left out here. A list is the object itself, so an unarchived one is another list.
*/
- (void)testAnUnarchivedStyleIsEqual
{
    var names = Object.keys(settings).filter(function(aName) { return aName !== "textLists"; }),
        style = [self styleWithSettings:names];

    [self assertTrue:[[CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:style]] isEqual:style]];
}

// MARK: The default style

- (void)testTheAlignmentAndTheWritingDirectionAreNaturalByDefault
{
    [self assert:CPNaturalTextAlignment equals:[[CPParagraphStyle defaultParagraphStyle] alignment]];
    [self assert:CPWritingDirectionNatural equals:[[CPParagraphStyle defaultParagraphStyle] baseWritingDirection]];
}

// MARK: Neighboring paragraphs

/*
    A text joins neighboring characters that have equal attributes. A paragraph whose style differs in one setting
    keeps this setting, and the paragraphs before and after it do not get it.
*/
- (void)testAParagraphKeepsASettingThatItsNeighborsDoNotHave
{
    var names = Object.keys(settings),
        defaultStyle = [self styleWithSettings:[]];

    for (var i = 0; i < names.length; i++)
    {
        var name = names[i],
            text = [[CPTextStorage alloc] initWithString:@"one\ntwo\nthree"],
            valueAtIndex = function(anIndex)
            {
                return [[text attribute:CPParagraphStyleAttributeName atIndex:anIndex effectiveRange:nil] valueForKey:name];
            };

        [text addAttribute:CPParagraphStyleAttributeName value:defaultStyle range:CPMakeRange(0, 13)];
        [text addAttribute:CPParagraphStyleAttributeName value:[self styleWithSettings:[name]] range:CPMakeRange(4, 4)];

        [self assert:[defaultStyle valueForKey:name] equals:valueAtIndex(0) message:name + @" of the first paragraph"];
        [self assert:settings[name] equals:valueAtIndex(4) message:name + @" of the second paragraph"];
        [self assert:[defaultStyle valueForKey:name] equals:valueAtIndex(8) message:name + @" of the third paragraph"];
    }
}

@end
