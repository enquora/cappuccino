@import <AppKit/AppKit.j>

@import "BuiltThemes.j"
@import "_CPInputElementTestObjects.j"
@import "_CPInputManagerTestObjects.j"

@class TestDelegateTokenField

@implementation CPTokenFieldTest : OJTestCase
{
    CPWindow                _theWindow;
    CPTokenField            _tokenField;
    TestDelegateTokenField  _delegate;
    int                     _numberOfTextChanges;
}

- (void)setUp
{
    // This will init the global var CPApp which are used internally in the AppKit
    [[CPApplication alloc] init];

    _theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 1024.0, 768.0)
                                             styleMask:CPWindowNotSizable];

    _tokenField = [CPTokenField new];
    _delegate = [TestDelegateTokenField new];

    [_tokenField setDelegate:_delegate];

    [[_theWindow contentView] addSubview:_tokenField];
}

- (void)tearDown
{

}

// MARK: -
// MARK: Test creation

- (void)testArchiving
{
    var tokenField = [CPTokenField new];
    [tokenField setCompletionDelay:5.0];
    [tokenField setTokenizingCharacterSet:[CPCharacterSet characterSetWithCharactersInString:@","]];

    var archived = [CPKeyedArchiver archivedDataWithRootObject:tokenField],
        unarchived = [CPKeyedUnarchiver unarchiveObjectWithData:archived];

    [self assert:[unarchived completionDelay] equals:5.0];
    [self assert:[unarchived tokenizingCharacterSet] equals:[CPCharacterSet characterSetWithCharactersInString:@","]];
}

- (void)testCreate
{
    var aWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 1024.0, 768.0) styleMask:CPWindowNotSizable],
        tokenField = [[CPTokenField alloc] initWithFrame:CGRectMake(10, 10, 100, 28)];

    // This shouldn't crash.
    [[aWindow contentView] addSubview:tokenField];
}


/*
    The tokens wrap at the visible width of the token scroll view. Where the theme gives
    a scroll view without a border a content inset, the visible width is the clip
    view's width, so the document view must not be wider.
*/
- (void)testTheDocumentViewHasTheVisibleWidthWhereTheScrollViewHasAContentInset
{
    var theme = BuiltThemeWithValue(@"Aristo3", CPScrollView, @"content-inset-no-border", CGInsetMake(1.0, 1.0, 1.0, 1.0)),
        previousTheme = [CPTheme defaultTheme];

    [self assertNotNull:theme message:@"The built blends hold no Aristo3 theme. Build the themes first."];
    [CPTheme setDefaultTheme:theme];

    try
    {
        /*
            2026-12-03: the token field was added to the window from -setUp, which was made
            before the default theme changed and so has the theme without the inset. The
            test passed only because the scroll view read its inset from the default theme,
            not from its own. The window is now made under the theme with the inset, so the
            token field inherits that theme.
        */
        var window = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 1024.0, 768.0) styleMask:CPWindowNotSizable],
            tokenField = [[CPTokenField alloc] initWithFrame:CGRectMake(10, 10, 100, 28)];

        [[window contentView] addSubview:tokenField];
        [self assertTrue:[tokenField._tokenScrollView theme] === theme message:@"precondition: the token scroll view has the theme with the inset"];
        [tokenField setNeedsLayout];
        [tokenField layoutIfNeeded];

        var scrollView = tokenField._tokenScrollView,
            visibleWidth = CGRectGetWidth([[scrollView contentView] bounds]);

        [self assert:CGRectGetWidth([scrollView bounds]) - 2 equals:visibleWidth message:@"The clip view leaves the content inset free"];
        [self assert:visibleWidth equals:CGRectGetWidth([[scrollView documentView] frame]) message:@"The document view has the visible width"];
    }
    finally
    {
        [CPTheme setDefaultTheme:previousTheme];
    }
}

- (void)testTheBackgroundIsBelowTheTokens
{
    [_tokenField setFrame:CGRectMake(10.0, 10.0, 100.0, 28.0)];
    [_tokenField setValue:[CPColor colorWithCSSDictionary:@{ @"background-color": @"white" }] forThemeAttribute:@"bezel-color"];
    [_tokenField setNeedsLayout];
    [_tokenField layoutIfNeeded];

    var subviews = [_tokenField subviews],
        backgroundIndex = [subviews indexOfObjectIdenticalTo:_tokenField._ephemeralSubviewsForNames["background-view"]];

    [self assertTrue:backgroundIndex !== CPNotFound message:@"precondition: the bezel is based on CSS"];
    [self assertTrue:backgroundIndex < [subviews indexOfObjectIdenticalTo:_tokenField._tokenScrollView]
             message:@"a view above the scroll view would receive the presses in the typed text"];
}

- (void)testTheTokensStayInPlaceWhenEditingBegins
{
    var bounds = CGRectMake(0.0, 0.0, 100.0, 28.0);

    [@"Aristo", @"Aristo2", @"Aristo3"].forEach(function(aThemeName)
    {
        var theme = BuiltThemeNamed(aThemeName);

        [self assertNotNull:theme message:aThemeName];

        [YES, NO].forEach(function(isBezeled)
        {
            var field = [[CPTokenField alloc] initWithFrame:bounds];

            [field setTheme:theme];
            [field setBezeled:isBezeled];
            [field setObjectValue:[@"one"]];

            var contentRect = [field contentRectForBounds:bounds];

            [field setThemeState:CPThemeStateEditing];
            [self assert:CPStringFromRect(contentRect)
                  equals:CPStringFromRect([field contentRectForBounds:bounds])
                 message:aThemeName + (isBezeled ? @", bezeled" : @", not bezeled")];
        });
    });
}

// MARK: -
// MARK: Test objectValue and stringValue

/*!
    This is totally different than cocoa
*/
- (void)testSetObjectValueWithString
{
    [_tokenField setObjectValue:@"Alexandre"];
    [self assert:[_tokenField stringValue] equals:""];
}

- (void)testObjectValueWithArrayOfStrings
{
    [_tokenField setObjectValue:[@"Alexandre", @"Antoine"]];
    [self assert:[_tokenField objectValue] equals:[@"Alexandre", @"Antoine"]];
}

- (void)testStringValueWithArrayOfStrings
{
    [_tokenField setObjectValue:[@"Alexandre", @"Antoine"]];
    [self assert:[_tokenField stringValue] equals:@"Alexandre,Antoine"];
}


// MARK: -
// MARK: Delegate methods

- (void)testDelegateDisplayStringForRepresentedObject
{
    [_tokenField setObjectValue:[@"Alexandre", @"Antoine"]];
    [self assert:[_delegate representedObjects] equals:[@"Alexandre", @"Antoine"]];
}

// MARK: -
// MARK: Appearance

/*
    The shared input element takes the token field's text colour when the field becomes first
    responder, outside layout, where the drawing appearance is the application's. The colour
    resolves in the field's appearance. The field holds a token: an empty field holds the
    placeholder state, which takes the placeholder's colour.
*/
- (void)testTheInputElementTextColorResolvesInTheFieldAppearance
{
    [_tokenField setObjectValue:[@"Alexandre"]];
    [_tokenField setAppearance:[CPAppearance appearanceNamed:CPAppearanceNameDarkAqua]];
    [_tokenField setTextColor:[[CPTokenFieldTestDynamicColor alloc] _initDynamicColor]];

    [self assert:CPAppearanceNameAqua equals:[[CPAppearance currentDrawingAppearance] name]];
    [self assert:[[CPColor whiteColor] cssString] equals:[_tokenField _inputElementTextColorCSSString]];
}

// MARK: -
// MARK: Input element

/*
    Returns the element that token fields type in, made in a document that
    stands in for the browser's.
*/
- (JSObject)inputElement
{
    var theDocument = {
            createElement: function(aTagName)
            {
                return {
                    nodeName: aTagName.toUpperCase(),
                    style: {},
                    value: "",
                    selectionStart: 0,
                    selectionEnd: 0,
                    numberOfSelections: 0,
                    setSelectionRange: function(start, end)
                    {
                        this.selectionStart = start;
                        this.selectionEnd = end;
                        this.numberOfSelections++;
                    }
                };
            }
        };

    return [CPTokenField _createInputElementInDocument:theDocument];
}

/*
    Gives anElement a new text and insertion point and tells it so, as the
    browser does after the user has changed the text.
*/
- (void)changeTextOfInputElement:(JSObject)anElement to:(CPString)aString insertionPoint:(CPInteger)anIndex
{
    anElement.value = aString;
    anElement.selectionStart = anIndex;
    anElement.selectionEnd = anIndex;
    anElement.oninput({ target: anElement });
}

/*
    Safari shows its password button only in an <input>.
*/
- (void)testTokensAreTypedInATextareaOfOneLine
{
    var element = [self inputElement];

    [self assert:@"TEXTAREA" equals:element.nodeName];
    [self assert:@"pre" equals:element.style.whiteSpace message:@"the text does not wrap"];
    [self assert:@"none" equals:element.style.resize message:@"no resize handle"];
    [self assert:@"hidden" equals:element.style.overflow message:@"no scroll bars"];
    [self assertTrue:element.spellcheck === NO message:@"the names in tokens are not marked as misspelled"];
}

- (void)testLineBreaksInPastedTextAreDropped
{
    var element = [self inputElement];

    [self changeTextOfInputElement:element to:@"one\r\ntwo\nthree\r" insertionPoint:15];

    [self assert:@"onetwothree" equals:element.value];
    [self assert:11 equals:element.selectionStart];
    [self assert:11 equals:element.selectionEnd];
}

- (void)testTheInsertionPointStaysBehindThePastedText
{
    var element = [self inputElement];

    [self changeTextOfInputElement:element to:@"aone\ntwo\nb" insertionPoint:9];

    [self assert:@"aonetwob" equals:element.value];
    [self assert:7 equals:element.selectionStart];
    [self assert:7 equals:element.selectionEnd];
}

- (void)testATypedLineBreakIsDropped
{
    var element = [self inputElement];

    [self changeTextOfInputElement:element to:@"\n" insertionPoint:1];

    [self assert:@"" equals:element.value];
    [self assert:0 equals:element.selectionEnd];
}

- (void)testTextWithoutALineBreakIsLeftAlone
{
    var element = [self inputElement];

    [self changeTextOfInputElement:element to:@"one two" insertionPoint:3];

    [self assert:@"one two" equals:element.value];
    [self assert:3 equals:element.selectionEnd];
    [self assert:0 equals:element.numberOfSelections message:@"a composed accent is not disturbed"];
}

/*
    Option-Return puts a line break in a text field whose browser does not do
    so itself. Setting the text sends no input event, so the element cannot
    drop the line break.
*/
- (void)testOptionReturnAddsNoLineBreak
{
    var field = [[_CPTokenFieldTestField alloc] initWithFrame:CGRectMake(10.0, 10.0, 200.0, 28.0)],
        savedDOMAvailable = CPDOMAvailable,
        savedFeature = CPFeatureIsCompatible(CPAltEnterTextAreaFeature);

    [field setEditable:YES];
    field._testInputElement = [self inputElement];
    field._testInputElement.value = @"one";
    [[_theWindow contentView] addSubview:field];

    CPDOMAvailable = YES;
    CPSetPlatformFeature(CPAltEnterTextAreaFeature, NO);

    try
    {
        [field insertNewlineIgnoringFieldEditor:nil];
    }
    finally
    {
        CPDOMAvailable = savedDOMAvailable;
        CPSetPlatformFeature(CPAltEnterTextAreaFeature, savedFeature);
    }

    [self assert:@"one" equals:field._testInputElement.value];
}

- (BOOL)pressReachesInputElement:(CPString)someCharacters
{
    return [self pressReachesInputElement:someCharacters modifierFlags:0];
}

- (BOOL)pressReachesInputElement:(CPString)someCharacters modifierFlags:(unsigned)someFlags
{
    var inputManager = [[_CPInputManagerTestDecisionRecorder alloc] initWithApplication:CPApp adapter:nil];

    [_CPInputManager setSharedInputManager:inputManager];

    [_tokenField setEditable:YES];
    [_tokenField keyDown:[CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:someFlags timestamp:0 windowNumber:0 context:nil characters:someCharacters charactersIgnoringModifiers:someCharacters isARepeat:NO keyCode:0]];

    return [inputManager leavesCurrentEventToBrowser];
}

- (void)testTheBrowserHasALetterAndADeadKeyButNoComma
{
    [self assertTrue:[self pressReachesInputElement:@"a"]];
    [self assertTrue:[self pressReachesInputElement:@""] message:@"a dead key"];
    [self assertFalse:[self pressReachesInputElement:@","]];
}

- (void)testTheBrowserPerformsTheCommandsThatTheFieldDoesNotImplement
{
    [CPKeyBinding _replaceKeyBindingsWithJSObject:_CPKeyboardForOperatingSystem(CPMacOperatingSystem).keyBindings];

    try
    {
        [self assertTrue:[self pressReachesInputElement:CPLeftArrowFunctionKey modifierFlags:CPCommandKeyMask]
                 message:@"moveToLeftEndOfLine:"];
        [self assertTrue:[self pressReachesInputElement:CPDeleteCharacter modifierFlags:CPAlternateKeyMask]
                 message:@"deleteWordBackward:"];
        [self assertFalse:[self pressReachesInputElement:CPEscapeFunctionKey modifierFlags:0]
                  message:@"cancelOperation:"];
    }
    finally
    {
        [CPKeyBinding _replaceKeyBindingsWithJSObject:CPStandardKeyBindings];
    }
}

// MARK: -
// MARK: Cut, copy, and paste

- (void)textDidChange:(CPNotification)aNotification
{
    _numberOfTextChanges++;
}

- (JSObject)performAction:(SEL)anAction editing:(CPString)aString selectedRange:(CPRange)aRange
{
    var field = [[_CPTokenFieldTestField alloc] initWithFrame:CGRectMake(10.0, 10.0, 200.0, 28.0)],
        element = _CPInputElementForTest("TEXTAREA", aString, aRange),
        center = [CPNotificationCenter defaultCenter],
        savedDOMAvailable = CPDOMAvailable;

    [field setEditable:YES];
    field._testInputElement = element;
    [[_theWindow contentView] addSubview:field];
    [_theWindow makeFirstResponder:field];
    [self assert:field same:[_theWindow firstResponder]];

    _numberOfTextChanges = 0;
    [center addObserver:self selector:@selector(textDidChange:) name:CPControlTextDidChangeNotification object:field];

    CPDOMAvailable = YES;

    try
    {
        [field performSelector:anAction withObject:nil];
    }
    finally
    {
        CPDOMAvailable = savedDOMAvailable;
        [center removeObserver:self name:CPControlTextDidChangeNotification object:field];
        [field removeFromSuperview];
    }

    return element;
}

- (void)putOnPasteboard:(CPString)aString
{
    var pasteboard = [CPPasteboard generalPasteboard];

    [pasteboard declareTypes:[CPStringPboardType] owner:nil];
    [pasteboard setString:aString forType:CPStringPboardType];
}

- (CPString)stringOnPasteboard
{
    return [[CPPasteboard generalPasteboard] stringForType:CPStringPboardType];
}

- (void)testCopyPutsTheSelectedTextOnThePasteboard
{
    var element = [self performAction:@selector(copy:) editing:@"abcdef" selectedRange:CPMakeRange(1, 3)];

    [self assert:@"bcd" equals:[self stringOnPasteboard]];
    [self assert:@"abcdef" equals:element.value];
    [self assert:0 equals:_numberOfTextChanges];
}

- (void)testCutDeletesTheSelectedText
{
    var element = [self performAction:@selector(cut:) editing:@"abcdef" selectedRange:CPMakeRange(1, 3)];

    [self assert:@"bcd" equals:[self stringOnPasteboard]];
    [self assert:@"aef" equals:element.value];
    [self assert:1 equals:element.selectionEnd];
    [self assert:1 equals:element.undoableChanges];
    [self assert:1 equals:_numberOfTextChanges];
}

- (void)testCutWithoutASelectionChangesNothing
{
    [self putOnPasteboard:@"earlier"];

    var element = [self performAction:@selector(cut:) editing:@"abcdef" selectedRange:CPMakeRange(2, 0)];

    [self assert:@"earlier" equals:[self stringOnPasteboard]];
    [self assert:@"abcdef" equals:element.value];
}

- (void)testPasteReplacesTheSelectedText
{
    [self putOnPasteboard:@"x\r\ny"];

    var element = [self performAction:@selector(paste:) editing:@"abcdef" selectedRange:CPMakeRange(1, 3)];

    [self assert:@"axyef" equals:element.value];
    [self assert:3 equals:element.selectionStart];
    [self assert:3 equals:element.selectionEnd];
    [self assert:1 equals:element.undoableChanges];
    [self assert:1 equals:_numberOfTextChanges];
}

/*
    A <textarea> starts its text at the top, an <input> centres it. A line as
    high as the element puts the text in the same place.
*/
- (void)testTheLineOfTheInputElementIsAsHighAsTheElement
{
    var field = [[_CPTokenFieldTestField alloc] initWithFrame:CGRectMake(10.0, 10.0, 200.0, 28.0)];

    field._testInputElement = [self inputElement];
    [field _setInputElementFrame:CGRectMake(40.0, 3.0, 120.0, 17.0)];

    var style = field._testInputElement.style;

    [self assert:@"40px" equals:style.left];
    [self assert:@"3px" equals:style.top];
    [self assert:@"120px" equals:style.width];
    [self assert:@"17px" equals:style.height];
    [self assert:@"17px" equals:style.lineHeight];
}

- (void)testTheInputElementFitsInTheViewThatHoldsTheTokens
{
    var field = [self fieldWithTypedText:@"new" atIndex:2],
        font = [CPFont fontWithName:@"CPTokenFieldTest" size:12.0];

    font._lineHeight = 40.0;
    [field setValue:font forThemeAttribute:@"font"];
    [_theWindow makeFirstResponder:field];
    [field setNeedsLayout];
    [field layoutIfNeeded];

    var style = field._testInputElement.style,
        documentView = [field._tokenScrollView documentView];

    [self assert:@"40px" equals:style.height];
    [self assertTrue:parseFloat(style.top) + 40.0 <= CGRectGetHeight([documentView bounds])];
}

// MARK: -
// MARK: Clicks

- (CPTokenField)fieldWithTypedText:(CPString)aString atIndex:(CPInteger)anIndex
{
    var field = [[_CPTokenFieldTestField alloc] initWithFrame:CGRectMake(10.0, 10.0, 200.0, 28.0)];

    [field setEditable:YES];
    [field setObjectValue:[@"one", @"two"]];
    [[_theWindow contentView] addSubview:field];

    field._testInputElement = _CPInputElementForTest("TEXTAREA", aString, CPMakeRange(0, 0));
    field._selectedRange = CPMakeRange(anIndex, 0);
    [field setThemeState:CPThemeStateEditing];

    return field;
}

- (void)clickToken:(CPView)aToken
{
    var location = CGPointMake(20.0, 20.0);

    [aToken mouseDown:[CPEvent mouseEventWithType:CPLeftMouseDown location:location modifierFlags:0 timestamp:0 windowNumber:[_theWindow windowNumber] context:nil eventNumber:0 clickCount:1 pressure:0]];
    [aToken mouseUp:[CPEvent mouseEventWithType:CPLeftMouseUp location:location modifierFlags:0 timestamp:0 windowNumber:[_theWindow windowNumber] context:nil eventNumber:0 clickCount:1 pressure:0]];
}

- (void)testAClickOnATokenTurnsTheTypedTextIntoATokenAtItsOwnPlace
{
    var expectations = [
            { index: 2, tokens: [@"one", @"two", @"new"], selection: @"{1, 1}" },
            { index: 1, tokens: [@"one", @"new", @"two"], selection: @"{2, 1}" }
        ];

    expectations.forEach(function(anExpectation)
    {
        var field = [self fieldWithTypedText:@"new" atIndex:anExpectation.index];

        [self clickToken:[field _tokens][1]];

        [self assert:anExpectation.tokens equals:[field objectValue]];
        [self assert:@"" equals:field._testInputElement.value];
        [self assert:anExpectation.selection equals:CPStringFromRange(field._selectedRange) message:@"the clicked token"];
    });
}

- (void)testTheInsertionPointForAClickStaysInTheTypedText
{
    var field = [self fieldWithTypedText:@"new" atIndex:1];

    [field _placeInsertionPointForClick];
    [self assert:@"{1, 0}" equals:CPStringFromRange(field._selectedRange)];
}

- (void)testTheInsertionPointForAClickIsAfterTheTokensWithoutTypedText
{
    var field = [self fieldWithTypedText:@"" atIndex:1];

    [field _placeInsertionPointForClick];
    [self assert:@"{2, 0}" equals:CPStringFromRange(field._selectedRange)];
}

@end

/*
    A colour that is white in a dark appearance and black in every other.
*/
@implementation CPTokenFieldTestDynamicColor : _CPDynamicColor

- (CPColor)_valueInAppearance:(CPAppearance)anAppearance
{
    return [anAppearance name] === CPAppearanceNameDarkAqua ? [CPColor whiteColor] : [CPColor blackColor];
}

- (_CPDynamicColor)_dynamicCopy
{
    return [[CPTokenFieldTestDynamicColor alloc] _initDynamicColor];
}

@end

@implementation TestDelegateTokenField : CPObject <CPTokenFieldDelegate>
{
    CPArray _representedObjects @accessors(property=representedObjects);
}

- (id)init
{
    if (self = [super init])
    {
        _representedObjects = [];
    }

    return self;
}

- (CPString)tokenField:(CPTokenField)tokenField displayStringForRepresentedObject:(id)representedObject
{
    [_representedObjects addObject:representedObject];
    return representedObject;
}

@end
