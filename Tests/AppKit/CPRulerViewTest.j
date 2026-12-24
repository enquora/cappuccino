@import <AppKit/CPApplication.j>
@import <AppKit/CPRulerView.j>
@import <AppKit/CPScrollView.j>
@import <AppKit/CPTextView.j>

@implementation CPRulerViewTest : OJTestCase
{
    CPScrollView    scrollView;
    CPRulerView     ruler;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    scrollView = [[CPScrollView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 200.0)];
    [scrollView setHasHorizontalRuler:YES];

    ruler = [scrollView horizontalRulerView];
}

- (id)roundTrip:(id)anObject
{
    return [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:anObject]];
}

- (void)testRequiredThicknessCombinesTheRulerAreas
{
    [ruler setRuleThickness:16.0];
    [ruler setReservedThicknessForMarkers:9.0];
    [ruler setReservedThicknessForAccessoryView:5.0];

    [self assert:30.0 equals:[ruler requiredThickness]];
    [self assert:14.0 equals:[ruler baselineLocation]];
}

- (void)testMeasurementUnitsAcceptOnlyRegisteredUnits
{
    [ruler setMeasurementUnits:CPRulerViewUnitPoints];
    [self assert:CPRulerViewUnitPoints equals:[ruler measurementUnits]];

    [ruler setMeasurementUnits:@"Furlongs"];
    [self assert:CPRulerViewUnitPoints equals:[ruler measurementUnits]];

    [CPRulerView registerUnitWithName:@"Furlongs" abbreviation:@"fur" unitToPointsConversionFactor:570240.0 stepUpCycle:[2.0] stepDownCycle:[0.5]];
    [ruler setMeasurementUnits:@"Furlongs"];
    [self assert:@"Furlongs" equals:[ruler measurementUnits]];
}

- (void)testRulerViewArchiving
{
    var marker = [[CPRulerMarker alloc] initWithRulerView:ruler markerLocation:42.0 image:nil imageOrigin:CGPointMake(4.0, 8.0)];

    [marker setRemovable:YES];
    [marker setRepresentedObject:@"Tab"];

    [ruler setRuleThickness:18.0];
    [ruler setReservedThicknessForMarkers:9.0];
    [ruler setOriginOffset:7.0];
    [ruler setMeasurementUnits:CPRulerViewUnitPicas];
    [ruler setMarkers:[marker]];

    var decodedScrollView = [self roundTrip:scrollView],
        decodedRuler = [decodedScrollView horizontalRulerView],
        decodedMarker = [[decodedRuler markers] firstObject];

    [self assert:decodedScrollView equals:[decodedRuler scrollView] message:@"the scroll view should reconnect its decoded ruler"];
    [self assert:CPHorizontalRuler equals:[decodedRuler orientation]];
    [self assert:18.0 equals:[decodedRuler ruleThickness]];
    [self assert:9.0 equals:[decodedRuler reservedThicknessForMarkers]];
    [self assert:7.0 equals:[decodedRuler originOffset]];
    [self assert:CPRulerViewUnitPicas equals:[decodedRuler measurementUnits]];

    [self assert:42.0 equals:[decodedMarker markerLocation]];
    [self assert:4.0 equals:[decodedMarker imageOrigin].x];
    [self assert:8.0 equals:[decodedMarker imageOrigin].y];
    [self assertTrue:[decodedMarker isMovable]];
    [self assertTrue:[decodedMarker isRemovable]];
    [self assert:@"Tab" equals:[decodedMarker representedObject]];
    [self assert:decodedRuler equals:[decodedMarker ruler]];
}

- (void)testTextViewUsesRulerArchiving
{
    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 200.0)];

    [self assertTrue:[textView usesRuler] message:@"a text view uses a ruler by default"];

    [textView setUsesRuler:NO];
    [self assertFalse:[[self roundTrip:textView] usesRuler]];

    [textView setUsesRuler:YES];
    [self assertTrue:[[self roundTrip:textView] usesRuler]];
}

- (void)testTextViewWithoutRulerCannotShowIt
{
    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 200.0)];

    [scrollView setDocumentView:textView];
    [textView setUsesRuler:NO];
    [textView setRulerVisible:YES];

    [self assertFalse:[textView isRulerVisible]];
}

/*
    The last marker shows where lines of text end: at 297, after the inset of 2, the padding of 5 and a
    line of 290. A text view without a text container has no text and no room for any. Its selection
    moves to the start, and the ruler follows it.
*/
- (void)testTheRulerOfATextViewThatLosesItsTextContainer
{
    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 200.0)];

    [scrollView setDocumentView:textView];
    [textView setString:@"one"];
    [textView setRulerVisible:YES];
    [textView setSelectedRange:CPMakeRange(3, 0)];

    [self assert:297.0 equals:[[[ruler markers] lastObject] markerLocation]];

    [[textView textContainer] setTextView:nil];

    [self assert:2.0 equals:[[[ruler markers] lastObject] markerLocation]];
}

/*
    The last marker moves with the end of the lines. It stands at the inset, plus the padding on the left
    side, plus the width of the text container without the padding on both sides.
*/
- (void)testTheRulerFollowsTheTextContainer
{
    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 200.0)],
        container = [[CPTextContainer alloc] initWithSize:CGSizeMake(100.0, 1e7)];

    [scrollView setDocumentView:textView];
    [textView setString:@"one"];
    [textView setRulerVisible:YES];

    [[textView textContainer] setSize:CGSizeMake(200.0, 1e7)];
    [self assert:197.0 equals:[[[ruler markers] lastObject] markerLocation] message:@"another width"];

    [[textView textContainer] setLineFragmentPadding:10.0];
    [self assert:192.0 equals:[[[ruler markers] lastObject] markerLocation] message:@"another padding"];

    [textView setTextContainerInset:CGSizeMake(20.0, 0.0)];
    [self assert:210.0 equals:[[[ruler markers] lastObject] markerLocation] message:@"another inset"];

    [textView replaceTextContainer:container];
    [self assert:115.0 equals:[[[ruler markers] lastObject] markerLocation] message:@"another text container"];

    [container setWidthTracksTextView:YES];
    [textView setFrameSize:CGSizeMake(500.0, 200.0)];
    [self assert:475.0 equals:[[[ruler markers] lastObject] markerLocation] message:@"a wider text view"];
}

/*
    A table cell is a text view inside the text view of the document, and both use the same ruler. The ruler
    shows the one that is in use, also when the width of the other one changes.
*/
- (void)testTheRulerStaysWithTheTextViewInUse
{
    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 200.0)],
        cell = [[CPTextView alloc] initWithFrame:CGRectMake(50.0, 0.0, 100.0, 20.0)];

    [scrollView setDocumentView:textView];
    [textView addSubview:cell];
    [textView setRulerVisible:YES];

    [[cell textContainer] setSize:CGSizeMake(80.0, 1e7)];
    [self assert:textView same:[ruler clientView]];
    [self assert:297.0 equals:[[[ruler markers] lastObject] markerLocation]];

    // A text view sends itself this message when it becomes first responder.
    [cell updateRuler];

    [[textView textContainer] setSize:CGSizeMake(200.0, 1e7)];
    [self assert:cell same:[ruler clientView]];
    [self assert:77.0 equals:[[[ruler markers] lastObject] markerLocation]];

    [[cell textContainer] setSize:CGSizeMake(100.0, 1e7)];
    [self assert:97.0 equals:[[[ruler markers] lastObject] markerLocation]];
}

@end
