@import <AppKit/CPApplication.j>
@import <AppKit/CPRulerView.j>
@import <AppKit/CPScrollView.j>
@import <AppKit/CPTextView.j>

@implementation CPRulerViewTest : OJTestCase
{
    CPScrollView    scrollView;
    CPRulerView     ruler;

    // Made by -showRulerOfText:.
    CPWindow        theWindow;
    CPTextView      client;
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

    // A text view that stays in its superview is told of images that load in later tests.
    [textView removeFromSuperview];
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

// MARK: - The markers of a text view

/*
    Shows a new text view with its ruler. Its text begins at 7, after the inset of 2 and the line fragment padding of 5,
    and a line is 290 wide. The markers are the tab stops, then the indent of the first line, that of the other lines
    and the tail indent.
*/
- (void)showRulerOfText:(CPString)aString
{
    if (!theWindow)
    {
        theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 300.0) styleMask:CPWindowNotSizable];
        [[theWindow contentView] addSubview:scrollView];
    }

    client = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 200.0)];
    [client setRichText:YES];
    [client setString:aString];

    [scrollView setDocumentView:client];
    [client setRulerVisible:YES];
    [[theWindow undoManager] removeAllActions];
}

/*
    Returns a paragraph style.
    @param someTabStops an array with the type and the location of each tab stop
    @param someIndents the indent of the first line, that of the other lines, and the tail indent
*/
- (CPParagraphStyle)styleWithTabStops:(CPArray)someTabStops indents:(CPArray)someIndents
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setTabStops:someTabStops.map(function(aTabStop) { return [[CPTextTab alloc] initWithType:aTabStop[0] location:aTabStop[1]]; })];
    [style setFirstLineHeadIndent:someIndents[0]];
    [style setHeadIndent:someIndents[1]];
    [style setTailIndent:someIndents[2]];

    return style;
}

/*
    Gives a style to the paragraph that begins at anIndex, and puts the insertion point there.
*/
- (void)setStyle:(CPParagraphStyle)aStyle ofParagraphAtIndex:(unsigned)anIndex
{
    var storage = [client textStorage];

    [storage addAttribute:CPParagraphStyleAttributeName value:aStyle range:[[storage string] paragraphRangeForRange:CPMakeRange(anIndex, 0)]];
    [client setSelectedRange:CPMakeRange(anIndex, 0)];
    [client updateRuler];
}

/*
    Returns the tab stops of a style, each with the first letter of its type, and then the three indents. Without a tab
    stop, there is a dash.
*/
- (CPString)settingsOfStyle:(CPParagraphStyle)aStyle
{
    var letters = [];

    letters[CPLeftTabStopType] = @"L";
    letters[CPCenterTabStopType] = @"C";
    letters[CPRightTabStopType] = @"R";
    letters[CPDecimalTabStopType] = @"D";

    var tabStops = [aStyle tabStops].map(function(aTab) { return letters[[aTab tabStopType]] + [aTab location]; });

    return [tabStops.join(@",") || @"-", [aStyle firstLineHeadIndent], [aStyle headIndent], [aStyle tailIndent]].join(@" ");
}

- (CPString)settingsOfParagraphAtIndex:(unsigned)anIndex
{
    return [self settingsOfStyle:[[client textStorage] attribute:CPParagraphStyleAttributeName atIndex:anIndex effectiveRange:nil]];
}

- (CPString)locationsOfMarkers
{
    return [ruler markers].map(function(aMarker) { return [aMarker markerLocation]; }).join(@" ");
}

/*
    Does what the ruler does when the user drags a marker and releases it.
*/
- (void)moveMarkerAtIndex:(unsigned)anIndex toLocation:(float)aLocation
{
    var marker = [ruler markers][anIndex];

    [marker setMarkerLocation:[client rulerView:ruler willMoveMarker:marker toLocation:aLocation]];
    [client rulerView:ruler didMoveMarker:marker];
}

/*
    Returns an event on the ruler.
    @param aLocation a location in the text view
    @param aHeight the distance from the upper edge of the ruler
*/
- (CPEvent)rulerEventWithType:(CPEventType)aType location:(float)aLocation height:(float)aHeight
{
    var x = [ruler convertPoint:CGPointMake(aLocation, 0.0) fromView:client].x;

    return [CPEvent mouseEventWithType:aType
                              location:[ruler convertPoint:CGPointMake(x, aHeight) toView:nil]
                         modifierFlags:0
                             timestamp:0
                          windowNumber:[theWindow windowNumber]
                               context:nil
                           eventNumber:0
                            clickCount:1
                              pressure:0];
}

/*
    Presses the ruler where it has no marker, and releases the pointer at aHeight.
*/
- (void)pressRulerAtLocation:(float)aLocation releaseAtHeight:(float)aHeight
{
    [ruler mouseDown:[self rulerEventWithType:CPLeftMouseDown location:aLocation height:4.0]];

    var marker = ruler._trackedMarker;

    [marker _trackMouseWithEvent:[self rulerEventWithType:CPLeftMouseDragged location:aLocation height:aHeight]];
    [marker _trackMouseWithEvent:[self rulerEventWithType:CPLeftMouseUp location:aLocation height:aHeight]];
}

/*
    Chooses a command in the menu of a marker.
*/
- (void)chooseItemWithTitle:(CPString)aTitle ofMarkerAtIndex:(unsigned)anIndex
{
    var item = [[client _rulerView:ruler menuForMarker:[ruler markers][anIndex]] itemWithTitle:aTitle];

    [[item target] performSelector:[item action] withObject:item];
}

- (void)testTheMarkersShowTheParagraphAtTheSelection
{
    [self showRulerOfText:@"one\ntwo"];
    [self setStyle:[self styleWithTabStops:[[CPLeftTabStopType, 50.0], [CPRightTabStopType, 100.0]] indents:[20.0, 10.0, 0.0]] ofParagraphAtIndex:0];
    [self assert:@"57 107 27 17 297" equals:[self locationsOfMarkers]];
    [self assert:[YES, YES, NO, NO, NO] equals:[ruler markers].map(function(aMarker) { return [aMarker isRemovable]; })];

    [self setStyle:[self styleWithTabStops:[[CPCenterTabStopType, 30.0]] indents:[0.0, 0.0, -40.0]] ofParagraphAtIndex:4];
    [self assert:@"37 7 7 257" equals:[self locationsOfMarkers]];

    [client setSelectedRange:CPMakeRange(1, 1)];
    [self assert:@"57 107 27 17 297" equals:[self locationsOfMarkers] message:@"after a change of the selection"];

    [self setStyle:[self styleWithTabStops:[] indents:[0.0, 0.0, 100.0]] ofParagraphAtIndex:4];
    [self assert:@"7 7 107" equals:[self locationsOfMarkers] message:@"a tail indent measured from the start of the text"];

    [self assert:client same:[ruler clientView]];
    [self assert:7.0 equals:[ruler originOffset]];
    [self assert:9.0 equals:[ruler reservedThicknessForMarkers]];
}

/*
    The selection touches the first two of three paragraphs.
*/
- (void)testAMovedIndentMarkerChangesTheSelectedParagraphs
{
    var undoManager,
        style = [self styleWithTabStops:[] indents:[0.0, 0.0, 0.0]],
        moves = [
            [27.0, @"- 20 0 0"],
            [37.0, @"- 0 30 0"],
            [257.0, @"- 0 0 -40"]
        ];

    for (var i = 0; i < moves.length; i++)
    {
        var expected = moves[i][1],
            message = @"marker " + i;

        [self showRulerOfText:@"one\ntwo\nsix"];
        [self setStyle:style ofParagraphAtIndex:0];
        [self setStyle:style ofParagraphAtIndex:4];
        [self setStyle:style ofParagraphAtIndex:8];
        [client setSelectedRange:CPMakeRange(1, 4)];

        undoManager = [theWindow undoManager];
        [undoManager removeAllActions];

        [self moveMarkerAtIndex:i toLocation:moves[i][0]];
        [self assert:expected equals:[self settingsOfParagraphAtIndex:0] message:message];
        [self assert:expected equals:[self settingsOfParagraphAtIndex:4] message:message];
        [self assert:@"- 0 0 0" equals:[self settingsOfParagraphAtIndex:8] message:message];
        [self assert:expected equals:[self settingsOfStyle:[[client typingAttributes] objectForKey:CPParagraphStyleAttributeName]] message:message];
        [self assert:moves[i][0] equals:[[ruler markers][i] markerLocation] message:message];

        [client setSelectedRange:CPMakeRange(9, 0)];
        [undoManager undo];
        [self assert:@"- 0 0 0" equals:[self settingsOfParagraphAtIndex:0] message:@"Undo, " + message];
        [self assert:@"- 0 0 0" equals:[self settingsOfParagraphAtIndex:4] message:@"Undo, " + message];
        [self assert:@"{1, 4}" equals:CPStringFromRange([client selectedRange]) message:@"Undo, " + message];
        [self assert:@"7 7 297" equals:[self locationsOfMarkers] message:@"Undo, " + message];

        [undoManager redo];
        [self assert:expected equals:[self settingsOfParagraphAtIndex:0] message:@"Redo, " + message];
        [self assert:expected equals:[self settingsOfParagraphAtIndex:4] message:@"Redo, " + message];
    }
}

/*
    A tail indent above 0 is measured from the start of the text, and one below 0 from its end.
*/
- (void)testAMovedTailIndentKeepsTheWayItIsMeasured
{
    [self showRulerOfText:@"one"];
    [self setStyle:[self styleWithTabStops:[] indents:[0.0, 0.0, 100.0]] ofParagraphAtIndex:0];
    [self moveMarkerAtIndex:2 toLocation:207.0];
    [self assert:@"- 0 0 200" equals:[self settingsOfParagraphAtIndex:0]];

    [self setStyle:[self styleWithTabStops:[] indents:[0.0, 0.0, -100.0]] ofParagraphAtIndex:0];
    [self moveMarkerAtIndex:2 toLocation:207.0];
    [self assert:@"- 0 0 -90" equals:[self settingsOfParagraphAtIndex:0]];
}

/*
    A tab stop stays 2 points away from its neighbors.
*/
- (void)testATabStopMovesBetweenItsNeighbors
{
    [self showRulerOfText:@"one"];
    [self setStyle:[self styleWithTabStops:[[CPLeftTabStopType, 50.0], [CPCenterTabStopType, 100.0], [CPRightTabStopType, 150.0]] indents:[0.0, 0.0, 0.0]] ofParagraphAtIndex:0];

    [self moveMarkerAtIndex:1 toLocation:127.0];
    [self assert:@"L50,C120,R150 0 0 0" equals:[self settingsOfParagraphAtIndex:0]];

    [self moveMarkerAtIndex:1 toLocation:290.0];
    [self assert:@"L50,C148,R150 0 0 0" equals:[self settingsOfParagraphAtIndex:0]];

    [self moveMarkerAtIndex:1 toLocation:0.0];
    [self assert:@"L50,C52,R150 0 0 0" equals:[self settingsOfParagraphAtIndex:0]];
    [self assert:@"57 59 157 7 7 297" equals:[self locationsOfMarkers]];
}

- (void)testAPressOnTheRulerAddsATabStop
{
    [self showRulerOfText:@"one"];
    [self setStyle:[self styleWithTabStops:[[CPRightTabStopType, 50.0], [CPRightTabStopType, 100.0]] indents:[0.0, 0.0, 0.0]] ofParagraphAtIndex:0];

    [self pressRulerAtLocation:87.0 releaseAtHeight:-50.0];
    [self assert:@"R50,R100 0 0 0" equals:[self settingsOfParagraphAtIndex:0] message:@"released outside of the ruler"];
    [self assertFalse:[[theWindow undoManager] canUndo]];

    [self pressRulerAtLocation:87.0 releaseAtHeight:4.0];
    [self assert:@"R50,L80,R100 0 0 0" equals:[self settingsOfParagraphAtIndex:0]];
    [self assert:@"57 87 107 7 7 297" equals:[self locationsOfMarkers]];

    [[theWindow undoManager] undo];
    [self assert:@"R50,R100 0 0 0" equals:[self settingsOfParagraphAtIndex:0] message:@"after Undo"];
}

- (void)testTheMenuOfATabStopChangesItsTypeAndRemovesIt
{
    [self showRulerOfText:@"one"];
    [self setStyle:[self styleWithTabStops:[[CPLeftTabStopType, 50.0], [CPCenterTabStopType, 100.0]] indents:[0.0, 0.0, 0.0]] ofParagraphAtIndex:0];

    var items = [[client _rulerView:ruler menuForMarker:[ruler markers][1]] itemArray],
        titles = [@"Left Tab", @"Right Tab", @"Decimal Tab", @"Center Tab"],
        types = [@"L", @"R", @"D", @"C"];

    [self assert:[@"Left Tab", @"Center Tab", @"Right Tab", @"Decimal Tab", @"", @"Remove Tab"] equals:items.map(function(anItem) { return [anItem title] || @""; })];
    [self assert:[CPOffState, CPOnState, CPOffState, CPOffState] equals:items.slice(0, 4).map(function(anItem) { return [anItem state]; })];

    for (var i = 0; i < titles.length; i++)
    {
        [self chooseItemWithTitle:titles[i] ofMarkerAtIndex:1];
        [self assert:@"L50," + types[i] + @"100 0 0 0" equals:[self settingsOfParagraphAtIndex:0] message:titles[i]];
    }

    [self chooseItemWithTitle:@"Remove Tab" ofMarkerAtIndex:0];
    [self assert:@"C100 0 0 0" equals:[self settingsOfParagraphAtIndex:0]];

    [client rulerView:ruler didRemoveMarker:[ruler markers][0]];
    [self assert:@"- 0 0 0" equals:[self settingsOfParagraphAtIndex:0] message:@"dragged off the ruler"];
    [self assert:@"7 7 297" equals:[self locationsOfMarkers]];
}

- (void)testTheMenuOfAnIndentResetsIt
{
    var expected = [@"- 0 10 -40", @"- 20 0 -40", @"- 20 10 0"];

    [self showRulerOfText:@"one"];

    for (var i = 0; i < expected.length; i++)
    {
        [self setStyle:[self styleWithTabStops:[] indents:[20.0, 10.0, -40.0]] ofParagraphAtIndex:0];
        [self assert:1 equals:[[client _rulerView:ruler menuForMarker:[ruler markers][i]] numberOfItems]];

        [self chooseItemWithTitle:@"Reset Indent" ofMarkerAtIndex:i];
        [self assert:expected[i] equals:[self settingsOfParagraphAtIndex:0]];
    }
}

/*
    The user can remove a tab stop, but not an indent.
*/
- (void)testTheRulerChangesOnlyEditableText
{
    var states = [YES, NO];

    for (var i = 0; i < states.length; i++)
    {
        [self showRulerOfText:@"one"];
        [self setStyle:[self styleWithTabStops:[[CPLeftTabStopType, 50.0]] indents:[0.0, 0.0, 0.0]] ofParagraphAtIndex:0];
        [client setEditable:states[i]];

        var markers = [ruler markers],
            message = states[i] ? @"editable" : @"not editable";

        [self assert:states[i] equals:[client rulerView:ruler shouldAddMarker:markers[0]] message:message];
        [self assert:states[i] equals:[client rulerView:ruler shouldMoveMarker:markers[0]] message:message];
        [self assert:states[i] equals:[client rulerView:ruler shouldRemoveMarker:markers[0]] message:message];
        [self assertFalse:[client rulerView:ruler shouldRemoveMarker:markers[1]] message:message];
        [self assert:states[i] equals:!![client _rulerView:ruler menuForMarker:markers[0]] message:message];

        [ruler mouseDown:[self rulerEventWithType:CPLeftMouseDown location:87.0 height:4.0]];
        [self assert:states[i] equals:!!ruler._trackedMarker message:message];

        [ruler _setTrackedMarker:nil];
    }
}

/*
    A new tab stop stays within the tail indent, and 2 points away from the tab stops beside it.
*/
- (void)testTheLimitsOfMarkers
{
    var tabStops = [[CPLeftTabStopType, 50.0], [CPLeftTabStopType, 100.0]],
        marker = [[CPRulerMarker alloc] initWithRulerView:ruler markerLocation:0.0 image:nil imageOrigin:CGPointMakeZero()];

    [marker setRepresentedObject:[[CPTextTab alloc] initWithType:CPLeftTabStopType location:0.0]];

    [self showRulerOfText:@"one"];
    [self setStyle:[self styleWithTabStops:tabStops indents:[0.0, 0.0, -40.0]] ofParagraphAtIndex:0];
    [self assert:257.0 equals:[client rulerView:ruler willAddMarker:marker atLocation:300.0] message:@"a tail indent measured from the end"];
    [self assert:59.0 equals:[client rulerView:ruler willAddMarker:marker atLocation:58.0]];
    [self assert:87.0 equals:[client rulerView:ruler willAddMarker:marker atLocation:87.0]];
    [self assert:105.0 equals:[client rulerView:ruler willAddMarker:marker atLocation:106.0]];
    [self assert:7.0 equals:[client rulerView:ruler willAddMarker:marker atLocation:0.0]];

    [self setStyle:[self styleWithTabStops:tabStops indents:[0.0, 0.0, 120.0]] ofParagraphAtIndex:0];
    [self assert:127.0 equals:[client rulerView:ruler willAddMarker:marker atLocation:300.0] message:@"a tail indent measured from the start"];

    [self setStyle:[self styleWithTabStops:tabStops indents:[0.0, 0.0, 0.0]] ofParagraphAtIndex:0];
    [self assert:297.0 equals:[client rulerView:ruler willAddMarker:marker atLocation:400.0] message:@"no tail indent"];

    var indentMarker = [ruler markers][2];

    [self assert:7.0 equals:[client rulerView:ruler willMoveMarker:indentMarker toLocation:-20.0]];
    [self assert:297.0 equals:[client rulerView:ruler willMoveMarker:indentMarker toLocation:500.0]];
}

- (void)testAMarkerThatIsDraggedStaysOnTheRuler
{
    [self showRulerOfText:@"one\ntwo"];
    [self setStyle:[self styleWithTabStops:[] indents:[0.0, 0.0, 0.0]] ofParagraphAtIndex:4];
    [self setStyle:[self styleWithTabStops:[[CPLeftTabStopType, 50.0]] indents:[0.0, 0.0, 0.0]] ofParagraphAtIndex:0];

    var marker = [ruler markers][0];

    marker._isDragging = YES;
    [client setSelectedRange:CPMakeRange(4, 0)];
    [self assert:marker same:[ruler markers][0]];

    marker._isDragging = NO;
    [client updateRuler];
    [self assert:@"7 7 297" equals:[self locationsOfMarkers]];
}

/*
    The application can select other text while the user drags a tab stop. If the paragraph that is selected then has no
    such tab stop, the text stays as it is, and the ruler shows that paragraph.
*/
- (void)testATabStopOfAnotherParagraphChangesNothingWhenItIsReleased
{
    [self showRulerOfText:@"one\ntwo"];
    [self setStyle:[self styleWithTabStops:[[CPLeftTabStopType, 100.0]] indents:[0.0, 0.0, 0.0]] ofParagraphAtIndex:4];
    [self setStyle:[self styleWithTabStops:[[CPLeftTabStopType, 50.0]] indents:[0.0, 0.0, 0.0]] ofParagraphAtIndex:0];

    var marker = [ruler markers][0];

    marker._isDragging = YES;
    [client setSelectedRange:CPMakeRange(4, 0)];
    [marker setMarkerLocation:87.0];

    marker._isDragging = NO;
    [client rulerView:ruler didMoveMarker:marker];

    [self assert:@"L50 0 0 0" equals:[self settingsOfParagraphAtIndex:0]];
    [self assert:@"L100 0 0 0" equals:[self settingsOfParagraphAtIndex:4]];
    [self assert:@"107 7 7 297" equals:[self locationsOfMarkers]];
    [self assertFalse:[[theWindow undoManager] canUndo]];
}

- (void)testShowingAndHidingTheRulerOfATextView
{
    var textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 200.0)];

    [textView setRulerVisible:YES];
    [self assertFalse:[textView isRulerVisible] message:@"without a scroll view"];

    [scrollView setHasHorizontalRuler:NO];
    [scrollView setDocumentView:textView];
    [self assertFalse:[textView isRulerVisible]];

    [textView toggleRuler:nil];
    [self assertTrue:[textView isRulerVisible]];
    [self assertTrue:[scrollView hasHorizontalRuler]];

    [textView toggleRuler:nil];
    [self assertFalse:[textView isRulerVisible]];

    [textView setRulerVisible:YES];
    [textView setUsesRuler:NO];
    [self assertFalse:[textView isRulerVisible] message:@"a text view that does not use a ruler"];

    [textView setUsesRuler:YES];
    [self assertFalse:[textView isRulerVisible] message:@"the ruler stays hidden"];
}

/*
    An empty text has no paragraph that could hold the indent. The text typed next has it.
*/
- (void)testTheRulerOfAnEmptyText
{
    var undoManager;

    [self showRulerOfText:@""];
    undoManager = [theWindow undoManager];

    [client setTypingAttributes:[CPDictionary dictionaryWithObject:[self styleWithTabStops:[] indents:[0.0, 0.0, 0.0]] forKey:CPParagraphStyleAttributeName]];
    [self assert:@"7 7 297" equals:[self locationsOfMarkers]];

    [self moveMarkerAtIndex:0 toLocation:27.0];
    [self assert:@"27 7 297" equals:[self locationsOfMarkers]];
    [self assertFalse:[undoManager canUndo]];

    [client insertText:@"x"];
    [self assert:@"- 20 0 0" equals:[self settingsOfParagraphAtIndex:0]];
}

@end
