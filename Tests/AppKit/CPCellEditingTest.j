/*
 * CPCellEditingTest.j
 * AppKit Tests
 *
 * Tests of the CPCell field editor methods against the NSCell contract,
 * with a test editor that implements the attribute API of NSText.
 */

@import <AppKit/AppKit.j>

@class _CPCellEditingTestView
@class _CPCellTestEditor
@class _CPCellMinimalTestEditor
@class _CPCellEditingTestUnitFormatter

@implementation CPCellEditingTest : OJTestCase
{
    CPWindow                theWindow;
    _CPCellEditingTestView  view;
    _CPCellTestEditor       editor;
    CGRect                  frame;
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];

    theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 300.0, 100.0) styleMask:CPBorderlessWindowMask];
    view = [[_CPCellEditingTestView alloc] initWithFrame:CGRectMake(0.0, 0.0, 200.0, 40.0)];
    editor = [[_CPCellTestEditor alloc] initWithFrame:CGRectMakeZero()];
    frame = CGRectMake(10.0, 5.0, 100.0, 22.0);

    [[theWindow contentView] addSubview:view];
}

- (CPEvent)pressAt:(CGPoint)aPoint
{
    return [CPEvent mouseEventWithType:CPLeftMouseDown location:aPoint modifierFlags:0 timestamp:0 windowNumber:0 context:nil eventNumber:0 clickCount:1 pressure:0];
}

// MARK: - Starting

- (void)testEditingPutsTheEditorOverTheTitle
{
    var cell = [[CPCell alloc] initTextCell:@"Edit me"],
        delegate = [CPObject new];

    [cell setBezeled:YES];
    [cell setEditable:YES];
    [cell editWithFrame:frame inView:view editor:editor delegate:delegate event:[self pressAt:CGPointMake(20.0, 10.0)]];

    [self assert:view same:[editor superview]];
    [self assertTrue:CGRectEqualToRect([cell titleRectForBounds:frame], [editor frame])];
    [self assert:@"Edit me" equals:[editor string]];
    [self assert:delegate same:[editor delegate]];
    [self assert:[cell font] equals:[editor font]];
    [self assertTrue:[editor isEditable]];
    [self assertTrue:[editor isSelectable]];
    [self assertTrue:[cell _isEditingText]];
    [self assert:editor same:[theWindow firstResponder]];
    [self assertNotNull:[editor mouseDownEvent]];
}

- (void)testSelectingSelectsTheRangeWithoutAPress
{
    var cell = [[CPCell alloc] initTextCell:@"Select me"];

    [cell selectWithFrame:frame inView:view editor:editor delegate:nil start:2 length:4];

    [self assert:view same:[editor superview]];
    [self assertTrue:CPEqualRanges(CPMakeRange(2, 4), [editor selectedRange])];
    [self assertNull:[editor mouseDownEvent]];
    [self assertTrue:[cell _isEditingText]];
}

- (void)testACellThatIsNotATextCellDoesNotEdit
{
    var cell = [[CPCell alloc] initImageCell:nil];

    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];
    [cell selectWithFrame:frame inView:view editor:editor delegate:nil start:0 length:0];

    [self assertNull:[editor superview]];
    [self assertFalse:[cell _isEditingText]];
}

- (void)testEditingWithoutAViewOrAnEditorDoesNothing
{
    var cell = [[CPCell alloc] initTextCell:@"Text"];

    [cell editWithFrame:frame inView:nil editor:editor delegate:nil event:nil];
    [self assertNull:[editor superview]];

    [cell editWithFrame:frame inView:view editor:nil delegate:nil event:nil];
    [self assertFalse:[cell _isEditingText]];
}

- (void)testEditingMakesTheViewTheControlViewOfAnActionCell
{
    var cell = [[CPActionCell alloc] initTextCell:@"Text"];

    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];

    [self assert:view same:[cell controlView]];
}

- (void)testTheEditorGetsTheFormattersEditingString
{
    var cell = [[CPCell alloc] initTextCell:@""];

    [cell setFormatter:[_CPCellEditingTestUnitFormatter new]];
    [cell setObjectValue:21.5];
    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];

    [self assert:@"21.5 °C" equals:[cell stringValue] message:@"the cell shows the display string"];
    [self assert:@"21.5" equals:[editor string] message:@"the editor gets the editing string"];
}

- (void)testTheEditorOfACellThatCanOnlyBeSelectedGetsTheStringTheCellShows
{
    var cell = [[CPCell alloc] initTextCell:@""];

    [cell setFormatter:[_CPCellEditingTestUnitFormatter new]];
    [cell setObjectValue:21.5];
    [cell setSelectable:YES];
    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];

    [self assert:@"21.5 °C" equals:[editor string]];
}

- (void)testWithoutAFormatterTheEditorGetsTheCellsString
{
    var cell = [[CPCell alloc] initTextCell:@"Plain"];

    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];

    [self assert:@"Plain" equals:[editor string]];
}

// MARK: - Attributes

- (void)testTheEditorGetsTheTextAttributesOfTheCell
{
    var cell = [[CPCell alloc] initTextCell:@"Text"];

    [cell setAlignment:CPRightTextAlignment];
    [cell setImportsGraphics:YES];
    [cell setAllowsUndo:YES];
    [cell setBaseWritingDirection:CPWritingDirectionRightToLeft];
    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];

    [self assert:CPRightTextAlignment equals:[editor alignment]];
    [self assertTrue:[editor isRichText]];
    [self assertTrue:[editor importsGraphics]];
    [self assertTrue:[editor allowsUndo]];
    [self assert:CPWritingDirectionRightToLeft equals:[editor baseWritingDirection]];
}

- (void)testAnEditorOfACellThatIsNotEditableCanOnlySelect
{
    var cell = [[CPCell alloc] initTextCell:@"Text"];

    [cell setSelectable:YES];
    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];

    [self assertFalse:[editor isEditable]];
    [self assertTrue:[editor isSelectable]];
}

- (void)testTheTextColourOfADisabledCellIsTheDisabledColour
{
    var cell = [[CPCell alloc] initTextCell:@"Text"];

    [cell setEnabled:NO];
    [cell setUpFieldEditorAttributes:editor];

    [self assert:[CPColor disabledControlTextColor] equals:[editor textColor]];
}

- (void)testABezeledCellGivesTheTextBackground
{
    var cell = [[CPCell alloc] initTextCell:@"Text"];

    [cell setBezeled:YES];
    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];

    [self assert:[CPColor textBackgroundColor] equals:[editor backgroundColor]];
    [self assertTrue:[editor drawsBackground]];
}

- (void)testACellWithoutABezelGivesTheColourOfTheView
{
    var cell = [[CPCell alloc] initTextCell:@"Text"];

    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];

    [self assertNull:[editor backgroundColor]];
    [self assertFalse:[editor drawsBackground]];

    [cell endEditing:editor];
    [view setBackgroundColor:[CPColor redColor]];
    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];

    [self assert:[CPColor redColor] equals:[editor backgroundColor]];
    [self assertTrue:[editor drawsBackground]];
}

- (void)testSetUpReturnsTheEditor
{
    var cell = [[CPCell alloc] initTextCell:@"Text"];

    [self assert:editor same:[cell setUpFieldEditorAttributes:editor]];
}

- (void)testAnEditorWithoutTheAttributeMethodsIsAccepted
{
    var cell = [[CPCell alloc] initTextCell:@"Text"],
        minimalEditor = [[_CPCellMinimalTestEditor alloc] initWithFrame:CGRectMakeZero()];

    [self assertNoThrow:function()
    {
        [cell selectWithFrame:frame inView:view editor:minimalEditor delegate:[CPObject new] start:0 length:2];
        [cell endEditing:minimalEditor];
    }];
}

// MARK: - Ending

- (void)testEndingRemovesTheEditorAndItsData
{
    var cell = [[CPCell alloc] initTextCell:@"Text"];

    [cell editWithFrame:frame inView:view editor:editor delegate:[CPObject new] event:nil];
    [view resetLayoutRequests];
    [cell endEditing:editor];

    [self assertNull:[editor superview]];
    [self assertNull:[editor delegate]];
    [self assert:@"" equals:[editor string]];
    [self assertFalse:[cell _isEditingText]];
    [self assertTrue:[view layoutRequests] > 0];
}

- (void)testTheTitleIsHiddenWhileEditing
{
    var cell = [[CPCell alloc] initTextCell:@"Text"];

    [cell drawWithFrame:frame inView:view];
    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];
    [cell drawWithFrame:frame inView:view];

    [self assert:@"none" equals:[view _cellDrawingElement:@"title" forCell:cell].style.display];

    [cell endEditing:editor];
    [cell drawWithFrame:frame inView:view];

    [self assert:@"" equals:[view _cellDrawingElement:@"title" forCell:cell].style.display];
}

- (void)testEditingAsksTheViewToLayOutAgain
{
    var cell = [[CPCell alloc] initTextCell:@"Text"];

    [view resetLayoutRequests];
    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];

    [self assertTrue:[view layoutRequests] > 0];
}

- (void)testEndingWithoutAnEditorStillDrawsTheTitleAgain
{
    var cell = [[CPCell alloc] initTextCell:@"Text"];

    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];
    [view resetLayoutRequests];
    [cell endEditing:nil];

    [self assertFalse:[cell _isEditingText]];
    [self assertTrue:[view layoutRequests] > 0];

    [cell drawWithFrame:frame inView:view];

    [self assert:@"" equals:[view _cellDrawingElement:@"title" forCell:cell].style.display];
}

- (void)testEditingWithAnotherEditorEndsTheFirstSession
{
    var cell = [[CPCell alloc] initTextCell:@"Text"],
        secondEditor = [[_CPCellTestEditor alloc] initWithFrame:CGRectMakeZero()];

    [cell editWithFrame:frame inView:view editor:editor delegate:[CPObject new] event:nil];
    [cell editWithFrame:frame inView:view editor:secondEditor delegate:nil event:nil];

    [self assertNull:[editor superview]];
    [self assertNull:[editor delegate]];
    [self assert:@"" equals:[editor string]];
    [self assert:view same:[secondEditor superview]];
    [self assertTrue:[cell _isEditingText]];

    [cell endEditing:secondEditor];

    [self assertNull:[secondEditor superview]];
    [self assertFalse:[cell _isEditingText]];
}

- (void)testALateEndWithTheFirstEditorKeepsTheCurrentSession
{
    var cell = [[CPCell alloc] initTextCell:@"Text"],
        secondEditor = [[_CPCellTestEditor alloc] initWithFrame:CGRectMakeZero()];

    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];
    [cell editWithFrame:frame inView:view editor:secondEditor delegate:nil event:nil];
    [cell endEditing:editor];

    [self assertTrue:[cell _isEditingText]];
    [self assert:view same:[secondEditor superview]];

    [cell drawWithFrame:frame inView:view];

    [self assertNull:[view _cellDrawingElement:@"title" forCell:cell]];

    [cell endEditing:secondEditor];

    [self assertFalse:[cell _isEditingText]];
}

/*
    A control can give the shared editor to another control while the first
    one is still ending its session.
*/
- (void)testAnEditorThatEditsAnotherCellIsLeftAlone
{
    var cell = [[CPCell alloc] initTextCell:@"Text"],
        otherCell = [[CPCell alloc] initTextCell:@"Other"],
        otherView = [[CPView alloc] initWithFrame:frame],
        otherDelegate = [CPObject new];

    [cell editWithFrame:frame inView:view editor:editor delegate:[CPObject new] event:nil];
    [editor setDelegate:nil];
    [otherCell editWithFrame:frame inView:otherView editor:editor delegate:otherDelegate event:nil];
    [cell endEditing:editor];

    [self assertFalse:[cell _isEditingText]];
    [self assertTrue:[otherCell _isEditingText]];
    [self assert:otherView same:[editor superview]];
    [self assert:otherDelegate same:[editor delegate]];
    [self assert:@"Other" equals:[editor string]];
}

- (void)testEditingAgainWithTheSameEditorTakesTheSessionOver
{
    var cell = [[CPCell alloc] initTextCell:@"Text"],
        otherView = [[_CPCellEditingTestView alloc] initWithFrame:CGRectMake(0.0, 50.0, 200.0, 40.0)];

    [[theWindow contentView] addSubview:otherView];
    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];
    [view resetLayoutRequests];
    [cell editWithFrame:frame inView:otherView editor:editor delegate:nil event:nil];

    [self assert:otherView same:[editor superview]];
    [self assertTrue:[view layoutRequests] > 0];
    [self assertTrue:[cell _isEditingText]];
}

- (void)testTheTitleIsHiddenOnlyInTheViewBeingEdited
{
    var cell = [[CPCell alloc] initTextCell:@"Text"],
        otherView = [[_CPCellEditingTestView alloc] initWithFrame:CGRectMake(0.0, 50.0, 200.0, 40.0)];

    [cell drawWithFrame:frame inView:view];
    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];
    [cell drawWithFrame:frame inView:view];
    [cell drawWithFrame:frame inView:otherView];

    [self assert:@"none" equals:[view _cellDrawingElement:@"title" forCell:cell].style.display];
    [self assert:@"" equals:[otherView _cellDrawingElement:@"title" forCell:cell].style.display];
}

- (void)testACopyIsNotEditing
{
    var cell = [[CPCell alloc] initTextCell:@"Text"];

    [cell editWithFrame:frame inView:view editor:editor delegate:nil event:nil];

    [self assertFalse:[[cell copy] _isEditingText]];
}

@end

/*
    A field editor with the attribute API of NSText, which records what the
    cell sets.
*/
@implementation _CPCellTestEditor : CPText
{
    CPString            _editorString;
    CPFont              _editorFont;
    CPColor             _editorTextColor;
    CPColor             _editorBackgroundColor;
    BOOL                _editorDrawsBackground;
    CPTextAlignment     _editorAlignment;
    BOOL                _editorImportsGraphics;
    BOOL                _editorAllowsUndo;
    CPWritingDirection  _editorBaseWritingDirection;
    CPRange             _editorSelectedRange;
    id                  _editorDelegate;
    CPEvent             _editorMouseDownEvent;
}

- (CPString)string
{
    return _editorString || @"";
}

- (void)replaceCharactersInRange:(CPRange)aRange withString:(CPString)aString
{
    var string = [self string];

    _editorString = string.substring(0, aRange.location) + aString + string.substring(CPMaxRange(aRange));
}

- (CPFont)font
{
    return _editorFont;
}

- (void)setFont:(CPFont)aFont
{
    _editorFont = aFont;
}

- (CPColor)textColor
{
    return _editorTextColor;
}

- (void)setTextColor:(CPColor)aColor
{
    _editorTextColor = aColor;
}

- (CPColor)backgroundColor
{
    return _editorBackgroundColor;
}

- (void)setBackgroundColor:(CPColor)aColor
{
    _editorBackgroundColor = aColor;
}

- (BOOL)drawsBackground
{
    return !!_editorDrawsBackground;
}

- (void)setDrawsBackground:(BOOL)shouldDraw
{
    _editorDrawsBackground = shouldDraw;
}

- (CPTextAlignment)alignment
{
    return _editorAlignment;
}

- (void)setAlignment:(CPTextAlignment)anAlignment
{
    _editorAlignment = anAlignment;
}

- (BOOL)importsGraphics
{
    return !!_editorImportsGraphics;
}

- (void)setImportsGraphics:(BOOL)shouldImport
{
    _editorImportsGraphics = shouldImport;
}

- (BOOL)allowsUndo
{
    return !!_editorAllowsUndo;
}

- (void)setAllowsUndo:(BOOL)shouldAllow
{
    _editorAllowsUndo = shouldAllow;
}

- (CPWritingDirection)baseWritingDirection
{
    return _editorBaseWritingDirection;
}

- (void)setBaseWritingDirection:(CPWritingDirection)aDirection
{
    _editorBaseWritingDirection = aDirection;
}

- (CPRange)selectedRange
{
    return _editorSelectedRange || CPMakeRange(0, 0);
}

- (void)setSelectedRange:(CPRange)aRange
{
    _editorSelectedRange = aRange;
}

- (id)delegate
{
    return _editorDelegate;
}

- (void)setDelegate:(id)aDelegate
{
    _editorDelegate = aDelegate;
}

- (CPEvent)mouseDownEvent
{
    return _editorMouseDownEvent;
}

- (void)mouseDown:(CPEvent)anEvent
{
    _editorMouseDownEvent = anEvent;
}

- (BOOL)acceptsFirstResponder
{
    return YES;
}

@end

/*
    A field editor with only the methods that CPText requires.
*/
@implementation _CPCellMinimalTestEditor : CPText
{
    CPString _editorString;
}

- (CPString)string
{
    return _editorString || @"";
}

- (void)replaceCharactersInRange:(CPRange)aRange withString:(CPString)aString
{
    var string = [self string];

    _editorString = string.substring(0, aRange.location) + aString + string.substring(CPMaxRange(aRange));
}

- (void)setFont:(CPFont)aFont
{
}

@end

/*
    A view that counts the requests to lay it out again.
*/
@implementation _CPCellEditingTestView : CPView
{
    int _layoutRequests;
}

- (void)resetLayoutRequests
{
    _layoutRequests = 0;
}

- (int)layoutRequests
{
    return _layoutRequests || 0;
}

- (void)setNeedsLayout
{
    _layoutRequests = (_layoutRequests || 0) + 1;

    [super setNeedsLayout];
}

@end

/*
    Shows a number in degrees Celsius with its unit, and gives the number
    alone as the editing string.
*/
@implementation _CPCellEditingTestUnitFormatter : CPFormatter

- (CPString)stringForObjectValue:(id)anObject
{
    return [anObject isKindOfClass:[CPNumber class]] ? [anObject description] + @" °C" : nil;
}

- (CPString)editingStringForObjectValue:(id)anObject
{
    return [anObject isKindOfClass:[CPNumber class]] ? [anObject description] : nil;
}

- (BOOL)getObjectValue:(idRef)anObjectRef forString:(CPString)aString errorDescription:(CPStringRef)anErrorRef
{
    var number = parseFloat(aString);

    if (isNaN(number))
        return NO;

    @deref(anObjectRef) = number;
    return YES;
}

@end
