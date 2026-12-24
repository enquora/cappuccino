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
    Takes the place of a layout manager and of an observer, and keeps what a text storage tells them.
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
    _reports.push(descriptionOfChange(aMask, aRange, aChange));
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
