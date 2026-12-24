@import <AppKit/AppKit.j>

@import "BuiltThemes.j"

@class TestDelegateTokenField
@class _CPTokenFieldTestField

@implementation CPTokenFieldTest : OJTestCase
{
    CPWindow                _theWindow;
    CPTokenField            _tokenField;
    TestDelegateTokenField  _delegate;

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

/*
    Presses a key in the token field, and returns YES if the press goes on to the input element.
*/
- (BOOL)pressReachesInputElement:(CPString)someCharacters
{
    var platformWindow = [_theWindow platformWindow];

    [_tokenField setEditable:YES];
    [platformWindow _propagateCurrentDOMEvent:NO];
    [_tokenField keyDown:[CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:0 timestamp:0 windowNumber:0 context:nil characters:someCharacters charactersIgnoringModifiers:someCharacters isARepeat:NO keyCode:0]];

    return [platformWindow _willPropagateCurrentDOMEvent];
}

/*
    A dead key has no characters. The browser composes the letter in the input element, so it has
    to have the key. The comma makes a token instead.
*/
- (void)testTheBrowserHasALetterAndADeadKeyButNoComma
{
    [self assertTrue:[self pressReachesInputElement:@"a"]];
    [self assertTrue:[self pressReachesInputElement:@""] message:@"a dead key"];
    [self assertFalse:[self pressReachesInputElement:@","]];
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

@end

/*
    A token field whose input element the test provides.
*/
@implementation _CPTokenFieldTestField : CPTokenField
{
    JSObject    _testInputElement;
}

- (DOMElement)_inputElement
{
    return _testInputElement;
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
