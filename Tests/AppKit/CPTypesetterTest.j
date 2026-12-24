@import <AppKit/CPApplication.j>
@import <AppKit/CPTextAttachment.j>
@import <AppKit/CPTextContainer.j>
@import <AppKit/CPTextList.j>
@import <AppKit/CPTextView.j>
@import <AppKit/CPTypesetter.j>

/*
    The most lines the typesetter lays out in one pass of these tests. No text here needs as many.
*/
var CPTypesetterTestMaximumLineCount = 20;

/*
    Stops after a fixed number of lines, so a test of text that would be laid out without end fails
    and does not hang.
*/
@implementation _CPTypesetterTestLimitedTypesetter : CPSimpleTypesetter

- (void)layoutGlyphsInLayoutManager:(CPLayoutManager)layoutManager
        startingAtGlyphIndex:(unsigned)glyphIndex
        maxNumberOfLineFragments:(unsigned)maxNumLines
        nextGlyphIndex:(UIntegerReference)nextGlyph
{
    [super layoutGlyphsInLayoutManager:layoutManager
                  startingAtGlyphIndex:glyphIndex
              maxNumberOfLineFragments:CPTypesetterTestMaximumLineCount
                        nextGlyphIndex:nextGlyph];
}

@end

/*
    The container is 300 points wide and its line fragment padding is 5 points, so a line has 290
    points of room, and an unindented line starts at 5. Without a browser, text has no size: letters
    are 0 points wide, and the minimum line height gives the lines their height. A test that needs
    wider letters sends -makeLettersTenPointsWide first.
*/
@implementation CPTypesetterTest : OJTestCase
{
    CPTextContainer container;
    CPLayoutManager layoutManager;
    CPTextStorage   textStorage;
    JSObject        measuringMethod;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    container = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(300.0, 1e7)];
    layoutManager = [[CPLayoutManager alloc] init];
    textStorage = [[CPTextStorage alloc] init];

    [container setLineFragmentPadding:5.0];
    [layoutManager setTypesetter:[[_CPTypesetterTestLimitedTypesetter alloc] init]];
    [layoutManager addTextContainer:container];
    [textStorage addLayoutManager:layoutManager];
}

- (void)tearDown
{
    if (measuringMethod)
        class_replaceMethod([CPString class], @selector(sizeWithFont:inWidth:), measuringMethod);
}

// MARK: Helpers

/*
    Measures each character as 10 points wide, and a line end as 0, as in a browser. -tearDown puts
    the method that measures text back.
*/
- (void)makeLettersTenPointsWide
{
    measuringMethod = class_replaceMethod([CPString class], @selector(sizeWithFont:inWidth:), function(aReceiver, aSelector, aFont, aWidth)
    {
        return CGSizeMake(10.0 * aReceiver.replace(/\n/g, "").length, 0.0);
    });
}

- (CPParagraphStyle)styleWithFirstLineHeadIndent:(float)aFirstLineHeadIndent headIndent:(float)aHeadIndent tailIndent:(float)aTailIndent
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setFirstLineHeadIndent:aFirstLineHeadIndent];
    [style setHeadIndent:aHeadIndent];
    [style setTailIndent:aTailIndent];
    [style setMinimumLineHeight:20.0];

    return style;
}

/*
    The style of an item in a list of one level: the marker stands at 11 points, and the text at 36.
*/
- (CPParagraphStyle)listItemStyleWithTailIndent:(float)aTailIndent
{
    var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:36.0 tailIndent:aTailIndent];

    [style setTabStops:[[[CPTextTab alloc] initWithType:CPLeftTabStopType location:11.0],
                        [[CPTextTab alloc] initWithType:CPLeftTabStopType location:36.0]]];

    return style;
}

- (CPView)viewWithSize:(CGSize)aSize
{
    return [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, aSize.width, aSize.height)];
}

/*
    Returns an attachment with a fixed size and no image, so that no image needs to load.
*/
- (CPTextAttachment)attachmentWithSize:(CGSize)aSize
{
    var attachment = [[CPTextAttachment alloc] initWithData:nil ofType:@"image/png"];

    [attachment setBounds:CGRectMake(0.0, 0.0, aSize.width, aSize.height)];

    return attachment;
}

/*
    Lays out aString in one paragraph style. Each attachment character stands for the next of
    someAttachments, which are attachments or views.
*/
- (void)layOutString:(CPString)aString attachments:(CPArray)someAttachments style:(CPParagraphStyle)aStyle
{
    var text = [[CPAttributedString alloc] initWithString:@""],
        pieces = aString.split(_CPAttachmentCharacterAsString);

    for (var i = 0; i < pieces.length; i++)
    {
        if (pieces[i].length)
            [text appendAttributedString:[[CPAttributedString alloc] initWithString:pieces[i]]];

        if (i < someAttachments.length)
            [text appendAttributedString:[CPTextStorage attributedStringWithAttachment:someAttachments[i]]];
    }

    [text addAttribute:CPParagraphStyleAttributeName value:aStyle range:CPMakeRange(0, [text length])];
    [textStorage replaceCharactersInRange:CPMakeRange(0, [textStorage length]) withAttributedString:text];
}

- (CGPoint)originOfLineFragmentAtIndex:(unsigned)anIndex
{
    return [layoutManager lineFragmentRectForGlyphAtIndex:anIndex effectiveRange:nil].origin;
}

- (void)assertOrigin:(CGPoint)anOrigin ofLineFragmentAtIndex:(unsigned)anIndex
{
    [self assert:CPStringFromPoint(anOrigin) equals:CPStringFromPoint([self originOfLineFragmentAtIndex:anIndex])];
}

- (void)assertRange:(CPRange)aRange ofLineFragmentAtIndex:(unsigned)anIndex
{
    var range = CPMakeRange(CPNotFound, 0);

    [layoutManager lineFragmentRectForGlyphAtIndex:anIndex effectiveRange:range];

    [self assert:CPStringFromRange(aRange) equals:CPStringFromRange(range)];
}

- (float)displayedWidthOfAttachment:(CPTextAttachment)anAttachment
{
    return [[anAttachment _attachmentView] frameSize].width;
}

// MARK: Attachments that are too wide

- (void)testViewWiderThanTheIndentsStaysOnItsLine
{
    var style = [self styleWithFirstLineHeadIndent:36.0 headIndent:36.0 tailIndent:0.0],
        range = CPMakeRange(CPNotFound, 0);

    // Narrower than the container's 290 points, and wider than the 254 between the indents.
    [self layOutString:_CPAttachmentCharacterAsString + @"b" attachments:[[self viewWithSize:CGSizeMake(280.0, 50.0)]] style:style];

    [layoutManager lineFragmentRectForGlyphAtIndex:0 effectiveRange:range];

    [self assert:0 equals:range.location message:@"the view has a line fragment"];
    [self assert:1 equals:range.length];
    [self assertOrigin:CGPointMake(41.0, 0.0) ofLineFragmentAtIndex:0];
    [self assertOrigin:CGPointMake(41.0, 50.0) ofLineFragmentAtIndex:1];
}

- (void)testViewWiderThanTheIndentsMovesBelowTheMarkerOfAListItem
{
    [self layOutString:@"\t1.\t" + _CPAttachmentCharacterAsString + @"b"
           attachments:[[self viewWithSize:CGSizeMake(280.0, 50.0)]]
                 style:[self listItemStyleWithTailIndent:0.0]];

    [self assertOrigin:CGPointMake(5.0, 0.0) ofLineFragmentAtIndex:0];
    [self assertOrigin:CGPointMake(41.0, 20.0) ofLineFragmentAtIndex:4];
    [self assertOrigin:CGPointMake(41.0, 70.0) ofLineFragmentAtIndex:5];
}

- (void)testViewWiderThanTheContainerGetsALineOfItsOwn
{
    [self layOutString:@"ab" + _CPAttachmentCharacterAsString + @"cd"
           attachments:[[self viewWithSize:CGSizeMake(400.0, 50.0)]]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    [self assertOrigin:CGPointMake(5.0, 0.0) ofLineFragmentAtIndex:0];
    [self assertOrigin:CGPointMake(5.0, 20.0) ofLineFragmentAtIndex:2];
    [self assertOrigin:CGPointMake(5.0, 70.0) ofLineFragmentAtIndex:3];
}

// MARK: Images fitted to the line

- (void)testImageFitsBesideTheMarkerOfAListItem
{
    var attachment = [self attachmentWithSize:CGSizeMake(1000.0, 500.0)];

    [self layOutString:@"\t1.\t" + _CPAttachmentCharacterAsString attachments:[attachment] style:[self listItemStyleWithTailIndent:-20.0]];

    [self assert:234.0 equals:[self displayedWidthOfAttachment:attachment]];
    [self assert:117.0 equals:[[attachment _attachmentView] frameSize].height message:@"the image keeps its proportions"];
    [self assertOrigin:CGPointMake(41.0, 0.0) ofLineFragmentAtIndex:4];
}

- (void)testImagesThatFillTheirLinesStandBelowEachOther
{
    var first = [self attachmentWithSize:CGSizeMake(1000.0, 500.0)],
        second = [self attachmentWithSize:CGSizeMake(1000.0, 500.0)];

    [self layOutString:_CPAttachmentCharacterAsString + _CPAttachmentCharacterAsString
           attachments:[first, second]
                 style:[self styleWithFirstLineHeadIndent:36.0 headIndent:36.0 tailIndent:0.0]];

    [self assert:254.0 equals:[self displayedWidthOfAttachment:first]];
    [self assert:254.0 equals:[self displayedWidthOfAttachment:second]];
    [self assertOrigin:CGPointMake(41.0, 0.0) ofLineFragmentAtIndex:0];
    [self assertOrigin:CGPointMake(41.0, 127.0) ofLineFragmentAtIndex:1];
}

- (void)testImageKeepsItsSizeWhereTheLineHasRoom
{
    var attachment = [self attachmentWithSize:CGSizeMake(200.0, 100.0)];

    // The first line has 290 points of room. A line of its own would have only 90.
    [self layOutString:@"a" + _CPAttachmentCharacterAsString
           attachments:[attachment]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:200.0 tailIndent:0.0]];

    [self assert:200.0 equals:[self displayedWidthOfAttachment:attachment]];
    [self assertOrigin:CGPointMake(5.0, 0.0) ofLineFragmentAtIndex:1];
}

- (void)testImageFollowsTheIndents
{
    var attachment = [self attachmentWithSize:CGSizeMake(1000.0, 500.0)],
        plainStyle = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0],
        indentedStyle = [self styleWithFirstLineHeadIndent:36.0 headIndent:36.0 tailIndent:0.0];

    [self layOutString:_CPAttachmentCharacterAsString attachments:[attachment] style:plainStyle];
    [self assert:290.0 equals:[self displayedWidthOfAttachment:attachment]];

    [textStorage addAttribute:CPParagraphStyleAttributeName value:indentedStyle range:CPMakeRange(0, 1)];
    [self assert:254.0 equals:[self displayedWidthOfAttachment:attachment]];

    [textStorage addAttribute:CPParagraphStyleAttributeName value:plainStyle range:CPMakeRange(0, 1)];
    [self assert:290.0 equals:[self displayedWidthOfAttachment:attachment]];
}

- (void)testImageFollowsTheWidthOfTheContainer
{
    var attachment = [self attachmentWithSize:CGSizeMake(1000.0, 500.0)];

    [self layOutString:_CPAttachmentCharacterAsString
           attachments:[attachment]
                 style:[self styleWithFirstLineHeadIndent:36.0 headIndent:36.0 tailIndent:0.0]];

    [container setContainerSize:CGSizeMake(200.0, 1e7)];
    [self assert:154.0 equals:[self displayedWidthOfAttachment:attachment]];

    [container setContainerSize:CGSizeMake(500.0, 1e7)];
    [self assert:454.0 equals:[self displayedWidthOfAttachment:attachment]];
}

// MARK: The width of the container

/*
    29 letters fit into a line. "seven" does not fit behind the first six words, and starts a new line. With
    a width of 0 or less there is no limit, and the text stays on one line.
*/
- (void)testTextDoesNotWrapWithoutALimitToTheWidth
{
    var widths = [300.0, 0.0, 300.0, -1.0];

    [self makeLettersTenPointsWide];
    [self layOutString:@"one two three four five six seven eight"
           attachments:[]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    for (var i = 0; i < widths.length; i++)
    {
        [container setSize:CGSizeMake(widths[i], 1e7)];

        if (widths[i] > 0.0)
            [self assertRange:CPMakeRange(28, 11) ofLineFragmentAtIndex:28];
        else
            [self assertRange:CPMakeRange(0, 39) ofLineFragmentAtIndex:28];
    }
}

/*
    A selection that goes on in the next line reaches to the right edge of the container. A container
    without a limit is as wide as a new one, which has a width of 1e7.
*/
- (void)testASelectionReachesTheEdgeOfTheContainer
{
    var widths = [300.0, 0.0],
        expectedWidths = [295.0, 1e7 - 5.0];

    [self makeLettersTenPointsWide];
    [self layOutString:@"one\ntwo"
           attachments:[]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    for (var i = 0; i < widths.length; i++)
    {
        [container setSize:CGSizeMake(widths[i], 1e7)];

        var rects = [layoutManager rectArrayForCharacterRange:CPMakeRange(0, 7)
                                 withinSelectedCharacterRange:CPMakeRange(0, 7)
                                              inTextContainer:container
                                                    rectCount:nil];

        [self assert:2 equals:rects.length];
        [self assert:expectedWidths[i] equals:CGRectGetWidth(rects[0])];
    }
}

// MARK: The maximum number of lines

/*
    Two of these words fit into a line, with the space after each.
*/
- (void)testWrappedLinesCountTowardsTheMaximum
{
    var maximums = [1, 2, 3, 0],
        expectedEnds = [22, 44, 54, 54];

    [self makeLettersTenPointsWide];
    [self layOutString:@"aaaaaaaaaa bbbbbbbbbb cccccccccc dddddddddd eeeeeeeeee"
           attachments:[]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    for (var i = 0; i < maximums.length; i++)
    {
        [container setMaximumNumberOfLines:maximums[i]];

        [self assert:expectedEnds[i]
              equals:[layoutManager firstUnlaidCharacterIndex]
             message:@"maximum " + maximums[i]];
    }
}

/*
    The text container always holds three lines. When a line is added or removed, the text after it moves
    down or up, and the last line changes. The layout then begins in the middle of the text, where the lines
    before the change count as well.
*/
- (void)testAChangeOfTheTextKeepsTheMaximumNumberOfLines
{
    [container setMaximumNumberOfLines:3];
    [self layOutString:@"one\ntwo\nthree\nfour\nfive"
           attachments:[]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    [self assert:14 equals:[layoutManager firstUnlaidCharacterIndex]];

    // Nothing has changed, so no line is added.
    [layoutManager _validateLayoutAndGlyphs];
    [self assert:14 equals:[layoutManager firstUnlaidCharacterIndex]];

    // An empty line before "three", and back.
    [textStorage replaceCharactersInRange:CPMakeRange(8, 0) withString:@"\n"];
    [self assert:9 equals:[layoutManager firstUnlaidCharacterIndex]];

    [textStorage replaceCharactersInRange:CPMakeRange(8, 1) withString:@""];
    [self assert:14 equals:[layoutManager firstUnlaidCharacterIndex]];

    // Without "one", "four" becomes the third line.
    [textStorage replaceCharactersInRange:CPMakeRange(0, 4) withString:@""];
    [self assert:15 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assertOrigin:CGPointMake(5.0, 40.0) ofLineFragmentAtIndex:10];

    // A change in "five", which has no line.
    [textStorage replaceCharactersInRange:CPMakeRange(17, 0) withString:@"\n\n"];
    [self assert:15 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assertOrigin:CGPointMake(5.0, 40.0) ofLineFragmentAtIndex:10];
}

/*
    The empty line after a final line end is a line as well, and has no place in a text container that is full.
*/
- (void)testTheEmptyLastLineCountsTowardsTheMaximum
{
    [container setMaximumNumberOfLines:1];
    [self layOutString:@"one\n"
           attachments:[]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    [self assert:4 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assertNull:[layoutManager extraLineFragmentTextContainer]];

    [container setMaximumNumberOfLines:2];

    [self assert:4 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assert:container same:[layoutManager extraLineFragmentTextContainer]];
}

- (void)testAPointBelowTheLastLineIsTheEndOfTheLaidOutText
{
    var maximums = [2, 0],
        expectedIndexes = [8, 18];

    [self layOutString:@"one\ntwo\nthree\nfour"
           attachments:[]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    for (var i = 0; i < maximums.length; i++)
    {
        [container setMaximumNumberOfLines:maximums[i]];

        [self assert:expectedIndexes[i]
              equals:[layoutManager glyphIndexForPoint:CGPointMake(10.0, 1000.0) inTextContainer:container]
             message:@"maximum " + maximums[i]];
    }
}

- (void)testLargeImageInsertedInAListItemOfATextView
{
    var theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 1024.0, 768.0) styleMask:CPWindowNotSizable],
        textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 300.0)],
        attachment = [self attachmentWithSize:CGSizeMake(1000.0, 500.0)];

    [textView setRichText:YES];
    [[textView layoutManager] setTypesetter:[[_CPTypesetterTestLimitedTypesetter alloc] init]];
    [[theWindow contentView] addSubview:textView];
    [theWindow makeFirstResponder:textView];

    [textView setString:@"one"];
    [textView setSelectedRange:CPMakeRange(0, 3)];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0]];

    // The image takes the place of the item's text, after the marker.
    [textView setSelectedRange:CPMakeRange(4, 3)];
    [textView _insertAttachmentsIfComplete:[attachment]];

    var textContainer = [textView textContainer],
        lineWidth = [textContainer containerSize].width - 2.0 * [textContainer lineFragmentPadding];

    [self assert:@"\t1.\t" + _CPAttachmentCharacterAsString equals:[textView string]];
    [self assert:lineWidth - 36.0 equals:[self displayedWidthOfAttachment:attachment]];
}

// MARK: Text after an attachment

- (void)testTextAfterAnImageThatFillsItsLineStartsTheNextLine
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"\t1.\t" + _CPAttachmentCharacterAsString + @"Table Example"
           attachments:[[self attachmentWithSize:CGSizeMake(1000.0, 500.0)]]
                 style:[self listItemStyleWithTailIndent:0.0]];

    // Beside the marker the image is 254 points wide and 127 high.
    [self assertOrigin:CGPointMake(41.0, 0.0) ofLineFragmentAtIndex:4];
    [self assertOrigin:CGPointMake(41.0, 127.0) ofLineFragmentAtIndex:5];
    [self assertRange:CPMakeRange(5, 13) ofLineFragmentAtIndex:5];
}

- (void)testAWordThatFitsOnlyPartlyAfterAnAttachmentMovesAsAWhole
{
    // The line has room for three letters after the view.
    [self makeLettersTenPointsWide];
    [self layOutString:_CPAttachmentCharacterAsString + @"words"
           attachments:[[self viewWithSize:CGSizeMake(260.0, 50.0)]]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    [self assertOrigin:CGPointMake(5.0, 50.0) ofLineFragmentAtIndex:1];
    [self assertRange:CPMakeRange(1, 5) ofLineFragmentAtIndex:1];
}

- (void)testAWordThatFitsAfterAnAttachmentStaysBesideIt
{
    [self makeLettersTenPointsWide];
    [self layOutString:_CPAttachmentCharacterAsString + @"ab cdef"
           attachments:[[self viewWithSize:CGSizeMake(240.0, 50.0)]]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    [self assertOrigin:CGPointMake(245.0, 0.0) ofLineFragmentAtIndex:1];
    [self assertRange:CPMakeRange(1, 3) ofLineFragmentAtIndex:1];
    [self assertOrigin:CGPointMake(5.0, 50.0) ofLineFragmentAtIndex:4];
}

- (void)testASpaceOrALineEndAfterAnAttachmentStaysOnItsLine
{
    var style = [self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0];

    [self makeLettersTenPointsWide];
    [self layOutString:_CPAttachmentCharacterAsString + @" a" attachments:[[self viewWithSize:CGSizeMake(290.0, 50.0)]] style:style];

    [self assertOrigin:CGPointMake(295.0, 0.0) ofLineFragmentAtIndex:1];
    [self assertOrigin:CGPointMake(5.0, 50.0) ofLineFragmentAtIndex:2];

    [self layOutString:_CPAttachmentCharacterAsString + @"\na" attachments:[[self viewWithSize:CGSizeMake(290.0, 50.0)]] style:style];

    [self assertOrigin:CGPointMake(295.0, 0.0) ofLineFragmentAtIndex:1];
    [self assertOrigin:CGPointMake(5.0, 50.0) ofLineFragmentAtIndex:2];
}

- (void)testAWordMovesBackBesideAnAttachmentWhenItFitsAgain
{
    [self makeLettersTenPointsWide];
    [self layOutString:_CPAttachmentCharacterAsString + @"word"
           attachments:[[self viewWithSize:CGSizeMake(270.0, 50.0)]]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    [self assertOrigin:CGPointMake(5.0, 50.0) ofLineFragmentAtIndex:1];

    [textStorage deleteCharactersInRange:CPMakeRange(2, 3)];

    [self assertOrigin:CGPointMake(275.0, 0.0) ofLineFragmentAtIndex:1];
}

/*
    After a change above them, lines that look the same are moved and not laid out again. The break
    after the view has to be kept.
*/
- (void)testAChangeAboveAnAttachmentKeepsTheBreakAfterIt
{
    [self makeLettersTenPointsWide];
    [self layOutString:@"a\n" + _CPAttachmentCharacterAsString + @"word"
           attachments:[[self viewWithSize:CGSizeMake(290.0, 50.0)]]
                 style:[self styleWithFirstLineHeadIndent:0.0 headIndent:0.0 tailIndent:0.0]];

    [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"b"];

    [self assertOrigin:CGPointMake(5.0, 20.0) ofLineFragmentAtIndex:3];
    [self assertOrigin:CGPointMake(5.0, 70.0) ofLineFragmentAtIndex:4];
    [self assertRange:CPMakeRange(4, 4) ofLineFragmentAtIndex:4];
}

@end
