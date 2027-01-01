/*
 *  CPTextContainerTest.j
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
    CPFont  font;
    CPArray observedWidths;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    // Fonts are shared, so this one has a name of its own. Its line height contains 2 points of leading.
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
            text += [runs[j] string];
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

/*
    A text container takes its lines along to another text view. The old text view shows no text afterwards.
*/
- (void)testTheLinesFollowTheirTextContainerToAnotherTextView
{
    var oldView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0)],
        newView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0) textContainer:nil],
        container = [oldView textContainer],
        layoutManager = [oldView layoutManager],
        textStorage = [oldView textStorage],
        view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 20.0, 10.0)];

    [textStorage appendAttributedString:[CPTextStorage attributedStringWithAttachment:view]];
    [layoutManager drawGlyphsForGlyphRange:CPMakeRange(0, 1) atPoint:CGPointMakeZero()];

    [self assert:oldView same:[view superview]];

    [container setTextView:newView];

    [self assertNull:[view superview]];
    [self assertNull:[oldView textContainer]];
    [self assertNull:[oldView textStorage]];
    [self assert:newView same:[container textView]];
    [self assert:layoutManager same:[newView layoutManager]];
    [self assert:textStorage same:[newView textStorage]];

    [layoutManager drawGlyphsForGlyphRange:CPMakeRange(0, 1) atPoint:CGPointMakeZero()];

    [self assert:newView same:[view superview]];
}

/*
    In a browser, a page element shows the letters of a line. Here an object stands in for the element, and
    another one for the element of the text view that contains it.
*/
- (void)testTheLettersLeaveTheTextViewThatShowsThem
{
    var textView = [self textViewShowing:[self textStorageWithString:@"one"]],
        layoutManager = [textView layoutManager],
        run = layoutManager._lineFragments[0]._runs[0],
        removedElements = [],
        elementOfTextView = {removeChild: function(anElement) { removedElements.push(anElement); }},
        elementOfLetters = {parentNode: elementOfTextView},
        element = [[_CPTextRunElement alloc] initWithRun:run];

    element._DOMElement = elementOfLetters;
    element._isInPage = YES;
    [run setElement:element];

    [[textView textContainer] setTextView:nil];

    [self assert:1 equals:removedElements.length];
    [self assertTrue:removedElements[0] === elementOfLetters];
    [self assertNull:[run element]];
    [self assert:@"one" equals:[self textLaidOutBy:layoutManager]];
}

/*
    A text view has one text container. The one that it had before is left without a text view.
*/
- (void)testATextViewLeavesItsFormerTextContainer
{
    var firstView = [self textViewShowing:[self textStorageWithString:@"one"]],
        secondView = [self textViewShowing:[self textStorageWithString:@"four"]],
        firstContainer = [firstView textContainer],
        secondContainer = [secondView textContainer];

    [secondView setSelectedRange:CPMakeRange(4, 0)];
    [firstContainer setTextView:secondView];

    [self assertNull:[firstView textContainer]];
    [self assertNull:[secondContainer textView]];
    [self assert:firstContainer same:[secondView textContainer]];
    [self assert:@"one" equals:[secondView string]];
    [self assert:@"{3, 0}" equals:CPStringFromRange([secondView selectedRange])];
}

/*
    The new text view takes the height of the text, and a text container that tracks the width of its text
    view takes the width of the new one, without the inset on both sides.
*/
- (void)testATextContainerAndItsNewTextViewFitEachOther
{
    var oldView = [self textViewShowing:[self textStorageWithString:@"one\ntwo\nthree"]],
        newView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0) textContainer:nil],
        narrowView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 200.0, 20.0) textContainer:nil],
        container = [oldView textContainer],
        height = CGRectGetHeight([oldView frame]);

    [container setTextView:newView];

    [self assertTrue:height > 20.0];
    [self assert:height equals:CGRectGetHeight([newView frame])];
    [self assert:300.0 equals:[container containerSize].width];

    [narrowView setTextContainerInset:CGSizeMake(10.0, 0.0)];
    [container setWidthTracksTextView:YES];
    [container setTextView:narrowView];

    [self assert:180.0 equals:[container containerSize].width];
}

/*
    The new text container takes the place of the old one. The text view keeps its layout manager, its text
    and its selection.
*/
- (void)testReplaceTextContainerKeepsTheTextAndTheSelection
{
    var layoutManager = [[CPLayoutManager alloc] init],
        oldContainer = [self textContainerWithHeight:10.0],
        lastContainer = [self textContainerWithHeight:10.0],
        newContainer = [self textContainerWithHeight:10.0];

    [[self textStorageWithString:@"one\ntwo\nthree"] addLayoutManager:layoutManager];
    [layoutManager addTextContainer:oldContainer];
    [layoutManager addTextContainer:lastContainer];

    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0) textContainer:oldContainer];

    [textView setSelectedRange:CPMakeRange(1, 2)];
    [textView replaceTextContainer:newContainer];

    [self assert:[newContainer, lastContainer] equals:[layoutManager textContainers]];
    [self assert:[@"{0, 4}", @"{4, 9}"] equals:[self rangesOfTextContainersOf:layoutManager]];
    [self assert:newContainer same:[textView textContainer]];
    [self assert:textView same:[newContainer textView]];
    [self assert:layoutManager same:[textView layoutManager]];
    [self assert:@"{1, 2}" equals:CPStringFromRange([textView selectedRange])];
    [self assertNull:[oldContainer textView]];
    [self assertNull:[oldContainer layoutManager]];

    // The other text container of the layout manager can take its place as well.
    [textView replaceTextContainer:lastContainer];

    [self assert:1 equals:[[layoutManager textContainers] count]];
    [self assert:lastContainer same:[layoutManager textContainers][0]];
    [self assert:[@"{0, 13}"] equals:[self rangesOfTextContainersOf:layoutManager]];
    [self assert:@"{1, 2}" equals:CPStringFromRange([textView selectedRange])];
}

/*
    A text container that is in use elsewhere leaves its layout manager and its text view.
*/
- (void)testReplaceTextContainerTakesTheNewOneFromItsFormerPlace
{
    var firstView = [self textViewShowing:[self textStorageWithString:@"one"]],
        secondView = [self textViewShowing:[self textStorageWithString:@"four"]],
        layoutManager = [firstView layoutManager],
        formerManager = [secondView layoutManager],
        container = [secondView textContainer];

    [firstView replaceTextContainer:container];

    [self assert:container same:[firstView textContainer]];
    [self assert:layoutManager same:[container layoutManager]];
    [self assert:@"one" equals:[firstView string]];
    [self assert:@"one" equals:[self textLaidOutBy:layoutManager]];

    [self assert:0 equals:[[formerManager textContainers] count]];
    [self assert:@"" equals:[self textLaidOutBy:formerManager]];
    [self assertNull:[secondView textContainer]];
}

- (void)testReplaceTextContainerNeedsATextContainer
{
    var textView = [self textViewShowing:[self textStorageWithString:@"one"]],
        container = [textView textContainer],
        exception = [self assertThrows:function() { [textView replaceTextContainer:nil]; }];

    [self assert:CPInvalidArgumentException equals:[exception name]];
    [self assert:container same:[textView textContainer]];
}

// MARK: - Size and padding

/*
    -containerSize is the older name of -size. The text container keeps a size of its own, which does not
    change with the one that was given to it or that it has returned.
*/
- (void)testSizeAndContainerSizeAreTheSame
{
    var size = CGSizeMake(100.0, 50.0),
        container = [[CPTextContainer alloc] initWithSize:size],
        returnedSize = [container size];

    size.width = 1.0;
    returnedSize.width = 2.0;

    [self assert:@"{100, 50}" equals:CPStringFromSize([container size])];
    [self assert:@"{100, 50}" equals:CPStringFromSize([container containerSize])];

    [container setContainerSize:CGSizeMake(80.0, 40.0)];
    [self assert:@"{80, 40}" equals:CPStringFromSize([container size])];

    [container setSize:CGSizeMake(60.0, 30.0)];
    [self assert:@"{60, 30}" equals:CPStringFromSize([container containerSize])];

    [self assert:@"{10000000, 10000000}" equals:CPStringFromSize([[[CPTextContainer alloc] init] size])];
}

/*
    The first text container has room for one line, then for two, and then for all of them. A height of 0
    means that there is no limit.
*/
- (void)testAChangeOfHeightMovesLinesToTheNextTextContainer
{
    var layoutManager = [[CPLayoutManager alloc] init],
        container = [self textContainerWithHeight:10.0],
        heights = [20.0, 1e7, 10.0, 0.0],
        expectedRanges = [[@"{0, 8}", @"{8, 5}"],
                          [@"{0, 13}", @"{-1, 0}"],
                          [@"{0, 4}", @"{4, 9}"],
                          [@"{0, 13}", @"{-1, 0}"]];

    [[self textStorageWithString:@"one\ntwo\nthree"] addLayoutManager:layoutManager];
    [layoutManager addTextContainer:container];
    [layoutManager addTextContainer:[self textContainerWithHeight:10.0]];

    [self assert:[@"{0, 4}", @"{4, 9}"] equals:[self rangesOfTextContainersOf:layoutManager]];

    for (var i = 0; i < heights.length; i++)
    {
        [container setSize:CGSizeMake(300.0, heights[i])];

        [self assert:expectedRanges[i]
              equals:[self rangesOfTextContainersOf:layoutManager]
             message:@"height " + heights[i]];
    }
}

- (void)testAChangeOfThePaddingMovesTheText
{
    var textView = [self textViewShowing:[self textStorageWithString:@"one"]],
        layoutManager = [textView layoutManager];

    [self assert:5.0 equals:[layoutManager locationForGlyphAtIndex:0].x];

    textView._dirtyRect = nil;
    [[textView textContainer] setLineFragmentPadding:12.0];

    [self assert:12.0 equals:[layoutManager locationForGlyphAtIndex:0].x];
    [self assertTrue:[textView needsDisplay]];

    // The padding is inside the rectangle of the line, and does not move it.
    [self assert:0.0 equals:[layoutManager lineFragmentRectForGlyphAtIndex:0 effectiveRange:nil].origin.x];
}

/*
    The line is wider than the first text container, and the point lies outside it. The second text container
    has a size of 0, which means that there is no limit.
*/
- (void)testATextContainerWithoutALimitHasRoomForEveryLine
{
    var sizes = [CGSizeMake(300.0, 100.0), CGSizeMake(0.0, 0.0)],
        widths = [300.0, 500.0];

    for (var i = 0; i < sizes.length; i++)
    {
        var container = [[CPTextContainer alloc] initWithSize:sizes[i]],
            lineRect = [container lineFragmentRectForProposedRect:CGRectMake(0.0, 0.0, 500.0, 20.0)
                                                   sweepDirection:CPLineSweepRight
                                                movementDirection:CPLineMovesDown
                                                    remainingRect:nil];

        [self assert:widths[i] equals:CGRectGetWidth(lineRect)];
        [self assert:i === 1 equals:[container containsPoint:CGPointMake(400.0, 400.0)]];
    }
}

/*
    Verifies that a line's rectangle ends at the right edge of the text container,
    leaving no room beside it, and may extend below the bottom edge.
*/
- (void)testATextContainerLimitsTheWidthOfALine
{
    var container = [[CPTextContainer alloc] initWithSize:CGSizeMake(300.0, 100.0)],
        remainingRect = CGRectMakeZero(),
        lineRect = [container lineFragmentRectForProposedRect:CGRectMake(20.0, 90.0, 500.0, 20.0)
                                                      atIndex:0
                                             writingDirection:CPWritingDirectionLeftToRight
                                                remainingRect:remainingRect];

    [self assert:CPStringFromRect(CGRectMake(20.0, 90.0, 280.0, 20.0)) equals:CPStringFromRect(lineRect)];
    [self assert:0.0 equals:CGRectGetWidth(remainingRect)];
}

// MARK: - Tracking the size of the text view

/*
    An application decides whether a text view posts notifications about its frame. They are on in a new
    text view, as in Cocoa.
*/
- (void)testATextContainerLeavesTheNotificationsOfItsTextViewAlone
{
    var textView = [self textViewShowing:[self textStorageWithString:@"one"]],
        container = [textView textContainer];

    [self assertTrue:[textView postsFrameChangedNotifications]];

    [container setWidthTracksTextView:YES];
    [container setWidthTracksTextView:NO];
    [self assertTrue:[textView postsFrameChangedNotifications]];

    [textView setPostsFrameChangedNotifications:NO];
    [container setWidthTracksTextView:YES];
    [self assertFalse:[textView postsFrameChangedNotifications]];
}

/*
    The text container is smaller than the text view by twice the inset, in each direction that it tracks.
*/
- (void)testATextContainerTracksItsTextViewWithoutNotifications
{
    var textView = [self textViewShowing:[self textStorageWithString:@"one"]],
        container = [textView textContainer];

    // The height of the text view would otherwise follow the text.
    [textView setVerticallyResizable:NO];
    [textView setPostsFrameChangedNotifications:NO];
    [textView setTextContainerInset:CGSizeMake(10.0, 5.0)];
    [container setWidthTracksTextView:YES];
    [container setHeightTracksTextView:YES];

    [textView setFrameSize:CGSizeMake(138.0, 100.0)];
    [self assert:@"{118, 90}" equals:CPStringFromSize([container size])];

    [textView setFrame:CGRectMake(10.0, 10.0, 238.0, 200.0)];
    [self assert:@"{218, 190}" equals:CPStringFromSize([container size])];

    [container setWidthTracksTextView:NO];
    [textView setFrameSize:CGSizeMake(338.0, 100.0)];
    [self assert:@"{218, 90}" equals:CPStringFromSize([container size])];
}

/*
    An observer of the text view, such as a view with line numbers, finds the text laid out for the new
    width, even if it was added before the text container began to track the text view.
*/
- (void)testTheTextIsLaidOutBeforeTheTextViewPostsItsNewFrame
{
    var textView = [self textViewShowing:[self textStorageWithString:@"one\ntwo"]],
        center = [CPNotificationCenter defaultCenter];

    observedWidths = [];
    [textView setPostsFrameChangedNotifications:YES];
    [center addObserver:self
               selector:@selector(textViewFrameDidChange:)
                   name:CPViewFrameDidChangeNotification
                 object:textView];

    [[textView textContainer] setWidthTracksTextView:YES];
    [textView setFrameSize:CGSizeMake(200.0, 100.0)];
    [textView setFrame:CGRectMake(10.0, 0.0, 100.0, 100.0)];

    [center removeObserver:self name:CPViewFrameDidChangeNotification object:textView];

    // The inset is 2 points on each side.
    [self assert:[196.0, 96.0] equals:observedWidths];
}

- (void)textViewFrameDidChange:(CPNotification)aNotification
{
    observedWidths.push([[[aNotification object] textContainer] size].width);
}

- (void)testTheDirectionsOfLineMovementHaveTheNamesOfCocoa
{
    [self assert:[0, 1, 2, 3, 4]
          equals:[CPLineDoesntMove, CPLineMovesLeft, CPLineMovesRight, CPLineMovesDown, CPLineMovesUp]];
}

// MARK: - Maximum number of lines

/*
    A text container with its maximum number of lines is full, and the text continues in the next one. Text
    that does not fit into the last one is not laid out. A maximum of 0 means that there is no limit.
*/
- (void)testTextAfterTheMaximumNumberOfLinesMovesToTheNextTextContainer
{
    var layoutManager = [[CPLayoutManager alloc] init],
        containers = [[self textContainerWithHeight:1e7], [self textContainerWithHeight:1e7]],
        maximums = [[0, 0], [1, 0], [2, 0], [1, 1], [0, 1]],
        expectedRanges = [[@"{0, 18}", @"{-1, 0}"],
                          [@"{0, 4}", @"{4, 14}"],
                          [@"{0, 8}", @"{8, 10}"],
                          [@"{0, 4}", @"{4, 4}"],
                          [@"{0, 18}", @"{-1, 0}"]],
        expectedEnds = [18, 18, 18, 8, 18];

    [[self textStorageWithString:@"one\ntwo\nthree\nfour"] addLayoutManager:layoutManager];
    [layoutManager addTextContainer:containers[0]];
    [layoutManager addTextContainer:containers[1]];

    for (var i = 0; i < maximums.length; i++)
    {
        var message = @"maximums " + maximums[i].join(", ");

        [containers[0] setMaximumNumberOfLines:maximums[i][0]];
        [containers[1] setMaximumNumberOfLines:maximums[i][1]];

        [self assert:expectedRanges[i] equals:[self rangesOfTextContainersOf:layoutManager] message:message];
        [self assert:expectedEnds[i] equals:[layoutManager firstUnlaidCharacterIndex] message:message];
    }
}

/*
    Three lines are 36 points high. The text view is as high as the lines that are laid out, whatever the
    length of the text.
*/
- (void)testATextViewIsAsHighAsTheLinesThatAreLaidOut
{
    var textView = [self textViewShowing:[self textStorageWithString:@"one\ntwo\nthree\nfour\nfive"]];

    [[textView textContainer] setMaximumNumberOfLines:3];
    [self assert:36.0 equals:[textView frameSize].height];

    [[textView textStorage] replaceCharactersInRange:CPMakeRange(0, 4) withString:@""];
    [self assert:36.0 equals:[textView frameSize].height];
}

- (void)testTheMaximumNumberOfLinesIsArchived
{
    var container = [[CPTextContainer alloc] init];

    [self assert:0 equals:[container maximumNumberOfLines]];
    [self assertTrue:[container isSimpleRectangularTextContainer]];

    [container setMaximumNumberOfLines:3];

    var decoded = [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:container]];

    [self assert:3 equals:[decoded maximumNumberOfLines]];
    [self assertFalse:[decoded isSimpleRectangularTextContainer]];
}

- (void)testTheLineBreakModeIsArchived
{
    var container = [[CPTextContainer alloc] init];

    [self assert:CPLineBreakByWordWrapping equals:[container lineBreakMode]];

    [container setLineBreakMode:CPLineBreakByClipping];

    var decoded = [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:container]];

    [self assert:CPLineBreakByClipping equals:[decoded lineBreakMode]];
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
