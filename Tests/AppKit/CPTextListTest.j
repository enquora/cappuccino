@import <AppKit/CPApplication.j>
@import <AppKit/CPTextList.j>
@import <AppKit/CPTextView.j>

@implementation CPTextListTest : OJTestCase
{
    CPWindow    theWindow;
    CPTextView  textView;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 1024.0, 768.0) styleMask:CPWindowNotSizable];
    textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 300.0)];

    [textView setRichText:YES];
    [[theWindow contentView] addSubview:textView];
    [theWindow makeFirstResponder:textView];
}

- (id)roundTrip:(id)anObject
{
    return [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:anObject]];
}

// MARK: CPTextList

- (void)testBulletMarkers
{
    [self assert:@"•" equals:[[[CPTextList alloc] initWithMarkerFormat:CPTextListMarkerDisc options:0] markerForItemNumber:3]];
    [self assert:@"◦" equals:[[[CPTextList alloc] initWithMarkerFormat:CPTextListMarkerCircle options:0] markerForItemNumber:1]];
    [self assert:@"⁃" equals:[[[CPTextList alloc] initWithMarkerFormat:CPTextListMarkerHyphen options:0] markerForItemNumber:1]];
}

- (void)testOrderedMarkers
{
    [self assert:@"12." equals:[[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0] markerForItemNumber:12]];
    [self assert:@"(c)" equals:[[[CPTextList alloc] initWithMarkerFormat:@"({lower-alpha})" options:0] markerForItemNumber:3]];
    [self assert:@"AA" equals:[[[CPTextList alloc] initWithMarkerFormat:CPTextListMarkerUppercaseAlpha options:0] markerForItemNumber:27]];
    [self assert:@"xiv" equals:[[[CPTextList alloc] initWithMarkerFormat:CPTextListMarkerLowercaseRoman options:0] markerForItemNumber:14]];
    [self assert:@"MCMXCIX" equals:[[[CPTextList alloc] initWithMarkerFormat:CPTextListMarkerUppercaseRoman options:0] markerForItemNumber:1999]];
    [self assert:@"FF" equals:[[[CPTextList alloc] initWithMarkerFormat:CPTextListMarkerUppercaseHexadecimal options:0] markerForItemNumber:255]];
    [self assert:@"17" equals:[[[CPTextList alloc] initWithMarkerFormat:CPTextListMarkerOctal options:0] markerForItemNumber:15]];
}

- (void)testIsOrdered
{
    [self assertFalse:[[[CPTextList alloc] initWithMarkerFormat:CPTextListMarkerSquare options:0] isOrdered]];
    [self assertTrue:[[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0] isOrdered]];
}

- (void)testTextListArchiving
{
    var list = [[CPTextList alloc] initWithMarkerFormat:@"{upper-roman}." options:CPTextListPrependEnclosingMarker startingItemNumber:4],
        decodedList = [self roundTrip:list];

    [self assert:@"{upper-roman}." equals:[decodedList markerFormat]];
    [self assert:CPTextListPrependEnclosingMarker equals:[decodedList listOptions]];
    [self assert:4 equals:[decodedList startingItemNumber]];
}

- (void)testParagraphStyleTextLists
{
    var list = [[CPTextList alloc] initWithMarkerFormat:CPTextListMarkerDisc options:0],
        paragraphStyle = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [self assert:0 equals:[[paragraphStyle textLists] count]];

    [paragraphStyle setTextLists:[list]];
    [self assert:list equals:[[[paragraphStyle copy] textLists] firstObject]];
    [self assertFalse:[paragraphStyle isEqual:[CPParagraphStyle defaultParagraphStyle]] message:@"a paragraph style with a list differs from one without"];
    [self assert:@"{disc}" equals:[[[[self roundTrip:paragraphStyle] textLists] firstObject] markerFormat]];
}

// MARK: CPAttributedString

- (void)testRangeAndItemNumberOfTextList
{
    var outer = [[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0],
        inner = [[CPTextList alloc] initWithMarkerFormat:CPTextListMarkerDisc options:0],
        outerStyle = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        innerStyle = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        string = [[CPAttributedString alloc] initWithString:@"Intro\none\ntwo\nnested\nthree\nEnd"];

    [outerStyle setTextLists:[outer]];
    [innerStyle setTextLists:[outer, inner]];

    [string addAttribute:CPParagraphStyleAttributeName value:outerStyle range:CPMakeRange(6, 8)];
    [string addAttribute:CPParagraphStyleAttributeName value:innerStyle range:CPMakeRange(14, 7)];
    [string addAttribute:CPParagraphStyleAttributeName value:outerStyle range:CPMakeRange(21, 6)];

    var outerRange = [string rangeOfTextList:outer atIndex:15];

    [self assert:6 equals:outerRange.location];
    [self assert:21 equals:outerRange.length];
    [self assert:CPNotFound equals:[string rangeOfTextList:outer atIndex:2].location];

    [self assert:1 equals:[string itemNumberInTextList:outer atIndex:7]];
    [self assert:2 equals:[string itemNumberInTextList:outer atIndex:11]];
    [self assert:3 equals:[string itemNumberInTextList:outer atIndex:23] message:@"nested items do not count in the enclosing list"];
    [self assert:1 equals:[string itemNumberInTextList:inner atIndex:16]];
}

// MARK: CPTextView

- (void)testSetTextListAddsAndRemovesMarkers
{
    [textView setString:@"one\ntwo"];
    [textView setSelectedRange:CPMakeRange(0, 7)];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0]];

    [self assert:@"\t1.\tone\n\t2.\ttwo" equals:[textView string]];
    [self assert:36.0 equals:[[[textView textStorage] attribute:CPParagraphStyleAttributeName atIndex:0 effectiveRange:nil] headIndent]];

    [textView setSelectedRange:CPMakeRange(0, [[textView string] length])];
    [textView setTextList:nil];

    [self assert:@"one\ntwo" equals:[textView string]];
}

- (void)testNewlineContinuesAndEndsList
{
    [textView setString:@"one"];
    [textView setSelectedRange:CPMakeRange(3, 0)];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0]];

    [textView setSelectedRange:CPMakeRange([[textView string] length], 0)];
    [textView insertNewline:nil];
    [textView insertText:@"two"];

    [self assert:@"\t1.\tone\n\t2.\ttwo" equals:[textView string]];

    [textView insertNewline:nil];
    [textView insertNewline:nil];

    [self assert:@"\t1.\tone\n\t2.\ttwo\n" equals:[textView string] message:@"Return in an empty item ends the list"];
}

- (void)testTabNestsAndBacktabReturnsItem
{
    [textView setString:@"one\ntwo\nthree"];
    [textView setSelectedRange:CPMakeRange(0, 13)];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0]];

    // The insertion point at the start of the second item's text.
    var secondItemText = [[textView string] rangeOfString:@"two"].location;

    [textView setSelectedRange:CPMakeRange(secondItemText, 0)];
    [textView insertTab:nil];

    [self assert:@"\t1.\tone\n\t1.\ttwo\n\t2.\tthree" equals:[textView string]];
    [self assert:2 equals:[[[[textView textStorage] attribute:CPParagraphStyleAttributeName atIndex:secondItemText effectiveRange:nil] textLists] count]];

    [textView insertBacktab:nil];

    [self assert:@"\t1.\tone\n\t2.\ttwo\n\t3.\tthree" equals:[textView string]];
}

- (void)testDeleteBackwardAtItemStartRemovesItem
{
    [textView setString:@"one\ntwo"];
    [textView setSelectedRange:CPMakeRange(0, 7)];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0]];

    [textView setSelectedRange:CPMakeRange([[textView string] rangeOfString:@"one"].location, 0)];
    [textView deleteBackward:nil];

    [self assert:@"one\n\t1.\ttwo" equals:[textView string] message:@"the remaining item is numbered again"];
}

- (void)testPrependEnclosingMarker
{
    [textView setString:@"one\ntwo"];
    [textView setSelectedRange:CPMakeRange(0, 7)];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:CPTextListPrependEnclosingMarker]];

    [textView setSelectedRange:CPMakeRange([[textView string] rangeOfString:@"two"].location, 0)];
    [textView insertTab:nil];

    [self assert:@"\t1.\tone\n\t1.1.\ttwo" equals:[textView string]];
}

- (void)testPasteRulerAddsAndRemovesMarkers
{
    [textView setString:@"one\ntwo\nthree"];
    [textView setSelectedRange:CPMakeRange(0, 0)];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0]];

    // Copy the first item's ruler and paste it on the next paragraph, which joins the list.
    [textView setSelectedRange:CPMakeRange(5, 0)];
    [textView copyRuler:nil];
    [textView setSelectedRange:CPMakeRange([[textView string] rangeOfString:@"two"].location, 0)];
    [textView pasteRuler:nil];

    [self assert:@"\t1.\tone\n\t2.\ttwo\nthree" equals:[textView string]];

    // Copy the plain paragraph's ruler and paste it on the first item, which leaves the list.
    [textView setSelectedRange:CPMakeRange([[textView string] length], 0)];
    [textView copyRuler:nil];
    [textView setSelectedRange:CPMakeRange(5, 0)];
    [textView pasteRuler:nil];

    [self assert:@"one\n\t1.\ttwo\nthree" equals:[textView string]];
}

- (void)testChangeTextListFromMenuItem
{
    var numberedItem = [[CPMenuItem alloc] initWithTitle:@"1. 2. 3." action:@selector(changeTextList:) keyEquivalent:@""],
        noneItem = [[CPMenuItem alloc] initWithTitle:@"None" action:@selector(changeTextList:) keyEquivalent:@""];

    [numberedItem setTag:10];

    [textView setString:@"one\ntwo"];
    [textView setSelectedRange:CPMakeRange(0, 0)];

    [self assertTrue:[textView validateUserInterfaceItem:noneItem]];
    [self assert:CPOnState equals:[noneItem state]];

    [textView changeTextList:numberedItem];
    [self assert:@"\t1.\tone\ntwo" equals:[textView string]];

    [textView validateUserInterfaceItem:numberedItem];
    [textView validateUserInterfaceItem:noneItem];
    [self assert:CPOnState equals:[numberedItem state]];
    [self assert:CPOffState equals:[noneItem state]];

    // The next paragraph joins the list above it, so its numbering continues.
    [textView setSelectedRange:CPMakeRange([[textView string] length], 0)];
    [textView changeTextList:numberedItem];
    [self assert:@"\t1.\tone\n\t2.\ttwo" equals:[textView string]];

    [textView setRichText:NO];
    [self assertFalse:[textView validateUserInterfaceItem:numberedItem]];
}

// MARK: Return in a List

/*
    Shows a list of two items between two plain lines, in a new text view. In -state, the text is
    ab/>1.>one/>2.>two/cd, with > for a tab and / for a line end. The first item starts at 3 and
    its text at 7. The second item starts at 11 and its text at 15.
*/
- (void)setTwoItems
{
    [self setTwoItemsWithLineEnd:@"\n"];
}

- (void)setTwoItemsWithLineEnd:(CPString)aLineEnd
{
    [self setUp];

    [textView setString:[@"ab", @"one", @"two", @"cd"].join(aLineEnd)];
    [textView setSelectedRange:CPMakeRange(3, 7)];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0]];
}

/*
    Returns the text and the selection.
*/
- (CPString)state
{
    return [textView string].replace(/[\n\r]/g, "/").replace(/\t/g, ">") + " " + CPStringFromRange([textView selectedRange]);
}

- (int)numberOfListsAtIndex:(int)anIndex
{
    var paragraphStyle = [[textView textStorage] attribute:CPParagraphStyleAttributeName atIndex:anIndex effectiveRange:nil];

    return paragraphStyle ? [[paragraphStyle textLists] count] : 0;
}

- (CPString)stateAfter:(SEL)aCommand withSelection:(CPRange)aRange
{
    [self setTwoItems];
    [textView setSelectedRange:aRange];
    [textView doCommandBySelector:aCommand];

    return [self state];
}

/*
    The results are those of NSTextView. Return before a marker does the same as Return at the
    start of the item's text. Return inside a marker splits it, and what remains of it is text.
*/
- (void)testReturnAnywhereInAnItemNumbersTheList
{
    var expected = {
            3:  @"ab/>1.>/>2.>one/>3.>two/cd {12, 0}",
            4:  @"ab/>1.>/>2.>1.>one/>3.>two/cd {12, 0}",
            6:  @"ab/>1.>1./>2.>one/>3.>two/cd {14, 0}",
            7:  @"ab/>1.>/>2.>one/>3.>two/cd {12, 0}",
            8:  @"ab/>1.>o/>2.>ne/>3.>two/cd {13, 0}",
            10: @"ab/>1.>one/>2.>/>3.>two/cd {15, 0}",
            11: @"ab/>1.>one/>2.>/>3.>two/cd {20, 0}",
            12: @"ab/>1.>one/>2.>/>3.>2.>two/cd {20, 0}",
            14: @"ab/>1.>one/>2.>2./>3.>two/cd {22, 0}",
            15: @"ab/>1.>one/>2.>/>3.>two/cd {20, 0}",
            18: @"ab/>1.>one/>2.>two/>3.>/cd {23, 0}"
        };

    for (var location in expected)
        [self assert:expected[location] equals:[self stateAfter:@selector(insertNewline:) withSelection:CPMakeRange(parseInt(location, 10), 0)] message:@"at " + location];
}

- (void)testReturnReplacesTheSelectedTextOfItems
{
    var insertNewline = @selector(insertNewline:);

    [self assert:@"ab/>1.>o/>2.>wo/cd {13, 0}" equals:[self stateAfter:insertNewline withSelection:CPMakeRange(8, 8)] message:@"from one item into the next"];
    [self assert:@"ab/>1.>/>2.>two/cd {12, 0}" equals:[self stateAfter:insertNewline withSelection:CPMakeRange(7, 4)] message:@"up to the start of the next item"];
    [self assert:@"ab/>1.>/>2.>two/cd {12, 0}" equals:[self stateAfter:insertNewline withSelection:CPMakeRange(3, 8)] message:@"a whole item with its marker"];
    [self assert:@"ab/>1.>one/>2.>/cd {16, 0}" equals:[self stateAfter:insertNewline withSelection:CPMakeRange(15, 4)] message:@"up to the start of a plain line"];
}

- (void)testTextTypedAfterReturnBelongsToItsParagraph
{
    [self stateAfter:@selector(insertNewline:) withSelection:CPMakeRange(3, 0)];
    [textView insertText:@"x"];

    [self assert:@"ab/>1.>/>2.>xone/>3.>two/cd {13, 0}" equals:[self state]];
    [self assert:1 equals:[self numberOfListsAtIndex:12]];

    // The selected line end is replaced, so the plain line after the list stays plain.
    [self stateAfter:@selector(insertNewline:) withSelection:CPMakeRange(15, 4)];
    [textView insertText:@"x"];

    [self assert:@"ab/>1.>one/>2.>/xcd {17, 0}" equals:[self state]];
    [self assert:0 equals:[self numberOfListsAtIndex:16]];
}

/*
    The delegate hears of the line break that the user typed, not of the marker that follows it.
*/
- (void)testReturnInAnItemAsksTheDelegateForALineBreak
{
    var delegate = [[_CPTextListTestDelegate alloc] init];

    [self setTwoItems];
    [textView setSelectedRange:CPMakeRange(8, 1)];
    [textView setDelegate:delegate];
    [textView insertNewline:nil];

    [self assert:[@"{8, 1} \n"] equals:[delegate requests]];
    [self assert:@"ab/>1.>one/>2.>two/cd {8, 1}" equals:[self state] message:@"the delegate refused"];
}

// MARK: Items Without Text

- (void)setTwoItemsAndEmptyTheFirstWithLineEnd:(CPString)aLineEnd
{
    [self setTwoItemsWithLineEnd:aLineEnd];
    [textView setSelectedRange:CPMakeRange(7, 3)];
    [textView deleteBackward:nil];

    [self assert:@"ab/>1.>/>2.>two/cd {7, 0}" equals:[self state]];
}

- (void)testReturnInAnEmptyItemBeforeOthersTakesItOutOfTheList
{
    var lineEnds = [@"\n", @"\r"];

    for (var i = 0; i < lineEnds.length; i++)
    {
        [self setTwoItemsAndEmptyTheFirstWithLineEnd:lineEnds[i]];
        [textView insertNewline:nil];

        [self assert:@"ab//>1.>two/cd {3, 0}" equals:[self state]];
    }
}

/*
    Tab makes the item nested, with a new marker. The marker has the color of the old one, and not that of the line end.
*/
- (void)testTheMarkerOfAnEmptyItemKeepsItsColor
{
    var lineEnds = [@"\n", @"\r"],
        red = [CPColor redColor];

    for (var i = 0; i < lineEnds.length; i++)
    {
        [self setTwoItemsAndEmptyTheFirstWithLineEnd:lineEnds[i]];

        var textStorage = [textView textStorage];

        [textStorage addAttribute:CPForegroundColorAttributeName value:red range:CPMakeRange(7, 1)];
        [textView insertTab:nil];

        [self assert:2 equals:[self numberOfListsAtIndex:3]];
        [self assertFalse:[red isEqual:[textStorage attribute:CPForegroundColorAttributeName atIndex:3 effectiveRange:nil]] message:@"the marker"];
        [self assertTrue:[red isEqual:[textStorage attribute:CPForegroundColorAttributeName atIndex:7 effectiveRange:nil]] message:@"the line end"];
    }
}

// MARK: Backspace in a List

/*
    Before the marker and inside it, Backspace does the same as at the start of the item's text:
    the marker goes, and the line stays a line of its own.
*/
- (void)testBackspaceUpToTheStartOfAnItemsTextRemovesItsMarker
{
    var deleteBackward = @selector(deleteBackward:);

    for (var location = 3; location <= 7; location++)
        [self assert:@"ab/one/>1.>two/cd {3, 0}" equals:[self stateAfter:deleteBackward withSelection:CPMakeRange(location, 0)] message:@"at " + location];

    for (var location = 11; location <= 15; location++)
        [self assert:@"ab/>1.>one/two/cd {11, 0}" equals:[self stateAfter:deleteBackward withSelection:CPMakeRange(location, 0)] message:@"at " + location];
}

- (void)testBackspaceBeforeANestedMarkerReturnsTheItemToTheEnclosingList
{
    [self assert:@"ab/>1.>one/>1.>two/cd {15, 0}" equals:[self stateAfter:@selector(insertTab:) withSelection:CPMakeRange(15, 0)]];
    [self assert:2 equals:[self numberOfListsAtIndex:15]];

    [textView setSelectedRange:CPMakeRange(11, 0)];
    [textView deleteBackward:nil];

    [self assert:@"ab/>1.>one/>2.>two/cd {15, 0}" equals:[self state]];
    [self assert:1 equals:[self numberOfListsAtIndex:15]];
}

// MARK: Undo in a List

/*
    Sends the command, then Undo, then Redo.
*/
- (void)assertUndoAndRedoOf:(SEL)aCommand withSelection:(CPRange)aRange
{
    var undoManager = [theWindow undoManager];

    [textView setSelectedRange:aRange];
    [undoManager removeAllActions];

    var before = [self state],
        message = CPStringFromSelector(aCommand) + " " + CPStringFromRange(aRange);

    [textView doCommandBySelector:aCommand];

    var after = [self state];

    [self assertFalse:(before === after) message:message];

    [undoManager undo];
    [self assert:before equals:[self state] message:@"Undo of " + message];

    [undoManager redo];
    [self assert:after equals:[self state] message:@"Redo of " + message];

    [undoManager undo];
    [self assert:before equals:[self state] message:@"the second Undo of " + message];
}

- (void)testUndoRestoresAListAndItsMarkers
{
    var insertNewline = @selector(insertNewline:),
        locations = [3, 4, 6, 7, 8, 10, 11, 18];

    [self setTwoItems];

    for (var i = 0; i < locations.length; i++)
        [self assertUndoAndRedoOf:insertNewline withSelection:CPMakeRange(locations[i], 0)];

    [self assertUndoAndRedoOf:insertNewline withSelection:CPMakeRange(7, 4)];
    [self assertUndoAndRedoOf:insertNewline withSelection:CPMakeRange(8, 8)];

    // The first item leaves the list, or goes, and the second becomes the first.
    [self assertUndoAndRedoOf:@selector(deleteBackward:) withSelection:CPMakeRange(7, 0)];
    [self assertUndoAndRedoOf:@selector(deleteBackward:) withSelection:CPMakeRange(3, 8)];
    [self assertUndoAndRedoOf:@selector(deleteBackward:) withSelection:CPMakeRange(11, 0)];

    // The second item becomes an item of a nested list, and returns.
    [self assertUndoAndRedoOf:@selector(insertTab:) withSelection:CPMakeRange(15, 0)];
    [textView setSelectedRange:CPMakeRange(15, 0)];
    [textView insertTab:nil];
    [self assertUndoAndRedoOf:@selector(insertBacktab:) withSelection:CPMakeRange(15, 0)];
}

- (void)testUndoOfMakingAndRemovingAList
{
    var undoManager = [theWindow undoManager];

    [textView setString:@"ab\none\ntwo\ncd"];
    [undoManager removeAllActions];
    [textView setSelectedRange:CPMakeRange(3, 7)];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0]];

    var list = [self state];

    [undoManager undo];
    [self assert:@"ab/one/two/cd {3, 7}" equals:[self state]];

    [undoManager redo];
    [self assert:list equals:[self state]];

    [undoManager removeAllActions];
    [textView setTextList:nil];
    [self assert:@"ab/one/two/cd {3, 7}" equals:[self state]];

    [undoManager undo];
    [self assert:list equals:[self state]];
}

/*
    The end of the first item becomes part of the plain line before the list, and leaves the list with
    it. Undo makes it an item again.
*/
- (void)testUndoRestoresAnItemThatWasJoinedToAPlainLine
{
    [self setTwoItems];

    var undoManager = [theWindow undoManager];

    [textView setSelectedRange:CPMakeRange(1, 7)];
    [undoManager removeAllActions];
    [textView deleteBackward:nil];

    [self assert:@"ane/>1.>two/cd {1, 0}" equals:[self state]];
    [self assert:0 equals:[self numberOfListsAtIndex:2]];

    [undoManager undo];

    [self assert:@"ab/>1.>one/>2.>two/cd {1, 7}" equals:[self state]];
    [self assert:0 equals:[self numberOfListsAtIndex:1]];
    [self assert:1 equals:[self numberOfListsAtIndex:7]];
    [self assert:1 equals:[self numberOfListsAtIndex:9]];
}

/*
    With a tenth item, a marker outside the changed text becomes longer.
*/
- (void)testUndoRestoresMarkersAfterTheChangedText
{
    [textView setString:@"a\nb\nc\nd\ne\nf\ng\nh\ni"];
    [textView setSelectedRange:CPMakeRange(0, 17)];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0]];

    [self assertUndoAndRedoOf:@selector(insertNewline:) withSelection:CPMakeRange(5, 0)];

    [textView setSelectedRange:CPMakeRange(5, 0)];
    [textView insertNewline:nil];

    [self assert:@">1.>a/>2.>/>3.>b/>4.>c/>5.>d/>6.>e/>7.>f/>8.>g/>9.>h/>10.>i {10, 0}" equals:[self state]];
}

@end

/*
    Records what the text view asks, and refuses it.
*/
@implementation _CPTextListTestDelegate : CPObject
{
    CPArray requests @accessors(readonly);
}

- (id)init
{
    if (self = [super init])
        requests = [];

    return self;
}

- (BOOL)textView:(CPTextView)aTextView shouldChangeTextInRange:(CPRange)aRange replacementString:(CPString)aString
{
    requests.push(CPStringFromRange(aRange) + " " + aString);

    return NO;
}

@end
