/*
 *  CPLayoutManagerIncrementalLayoutTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2027-01-01.
 *  Copyright David Richardson 2027.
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
@import <AppKit/CPLayoutManager.j>
@import <AppKit/CPTextContainer.j>
@import <AppKit/CPTextStorage.j>

/*
    Covers each constraint on moving the lines below an edit: none, a text
    container's bottom edge, and its maximum number of lines.
*/
var CPLayoutManagerIncrementalLayoutTestArrangements = {
        "one text container": [
            {height: 1e7, maximumNumberOfLines: 0}
        ],
        "three text containers": [
            {height: 25.0, maximumNumberOfLines: 0},
            {height: 25.0, maximumNumberOfLines: 0},
            {height: 1e7, maximumNumberOfLines: 0}
        ],
        "two lines in each of two text containers": [
            {height: 1e7, maximumNumberOfLines: 2},
            {height: 1e7, maximumNumberOfLines: 2}
        ]
    };

/*
    Verifies that an edited text has the same lines, in the same places, as a
    copy of it laid out from scratch, although CPLayoutManager reuses the lines
    that an edit leaves valid.

    Makes short strings wrap by limiting lines to two characters, and a
    paragraph's indented first line to one: appending "a" to "aaa" turns the
    lines "a" and "aa" into "a", "aa", and "a".
*/
@implementation CPLayoutManagerIncrementalLayoutTest : OJTestCase
{
    CPDictionary    attributes;
    CPTextStorage   textStorage;
    JSObject        measuringMethod;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setFirstLineHeadIndent:10.0];
    [style setParagraphSpacing:7.0];
    [style setParagraphSpacingBefore:3.0];

    attributes = @{CPFontAttributeName: [self fontWithLineHeight:11.0], CPParagraphStyleAttributeName: style};

    measuringMethod = class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), function(aReceiver, aSelector, aFont, aSpacing)
    {
        return 10.0 * aReceiver.length;
    });
}

- (void)tearDown
{
    class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), measuringMethod);
}

// MARK: Helpers

- (CPFont)fontWithLineHeight:(float)aHeight
{
    // Keeps these metrics from leaking into other tests, since a unique name creates a separate font.
    var font = [CPFont fontWithName:@"CPLayoutManagerIncrementalLayoutTest" + aHeight size:10.0];

    font._ascender = aHeight - 3.0;
    font._descender = -2.0;
    font._lineHeight = aHeight;

    return font;
}

- (CPLayoutManager)layoutManagerWithArrangement:(CPArray)anArrangement
{
    var layoutManager = [[CPLayoutManager alloc] init];

    anArrangement.forEach(function(aDescription)
    {
        var textContainer = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(20.0, aDescription.height)];

        [textContainer setLineFragmentPadding:0.0];
        [textContainer setMaximumNumberOfLines:aDescription.maximumNumberOfLines];
        [layoutManager addTextContainer:textContainer];
    });

    return layoutManager;
}

- (CPString)descriptionOfLinesInLayoutManager:(CPLayoutManager)aLayoutManager
{
    var textContainers = [aLayoutManager textContainers],
        descriptions = aLayoutManager._lineFragments.map(function(aLine)
        {
            return [CPStringFromRange([aLine range]),
                    textContainers.indexOf([aLine textContainer]),
                    CPStringFromRect([aLine fragmentRect]),
                    CPStringFromRect([aLine usedRect]),
                    CPStringFromRect([aLine rectOfGlyphsInRange:[aLine range]]),
                    JSON.stringify(aLine._runs.map(function(aRun) { return [aRun string]; }))].join(" ");
        });

    descriptions.push([textContainers.indexOf([aLayoutManager extraLineFragmentTextContainer]),
                       CPStringFromRect([aLayoutManager extraLineFragmentRect]),
                       CPStringFromRect([aLayoutManager extraLineFragmentUsedRect])].join(" "));

    return descriptions.join("\n");
}

- (void)assertChanges:(CPArray)someChanges ofString:(CPString)aString inArrangement:(CPString)aName message:(CPString)aMessage
{
    var arrangement = CPLayoutManagerIncrementalLayoutTestArrangements[aName],
        layoutManager = [self layoutManagerWithArrangement:arrangement],
        layoutManagerOfCopy = [self layoutManagerWithArrangement:arrangement];

    textStorage = [[CPTextStorage alloc] initWithString:aString attributes:attributes];
    [textStorage addLayoutManager:layoutManager];

    // Makes a single layout pass account for all changes, by grouping them.
    [textStorage beginEditing];
    someChanges.forEach(function(aChange) { aChange(); });
    [textStorage endEditing];

    [[[CPTextStorage alloc] initWithAttributedString:textStorage] addLayoutManager:layoutManagerOfCopy];

    [self assert:[self descriptionOfLinesInLayoutManager:layoutManagerOfCopy]
          equals:[self descriptionOfLinesInLayoutManager:layoutManager]
         message:JSON.stringify(aString) + @" in " + aName + @": " + aMessage];
}

- (Function)replacementOfCharactersInRange:(CPRange)aRange withString:(CPString)aString
{
    var replacement = [[CPAttributedString alloc] initWithString:aString attributes:attributes];

    return function() { [textStorage replaceCharactersInRange:aRange withAttributedString:replacement]; };
}

- (CPArray)stringsOfCharacters:(CPArray)someCharacters maximumLength:(unsigned)aLength
{
    var strings = [@""];

    for (var i = 0; strings[i].length < aLength; i++)
        someCharacters.forEach(function(aCharacter) { strings.push(strings[i] + aCharacter); });

    return strings;
}

// MARK: Tests

/*
    Verifies incremental layout after replacing any range of a short string,
    including edits that split or join wrapped lines, empty lines, and the
    two-character line terminator "\r\n".
*/
- (void)testEveryReplacementInAShortText
{
    var strings = [self stringsOfCharacters:[@"a", @"\n", @"\r"] maximumLength:3],
        replacements = [@"", @"a", @"\n", @"\r"];

    for (var name in CPLayoutManagerIncrementalLayoutTestArrangements)
    {
        strings.forEach(function(aString)
        {
            for (var location = 0; location <= aString.length; location++)
            {
                for (var end = location; end <= aString.length; end++)
                {
                    replacements.forEach(function(aReplacement)
                    {
                        var range = CPMakeRange(location, end - location);

                        [self assertChanges:[[self replacementOfCharactersInRange:range withString:aReplacement]]
                                   ofString:aString
                              inArrangement:name
                                    message:CPStringFromRange(range) + @" by " + JSON.stringify(aReplacement)];
                    });
                }
            }
        });
    }
}

/*
    Verifies incremental invalidation across paired edits before a single layout
    pass, including length-preserving pairs (e.g., inserting in one line and
    deleting from another) that still alter both lines.
*/
- (void)testEveryTwoChangesBeforeALayout
{
    var string = @"\na\naa\na",
        changesOfTextWithLength = function(aLength)
        {
            var changes = [];

            for (var location = 0; location <= aLength; location++)
            {
                changes.push({range: CPMakeRange(location, 0), string: @"a"});
                changes.push({range: CPMakeRange(location, 0), string: @"\n"});

                for (var length = 1; length <= MIN(2, aLength - location); length++)
                    changes.push({range: CPMakeRange(location, length), string: @""});
            }

            return changes;
        },
        describe = function(aChange) { return CPStringFromRange(aChange.range) + @" by " + JSON.stringify(aChange.string); };

    for (var name in CPLayoutManagerIncrementalLayoutTestArrangements)
    {
        changesOfTextWithLength(string.length).forEach(function(firstChange)
        {
            var length = string.length - firstChange.range.length + firstChange.string.length;

            changesOfTextWithLength(length).forEach(function(secondChange)
            {
                [self assertChanges:[[self replacementOfCharactersInRange:firstChange.range withString:firstChange.string],
                                     [self replacementOfCharactersInRange:secondChange.range withString:secondChange.string]]
                           ofString:string
                      inArrangement:name
                            message:describe(firstChange) + @", then " + describe(secondChange)];
            });
        });
    }
}

/*
    Verifies incremental layout after applying a taller font to any range, which
    moves the lines below it without altering a character.
*/
- (void)testEveryChangeOfAnAttribute
{
    var string = @"\na\naa\n\naaa",
        font = [self fontWithLineHeight:22.0];

    for (var name in CPLayoutManagerIncrementalLayoutTestArrangements)
    {
        for (var location = 0; location < string.length; location++)
        {
            for (var length = 1; length <= string.length - location; length++)
            {
                var range = CPMakeRange(location, length);

                [self assertChanges:[function() { [textStorage addAttribute:CPFontAttributeName value:font range:range]; }]
                           ofString:string
                      inArrangement:name
                            message:@"the font in " + CPStringFromRange(range)];
            }
        }
    }
}

@end
