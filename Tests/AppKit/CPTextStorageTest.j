/*
 *  CPTextStorageTest.j
 *  AppKit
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

/*
    Returns a change as "characters {4, 2} 2": what changed, the range of the changed text, and by how
    many characters the text grew.
*/
var descriptionOfChange = function(aMask, aRange, aChange)
{
    var changedParts = [];

    if (aMask & CPTextStorageEditedCharacters)
        changedParts.push("characters");

    if (aMask & CPTextStorageEditedAttributes)
        changedParts.push("attributes");

    return changedParts.join(" and ") + " " + CPStringFromRange(aRange) + " " + aChange;
};

/*
    Is the delegate of a text storage, and keeps what it is told. It can change the text itself, before
    the attributes are fixed and after.
*/
@implementation _CPTextStorageTestDelegate : CPObject <CPTextStorageDelegate>
{
    CPArray     _messages       @accessors(getter=messages);
    Function    _changeInWill   @accessors(property=changeInWill);
    Function    _changeInDid    @accessors(property=changeInDid);
}

- (id)init
{
    if (self = [super init])
        _messages = [];

    return self;
}

- (void)textStorage:(CPTextStorage)aTextStorage willProcessEditing:(CPTextStorageEditActions)aMask range:(CPRange)aRange changeInLength:(CPInteger)aChange
{
    _messages.push("will " + descriptionOfChange(aMask, aRange, aChange));

    if (_changeInWill)
        _changeInWill();
}

- (void)textStorage:(CPTextStorage)aTextStorage didProcessEditing:(CPTextStorageEditActions)aMask range:(CPRange)aRange changeInLength:(CPInteger)aChange
{
    _messages.push("did " + descriptionOfChange(aMask, aRange, aChange));

    if (_changeInDid)
        _changeInDid();
}

@end

/*
    Is a delegate with the two deprecated methods, and keeps the names of the notifications.
*/
@implementation _CPTextStorageTestDeprecatedDelegate : CPObject <CPTextStorageDelegate>
{
    CPArray _messages   @accessors(getter=messages);
}

- (id)init
{
    if (self = [super init])
        _messages = [];

    return self;
}

- (void)textStorageWillProcessEditing:(CPNotification)aNotification
{
    _messages.push("will " + [aNotification name]);
}

- (void)textStorageDidProcessEditing:(CPNotification)aNotification
{
    _messages.push("did " + [aNotification name]);
}

@end

/*
    Returns a text in which each character has a paragraph style of its own: "c" stands for a centered
    one, "r" for one aligned right, and "-" for none.
*/
var textWithStyles = function(aString, someLetters)
{
    var text = [[CPAttributedString alloc] initWithString:aString];

    for (var i = 0; i < someLetters.length; i++)
    {
        if (someLetters.charAt(i) === "-")
            continue;

        var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

        [style setAlignment:(someLetters.charAt(i) === "c" ? CPCenterTextAlignment : CPRightTextAlignment)];
        [text addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(i, 1)];
    }

    return text;
};

/*
    Returns a text and its paragraph styles as "one/two cccc---". A slash stands for a line feed, and a
    backslash for a carriage return.
*/
var descriptionOfStyles = function(aText)
{
    var letters = "";

    for (var i = 0; i < [aText length]; i++)
    {
        var style = [aText attribute:CPParagraphStyleAttributeName atIndex:i effectiveRange:nil];

        if (!style)
            letters += "-";
        else
            letters += [style alignment] === CPCenterTextAlignment ? "c" : "r";
    }

    return [aText string].replace(/\n/g, "/").replace(/\r/g, "\\") + " " + letters;
};

/*
    Returns a text in which every character is underlined and has an attachment. A star stands for the
    attachment character.
*/
var textWithAttachments = function(aString)
{
    var attributes = @{CPAttachmentAttributeName:@"attachment", _CPAttachmentView:@"view", CPUnderlineStyleAttributeName:CPUnderlineStyleSingle};

    return [[CPAttributedString alloc] initWithString:aString.replace(/\*/g, _CPAttachmentCharacterAsString) attributes:attributes];
};

/*
    Returns a text and its attachments as "a*b -a-": "a" stands for a character with an attachment, and
    "-" for one without. A character that is not underlined, or has only one of the two attributes of
    an attachment, is shown as "?".
*/
var descriptionOfAttachments = function(aText)
{
    var letters = "";

    for (var i = 0; i < [aText length]; i++)
    {
        var attributes = [aText attributesAtIndex:i effectiveRange:nil],
            hasAttachment = [attributes containsKey:CPAttachmentAttributeName],
            hasView = [attributes containsKey:_CPAttachmentView];

        if (hasAttachment !== hasView || ![attributes containsKey:CPUnderlineStyleAttributeName])
            letters += "?";
        else
            letters += hasAttachment ? "a" : "-";
    }

    return [aText string].split(_CPAttachmentCharacterAsString).join("*") + " " + letters;
};

/*
    Takes the place of a layout manager and of an observer, and keeps what a text storage tells them.
    The range to lay out again is kept only if it differs from the range of the change.
*/
@implementation _CPTextStorageTestRecorder : CPObject
{
    CPArray     _reports                @accessors(getter=reports);
    unsigned    _numberOfNotifications  @accessors(getter=numberOfNotifications);
}

- (id)init
{
    if (self = [super init])
    {
        _reports = [];
        _numberOfNotifications = 0;
    }

    return self;
}

- (void)setTextStorage:(CPTextStorage)aTextStorage
{
}

- (void)textStorage:(CPTextStorage)aTextStorage edited:(unsigned)aMask range:(CPRange)aRange changeInLength:(int)aChange invalidatedRange:(CPRange)anInvalidatedRange
{
    var report = descriptionOfChange(aMask, aRange, aChange);

    if (!CPEqualRanges(aRange, anInvalidatedRange))
        report += ", invalidated " + CPStringFromRange(anInvalidatedRange);

    _reports.push(report);
}

- (void)textStorageDidProcessEditing:(CPNotification)aNotification
{
    _numberOfNotifications++;
}

@end

/*
    Keeps its text in an attributed string of its own. It has only the four methods that a subclass has
    to provide, and the two of them that change the text report the change.
*/
@implementation _CPTextStorageTestSubclass : CPTextStorage
{
    CPMutableAttributedString _contents;
}

- (id)init
{
    if (self = [super init])
        _contents = [[CPMutableAttributedString alloc] init];

    return self;
}

- (CPString)string
{
    return [_contents string];
}

- (CPDictionary)attributesAtIndex:(CPUInteger)anIndex effectiveRange:(CPRangePointer)aRange
{
    return [_contents attributesAtIndex:anIndex effectiveRange:aRange];
}

- (void)replaceCharactersInRange:(CPRange)aRange withString:(CPString)aString
{
    [_contents replaceCharactersInRange:aRange withString:aString];
    [self edited:CPTextStorageEditedCharacters range:aRange changeInLength:([aString length] - aRange.length)];
}

- (void)setAttributes:(CPDictionary)aDictionary range:(CPRange)aRange
{
    [_contents setAttributes:aDictionary range:aRange];
    [self edited:CPTextStorageEditedAttributes range:aRange changeInLength:0];
}

@end

/*
    Keeps the messages that fix one attribute, and does not fix it.
*/
@implementation _CPTextStorageTestFixingRecorder : CPMutableAttributedString
{
    CPArray _messages   @accessors(getter=messages);
}

- (id)init
{
    if (self = [super init])
        _messages = [];

    return self;
}

- (void)fixAttachmentAttributeInRange:(CPRange)aRange
{
    _messages.push("attachment " + CPStringFromRange(aRange));
}

- (void)fixFontAttributeInRange:(CPRange)aRange
{
    _messages.push("font " + CPStringFromRange(aRange));
}

- (void)fixParagraphStyleAttributeInRange:(CPRange)aRange
{
    _messages.push("paragraph style " + CPStringFromRange(aRange));
}

@end

@implementation CPTextStorageTest : OJTestCase
{
    CPTextStorage               textStorage;
    _CPTextStorageTestRecorder  recorder;
}

- (void)setUp
{
    [[CPApplication alloc] init];
    [self makeTextStorage];
}

/*
    Makes a new text storage with 13 characters, in which nothing has changed yet.
*/
- (void)makeTextStorage
{
    textStorage = [[CPTextStorage alloc] initWithString:@"one two three" attributes:@{@"emphasis": 1}];
    recorder = [[_CPTextStorageTestRecorder alloc] init];

    [textStorage addLayoutManager:recorder];
}

- (CPString)reports
{
    return [recorder reports].join("; ");
}

/*
    Every method that changes the text or its attributes reports the change, and reports it once,
    also when it is the first change of the text storage.
*/
- (void)testEveryChangeIsReportedOnce
{
    var insertedText = [[CPAttributedString alloc] initWithString:@"ab" attributes:@{@"emphasis": 2}],
        range = CPMakeRange(4, 3),
        changes = [
            [@"insertAttributedString:atIndex:",
                function() { [textStorage insertAttributedString:insertedText atIndex:4]; },
                @"characters and attributes {4, 2} 2"],
            [@"appendAttributedString:",
                function() { [textStorage appendAttributedString:insertedText]; },
                @"characters and attributes {13, 2} 2"],
            [@"setAttributedString:",
                function() { [textStorage setAttributedString:insertedText]; },
                @"characters and attributes {0, 2} -11"],
            [@"replaceCharactersInRange:withAttributedString:",
                function() { [textStorage replaceCharactersInRange:range withAttributedString:insertedText]; },
                @"characters and attributes {4, 2} -1"],
            [@"replaceCharactersInRange:withString:",
                function() { [textStorage replaceCharactersInRange:range withString:@"2"]; },
                @"characters {4, 1} -2"],
            [@"deleteCharactersInRange:",
                function() { [textStorage deleteCharactersInRange:range]; },
                @"characters {4, 0} -3"],
            [@"setAttributes:range:",
                function() { [textStorage setAttributes:@{@"emphasis": 2} range:range]; },
                @"attributes {4, 3} 0"],
            [@"addAttributes:range:",
                function() { [textStorage addAttributes:@{@"emphasis": 2} range:range]; },
                @"attributes {4, 3} 0"],
            [@"addAttribute:value:range:",
                function() { [textStorage addAttribute:@"emphasis" value:2 range:range]; },
                @"attributes {4, 3} 0"],
            [@"removeAttribute:range:",
                function() { [textStorage removeAttribute:@"emphasis" range:range]; },
                @"attributes {4, 3} 0"]
        ];

    for (var i = 0; i < changes.length; i++)
    {
        [self makeTextStorage];
        changes[i][1]();
        [self assert:changes[i][2] equals:[self reports] message:changes[i][0]];
    }
}

- (void)testChangesInAGroupAreReportedTogether
{
    [textStorage beginEditing];
    [textStorage appendAttributedString:[[CPAttributedString alloc] initWithString:@"a"]];
    [textStorage appendAttributedString:[[CPAttributedString alloc] initWithString:@"b"]];
    [self assert:@"" equals:[self reports]];
    [textStorage endEditing];

    [self assert:@"characters and attributes {13, 2} 2" equals:[self reports]];
}

/*
    The range reported for a group covers all its changes, and names their place in the text as it is
    after the last one. A change moves the changes before it that stand further down in the text.
*/
- (void)testTheRangeOfAGroupCoversAllItsChanges
{
    var insertedText = [[CPAttributedString alloc] initWithString:@"abcde"],
        groups = [
            [@"an insertion above an insertion",
                function()
                {
                    [textStorage insertAttributedString:insertedText atIndex:10];
                    [textStorage insertAttributedString:insertedText atIndex:0];
                },
                @"characters and attributes {0, 20} 10"],
            [@"an insertion below an insertion",
                function()
                {
                    [textStorage insertAttributedString:insertedText atIndex:0];
                    [textStorage insertAttributedString:insertedText atIndex:10];
                },
                @"characters and attributes {0, 15} 10"],
            [@"a deletion above a replacement",
                function()
                {
                    [textStorage replaceCharactersInRange:CPMakeRange(10, 3) withString:@"x"];
                    [textStorage deleteCharactersInRange:CPMakeRange(0, 4)];
                },
                @"characters {0, 7} -6"],
            [@"a deletion that takes part of an insertion",
                function()
                {
                    [textStorage insertAttributedString:insertedText atIndex:4];
                    [textStorage deleteCharactersInRange:CPMakeRange(6, 5)];
                },
                @"characters and attributes {4, 2} 0"],
            [@"an insertion above a change of attributes",
                function()
                {
                    [textStorage addAttributes:@{@"emphasis": 2} range:CPMakeRange(10, 3)];
                    [textStorage insertAttributedString:insertedText atIndex:4];
                },
                @"characters and attributes {4, 14} 5"]
        ];

    for (var i = 0; i < groups.length; i++)
    {
        [self makeTextStorage];
        [textStorage beginEditing];
        groups[i][1]();
        [textStorage endEditing];

        [self assert:groups[i][2] equals:[self reports] message:groups[i][0]];
    }
}

- (void)testObserversAreToldOfAppendedText
{
    var center = [CPNotificationCenter defaultCenter];

    [center addObserver:recorder
               selector:@selector(textStorageDidProcessEditing:)
                   name:CPTextStorageDidProcessEditingNotification
                 object:textStorage];

    [textStorage appendAttributedString:[[CPAttributedString alloc] initWithString:@"!"]];
    [center removeObserver:recorder];

    [self assert:1 equals:[recorder numberOfNotifications]];
}

/*
    An insertion past the end is refused with an exception. The changes after it are still reported.
*/
- (void)testARefusedInsertionLeavesLaterChangesReported
{
    var insertedText = [[CPAttributedString alloc] initWithString:@"!"];

    [self assertThrows:function() { [textStorage insertAttributedString:insertedText atIndex:99]; }];
    [textStorage appendAttributedString:insertedText];

    [self assert:@"one two three!" equals:[textStorage string]];
    [self assert:@"characters and attributes {13, 1} 1" equals:[self reports]];
}

- (void)testARefusedReplacementLeavesLaterChangesReported
{
    var insertedText = [[CPAttributedString alloc] initWithString:@"!"];

    [self assertThrows:function() { [textStorage replaceCharactersInRange:CPMakeRange(99, 0) withAttributedString:insertedText]; }];
    [textStorage appendAttributedString:insertedText];

    [self assert:@"one two three!" equals:[textStorage string]];
    [self assert:@"characters and attributes {13, 1} 1" equals:[self reports]];
}

/*
    A range that reaches past the end is refused before anything changes. The text storage does not
    record it, so the next change is reported with its own range.
*/
- (void)testARefusedRangeIsNotReportedWithLaterChanges
{
    var range = CPMakeRange(8, 9),
        insertedText = [[CPAttributedString alloc] initWithString:@"!"],
        changes = [
            [@"setAttributes:range:", function() { [textStorage setAttributes:@{@"emphasis": 2} range:range]; }],
            [@"addAttribute:value:range:", function() { [textStorage addAttribute:@"emphasis" value:2 range:range]; }],
            [@"replaceCharactersInRange:withString:", function() { [textStorage replaceCharactersInRange:range withString:@"!"]; }],
            [@"replaceCharactersInRange:withAttributedString:", function() { [textStorage replaceCharactersInRange:range withAttributedString:insertedText]; }]
        ];

    for (var i = 0; i < changes.length; i++)
    {
        [self makeTextStorage];
        [self assertThrows:changes[i][1]];
        [textStorage replaceCharactersInRange:CPMakeRange(0, 3) withString:@"1"];

        [self assert:@"1 two three" equals:[textStorage string] message:changes[i][0]];
        [self assert:1 equals:[textStorage attribute:@"emphasis" atIndex:10 effectiveRange:nil] message:changes[i][0]];
        [self assert:@"characters {0, 1} -2" equals:[self reports] message:changes[i][0]];
    }
}

// MARK: - One style for each paragraph

/*
    The first character decides, also when it has no style. A carriage return and the line feed after
    it end one paragraph. The results are those of NSMutableAttributedString.
*/
- (void)testAParagraphTakesTheStyleOfItsFirstCharacter
{
    var paragraphs = [
            [@"abcdef\n", @"ccc----", @"abcdef/ ccccccc"],
            [@"abcdef\n", @"---ccc-", @"abcdef/ -------"],
            [@"abc\r\ndef", @"ccc--rrr", @"abc\\/def cccccrrr"]
        ];

    for (var i = 0; i < paragraphs.length; i++)
    {
        var text = textWithStyles(paragraphs[i][0], paragraphs[i][1]);

        [text fixParagraphStyleAttributeInRange:CPMakeRange(0, [text length])];
        [self assert:paragraphs[i][2] equals:descriptionOfStyles(text) message:paragraphs[i][1]];
    }
}

- (void)testOnlyTheParagraphsInTheRangeAreFixed
{
    var text = textWithStyles(@"one\ntwo", @"c---r--");

    [text fixAttributesInRange:CPMakeRange(0, 4)];
    [self assert:@"one/two ccccr--" equals:descriptionOfStyles(text)];

    [self assertThrows:function() { [text fixAttributesInRange:CPMakeRange(4, 4)]; }];
    [self assert:@"one/two ccccr--" equals:descriptionOfStyles(text)];
}

/*
    After the fixing, the delegate is told of a range that also covers the characters that have got
    another style. The layout managers are told of two ranges: that of the change, and this one. The
    first five results are those of NSTextStorage and of a subclass of it.
*/
- (void)testATextStorageGivesEveryChangedParagraphOneStyle
{
    var centeredStyle = [textWithStyles(@"x", @"c") attribute:CPParagraphStyleAttributeName atIndex:0 effectiveRange:nil],
        lineWithoutStyle = [[CPAttributedString alloc] initWithString:@"\nlog\n"],
        letterWithoutStyle = [[CPAttributedString alloc] initWithString:@"x"],
        classes = [CPTextStorage, _CPTextStorageTestSubclass],
        changes = [
            [@"a line without a style added after a centered one", @"one", @"ccc",
                function(aStorage) { [aStorage appendAttributedString:lineWithoutStyle]; },
                @"one/log/ cccc----",
                @"characters and attributes {3, 5} 5",
                @"characters and attributes {3, 5} 5"],
            [@"a centered line joined to one without a style", @"one\ntwo", @"----ccc",
                function(aStorage) { [aStorage deleteCharactersInRange:CPMakeRange(3, 1)]; },
                @"onetwo ------",
                @"characters and attributes {3, 3} -1",
                @"characters and attributes {3, 0} -1, invalidated {3, 3}"],
            [@"a line without a style joined to a centered one", @"one\ntwo", @"cccc---",
                function(aStorage) { [aStorage deleteCharactersInRange:CPMakeRange(3, 1)]; },
                @"onetwo cccccc",
                @"characters and attributes {3, 3} -1",
                @"characters and attributes {3, 0} -1, invalidated {3, 3}"],
            [@"a style set for the end of a line", @"one two", @"-------",
                function(aStorage) { [aStorage addAttribute:CPParagraphStyleAttributeName value:centeredStyle range:CPMakeRange(4, 3)]; },
                @"one two -------",
                @"attributes {4, 3} 0",
                @"attributes {4, 3} 0"],
            [@"a letter without a style put before a centered line", @"one", @"ccc",
                function(aStorage) { [aStorage insertAttributedString:letterWithoutStyle atIndex:0]; },
                @"xone ----",
                @"characters and attributes {0, 4} 1",
                @"characters and attributes {0, 1} 1, invalidated {0, 4}"],
            [@"a new text of three lines", @"one", @"---",
                function(aStorage) { [aStorage setAttributedString:textWithStyles(@"one\ntwo\nsix", @"c---r---c--")]; },
                @"one/two/six ccccrrrrccc",
                @"characters and attributes {0, 11} 8",
                @"characters and attributes {0, 11} 8"]
        ];

    for (var i = 0; i < changes.length; i++)
    {
        for (var j = 0; j < classes.length; j++)
        {
            var storage = [[classes[j] alloc] init],
                delegate = [[_CPTextStorageTestDelegate alloc] init],
                message = CPStringFromClass(classes[j]) + ", " + changes[i][0];

            recorder = [[_CPTextStorageTestRecorder alloc] init];
            [storage setAttributedString:textWithStyles(changes[i][1], changes[i][2])];
            [storage setDelegate:delegate];
            [storage addLayoutManager:recorder];
            changes[i][3](storage);

            [self assert:changes[i][4] equals:descriptionOfStyles(storage) message:message];
            [self assert:"did " + changes[i][5] equals:[[delegate messages] lastObject] message:message];
            [self assert:changes[i][6] equals:[self reports] message:message];
        }
    }
}

- (void)testAGroupWithoutAChangeHasNothingToFix
{
    [self assertNoThrow:function()
    {
        [textStorage beginEditing];
        [textStorage endEditing];
    }];

    [self assert:@"one two three" equals:[textStorage string]];
}

// MARK: - The writing direction of a paragraph

/*
    U+05D0 is a Hebrew letter and U+0627 an Arabic one. U+1E900 is a letter of the Adlam script, which is also written
    from right to left, and takes two places in the string. U+1D400 is a mathematical letter A, and takes two places as
    well.
*/
- (void)testTheFirstLetterDecidesTheWritingDirection
{
    var cases = [
            [@"abc \u05D0", CPWritingDirectionLeftToRight],
            [@"\u05D0 abc", CPWritingDirectionRightToLeft],
            [@"\u0627 abc", CPWritingDirectionRightToLeft],
            [@"\uD83A\uDD00 abc", CPWritingDirectionRightToLeft],
            [@"\uD835\uDC00 \u05D0", CPWritingDirectionLeftToRight],
            [@"\u4E2D \u05D0", CPWritingDirectionLeftToRight],
            [@"12. (\u05D0) abc", CPWritingDirectionRightToLeft],
            [@"\uD83D\uDE00 \u05D0", CPWritingDirectionRightToLeft],
            [@"12, 3!", CPWritingDirectionLeftToRight],
            [@"", CPWritingDirectionLeftToRight]
        ];

    for (var i = 0; i < cases.length; i++)
    {
        var text = [[CPAttributedString alloc] initWithString:cases[i][0]];

        [self assert:cases[i][1] equals:[text _writingDirectionOfParagraphAtIndex:0] message:@"case " + i];
    }
}

/*
    U+200E is the left-to-right mark, U+200F the right-to-left mark, and U+061C the Arabic letter mark. They cannot be
    seen, and count as letters.
*/
- (void)testAMarkDecidesTheWritingDirectionLikeALetter
{
    var cases = [
            [@"\u200E\u05D0", CPWritingDirectionLeftToRight],
            [@"\u200Fabc", CPWritingDirectionRightToLeft],
            [@"\u061Cabc", CPWritingDirectionRightToLeft]
        ];

    for (var i = 0; i < cases.length; i++)
    {
        var text = [[CPAttributedString alloc] initWithString:cases[i][0]];

        [self assert:cases[i][1] equals:[text _writingDirectionOfParagraphAtIndex:0] message:@"case " + i];
    }
}

/*
    An isolate begins with one of the characters U+2066, U+2067 and U+2068, and ends with U+2069. It can contain other
    isolates. Without an end, it goes on to the end of the paragraph.
*/
- (void)testLettersInAnIsolateDoNotDecideTheWritingDirection
{
    var cases = [
            [@"\u2067\u05D0\u2069 abc", CPWritingDirectionLeftToRight],
            [@"\u2066abc\u2069 \u05D0", CPWritingDirectionRightToLeft],
            [@"\u2068a \u2066b\u2069 c\u2069 \u05D0", CPWritingDirectionRightToLeft],
            [@"\u2067\u05D0 abc", CPWritingDirectionLeftToRight],
            [@"\u2069\u05D0", CPWritingDirectionRightToLeft]
        ];

    for (var i = 0; i < cases.length; i++)
    {
        var text = [[CPAttributedString alloc] initWithString:cases[i][0]];

        [self assert:cases[i][1] equals:[text _writingDirectionOfParagraphAtIndex:0] message:@"case " + i];
    }
}

/*
    Each index stands for the paragraph that contains it, also that of a line end. An isolate without an end does not
    reach into the next paragraph. The last paragraph is empty.
*/
- (void)testEachParagraphHasAWritingDirectionOfItsOwn
{
    var text = [[CPAttributedString alloc] initWithString:@"\u2067a\n\u05D0 b\n12\n"],
        directions = [];

    for (var i = 0; i <= [text length]; i++)
        directions.push([text _writingDirectionOfParagraphAtIndex:i]);

    [self assert:[0, 0, 0, 1, 1, 1, 1, 0, 0, 0, 0] equals:directions];
}

- (void)testAWritingDirectionInTheStyleComesBeforeThatOfTheLetters
{
    var directions = [CPWritingDirectionLeftToRight, CPWritingDirectionRightToLeft];

    for (var i = 0; i < directions.length; i++)
    {
        var text = [[CPAttributedString alloc] initWithString:@"a\n\u05D0"],
            style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

        [style setBaseWritingDirection:directions[i]];
        [text addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 3)];

        [self assert:directions[i] equals:[text _writingDirectionOfParagraphAtIndex:0]];
        [self assert:directions[i] equals:[text _writingDirectionOfParagraphAtIndex:2]];
    }
}

// MARK: - Attachments, fonts and the time of fixing

/*
    Only an attachment character keeps an attachment. The other attributes stay as they are.
*/
- (void)testOrdinaryCharactersInTheRangeLoseTheirAttachment
{
    var text = textWithAttachments(@"ab*cd*e");

    [text fixAttachmentAttributeInRange:CPMakeRange(1, 4)];
    [self assert:@"ab*cd*e a-a--aa" equals:descriptionOfAttachments(text)];

    [self assertThrows:function() { [text fixAttachmentAttributeInRange:CPMakeRange(5, 3)]; }];
    [self assert:@"ab*cd*e a-a--aa" equals:descriptionOfAttachments(text)];
}

/*
    Text that takes the place of an attachment, or is added after it, receives its attributes. A text
    storage removes the attachment from it.
*/
- (void)testATextStorageRemovesAttachmentsFromOrdinaryText
{
    var classes = [CPTextStorage, _CPTextStorageTestSubclass],
        changes = [
            [@"text added after an attachment",
                function(aStorage) { [aStorage replaceCharactersInRange:CPMakeRange(1, 0) withString:@"ab"]; },
                @"*ab a--"],
            [@"an attachment replaced by text",
                function(aStorage) { [aStorage replaceCharactersInRange:CPMakeRange(0, 1) withString:@"ab"]; },
                @"ab --"],
            [@"text added after the attachment was deleted",
                function(aStorage)
                {
                    [aStorage deleteCharactersInRange:CPMakeRange(0, 1)];
                    [aStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"ab"];
                },
                @"ab --"],
            [@"a new text with an attachment on every character",
                function(aStorage) { [aStorage setAttributedString:textWithAttachments(@"a*b")]; },
                @"a*b -a-"]
        ];

    for (var i = 0; i < changes.length; i++)
    {
        for (var j = 0; j < classes.length; j++)
        {
            var storage = [[classes[j] alloc] init];

            [storage setAttributedString:textWithAttachments(@"*")];
            changes[i][1](storage);

            [self assert:changes[i][2] equals:descriptionOfAttachments(storage) message:CPStringFromClass(classes[j]) + ", " + changes[i][0]];
        }
    }
}

/*
    A subclass can change how one attribute is fixed, because each has a method of its own.
*/
- (void)testFixingTheAttributesFixesEachOfThem
{
    var text = [[_CPTextStorageTestFixingRecorder alloc] init];

    [text replaceCharactersInRange:CPMakeRange(0, 0) withString:@"one"];
    [text fixAttributesInRange:CPMakeRange(1, 2)];

    [self assert:@"attachment {1, 2}; font {1, 2}; paragraph style {1, 2}" equals:[text messages].join("; ")];
}

/*
    The browser chooses another font for a character that the font does not have. The attribute stays.
*/
- (void)testFixingTheFontLeavesTheAttributeAsItIs
{
    var font = [CPFont systemFontOfSize:12.0],
        text = [[CPAttributedString alloc] initWithString:@"one \u6f22" attributes:@{CPFontAttributeName:font}];

    [text fixFontAttributeInRange:CPMakeRange(0, 5)];
    [self assert:font same:[text attribute:CPFontAttributeName atIndex:4 effectiveRange:nil]];

    [self assertThrows:function() { [text fixFontAttributeInRange:CPMakeRange(4, 2)]; }];
}

/*
    A text storage fixes its attributes with each change, not when they are read. A subclass may still
    ask for it before it returns attributes, as subclasses do in AppKit.
*/
- (void)testATextStorageFixesItsAttributesAtOnce
{
    [self assert:NO same:[textStorage fixesAttributesLazily]];

    [textStorage ensureAttributesAreFixedInRange:CPMakeRange(0, 13)];
    [self assert:@"" equals:[self reports] message:@"nothing has changed"];
}

// MARK: - Subclasses

/*
    Changes a text in each way that a text storage offers, once in a CPTextStorage and once in a
    subclass that keeps its text elsewhere. Both hold the same text afterwards, and both report the
    same change, once.
*/
- (void)testASubclassWithItsOwnTextReportsEveryChangeOnce
{
    var text = [[CPAttributedString alloc] initWithString:@"one two three" attributes:@{@"emphasis": 1}],
        insertedText = [[CPAttributedString alloc] initWithString:@"ab" attributes:@{@"emphasis": 2}],
        range = CPMakeRange(4, 3),
        classes = [CPTextStorage, _CPTextStorageTestSubclass],
        changes = [
            [@"insertAttributedString:atIndex:", function(aStorage) { [aStorage insertAttributedString:insertedText atIndex:4]; }],
            [@"appendAttributedString:", function(aStorage) { [aStorage appendAttributedString:insertedText]; }],
            [@"setAttributedString:", function(aStorage) { [aStorage setAttributedString:insertedText]; }],
            [@"replaceCharactersInRange:withAttributedString:", function(aStorage) { [aStorage replaceCharactersInRange:range withAttributedString:insertedText]; }],
            [@"replaceCharactersInRange:withString:", function(aStorage) { [aStorage replaceCharactersInRange:range withString:@"2"]; }],
            [@"deleteCharactersInRange:", function(aStorage) { [aStorage deleteCharactersInRange:range]; }],
            [@"setAttributes:range:", function(aStorage) { [aStorage setAttributes:@{@"emphasis": 2} range:range]; }],
            [@"addAttribute:value:range:", function(aStorage) { [aStorage addAttribute:@"emphasis" value:2 range:range]; }],
            [@"removeAttribute:range:", function(aStorage) { [aStorage removeAttribute:@"emphasis" range:range]; }]
        ];

    for (var i = 0; i < changes.length; i++)
    {
        var results = [];

        for (var j = 0; j < classes.length; j++)
        {
            var storage = [[classes[j] alloc] init],
                result = "";

            recorder = [[_CPTextStorageTestRecorder alloc] init];
            [storage setAttributedString:text];
            [storage addLayoutManager:recorder];
            changes[i][1](storage);

            for (var index = 0; index < [storage length]; index++)
                result += [[storage string] characterAtIndex:index] + [storage attribute:@"emphasis" atIndex:index effectiveRange:nil];

            results.push(result + " " + [self reports]);
        }

        [self assert:1 equals:[[recorder reports] count] message:changes[i][0]];
        [self assert:results[0] equals:results[1] message:changes[i][0]];
    }
}

/*
    The view reads its text, lays it out and changes it through the methods of the subclass.
*/
- (void)testATextViewShowsASubclassWithItsOwnText
{
    var storage = [[_CPTextStorageTestSubclass alloc] init],
        layoutManager = [[CPLayoutManager alloc] init],
        container = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(300.0, 1e7)],
        theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 400.0) styleMask:CPWindowNotSizable],
        laidOutText = "";

    [storage addLayoutManager:layoutManager];
    [layoutManager addTextContainer:container];

    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 300.0) textContainer:container];

    [[theWindow contentView] addSubview:textView];
    [textView setString:@"one two"];
    [textView setSelectedRange:CPMakeRange(7, 0)];
    [textView insertText:@"!"];

    [self assert:@"one two!" equals:[storage string]];
    [self assert:@"one two!" equals:[textView string]];
    [self assert:@"one two!" equals:[textView stringValue]];
    [self assert:@"one two!" equals:[textView objectValue]];

    [textView setRichText:YES];
    [self assert:@"one two!" equals:[[textView objectValue] string]];

    var runs = layoutManager._lineFragments[0]._runs;

    for (var i = 0; i < runs.length; i++)
        laidOutText += [runs[i] string];

    [self assert:@"one two!" equals:laidOutText];
}

// MARK: - Copying

/*
    A copy of a text storage is an attributed string without layout managers. Changing it changes
    nothing in the text storage, and the layout managers are told nothing.
*/
- (void)testACopyOfATextStorageIsAnAttributedString
{
    var duplicate = [textStorage copy],
        mutableDuplicate = [textStorage mutableCopy];

    [self assert:CPAttributedString same:[duplicate class]];
    [self assert:CPMutableAttributedString same:[mutableDuplicate class]];
    [self assertTrue:[textStorage isEqual:duplicate]];
    [self assertTrue:[textStorage isEqual:mutableDuplicate]];

    [duplicate deleteCharactersInRange:CPMakeRange(0, 4)];
    [mutableDuplicate addAttribute:@"emphasis" value:2 range:CPMakeRange(0, 3)];

    [self assert:@"" equals:[self reports]];
    [self assert:@"one two three" equals:[textStorage string]];
    [self assert:1 equals:[textStorage attribute:@"emphasis" atIndex:0 effectiveRange:nil]];
}

// MARK: - Delegate

- (void)testTheDelegateIsToldBeforeTheLayoutManagers
{
    var delegate = [[_CPTextStorageTestDelegate alloc] init],
        reportsBefore = nil;

    [delegate setChangeInDid:function() { reportsBefore = [self reports]; }];
    [textStorage setDelegate:delegate];
    [textStorage replaceCharactersInRange:CPMakeRange(4, 3) withString:@"2"];

    [self assert:[@"will characters {4, 1} -2", @"did characters {4, 1} -2"] equals:[delegate messages]];
    [self assert:@"" equals:reportsBefore];
    [self assert:@"characters {4, 1} -2" equals:[self reports]];
}

- (void)testNoChangeIsPendingAfterTheReport
{
    [textStorage replaceCharactersInRange:CPMakeRange(4, 3) withString:@"2"];

    [self assert:CPStringFromRange(CPMakeRange(CPNotFound, 0)) equals:CPStringFromRange([textStorage editedRange])];
    [self assert:0 equals:[textStorage editedMask]];
    [self assert:0 equals:[textStorage changeInLength]];
}

/*
    A delegate often extends the range of the change, for example to whole paragraphs, to color the
    text there. The layout managers are told of the change as it was made.
*/
- (void)testChangingTheReturnedRangeLeavesTheReportAsItIs
{
    var changeReturnedRange = function()
        {
            var range = [textStorage editedRange];

            range.location = 0;
            range.length = 1;
        },
        delegate = [[_CPTextStorageTestDelegate alloc] init];

    // While nothing has changed.
    changeReturnedRange();
    [textStorage replaceCharactersInRange:CPMakeRange(4, 3) withString:@"2"];
    [self assert:@"characters {4, 1} -2" equals:[self reports]];

    // Within a group.
    [self makeTextStorage];
    [textStorage beginEditing];
    [textStorage replaceCharactersInRange:CPMakeRange(4, 3) withString:@"2"];
    changeReturnedRange();
    [textStorage endEditing];
    [self assert:@"characters {4, 1} -2" equals:[self reports]];

    // In the delegate.
    [self makeTextStorage];
    [delegate setChangeInDid:changeReturnedRange];
    [textStorage setDelegate:delegate];
    [textStorage replaceCharactersInRange:CPMakeRange(4, 3) withString:@"2"];
    [self assert:@"characters {4, 1} -2" equals:[self reports]];
}

/*
    Only a change of the text, or -edited:range:changeInLength:, records a change.
*/
- (void)testTheRecordOfAChangeCannotBeSet
{
    [self assertFalse:[textStorage respondsToSelector:@selector(setEditedMask:)]];
    [self assertFalse:[textStorage respondsToSelector:@selector(setEditedRange:)]];
    [self assertFalse:[textStorage respondsToSelector:@selector(setChangeInLength:)]];
}

- (void)testChangingTheReturnedLayoutManagersLeavesThoseOfTheTextStorage
{
    [[textStorage layoutManagers] removeAllObjects];

    [self assert:[recorder] equals:[textStorage layoutManagers]];

    [textStorage replaceCharactersInRange:CPMakeRange(4, 3) withString:@"2"];
    [self assert:@"characters {4, 1} -2" equals:[self reports]];
}

- (void)testTheDeprecatedMethodsOfTheDelegateAreBothSent
{
    var delegate = [[_CPTextStorageTestDeprecatedDelegate alloc] init];

    [textStorage setDelegate:delegate];
    [textStorage replaceCharactersInRange:CPMakeRange(4, 3) withString:@"2"];

    [self assert:[@"will CPTextStorageWillProcessEditingNotification", @"did CPTextStorageDidProcessEditingNotification"]
          equals:[delegate messages]];
}

/*
    The recorder has only the second of the two deprecated methods.
*/
- (void)testADelegateMayHaveOnlyOneMethod
{
    [textStorage setDelegate:recorder];
    [textStorage replaceCharactersInRange:CPMakeRange(4, 3) withString:@"2"];

    [self assert:1 equals:[recorder numberOfNotifications]];
}

/*
    Before the attributes are fixed, the delegate may change characters and attributes. Its change
    belongs to the change that it is told of, and the delegate is not told of it again.
*/
- (void)testTheDelegateMayChangeTheTextBeforeTheAttributesAreFixed
{
    var delegate = [[_CPTextStorageTestDelegate alloc] init];

    [delegate setChangeInWill:function()
    {
        [textStorage beginEditing];
        [textStorage replaceCharactersInRange:CPMakeRange(0, 3) withString:@"1"];
        [textStorage endEditing];
    }];
    [textStorage setDelegate:delegate];
    [textStorage appendAttributedString:[[CPAttributedString alloc] initWithString:@"!"]];

    [self assert:@"1 two three!" equals:[textStorage string]];
    [self assert:[@"will characters and attributes {13, 1} 1", @"did characters and attributes {0, 12} -1"] equals:[delegate messages]];
    [self assert:@"characters and attributes {0, 12} -1" equals:[self reports]];
}

/*
    After the attributes are fixed, the delegate may still change attributes. The layout managers are
    told of a range that covers these changes too.
*/
- (void)testTheDelegateMayChangeAttributesAfterTheAttributesAreFixed
{
    var delegate = [[_CPTextStorageTestDelegate alloc] init];

    [delegate setChangeInDid:function() { [textStorage addAttribute:@"emphasis" value:2 range:CPMakeRange(0, 3)]; }];
    [textStorage setDelegate:delegate];
    [textStorage replaceCharactersInRange:CPMakeRange(4, 3) withString:@"2"];

    [self assert:2 equals:[textStorage attribute:@"emphasis" atIndex:0 effectiveRange:nil]];
    [self assert:[@"will characters {4, 1} -2", @"did characters {4, 1} -2"] equals:[delegate messages]];
    [self assert:@"characters and attributes {0, 5} -2" equals:[self reports]];
}

/*
    The delegate raises an exception once. The layout managers are not told of that change then, but
    with the next one.
*/
- (void)testAnExceptionInTheDelegateLeavesChangesReported
{
    var delegate = [[_CPTextStorageTestDelegate alloc] init],
        insertedText = [[CPAttributedString alloc] initWithString:@"ab"];

    [delegate setChangeInWill:function()
    {
        [delegate setChangeInWill:nil];
        [CPException raise:CPGenericException reason:@"The delegate fails."];
    }];
    [textStorage setDelegate:delegate];

    [self assertThrows:function() { [textStorage replaceCharactersInRange:CPMakeRange(12, 1) withString:@"e!"]; }];
    [self assert:@"" equals:[self reports]];
    [textStorage replaceCharactersInRange:CPMakeRange(0, 3) withAttributedString:insertedText];

    [self assert:@"ab two three!" equals:[textStorage string]];
    [self assert:@"characters and attributes {0, 13} 0" equals:[self reports]];
}

@end
