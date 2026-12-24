@import <AppKit/CPApplication.j>
@import <AppKit/CPTextView.j>

/*
    Takes the place of a layout manager and of an observer, and keeps what a text storage tells them.
    A report reads "characters {4, 2} 2": what changed, the range of the changed text, and by how
    many characters the text grew.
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
    var changedParts = [];

    if (aMask & CPTextStorageEditedCharacters)
        changedParts.push("characters");

    if (aMask & CPTextStorageEditedAttributes)
        changedParts.push("attributes");

    _reports.push(changedParts.join(" and ") + " " + CPStringFromRange(aRange) + " " + aChange);
}

- (void)textStorageDidProcessEditing:(CPNotification)aNotification
{
    _numberOfNotifications++;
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

@end
