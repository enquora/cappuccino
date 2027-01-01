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

// MARK: Making and Changing Lists

/*
    Shows a text in a new text view. A slash stands for a line end.
*/
- (void)showText:(CPString)aText
{
    [self setUp];
    [textView setString:aText.replace(/\//g, "\n")];
}

- (void)placeInsertionPointBefore:(CPString)aText
{
    [textView setSelectedRange:CPMakeRange([[textView string] rangeOfString:aText].location, 0)];
}

- (void)selectFrom:(CPString)aText to:(CPString)anotherText
{
    var start = [[textView string] rangeOfString:aText].location;

    [textView setSelectedRange:CPMakeRange(start, CPMaxRange([[textView string] rangeOfString:anotherText]) - start)];
}

- (CPMenuItem)itemWithTag:(int)aTag
{
    var item = [[CPMenuItem alloc] initWithTitle:@"" action:@selector(changeTextList:) keyEquivalent:@""];

    [item setTag:aTag];

    return item;
}

- (void)applyStyleWithTag:(int)aTag
{
    [textView changeTextList:[self itemWithTag:aTag]];
}

/*
    Returns the text as in -state, without the selection.
*/
- (CPString)textWithMarkers
{
    return [self state].split(" ")[0];
}

- (CPParagraphStyle)styleOfText:(CPString)aText
{
    return [[textView textStorage] attribute:CPParagraphStyleAttributeName atIndex:[[textView string] rangeOfString:aText].location effectiveRange:nil];
}

/*
    Returns the indent of the first line, that of the other lines, the tail indent and the tab stops.
*/
- (CPString)placesOfText:(CPString)aText
{
    var style = [self styleOfText:aText],
        tabStops = [style tabStops].map(function(aTab) { return [aTab location]; });

    return [[style firstLineHeadIndent], [style headIndent], [style tailIndent], tabStops.join(",")].join(" ");
}

- (void)testTheTagOfTheSenderSelectsTheStyleOfTheList
{
    var expected = {
            0:  @"one/two",
            1:  @">•>one/>•>two",
            2:  @">◦>one/>◦>two",
            3:  @">▪>one/>▪>two",
            4:  @">⁃>one/>⁃>two",
            10: @">1.>one/>2.>two",
            11: @">a.>one/>b.>two",
            12: @">A.>one/>B.>two",
            13: @">i.>one/>ii.>two",
            14: @">I.>one/>II.>two",
            20: @">1.>one/>2.>two",
            99: @"one/two"
        };

    for (var tag in expected)
    {
        [self showText:@"one/two"];
        [self selectFrom:@"one" to:@"two"];
        [self applyStyleWithTag:parseInt(tag, 10)];
        [self assert:expected[tag] equals:[self textWithMarkers] message:@"tag " + tag];
    }
}

/*
    A paragraph joins the list next to it if both have the same style. The list above comes first.
*/
- (void)testAListFromTheMenuJoinsTheListBesideIt
{
    var styles = [[10, @">1.>one/>2.>two/>3.>six"], [11, @">a.>one/>1.>two/>2.>six"], [20, @">1.>one/>1.>two/>2.>six"]];

    for (var i = 0; i < styles.length; i++)
    {
        [self showText:@"one/two/six"];
        [self selectFrom:@"two" to:@"six"];
        [self applyStyleWithTag:10];

        [self placeInsertionPointBefore:@"one"];
        [self applyStyleWithTag:styles[i][0]];
        [self assert:styles[i][1] equals:[self textWithMarkers] message:@"above a list, tag " + styles[i][0]];
    }

    [self showText:@"one/two/six"];
    [self placeInsertionPointBefore:@"one"];
    [self applyStyleWithTag:10];
    [self placeInsertionPointBefore:@"six"];
    [self applyStyleWithTag:10];
    [self assert:@">1.>one/two/>1.>six" equals:[self textWithMarkers]];

    [self placeInsertionPointBefore:@"two"];
    [self applyStyleWithTag:10];
    [self assert:@">1.>one/>2.>two/>1.>six" equals:[self textWithMarkers] message:@"between two lists"];
}

- (void)testItemsKeepTheirLevelWhenTheirListChanges
{
    var list = [[CPTextList alloc] initWithMarkerFormat:@"{upper-alpha}." options:0],
        texts = [@"one", @"two", @"six"],
        levels = [1, 2, 1];

    [self showText:@"one/two/six"];
    [self selectFrom:@"one" to:@"six"];
    [self applyStyleWithTag:10];
    [self placeInsertionPointBefore:@"two"];
    [textView insertTab:nil];
    [self assert:@">1.>one/>1.>two/>2.>six" equals:[self textWithMarkers]];

    [self applyStyleWithTag:1];
    [self assert:@">1.>one/>•>two/>2.>six" equals:[self textWithMarkers]];

    [self selectFrom:@"one" to:@"six"];
    [textView setTextList:list];

    for (var i = 0; i < texts.length; i++)
    {
        var lists = [[self styleOfText:texts[i]] textLists];

        [self assert:levels[i] equals:[lists count] message:texts[i]];
        [self assert:@"{upper-alpha}." equals:[[lists lastObject] markerFormat] message:texts[i]];
    }

    [textView setTextList:nil];
    [self assert:@"one/two/six" equals:[self textWithMarkers]];
    [self assert:0 equals:[[[self styleOfText:@"two"] textLists] count]];

    // A plain line becomes an item next to one.
    [self placeInsertionPointBefore:@"one"];
    [self applyStyleWithTag:10];
    [self selectFrom:@"one" to:@"two"];
    [textView setTextList:list];
    [self assert:@">A.>one/>B.>two/six" equals:[self textWithMarkers]];
}

- (void)nestText:(CPString)aText
{
    [self placeInsertionPointBefore:aText];
    [textView insertTab:nil];
}

/*
    A list has the items of one level. With one style for items of several levels, each level still counts for itself.
*/
- (void)testEachLevelIsNumberedByItselfWhenItsListChanges
{
    var expected = {
            10: @">1.>one/>1.>two/>2.>six/>3.>ten",
            12: @">A.>one/>A.>two/>B.>six/>C.>ten",
            20: @">1.>one/>1.1.>two/>2.>six/>3.>ten"
        };

    for (var tag in expected)
    {
        [self showText:@"one/two/six/ten"];
        [self selectFrom:@"one" to:@"ten"];
        [self applyStyleWithTag:20];
        [self nestText:@"two"];
        [self assert:@">1.>one/>1.1.>two/>2.>six/>3.>ten" equals:[self textWithMarkers]];

        [self selectFrom:@"one" to:@"ten"];
        [self applyStyleWithTag:parseInt(tag, 10)];
        [self assert:expected[tag] equals:[self textWithMarkers] message:@"tag " + tag];
    }

    // Two nested lists do not become one.
    [self nestText:@"ten"];
    [self selectFrom:@"one" to:@"ten"];
    [self applyStyleWithTag:12];
    [self assert:@">A.>one/>A.>two/>B.>six/>A.>ten" equals:[self textWithMarkers] message:@"two nested lists"];
}

- (void)testThreeLevelsAreNumberedByThemselvesWhenTheirListsChange
{
    [self showText:@"one/two/six/ten"];
    [self selectFrom:@"one" to:@"ten"];
    [self applyStyleWithTag:20];
    [self nestText:@"two"];
    [self nestText:@"six"];
    [self nestText:@"six"];
    [self nestText:@"ten"];
    [self assert:@">1.>one/>1.1.>two/>1.1.1.>six/>1.2.>ten" equals:[self textWithMarkers]];

    [self selectFrom:@"one" to:@"ten"];
    [self applyStyleWithTag:12];
    [self assert:@">A.>one/>A.>two/>A.>six/>B.>ten" equals:[self textWithMarkers]];

    [self selectFrom:@"one" to:@"ten"];
    [self applyStyleWithTag:20];
    [self assert:@">1.>one/>1.1.>two/>1.1.1.>six/>1.2.>ten" equals:[self textWithMarkers]];
}

/*
    The first item stays above the selection, which begins in the list nested in it.
*/
- (void)testAListChangesFromANestedItemOnwards
{
    var expected = {
            10: @">1.>one/>1.>two/>2.>six/>3.>ten",
            12: @">1.>one/>A.>two/>A.>six/>B.>ten"
        };

    for (var tag in expected)
    {
        [self showText:@"one/two/six/ten"];
        [self selectFrom:@"one" to:@"ten"];
        [self applyStyleWithTag:10];
        [self nestText:@"two"];

        [self selectFrom:@"two" to:@"ten"];
        [self applyStyleWithTag:parseInt(tag, 10)];
        [self assert:expected[tag] equals:[self textWithMarkers] message:@"tag " + tag];
    }
}

/*
    A nested item belongs to the item before it, also when that was a plain line.
*/
- (void)testAPlainLineAboveANestedItemBeginsTheList
{
    [self showText:@"one/two/six/ten"];
    [self selectFrom:@"two" to:@"ten"];
    [self applyStyleWithTag:20];
    [self nestText:@"two"];

    [self selectFrom:@"one" to:@"ten"];
    [self applyStyleWithTag:20];
    [self assert:@">1.>one/>1.1.>two/>2.>six/>3.>ten" equals:[self textWithMarkers]];
}

/*
    Text after a marker that ends past 36 points starts at the next multiple of 36 points.
*/
- (void)testAnItemHasTabStopsForWideMarkers
{
    [self showText:@"one/two"];
    [self selectFrom:@"one" to:@"two"];

    [self applyStyleWithTag:10];
    [self assert:36.0 equals:[[self styleOfText:@"one"] defaultTabInterval]];

    [self applyStyleWithTag:0];
    [self assert:0.0 equals:[[self styleOfText:@"one"] defaultTabInterval]];
}

/*
    The marker of an item stands 11 points behind the start of its level, and the text at the start of the next level.
    The alignment and the tail indent are those of the paragraph.
*/
- (void)testTheLevelOfAnItemSetsItsIndents
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        defaultTabStops = [[CPParagraphStyle defaultParagraphStyle] tabStops].map(function(aTab) { return [aTab location]; });

    [style setAlignment:CPCenterTextAlignment];
    [style setFirstLineHeadIndent:10.0];
    [style setHeadIndent:20.0];
    [style setTailIndent:-30.0];

    [self showText:@"one/two"];
    [[textView textStorage] addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 7)];
    [self selectFrom:@"one" to:@"two"];
    [self applyStyleWithTag:10];
    [self assert:@"0 36 -30 11,36" equals:[self placesOfText:@"one"]];
    [self assert:@"0 36 -30 11,36" equals:[self placesOfText:@"two"]];

    [self placeInsertionPointBefore:@"two"];
    [textView insertTab:nil];
    [self assert:@"36 72 -30 47,72" equals:[self placesOfText:@"two"] message:@"nested"];
    [self assert:@"0 36 -30 11,36" equals:[self placesOfText:@"one"]];

    [textView deleteBackward:nil];
    [self assert:@"0 36 -30 11,36" equals:[self placesOfText:@"two"] message:@"no longer nested"];

    [textView deleteBackward:nil];
    [self assert:@"0 0 -30 " + defaultTabStops.join(",") equals:[self placesOfText:@"two"] message:@"no longer an item"];

    [self assert:CPCenterTextAlignment equals:[[self styleOfText:@"one"] alignment]];
    [self assert:CPCenterTextAlignment equals:[[self styleOfText:@"two"] alignment]];
}

- (void)testTheSelectionKeepsItsPlaceWhenMarkersComeAndGo
{
    var made = [
            [CPMakeRange(4, 0), @"ab/>1.>one/two/cd {8, 0}"],
            [CPMakeRange(6, 0), @"ab/>1.>one/two/cd {10, 0}"],
            [CPMakeRange(4, 5), @"ab/>1.>one/>2.>two/cd {8, 9}"],
            [CPMakeRange(3, 7), @"ab/>1.>one/>2.>two/cd {7, 11}"],
            [CPMakeRange(3, 8), @"ab/>1.>one/>2.>two/cd {7, 12}"]
        ],
        removed = [
            [CPMakeRange(4, 0), @"ab/one/>1.>two/cd {3, 0}"],
            [CPMakeRange(4, 8), @"ab/one/two/cd {3, 4}"],
            [CPMakeRange(8, 8), @"ab/one/two/cd {4, 4}"]
        ];

    for (var i = 0; i < made.length; i++)
    {
        [self showText:@"ab/one/two/cd"];
        [textView setSelectedRange:made[i][0]];
        [self applyStyleWithTag:10];
        [self assert:made[i][1] equals:[self state]];
    }

    for (var i = 0; i < removed.length; i++)
    {
        [self setTwoItems];
        [textView setSelectedRange:removed[i][0]];
        [textView setTextList:nil];
        [self assert:removed[i][1] equals:[self state]];
    }
}

/*
    An empty line at the end of the text has no characters that could hold a paragraph style.
*/
- (void)testAListInAnEmptyLine
{
    [self showText:@""];
    [self applyStyleWithTag:10];
    [self assert:@">1.> {4, 0}" equals:[self state]];

    [textView insertText:@"x"];
    [self assert:@">1.>x {5, 0}" equals:[self state]];

    [self showText:@"one/"];
    [textView setSelectedRange:CPMakeRange(4, 0)];
    [self applyStyleWithTag:10];
    [self assert:@"one/>1.> {8, 0}" equals:[self state]];
    [self assert:0 equals:[self numberOfListsAtIndex:0]];

    [textView insertText:@"x"];
    [self assert:@"one/>1.>x {9, 0}" equals:[self state]];
    [self assert:1 equals:[self numberOfListsAtIndex:8]];
}

/*
    The delegate is asked about the paragraphs, without a new text, and hears of one change.
*/
- (void)testTheDelegateIsAskedOnceAboutAList
{
    var list = [[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0],
        commands = [@selector(insertTab:), @selector(deleteBackward:)],
        delegate = [[_CPTextListTestDelegate alloc] init];

    [self showText:@"ab/one/two/cd"];
    [textView setSelectedRange:CPMakeRange(4, 4)];
    [textView setDelegate:delegate];

    [textView setTextList:list];
    [self assert:[@"{3, 8} null"] equals:[delegate requests]];
    [self assert:0 equals:[delegate changeCount]];
    [self assert:@"ab/one/two/cd {4, 4}" equals:[self state] message:@"the delegate refused"];

    [delegate setAllowsChanges:YES];
    [textView setTextList:list];
    [self assert:[@"{3, 8} null", @"{3, 8} null"] equals:[delegate requests]];
    [self assert:1 equals:[delegate changeCount]];
    [self assert:@"ab/>1.>one/>2.>two/cd" equals:[self textWithMarkers]];

    for (var i = 0; i < commands.length; i++)
    {
        delegate = [[_CPTextListTestDelegate alloc] init];

        [self setTwoItems];
        [textView setSelectedRange:CPMakeRange(7, 0)];
        [textView setDelegate:delegate];
        [textView doCommandBySelector:commands[i]];

        [self assert:[@"{3, 8} null"] equals:[delegate requests] message:CPStringFromSelector(commands[i])];
        [self assert:@"ab/>1.>one/>2.>two/cd {7, 0}" equals:[self state] message:CPStringFromSelector(commands[i])];
    }
}

- (void)testAListInPlainText
{
    [self showText:@"one"];
    [textView setRichText:NO];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0]];
    [self assert:@"one {0, 0}" equals:[self state]];

    [textView insertTab:nil];
    [self assert:@">one {1, 0}" equals:[self state]];
}

- (void)testTheMarkerLooksLikeTheFirstLetter
{
    var red = [CPColor redColor],
        colorsAreRed = [];

    [self showText:@"one"];
    [[textView textStorage] addAttribute:CPForegroundColorAttributeName value:red range:CPMakeRange(0, 1)];
    [self applyStyleWithTag:10];
    [self assert:@">1.>one" equals:[self textWithMarkers]];

    for (var i = 0; i < 7; i++)
        colorsAreRed.push(!![red isEqual:[[textView textStorage] attribute:CPForegroundColorAttributeName atIndex:i effectiveRange:nil]]);

    [self assert:[YES, YES, YES, YES, YES, NO, NO] equals:colorsAreRed];
}

/*
    Returns the tags of the checked menu items.
*/
- (CPArray)checkedTags
{
    var tags = [0, 1, 2, 3, 4, 10, 11, 12, 13, 14, 20],
        checkedTags = [];

    for (var i = 0; i < tags.length; i++)
    {
        var item = [self itemWithTag:tags[i]];

        [textView validateUserInterfaceItem:item];

        if ([item state] === CPOnState)
            checkedTags.push(tags[i]);
    }

    return checkedTags;
}

- (void)testTheMenuShowsTheStyleOfTheInnermostList
{
    [self showText:@"one/two/six"];
    [self selectFrom:@"one" to:@"two"];
    [self applyStyleWithTag:20];
    [self placeInsertionPointBefore:@"two"];
    [textView insertTab:nil];
    [self applyStyleWithTag:1];

    [self assert:[1] equals:[self checkedTags]];

    [self placeInsertionPointBefore:@"one"];
    [self assert:[20] equals:[self checkedTags] message:@"other options than the style with the tag 10"];

    [self placeInsertionPointBefore:@"six"];
    [self assert:[0] equals:[self checkedTags]];
}

// MARK: Nested Lists

- (void)testTabJoinsTheNestedListAbove
{
    [self showText:@"one/two/six/ten"];
    [self selectFrom:@"one" to:@"ten"];
    [self applyStyleWithTag:10];

    [self placeInsertionPointBefore:@"two"];
    [textView insertTab:nil];
    [self placeInsertionPointBefore:@"six"];
    [textView insertTab:nil];
    [self assert:@">1.>one/>1.>two/>2.>six/>2.>ten" equals:[self textWithMarkers]];

    // The item above is not nested any deeper, so this makes a new list.
    [textView insertTab:nil];
    [self assert:@">1.>one/>1.>two/>1.>six/>2.>ten" equals:[self textWithMarkers]];
    [self assert:3 equals:[[[self styleOfText:@"six"] textLists] count]];
}

- (void)testTabAndShiftTabInsideTheTextOfAnItem
{
    [self assert:@"ab/>1.>o>ne/>2.>two/cd {9, 0}" equals:[self stateAfter:@selector(insertTab:) withSelection:CPMakeRange(8, 0)]];
    [self assert:@"ab/>1.>>ne/>2.>two/cd {8, 0}" equals:[self stateAfter:@selector(insertTab:) withSelection:CPMakeRange(7, 1)] message:@"a selected letter"];
    [self assert:@"ab/>1.>one/>2.>two/cd {8, 0}" equals:[self stateAfter:@selector(insertBacktab:) withSelection:CPMakeRange(8, 0)] message:@"not nested"];

    [self stateAfter:@selector(insertTab:) withSelection:CPMakeRange(15, 0)];
    [textView setSelectedRange:CPMakeRange(16, 0)];
    [textView insertBacktab:nil];
    [self assert:@"ab/>1.>one/>2.>two/cd {16, 0}" equals:[self state] message:@"nested"];
}

- (void)testReturnInAnEmptyNestedItemGoesBackToTheEnclosingList
{
    var expected = [@">1.>one/>1.1.>two/>1.2.>", @">1.>one/>1.1.>two/>2.>", @">1.>one/>1.1.>two/"];

    [self showText:@"one/two"];
    [self selectFrom:@"one" to:@"two"];
    [self applyStyleWithTag:20];
    [self placeInsertionPointBefore:@"two"];
    [textView insertTab:nil];
    [textView setSelectedRange:CPMakeRange([[textView string] length], 0)];

    for (var i = 0; i < expected.length; i++)
    {
        [textView insertNewline:nil];
        [self assert:expected[i] equals:[self textWithMarkers]];
    }
}

// MARK: Numbering

- (void)testReturnReplacesASelectionThatEndsInsideAMarker
{
    var insertNewline = @selector(insertNewline:);

    [self assert:@"ab/>1.>/>2.>e/>3.>two/cd {12, 0}" equals:[self stateAfter:insertNewline withSelection:CPMakeRange(4, 5)] message:@"from a marker into the text"];
    [self assert:@"ab/>1.>/>2.>2.>two/cd {12, 0}" equals:[self stateAfter:insertNewline withSelection:CPMakeRange(4, 8)] message:@"from one marker into the next"];
    [self assert:@"ab/>1.>o/>2.>two/cd {13, 0}" equals:[self stateAfter:insertNewline withSelection:CPMakeRange(8, 6)] message:@"up to the last tab of a marker"];
}

- (void)testTheFirstNumberOfAList
{
    [self showText:@"one/two"];
    [self selectFrom:@"one" to:@"two"];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0 startingItemNumber:4]];
    [self assert:@">4.>one/>5.>two" equals:[self textWithMarkers]];

    [self showText:@"one/two"];
    [self selectFrom:@"one" to:@"two"];
    [self applyStyleWithTag:20];
    [self placeInsertionPointBefore:@"one"];
    [textView insertTab:nil];
    [self assert:@">1.1.>one/>1.>two" equals:[self textWithMarkers] message:@"the first item is nested"];
}

/*
    There are two lists without a line between them. The last item of the first one goes, together with the first item
    of the second one.
*/
- (void)testTheListAfterTheChangedTextIsNumbered
{
    [self showText:@"one/two/six/ten"];
    [self selectFrom:@"one" to:@"two"];
    [self applyStyleWithTag:10];
    [self selectFrom:@"six" to:@"ten"];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0]];
    [self assert:@">1.>one/>2.>two/>1.>six/>2.>ten" equals:[self textWithMarkers]];

    [textView setSelectedRange:CPMakeRange(8, 16)];
    [textView deleteForward:nil];
    [self assert:@">1.>one/>1.>ten {8, 0}" equals:[self state]];
}

/*
    The insertion point is in front of the number, which the command deletes.
*/
- (void)testADamagedMarkerGetsItsNumberBack
{
    [self assert:@"ab/>1.>one/>2.>two/cd {15, 0}" equals:[self stateAfter:@selector(deleteForward:) withSelection:CPMakeRange(12, 0)]];
}

// MARK: Paste Ruler in Lists

- (void)testAPastedRulerJoinsANestedList
{
    [self showText:@"one/two/six/ten"];
    [self selectFrom:@"one" to:@"two"];
    [self applyStyleWithTag:10];
    [self placeInsertionPointBefore:@"two"];
    [textView insertTab:nil];
    [textView copyRuler:nil];

    [self selectFrom:@"six" to:@"ten"];
    [textView pasteRuler:nil];
    [self assert:@">1.>one/>1.>two/>2.>six/>3.>ten" equals:[self textWithMarkers]];
    [self assert:2 equals:[[[self styleOfText:@"six"] textLists] count]];
}

- (void)testAPastedRulerBesideAnotherList
{
    [self showText:@"one"];
    [self applyStyleWithTag:10];
    [textView copyRuler:nil];

    [self showText:@"one/two"];
    [self applyStyleWithTag:1];
    [self placeInsertionPointBefore:@"two"];
    [textView pasteRuler:nil];
    [self assert:@">•>one/>1.>two" equals:[self textWithMarkers] message:@"below a list of another style"];

    [self showText:@"one/two"];
    [self placeInsertionPointBefore:@"two"];
    [self applyStyleWithTag:10];
    [self placeInsertionPointBefore:@"one"];
    [textView pasteRuler:nil];
    [self assert:@">1.>one/>2.>two" equals:[self textWithMarkers] message:@"above a list of the same style"];
}

/*
    The user can change the indents of an item on the ruler. The pasted ruler has them.
*/
- (void)testAPastedRulerOfAnItemKeepsItsIndents
{
    [self showText:@"one/two"];
    [self applyStyleWithTag:10];

    var style = [[self styleOfText:@"one"] mutableCopy];

    [style setHeadIndent:50.0];
    [[textView textStorage] addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 8)];
    [textView copyRuler:nil];

    [self placeInsertionPointBefore:@"two"];
    [textView pasteRuler:nil];
    [self assert:@">1.>one/>2.>two" equals:[self textWithMarkers]];
    [self assert:@"0 50 0 11,36" equals:[self placesOfText:@"two"]];
}

@end

/*
    Records what the text view asks, and refuses it unless it allows changes.
*/
@implementation _CPTextListTestDelegate : CPObject
{
    BOOL    allowsChanges   @accessors;
    CPArray requests        @accessors(readonly);
    int     changeCount     @accessors(readonly);
}

- (id)init
{
    if (self = [super init])
    {
        allowsChanges = NO;
        requests = [];
        changeCount = 0;
    }

    return self;
}

- (BOOL)textView:(CPTextView)aTextView shouldChangeTextInRange:(CPRange)aRange replacementString:(CPString)aString
{
    requests.push(CPStringFromRange(aRange) + " " + aString);

    return allowsChanges;
}

- (void)textDidChange:(CPNotification)aNotification
{
    changeCount++;
}

@end
