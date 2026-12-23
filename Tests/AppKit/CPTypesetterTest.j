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
    are 0 points wide, and the minimum line height gives the lines their height.
*/
@implementation CPTypesetterTest : OJTestCase
{
    CPTextContainer container;
    CPLayoutManager layoutManager;
    CPTextStorage   textStorage;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    container = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(300.0, 1e7)];
    layoutManager = [container layoutManager];
    textStorage = [layoutManager textStorage];

    [container setLineFragmentPadding:5.0];
    [layoutManager setTypesetter:[[_CPTypesetterTestLimitedTypesetter alloc] init]];
}

// MARK: Helpers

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

@end
