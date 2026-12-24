@import <AppKit/CPApplication.j>
@import <AppKit/CPTextContainer.j>
@import <AppKit/CPTextView.j>

/*
    A text storage, a layout manager, a text container and a text view show a text together. These tests
    connect them, exchange them and take them apart.

    Without a browser, text has no size. In these tests letters are 0 points wide, and the font makes a
    line 12 points high.
*/
@implementation CPTextContainerTest : OJTestCase
{
    CPFont font;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    // Fonts are shared, so this one has a name of its own. The typesetter adds a fifth between the lines.
    font = [CPFont fontWithName:@"CPTextContainerTest" size:10.0];

    font._ascender = 8.0;
    font._descender = -2.0;
    font._lineHeight = 12.0;
}

// MARK: Helpers

- (CPTextStorage)textStorageWithString:(CPString)aString
{
    return [[CPTextStorage alloc] initWithString:aString attributes:@{CPFontAttributeName: font}];
}

/*
    Returns a text container with room for aHeight points of text.
*/
- (CPTextContainer)textContainerWithHeight:(float)aHeight
{
    return [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(300.0, aHeight)];
}

/*
    Returns a new text view that shows the text of aTextStorage, with a text container and a layout manager
    of its own.
*/
- (CPTextView)textViewShowing:(CPTextStorage)aTextStorage
{
    var layoutManager = [[CPLayoutManager alloc] init],
        container = [self textContainerWithHeight:1e7];

    [aTextStorage addLayoutManager:layoutManager];
    [layoutManager addTextContainer:container];

    return [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0) textContainer:container];
}

/*
    Returns the text of all lines that aLayoutManager has laid out.
*/
- (CPString)textLaidOutBy:(CPLayoutManager)aLayoutManager
{
    var lineFragments = aLayoutManager._lineFragments,
        text = "";

    for (var i = 0; i < lineFragments.length; i++)
    {
        var runs = lineFragments[i]._runs;

        for (var j = 0; j < runs.length; j++)
            text += runs[j].string;
    }

    return text;
}

/*
    Returns the range of the text in each text container of aLayoutManager.
*/
- (CPArray)rangesOfTextContainersOf:(CPLayoutManager)aLayoutManager
{
    var containers = [aLayoutManager textContainers],
        ranges = [];

    for (var i = 0; i < [containers count]; i++)
        ranges.push(CPStringFromRange([aLayoutManager glyphRangeForTextContainer:containers[i]]));

    return ranges;
}

// MARK: - Assembly

/*
    A text container belongs to a layout manager once it is added to one, and a layout manager to a text
    storage once it is added to one. Neither makes the other object itself.
*/
- (void)testNewTextObjectsAreNotConnected
{
    var layoutManager = [[CPLayoutManager alloc] init];

    [self assertNull:[[self textContainerWithHeight:1e7] layoutManager]];
    [self assertNull:[[[CPTextContainer alloc] init] layoutManager]];
    [self assertNull:[layoutManager textStorage]];
    [self assert:0 equals:[[layoutManager textContainers] count]];
}

- (void)testATextViewMadeWithAFrameHasAllItsTextObjects
{
    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0)],
        container = [textView textContainer],
        layoutManager = [textView layoutManager],
        textStorage = [textView textStorage];

    [self assertNotNull:textStorage];
    [self assert:textView same:[container textView]];
    [self assert:layoutManager same:[container layoutManager]];
    [self assert:textStorage same:[layoutManager textStorage]];
    [self assert:1 equals:[[layoutManager textContainers] count]];
    [self assert:container same:[layoutManager textContainers][0]];
    [self assert:1 equals:[[textStorage layoutManagers] count]];
    [self assert:layoutManager same:[textStorage layoutManagers][0]];
}

/*
    Three steps connect the four objects: the layout manager is added to the text storage, the text
    container is added to the layout manager, and the text view is made with the text container. The
    result is the same in every order. The text keeps its font, the text view grows to the height of the
    text, and typing changes the text storage.
*/
- (void)testATextViewShowsItsTextInEveryOrderOfAssembly
{
    var orders = [
            ["layout manager", "text container", "text view"],
            ["layout manager", "text view", "text container"],
            ["text container", "layout manager", "text view"],
            ["text container", "text view", "layout manager"],
            ["text view", "layout manager", "text container"],
            ["text view", "text container", "layout manager"]
        ],
        height = 0.0;

    for (var i = 0; i < orders.length; i++)
    {
        var message = orders[i].join(", "),
            textStorage = [self textStorageWithString:@"one\ntwo\nthree\nfour"],
            layoutManager = [[CPLayoutManager alloc] init],
            container = [self textContainerWithHeight:1e7],
            textView = nil;

        for (var j = 0; j < orders[i].length; j++)
        {
            switch (orders[i][j])
            {
                case "layout manager":
                    [textStorage addLayoutManager:layoutManager];
                    break;

                case "text container":
                    [layoutManager addTextContainer:container];
                    break;

                case "text view":
                    textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0) textContainer:container];
                    break;
            }
        }

        [self assert:container same:[textView textContainer] message:message];
        [self assert:layoutManager same:[textView layoutManager] message:message];
        [self assert:textStorage same:[textView textStorage] message:message];
        [self assert:@"one\ntwo\nthree\nfour" equals:[textView string] message:message];
        [self assert:@"one\ntwo\nthree\nfour" equals:[self textLaidOutBy:layoutManager] message:message];
        [self assert:font equals:[textStorage attribute:CPFontAttributeName atIndex:0 effectiveRange:nil] message:message];

        if (i === 0)
            height = [textView frameSize].height;

        // Four lines of 12 points do not fit in the 20 points that the text view was made with.
        [self assertTrue:height >= 48.0 message:message];
        [self assert:height equals:[textView frameSize].height message:message];

        [textView insertText:@"zero "];

        [self assert:@"zero one\ntwo\nthree\nfour" equals:[textStorage string] message:message];
        [self assert:@"zero one\ntwo\nthree\nfour" equals:[self textLaidOutBy:layoutManager] message:message];
    }
}

/*
    While its text objects are not connected, a text view has no text. It can be placed, sized and set up,
    and it does not take the keyboard. A text view may also be made without a text container.
*/
- (void)testATextViewCanWaitForItsTextObjects
{
    var theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 400.0) styleMask:CPWindowNotSizable],
        containers = [[self textContainerWithHeight:1e7], nil];

    for (var i = 0; i < containers.length; i++)
    {
        var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0) textContainer:containers[i]];

        [[theWindow contentView] addSubview:textView];
        [textView setFrameSize:CGSizeMake(200.0, 50.0)];
        [textView setFont:font];
        [textView setTextColor:[CPColor redColor]];
        [textView setSelectedRange:CPMakeRange(3, 2)];
        [textView insertText:@"one"];

        [self assertNull:[textView layoutManager]];
        [self assertNull:[textView textStorage]];
        [self assert:@"{200, 50}" equals:CPStringFromSize([textView frameSize])];
        [self assert:@"{0, 0}" equals:CPStringFromRange([textView selectedRange])];
        [self assertFalse:[textView acceptsFirstResponder]];
    }
}

- (void)testADecodedTextViewHasAllItsTextObjects
{
    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0)];

    [textView setString:@"one two"];

    var decoded = [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:textView]],
        container = [decoded textContainer],
        layoutManager = [decoded layoutManager],
        textStorage = [decoded textStorage];

    [self assert:@"one two" equals:[decoded string]];
    [self assert:@"one two" equals:[self textLaidOutBy:layoutManager]];
    [self assert:decoded same:[container textView]];
    [self assert:layoutManager same:[container layoutManager]];
    [self assert:textStorage same:[layoutManager textStorage]];
    [self assert:1 equals:[[layoutManager textContainers] count]];
    [self assert:1 equals:[[textStorage layoutManagers] count]];
}

// MARK: - Exchange

- (void)testATextViewShowsTheTextOfAnotherTextStorage
{
    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0)],
        layoutManager = [textView layoutManager],
        firstStorage = [textView textStorage],
        secondStorage = [self textStorageWithString:@"four"];

    [textView setString:@"one two three"];
    [textView setSelectedRange:CPMakeRange(4, 9)];

    [firstStorage removeLayoutManager:layoutManager];

    [self assertNull:[textView textStorage]];
    [self assert:@"" equals:[self textLaidOutBy:layoutManager]];
    [self assert:@"{0, 0}" equals:CPStringFromRange([textView selectedRange])];

    [secondStorage addLayoutManager:layoutManager];

    [self assert:secondStorage same:[textView textStorage]];
    [self assert:@"four" equals:[self textLaidOutBy:layoutManager]];

    [textView setSelectedRange:CPMakeRange(4, 0)];
    [textView insertText:@"!"];

    [self assert:@"four!" equals:[secondStorage string]];
    [self assert:@"four!" equals:[self textLaidOutBy:layoutManager]];
    [self assert:@"one two three" equals:[firstStorage string]];
}

- (void)testATextViewFollowsItsTextContainerToAnotherLayoutManager
{
    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0)],
        container = [textView textContainer],
        firstManager = [textView layoutManager],
        secondManager = [[CPLayoutManager alloc] init],
        secondStorage = [self textStorageWithString:@"four"];

    [textView setString:@"one two three"];
    [secondStorage addLayoutManager:secondManager];

    [firstManager removeTextContainerAtIndex:0];

    [self assertNull:[container layoutManager]];
    [self assertNull:[textView layoutManager]];
    [self assertNull:[textView textStorage]];
    [self assert:@"" equals:[self textLaidOutBy:firstManager]];

    [secondManager addTextContainer:container];

    [self assert:secondManager same:[textView layoutManager]];
    [self assert:secondStorage same:[textView textStorage]];
    [self assert:@"four" equals:[textView string]];
    [self assert:@"four" equals:[self textLaidOutBy:secondManager]];
}

/*
    A view in the text is a subview of the text view while its line is shown.
*/
- (void)testTheLinesOfTheOldTextLeaveTheTextView
{
    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0)],
        layoutManager = [textView layoutManager],
        textStorage = [textView textStorage],
        view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 20.0, 10.0)];

    [textStorage appendAttributedString:[CPTextStorage attributedStringWithAttachment:view]];
    [layoutManager drawGlyphsForGlyphRange:CPMakeRange(0, 1) atPoint:CGPointMakeZero()];

    [self assert:textView same:[view superview]];

    [textStorage removeLayoutManager:layoutManager];

    [self assertNull:[view superview]];
}

/*
    Two text views show one text storage. Replacing it through either layout manager gives both of them the
    new text. A selection stays where it is, or moves to the end of a text that is too short for it.
*/
- (void)testReplaceTextStorageShowsTheNewTextInAllTextViews
{
    var oldStorage = [self textStorageWithString:@"one two three"],
        newStorage = [self textStorageWithString:@"four five"],
        textViews = [[self textViewShowing:oldStorage], [self textViewShowing:oldStorage]],
        layoutManagers = [oldStorage layoutManagers];

    [textViews[0] setSelectedRange:CPMakeRange(5, 4)];
    [textViews[1] setSelectedRange:CPMakeRange(13, 0)];

    [layoutManagers[1] replaceTextStorage:newStorage];

    [self assert:0 equals:[[oldStorage layoutManagers] count]];
    [self assert:layoutManagers equals:[newStorage layoutManagers]];

    for (var i = 0; i < textViews.length; i++)
    {
        [self assert:layoutManagers[i] same:[textViews[i] layoutManager]];
        [self assert:newStorage same:[textViews[i] textStorage]];
        [self assert:@"four five" equals:[self textLaidOutBy:layoutManagers[i]]];
    }

    [self assert:@"{5, 4}" equals:CPStringFromRange([textViews[0] selectedRange])];
    [self assert:@"{9, 0}" equals:CPStringFromRange([textViews[1] selectedRange])];

    [textViews[0] insertText:@"fifteen"];

    [self assert:@"one two three" equals:[oldStorage string]];
    [self assert:@"four fifteen" equals:[self textLaidOutBy:layoutManagers[0]]];
    [self assert:@"four fifteen" equals:[self textLaidOutBy:layoutManagers[1]]];
}

/*
    A layout manager without a text storage is added to the new one. Replacing a text storage by itself
    changes nothing.
*/
- (void)testReplaceTextStorageConnectsALayoutManagerWithoutOne
{
    var textStorage = [self textStorageWithString:@"one"],
        layoutManager = [[CPLayoutManager alloc] init];

    [layoutManager addTextContainer:[self textContainerWithHeight:1e7]];

    for (var i = 0; i < 2; i++)
    {
        [layoutManager replaceTextStorage:textStorage];

        [self assert:textStorage same:[layoutManager textStorage]];
        [self assert:1 equals:[[textStorage layoutManagers] count]];
        [self assert:@"one" equals:[self textLaidOutBy:layoutManager]];
    }
}

/*
    The new layout manager takes the place of the old one: it receives the text storage and all text
    containers in their order. The text view keeps its text and its selection.
*/
- (void)testReplaceLayoutManagerMovesAllTextContainers
{
    var textStorage = [self textStorageWithString:@"one\ntwo\nthree"],
        oldManager = [[CPLayoutManager alloc] init],
        newManager = [[CPLayoutManager alloc] init],
        containers = [[self textContainerWithHeight:10.0], [self textContainerWithHeight:10.0]];

    [textStorage addLayoutManager:oldManager];
    [oldManager addTextContainer:containers[0]];
    [oldManager addTextContainer:containers[1]];

    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0) textContainer:containers[1]];

    [textView setSelectedRange:CPMakeRange(4, 3)];
    [containers[1] replaceLayoutManager:newManager];

    [self assert:containers equals:[newManager textContainers]];
    [self assert:newManager same:[containers[0] layoutManager]];
    [self assert:[@"{0, 4}", @"{4, 9}"] equals:[self rangesOfTextContainersOf:newManager]];
    [self assert:1 equals:[[textStorage layoutManagers] count]];
    [self assert:newManager same:[textStorage layoutManagers][0]];

    [self assert:newManager same:[textView layoutManager]];
    [self assert:textStorage same:[textView textStorage]];
    [self assert:@"{4, 3}" equals:CPStringFromRange([textView selectedRange])];

    [self assert:0 equals:[[oldManager textContainers] count]];
    [self assertNull:[oldManager textStorage]];
    [self assert:@"" equals:[self textLaidOutBy:oldManager]];
}

/*
    The text stays the same, also if the new layout manager showed another one before. A text container
    without a layout manager is added to the new one.
*/
- (void)testReplaceLayoutManagerKeepsTheText
{
    var textView = [self textViewShowing:[self textStorageWithString:@"one"]],
        otherStorage = [self textStorageWithString:@"four"],
        newManager = [[CPLayoutManager alloc] init],
        container = [self textContainerWithHeight:1e7];

    [otherStorage addLayoutManager:newManager];
    [[textView textContainer] replaceLayoutManager:newManager];

    [self assert:0 equals:[[otherStorage layoutManagers] count]];
    [self assert:@"one" equals:[textView string]];
    [self assert:@"one" equals:[self textLaidOutBy:newManager]];

    [container replaceLayoutManager:newManager];

    [self assert:newManager same:[container layoutManager]];
    [self assert:2 equals:[[newManager textContainers] count]];
}

// MARK: - Layout

/*
    The text can change before there is a place for it. It is laid out when a text container is added,
    also without a text view.
*/
- (void)testTextIsLaidOutWhenATextContainerIsAdded
{
    var textStorage = [self textStorageWithString:@"one"],
        layoutManager = [[CPLayoutManager alloc] init];

    [textStorage addLayoutManager:layoutManager];
    [textStorage replaceCharactersInRange:CPMakeRange(3, 0) withString:@" two"];

    [self assert:@"" equals:[self textLaidOutBy:layoutManager]];

    [layoutManager addTextContainer:[self textContainerWithHeight:1e7]];

    [self assert:@"one two" equals:[self textLaidOutBy:layoutManager]];
    [self assert:[@"{0, 7}"] equals:[self rangesOfTextContainersOf:layoutManager]];
}

/*
    The text fills the text containers in their order, and the last one holds the rest. Each has room for
    one line.
*/
- (void)testTheTextIsLaidOutAgainWhenTheTextContainersChange
{
    var layoutManager = [[CPLayoutManager alloc] init],
        inserted = [self textContainerWithHeight:10.0];

    [[self textStorageWithString:@"one\ntwo\nthree"] addLayoutManager:layoutManager];

    [layoutManager addTextContainer:[self textContainerWithHeight:10.0]];
    [self assert:[@"{0, 13}"] equals:[self rangesOfTextContainersOf:layoutManager]];

    [layoutManager addTextContainer:[self textContainerWithHeight:10.0]];
    [self assert:[@"{0, 4}", @"{4, 9}"] equals:[self rangesOfTextContainersOf:layoutManager]];

    [layoutManager insertTextContainer:inserted atIndex:0];
    [self assert:inserted same:[layoutManager textContainers][0]];
    [self assert:[@"{0, 4}", @"{4, 4}", @"{8, 5}"] equals:[self rangesOfTextContainersOf:layoutManager]];

    [layoutManager removeTextContainerAtIndex:0];
    [self assertNull:[inserted layoutManager]];
    [self assert:[@"{0, 4}", @"{4, 9}"] equals:[self rangesOfTextContainersOf:layoutManager]];
}

@end
