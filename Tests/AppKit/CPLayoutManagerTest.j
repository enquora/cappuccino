@import <AppKit/CPApplication.j>
@import <AppKit/CPTextContainer.j>
@import <AppKit/CPLayoutManager.j>
@import <AppKit/CPTextStorage.j>
@import <AppKit/CPTextView.j>
@import <AppKit/CPTypesetter.j>

/*
    The tops of the lines that were drawn.
*/
var CPLayoutManagerTestDrawnLines = [];

/*
    Notes that it was drawn. Without a browser there is nothing to draw into.
*/
@implementation _CPLayoutManagerTestLineFragment : _CPLineFragment

- (void)drawInContext:(CGContext)context atPoint:(CGPoint)aPoint forRange:(CPRange)aRange
{
    CPLayoutManagerTestDrawnLines.push(CGRectGetMinY(_fragmentRect));
}

@end

/*
    Raises an exception after two lines, as long as it is told to fail.
*/
@implementation _CPLayoutManagerTestTypesetter : CPSimpleTypesetter
{
    BOOL _fails @accessors(property=fails);
}

- (void)layoutGlyphsInLayoutManager:(CPLayoutManager)layoutManager
        startingAtGlyphIndex:(unsigned)glyphIndex
        maxNumberOfLineFragments:(unsigned)maxNumLines
        nextGlyphIndex:(UIntegerReference)nextGlyph
{
    var numberOfLines = _fails ? 2 : maxNumLines;

    [super layoutGlyphsInLayoutManager:layoutManager
                  startingAtGlyphIndex:glyphIndex
              maxNumberOfLineFragments:numberOfLines
                        nextGlyphIndex:nextGlyph];

    if (_fails)
        [CPException raise:CPGenericException reason:@"The typesetter fails."];
}

@end

/*
    A change of the text lays the text out at once. These tests are about the layout at any other time: after
    it was invalidated, and after an exception.

    Without a browser, text has no size. In these tests letters are 0 points wide, and the font makes a line
    12 points high. To see whether the text was laid out again, a test makes the font taller and the lines 24
    points high. The layout manager is not told of that.
*/
@implementation CPLayoutManagerTest : OJTestCase
{
    CPFont          font;
    CPTextStorage   textStorage;
    CPLayoutManager layoutManager;
    CPTextContainer firstContainer;
    CPTextContainer secondContainer;
    JSObject        measuringMethod;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    // Fonts are shared, so this one has a name of its own. The typesetter adds a fifth between the lines.
    font = [CPFont fontWithName:@"CPLayoutManagerTest" size:10.0];

    font._ascender = 8.0;
    font._descender = -2.0;
    font._lineHeight = 12.0;

    CPLayoutManagerTestDrawnLines = [];
}

- (void)tearDown
{
    if (measuringMethod)
        class_replaceMethod([CPString class], @selector(sizeWithFont:inWidth:), measuringMethod);
}

// MARK: Helpers

/*
    Lays out four lines. They begin at 0, 4, 8 and 14, and the text has 18 characters. The first text
    container has room for all of them, but only for three lines that are 24 points high. The second one takes
    the rest.
*/
- (void)layOutFourLines
{
    font._ascender = 8.0;

    textStorage = [[CPTextStorage alloc] initWithString:@"one\ntwo\nthree\nfour" attributes:@{CPFontAttributeName: font}];
    layoutManager = [[CPLayoutManager alloc] init];
    firstContainer = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(300.0, 50.0)];
    secondContainer = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(300.0, 50.0)];

    [layoutManager setLineFragmentFactory:[_CPLayoutManagerTestLineFragment class]];
    [textStorage addLayoutManager:layoutManager];
    [layoutManager addTextContainer:firstContainer];
    [layoutManager addTextContainer:secondContainer];
}

/*
    Makes the lines 24 points high, and invalidates the layout of all the text.
*/
- (void)makeTheLinesTaller
{
    font._ascender = 18.0;
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(0, [textStorage length]) actualCharacterRange:nil];
}

/*
    Lays out four lines in one text container. They begin at 0, 4, 8 and 10, and aView is on the third.
*/
- (void)layOutFourLinesWithView:(CPView)aView
{
    var text = [[CPAttributedString alloc] initWithString:@"one\ntwo\n"];

    [text appendAttributedString:[CPTextStorage attributedStringWithAttachment:aView]];
    [text appendAttributedString:[[CPAttributedString alloc] initWithString:@"\nfour"]];

    textStorage = [[CPTextStorage alloc] initWithAttributedString:text];
    layoutManager = [[CPLayoutManager alloc] init];
    firstContainer = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(300.0, 1e7)];

    [textStorage addLayoutManager:layoutManager];
    [layoutManager addTextContainer:firstContainer];
}

/*
    Returns a text view that shows the four lines of -layOutFourLines. All of them are in its text container.
*/
- (CPTextView)textViewWithFourLines
{
    [self layOutFourLines];
    [layoutManager removeTextContainerAtIndex:1];

    return [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0) textContainer:firstContainer];
}

- (float)topOfLineAtIndex:(unsigned)anIndex
{
    return CGRectGetMinY([layoutManager lineFragmentRectForGlyphAtIndex:anIndex effectiveRange:nil]);
}

// MARK: - Layout on demand

/*
    Each method answers for lines that are 24 points high, although nothing else has asked for them before.
*/
- (void)testTextIsLaidOutWhenAPositionIsAskedFor
{
    var visibleRect = CGRectMake(0.0, 0.0, 300.0, 24.0),
        secondLine = CPMakeRange(4, 1),
        answers =
        {
            // Four lines were in the first text container, and now there are three.
            "glyphRangeForTextContainer:": [@"{0, 14}", function()
            {
                return CPStringFromRange([layoutManager glyphRangeForTextContainer:firstContainer]);
            }],
            "textContainerForGlyphAtIndex:effectiveRange:": [1, function()
            {
                return [[layoutManager textContainers] indexOfObjectIdenticalTo:[layoutManager textContainerForGlyphAtIndex:14 effectiveRange:nil]];
            }],

            // The second line began 12 points down, and now it begins at 24.
            "lineFragmentRectForGlyphAtIndex:effectiveRange:": [24.0, function()
            {
                return CGRectGetMinY([layoutManager lineFragmentRectForGlyphAtIndex:4 effectiveRange:nil]);
            }],
            "lineFragmentUsedRectForGlyphAtIndex:effectiveRange:": [24.0, function()
            {
                return CGRectGetMinY([layoutManager lineFragmentUsedRectForGlyphAtIndex:4 effectiveRange:nil]);
            }],
            "boundingRectForGlyphRange:inTextContainer:": [24.0, function()
            {
                return CGRectGetMinY([layoutManager boundingRectForGlyphRange:secondLine inTextContainer:firstContainer]);
            }],
            "rectArrayForCharacterRange:withinSelectedCharacterRange:inTextContainer:rectCount:": [24.0, function()
            {
                return CGRectGetMinY([layoutManager rectArrayForCharacterRange:secondLine
                                                  withinSelectedCharacterRange:secondLine
                                                               inTextContainer:firstContainer
                                                                     rectCount:nil][0]);
            }],
            "drawGlyphsForGlyphRange:atPoint:": [@"24", function()
            {
                [layoutManager drawGlyphsForGlyphRange:secondLine atPoint:CGPointMakeZero()];

                return CPLayoutManagerTestDrawnLines.join(" ");
            }],

            // The baseline was 8 points down in the line, and now it is at 18.
            "locationForGlyphAtIndex:": [18.0, function()
            {
                return [layoutManager locationForGlyphAtIndex:4].y;
            }],

            // There was room for two lines, and now there is for one.
            "glyphRangeForBoundingRect:inTextContainer:": [@"{0, 4}", function()
            {
                return CPStringFromRange([layoutManager glyphRangeForBoundingRect:visibleRect inTextContainer:firstContainer]);
            }],

            // The point was beside the third line, and now it is beside the second.
            "glyphIndexForPoint:inTextContainer:": [7, function()
            {
                return [layoutManager glyphIndexForPoint:CGPointMake(100.0, 30.0) inTextContainer:firstContainer];
            }]
        };

    for (var name in answers)
    {
        [self layOutFourLines];
        [self makeTheLinesTaller];
        [self assert:answers[name][0] equals:answers[name][1]() message:name];
    }
}

/*
    Letters become 10 points wide. The line has room for 29 of its 40 letters, one of which goes to the
    ellipsis.
*/
- (void)testTextIsLaidOutWhenTheMissingTextIsAskedFor
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setLineBreakMode:CPLineBreakByTruncatingTail];

    [self layOutFourLines];
    [textStorage replaceCharactersInRange:CPMakeRange(0, 18) withString:@"aaaaaaaaaabbbbbbbbbbccccccccccdddddddddd"];
    [textStorage addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 40)];
    [self assert:CPNotFound equals:[layoutManager truncatedGlyphRangeInLineFragmentForGlyphAtIndex:0].location];

    measuringMethod = class_replaceMethod([CPString class], @selector(sizeWithFont:inWidth:), function(aReceiver, aSelector, aFont, aWidth)
    {
        return CGSizeMake(10.0 * aReceiver.length, 0.0);
    });

    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(0, 40) actualCharacterRange:nil];
    [self assert:@"{28, 12}" equals:CPStringFromRange([layoutManager truncatedGlyphRangeInLineFragmentForGlyphAtIndex:0])];
}

- (void)testEnsureLayoutLaysTheTextOut
{
    var requests =
        {
            "ensureLayoutForCharacterRange:": function()
            {
                [layoutManager ensureLayoutForCharacterRange:CPMakeRange(0, 18)];
            },
            "ensureLayoutForGlyphRange:": function()
            {
                [layoutManager ensureLayoutForGlyphRange:CPMakeRange(0, 18)];
            },
            "ensureLayoutForTextContainer:": function()
            {
                [layoutManager ensureLayoutForTextContainer:secondContainer];
            },
            "ensureLayoutForBoundingRect:inTextContainer:": function()
            {
                [layoutManager ensureLayoutForBoundingRect:CGRectMake(0.0, 0.0, 300.0, 50.0) inTextContainer:secondContainer];
            }
        };

    for (var name in requests)
    {
        [self layOutFourLines];
        [self makeTheLinesTaller];
        [self assert:0 equals:[layoutManager firstUnlaidCharacterIndex] message:name];

        requests[name]();
        [self assert:18 equals:[layoutManager firstUnlaidCharacterIndex] message:name];
        [self assert:72.0 equals:CGRectGetHeight([layoutManager usedRectForTextContainer:firstContainer]) message:name];
    }
}

/*
    These methods report the layout as it is. The line above an invalidated line is invalid as well, because a
    word can move up to it.
*/
- (void)testSomeMethodsReportTheLayoutWithoutChangingIt
{
    var invalidRange = CPMakeRange(0, 0),
        visibleRect = CGRectMake(0.0, 0.0, 300.0, 24.0);

    [self layOutFourLines];
    font._ascender = 18.0;
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(8, 1) actualCharacterRange:invalidRange];

    [self assert:@"{4, 14}" equals:CPStringFromRange(invalidRange)];
    [self assert:4 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assert:12.0 equals:CGRectGetHeight([layoutManager usedRectForTextContainer:firstContainer]) message:@"only the first line is laid out"];

    // The places that the invalid lines had.
    [self assert:24.0 equals:CGRectGetMinY([layoutManager lineFragmentRectForGlyphAtIndex:8 effectiveRange:nil withoutAdditionalLayout:YES])];
    [self assert:24.0 equals:CGRectGetMinY([layoutManager lineFragmentUsedRectForGlyphAtIndex:8 effectiveRange:nil withoutAdditionalLayout:YES])];
    [self assert:@"{0, 8}" equals:CPStringFromRange([layoutManager glyphRangeForBoundingRectWithoutAdditionalLayout:visibleRect inTextContainer:firstContainer])];
    [self assert:firstContainer same:[layoutManager textContainerForGlyphAtIndex:14 effectiveRange:nil withoutAdditionalLayout:YES]];
    [self assert:4 equals:[layoutManager firstUnlaidCharacterIndex] message:@"nothing has been laid out"];

    // The second line stays at 12, and is now 24 points high.
    [self assert:36.0 equals:CGRectGetMinY([layoutManager lineFragmentRectForGlyphAtIndex:8 effectiveRange:nil withoutAdditionalLayout:NO])];
    [self assert:18 equals:[layoutManager firstUnlaidCharacterIndex]];

    // The older form of the method.
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(8, 1) isSoft:NO actualCharacterRange:nil];
    [self assert:4 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assert:36.0 equals:CGRectGetMinY([layoutManager lineFragmentUsedRectForGlyphAtIndex:8 effectiveRange:nil withoutAdditionalLayout:NO])];
    [self assert:18 equals:[layoutManager firstUnlaidCharacterIndex]];
}

// MARK: - What is laid out

/*
    After a change of the text, the layout ends at the first line that looks as it did before, and the lines
    below it are moved. Here the second line looks as before, and the third does not.
*/
- (void)testEveryInvalidatedLineIsLaidOut
{
    var view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 50.0)];

    [self layOutFourLinesWithView:view];

    var top = [self topOfLineAtIndex:10];

    [view setFrameSize:CGSizeMake(10.0, 80.0)];
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(0, 14) actualCharacterRange:nil];
    [self assert:top + 30.0 equals:[self topOfLineAtIndex:10]];

    // Two ranges, of which only the first needs a new layout.
    [view setFrameSize:CGSizeMake(10.0, 50.0)];
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(8, 1) actualCharacterRange:nil];
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(0, 1) actualCharacterRange:nil];
    [self assert:top equals:[self topOfLineAtIndex:10]];
}

/*
    The text changes on the first line, while the third waits for its new layout.
*/
- (void)testAChangeOfTheTextLaysOutTheInvalidatedLinesToo
{
    var view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 50.0)];

    [self layOutFourLinesWithView:view];

    var top = [self topOfLineAtIndex:10];

    [view setFrameSize:CGSizeMake(10.0, 80.0)];
    [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(8, 1) actualCharacterRange:nil];
    [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"x"];

    [self assert:top + 30.0 equals:[self topOfLineAtIndex:11]];
}

/*
    In a group of changes, the lines belong to the text as it was before the group.
*/
- (void)testNothingIsLaidOutDuringAGroupOfChanges
{
    [self layOutFourLines];
    [self makeTheLinesTaller];

    [textStorage beginEditing];
    [textStorage deleteCharactersInRange:CPMakeRange(0, 4)];
    [layoutManager ensureLayoutForTextContainer:firstContainer];
    [self assert:0 equals:[layoutManager firstUnlaidCharacterIndex]];
    [textStorage endEditing];

    [self assert:14 equals:[layoutManager firstUnlaidCharacterIndex]];
    [self assert:24.0 equals:[self topOfLineAtIndex:4]];
}

// MARK: - After an exception

/*
    The exception reaches whoever changed the text. It leaves no lines, and the methods that return a position
    do not try again. The next change and the next invalidation do.
*/
- (void)testTheTextIsLaidOutAgainAfterAnException
{
    var typesetter = [[_CPLayoutManagerTestTypesetter alloc] init],
        exceptionCount = 0;

    [self layOutFourLines];
    [layoutManager setTypesetter:typesetter];

    for (var i = 0; i < 2; i++)
    {
        [typesetter setFails:YES];

        try
        {
            [textStorage replaceCharactersInRange:CPMakeRange(0, 0) withString:@"x"];
        }
        catch (anException)
        {
            exceptionCount++;
        }

        [self assert:i + 1 equals:exceptionCount];
        [self assert:CPNotFound equals:[layoutManager glyphRangeForTextContainer:firstContainer].location];
        [self assert:0 equals:[layoutManager firstUnlaidCharacterIndex]];

        [typesetter setFails:NO];

        if (i === 0)
            [layoutManager invalidateLayoutForCharacterRange:CPMakeRange(0, 19) actualCharacterRange:nil];
        else
            [textStorage replaceCharactersInRange:CPMakeRange(0, 1) withString:@""];

        // One "x" is left both times.
        [self assert:@"{0, 19}" equals:CPStringFromRange([layoutManager glyphRangeForTextContainer:firstContainer])];
    }
}

// MARK: - The text view

/*
    Invalidated text is laid out before its text view is drawn, or earlier if something asks for it. Both
    times the text view becomes higher with its lines, each of which grows by 12 points.
*/
- (void)testTheTextViewFitsTextThatIsLaidOutOnDemand
{
    var textView = [self textViewWithFourLines],
        height = [textView frameSize].height;

    [textView layoutIfNeeded];
    [self assertFalse:[textView needsLayout]];

    [self makeTheLinesTaller];
    [self assert:height equals:[textView frameSize].height];
    [self assertTrue:[textView needsLayout]];

    [textView layoutIfNeeded];
    [self assert:height + 48.0 equals:[textView frameSize].height];

    textView = [self textViewWithFourLines];
    [self makeTheLinesTaller];
    [layoutManager ensureLayoutForTextContainer:firstContainer];
    [self assert:height + 48.0 equals:[textView frameSize].height];
}

/*
    The arrow keys need to know where the text that is laid out ends. All of the text counts, also while its
    layout is invalid.
*/
- (void)testTheInsertionPointMovesInInvalidatedText
{
    var textView = [self textViewWithFourLines];

    [textView setSelectedRange:CPMakeRange(0, 0)];
    [self makeTheLinesTaller];
    [textView moveDown:nil];

    [self assert:@"{4, 0}" equals:CPStringFromRange([textView selectedRange])];
}

@end
