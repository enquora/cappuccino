@import <AppKit/AppKit.j>

@class _CPCibCustomObject

@implementation CPFontManagerTest : OJTestCase
{
    CPFont fontA;
    CPFont fontB;
    CPFont convertedFontA;
    CPFont convertedFontB;

    int tag @accessors;
}

- (void)setUp
{
    // This will init the global var CPApp which are used internally in the AppKit
    [[CPApplication alloc] init];

    fontA = [CPFont systemFontOfSize:8.0];
}

- (void)tearDown
{
    /* All tests share the font manager. */
    [[CPFontManager sharedFontManager] setTarget:nil];
    [[CPFontManager sharedFontManager] setSelectedFont:nil isMultiple:NO];
}

/*
    Returns the titles of the enabled items when a Font menu opens. Its items are sent to the font
    manager.
*/
- (CPArray)titlesOfEnabledItemsInFontMenu
{
    var menu = [CPMenu new],
        items = [[menu addItemWithTitle:@"Show Fonts" action:@selector(orderFrontFontPanel:) keyEquivalent:@""],
                 [menu addItemWithTitle:@"Bold" action:@selector(addFontTrait:) keyEquivalent:@""],
                 [menu addItemWithTitle:@"Bigger" action:@selector(modifyFont:) keyEquivalent:@""]],
        titles = [];

    for (var i = 0; i < items.length; i++)
        [items[i] setTarget:[CPFontManager sharedFontManager]];

    [menu update];

    for (var i = 0; i < items.length; i++)
        if ([items[i] isEnabled])
            titles.push([items[i] title]);

    return titles;
}

- (void)testFontItemsFollowTheTextViewThatReceivesTheChange
{
    /* Titled, so that it can become the key window. */
    var theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 400.0) styleMask:CPTitledWindowMask],
        textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 300.0)];

    [[theWindow contentView] addSubview:textView];
    [theWindow makeKeyWindow];
    [self assertTrue:[theWindow makeFirstResponder:textView]];

    [self assert:[@"Show Fonts", @"Bold", @"Bigger"] equals:[self titlesOfEnabledItemsInFontMenu]];

    [textView setEditable:NO];
    [self assert:[@"Show Fonts"] equals:[self titlesOfEnabledItemsInFontMenu]];
}

- (void)testFontItemsAreDisabledWhenNothingReceivesTheChange
{
    [self assert:[@"Show Fonts"] equals:[self titlesOfEnabledItemsInFontMenu]];
}

- (void)testFontItemsAreEnabledForATargetWithoutValidation
{
    [[CPFontManager sharedFontManager] setTarget:self];

    [self assert:[@"Show Fonts", @"Bold", @"Bigger"] equals:[self titlesOfEnabledItemsInFontMenu]];
}

// MARK: - The font of the selected text

/*
    Returns a text view that receives the font manager's changes: it is the first responder of the key
    window. Its text is "plain bold italic". Characters 6 to 9 are bold, and characters 11 to 16 italic.
*/
- (CPTextView)activeTextViewWithThreeFonts
{
    /* Titled, so that it can become the key window. */
    var theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 400.0) styleMask:CPTitledWindowMask],
        textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 300.0)],
        textStorage = [textView textStorage];

    [textView setRichText:YES];
    [textView setString:@"plain bold italic"];
    [textStorage addAttribute:CPFontAttributeName value:[CPFont fontWithName:@"Arial" size:12.0] range:CPMakeRange(0, 17)];
    [textStorage addAttribute:CPFontAttributeName value:[CPFont boldFontWithName:@"Arial" size:12.0] range:CPMakeRange(6, 4)];
    [textStorage addAttribute:CPFontAttributeName value:[CPFont fontWithName:@"Arial" size:12.0 italic:YES] range:CPMakeRange(11, 6)];

    [[theWindow contentView] addSubview:textView];
    [theWindow makeKeyWindow];
    [self assertTrue:[theWindow makeFirstResponder:textView]];

    return textView;
}

/*
    Returns a Font menu with the items Bold, Italic and Bigger, in this order.
*/
- (CPMenu)fontMenu
{
    var menu = [CPMenu new];

    [[menu addItemWithTitle:@"Bold" action:@selector(addFontTrait:) keyEquivalent:@""] setTag:CPBoldFontMask];
    [[menu addItemWithTitle:@"Italic" action:@selector(addFontTrait:) keyEquivalent:@""] setTag:CPItalicFontMask];
    [[menu addItemWithTitle:@"Bigger" action:@selector(modifyFont:) keyEquivalent:@""] setTag:CPSizeUpFontAction];

    for (var i = 0; i < [menu numberOfItems]; i++)
        [[menu itemAtIndex:i] setTarget:[CPFontManager sharedFontManager]];

    return menu;
}

/*
    Returns the titles of the checked items when aMenu opens.
*/
- (CPArray)titlesOfCheckedItemsInMenu:(CPMenu)aMenu
{
    var titles = [];

    [aMenu update];

    for (var i = 0; i < [aMenu numberOfItems]; i++)
        if ([[aMenu itemAtIndex:i] state] === CPOnState)
            titles.push([[aMenu itemAtIndex:i] title]);

    return titles;
}

/*
    Chooses an item as the user does: the menu opens first.
*/
- (void)chooseItemWithTitle:(CPString)aTitle inMenu:(CPMenu)aMenu
{
    [aMenu update];
    [aMenu performActionForItemAtIndex:[aMenu indexOfItemWithTitle:aTitle]];
}

- (void)testBoldAndItalicAreCheckedForTheSelectedText
{
    var textView = [self activeTextViewWithThreeFonts],
        menu = [self fontMenu];

    [textView setSelectedRange:CPMakeRange(0, 5)];
    [self assert:[] equals:[self titlesOfCheckedItemsInMenu:menu] message:@"plain text"];

    [textView setSelectedRange:CPMakeRange(6, 4)];
    [self assert:[@"Bold"] equals:[self titlesOfCheckedItemsInMenu:menu] message:@"bold text"];

    [textView setSelectedRange:CPMakeRange(11, 6)];
    [self assert:[@"Italic"] equals:[self titlesOfCheckedItemsInMenu:menu] message:@"italic text"];

    [textView setSelectedRange:CPMakeRange(8, 0)];
    [self assert:[@"Bold"] equals:[self titlesOfCheckedItemsInMenu:menu] message:@"an insertion point in bold text"];
}

- (void)testTheFirstSelectedCharacterDecidesInTextWithSeveralFonts
{
    var fontManager = [CPFontManager sharedFontManager],
        textView = [self activeTextViewWithThreeFonts],
        menu = [self fontMenu];

    [textView setSelectedRange:CPMakeRange(6, 4)];
    [self assertFalse:[fontManager isMultiple] message:@"one font"];

    [textView setSelectedRange:CPMakeRange(6, 11)];
    [self assertTrue:[fontManager isMultiple] message:@"three fonts"];
    [self assert:[@"Bold"] equals:[self titlesOfCheckedItemsInMenu:menu]];
}

- (void)testChoosingACheckedTraitRemovesIt
{
    var textView = [self activeTextViewWithThreeFonts],
        menu = [self fontMenu];

    [textView setSelectedRange:CPMakeRange(0, 5)];

    [self chooseItemWithTitle:@"Bold" inMenu:menu];
    [self assertTrue:[[[textView textStorage] attribute:CPFontAttributeName atIndex:0 effectiveRange:nil] isBold]];
    [self assert:[@"Bold"] equals:[self titlesOfCheckedItemsInMenu:menu]];

    [self chooseItemWithTitle:@"Italic" inMenu:menu];
    [self assertTrue:[[[textView textStorage] attribute:CPFontAttributeName atIndex:0 effectiveRange:nil] isItalic]];
    [self assert:[@"Bold", @"Italic"] equals:[self titlesOfCheckedItemsInMenu:menu]];

    [self chooseItemWithTitle:@"Bold" inMenu:menu];
    [self assertFalse:[[[textView textStorage] attribute:CPFontAttributeName atIndex:0 effectiveRange:nil] isBold]];
    [self assert:[@"Italic"] equals:[self titlesOfCheckedItemsInMenu:menu]];

    [self chooseItemWithTitle:@"Italic" inMenu:menu];
    [self assertFalse:[[[textView textStorage] attribute:CPFontAttributeName atIndex:0 effectiveRange:nil] isItalic]];
    [self assert:[] equals:[self titlesOfCheckedItemsInMenu:menu]];
}

- (void)testBoldIsCheckedForTheTextTypedNext
{
    var textView = [self activeTextViewWithThreeFonts],
        menu = [self fontMenu];

    [textView setSelectedRange:CPMakeRange(3, 0)];
    [self assert:[] equals:[self titlesOfCheckedItemsInMenu:menu]];

    [self chooseItemWithTitle:@"Bold" inMenu:menu];
    [self assertTrue:[[[textView typingAttributes] objectForKey:CPFontAttributeName] isBold]];
    [self assert:[@"Bold"] equals:[self titlesOfCheckedItemsInMenu:menu]];

    [self chooseItemWithTitle:@"Bold" inMenu:menu];
    [self assertFalse:[[[textView typingAttributes] objectForKey:CPFontAttributeName] isBold]];
    [self assert:[] equals:[self titlesOfCheckedItemsInMenu:menu]];
}

- (void)testUndoAndRedoOfBoldChangeTheCheckmark
{
    var textView = [self activeTextViewWithThreeFonts],
        undoManager = [[textView window] undoManager],
        menu = [self fontMenu];

    [textView setSelectedRange:CPMakeRange(0, 5)];
    [undoManager removeAllActions];
    [self chooseItemWithTitle:@"Bold" inMenu:menu];

    [undoManager undo];
    [self assert:[] equals:[self titlesOfCheckedItemsInMenu:menu] message:@"after Undo"];

    [undoManager redo];
    [self assert:[@"Bold"] equals:[self titlesOfCheckedItemsInMenu:menu] message:@"after Redo"];
}

/*
    Plain text has one font. A change of the font changes all of the text, also without a selection.
*/
- (void)testUndoAndRedoOfBoldChangeTheCheckmarkInPlainText
{
    var textView = [self activeTextViewWithThreeFonts],
        undoManager = [[textView window] undoManager],
        menu = [self fontMenu];

    [textView setRichText:NO];
    [textView setFont:[CPFont fontWithName:@"Arial" size:12.0]];
    [textView setSelectedRange:CPMakeRange(3, 0)];
    [undoManager removeAllActions];

    [self chooseItemWithTitle:@"Bold" inMenu:menu];
    [self assert:[@"Bold"] equals:[self titlesOfCheckedItemsInMenu:menu]];

    [undoManager undo];
    [self assert:[] equals:[self titlesOfCheckedItemsInMenu:menu] message:@"after Undo"];

    [undoManager redo];
    [self assert:[@"Bold"] equals:[self titlesOfCheckedItemsInMenu:menu] message:@"after Redo"];
}

- (void)testPasteStyleChangesTheCheckmark
{
    var textView = [self activeTextViewWithThreeFonts],
        menu = [self fontMenu];

    [textView setSelectedRange:CPMakeRange(6, 4)];
    [textView copyFont:nil];
    [textView setSelectedRange:CPMakeRange(0, 5)];
    [textView pasteFont:nil];

    [self assert:[@"Bold"] equals:[self titlesOfCheckedItemsInMenu:menu]];
}

/*
    The text view does not report its font while it changes it. The font manager records the change once.
*/
- (void)testTheFontManagerRecordsAChangeOnce
{
    var fontManager = [CPFontManager sharedFontManager],
        textView = [self activeTextViewWithThreeFonts],
        menu = [self fontMenu];

    [textView setSelectedRange:CPMakeRange(0, 5)];
    [self assert:12.0 equals:[[fontManager selectedFont] size]];

    [self chooseItemWithTitle:@"Bigger" inMenu:menu];
    [self assert:13.0 equals:[[[textView textStorage] attribute:CPFontAttributeName atIndex:0 effectiveRange:nil] size]];
    [self assert:13.0 equals:[[fontManager selectedFont] size]];
}

- (void)testAChangeThatNothingReceivesIsNotRecorded
{
    var fontManager = [CPFontManager sharedFontManager];

    [fontManager setSelectedFont:fontA isMultiple:NO];
    [fontManager addFontTrait:CPBoldFontMask];

    [self assertFalse:[[fontManager selectedFont] isBold]];
}

- (void)testOnlyTheActiveTextViewReportsItsFont
{
    var textView = [self activeTextViewWithThreeFonts],
        otherTextView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 300.0)],
        menu = [self fontMenu];

    [[[textView window] contentView] addSubview:otherTextView];
    [otherTextView setRichText:YES];
    [otherTextView setString:@"plain"];

    [textView setSelectedRange:CPMakeRange(6, 4)];
    [otherTextView setSelectedRange:CPMakeRange(0, 5)];
    [self assert:[@"Bold"] equals:[self titlesOfCheckedItemsInMenu:menu] message:@"after a selection in the other text view"];

    [self assertTrue:[[textView window] makeFirstResponder:otherTextView]];
    [self assert:[] equals:[self titlesOfCheckedItemsInMenu:menu] message:@"when the other text view is active"];
}

- (void)testATextViewWithoutTheFontPanelDoesNotReportItsFont
{
    var textView = [self activeTextViewWithThreeFonts];

    [textView setSelectedRange:CPMakeRange(0, 5)];
    [textView setUsesFontPanel:NO];
    [textView setSelectedRange:CPMakeRange(6, 4)];

    [self assertFalse:[[[CPFontManager sharedFontManager] selectedFont] isBold]];
}

/*
    A nib holds the font manager as an object with the name of its class. The items of the Font menu are
    connected to it.
*/
- (void)testTheFontManagerOfANibIsTheSharedOne
{
    var object = [_CPCibCustomObject new];

    [object setCustomClassName:@"CPFontManager"];

    [self assertTrue:[object _cibInstantiate] === [CPFontManager sharedFontManager]];
}

- (void)testAvailableFonts
{
    var fonts = [[CPFontManager sharedFontManager] availableFonts];

    [self assertTrue:[fonts isKindOfClass:[CPArray class]] message:@"font list returned by availableFonts"];
}

- (void)testSetSelectedFont_isMultiple_
{
    var fontManager = [CPFontManager sharedFontManager];

    [fontManager setSelectedFont:fontA isMultiple:NO];
    [self assert:[fontManager selectedFont] equals:fontA];
    [self assertFalse:[fontManager isMultiple]];

    [fontManager setSelectedFont:fontA isMultiple:YES];
    [self assert:[fontManager selectedFont] equals:fontA];
    [self assertTrue:[fontManager isMultiple]];
}

- (void)testWeightOfFont_
{
    var fontManager = [CPFontManager sharedFontManager];

    [self assert:[fontManager weightOfFont:fontA] equals:5 message:@"standard font weight"];

    fontB = [CPFont boldFontWithName:@"Helvetica" size:12.0 italic:YES];
    [self assert:[fontManager weightOfFont:fontB] equals:9 message:@"bold font weight"];

}

- (void)testTraitsOfFont_
{
    var fontManager = [CPFontManager sharedFontManager];
    fontB = [CPFont boldFontWithName:@"Helvetica" size:12.0 italic:YES];

    [self assert:[fontManager traitsOfFont:fontA] equals:0 message:@"fontA traits"];
    [self assert:[fontManager traitsOfFont:fontB] equals:CPBoldFontMask | CPItalicFontMask message:@"fontB traits"];
}

- (void)testAddFontTrait_
{
    var fontManager = [CPFontManager sharedFontManager];

    [fontManager setSelectedFont:fontA isMultiple:NO];
    [fontManager setTarget:self];

    fontB = [CPFont boldFontWithName:@"Helvetica" size:12.0 italic:YES];
    // Do nothing conversion.
    [fontManager addFontTrait:self];

    [self assert:fontA equals:convertedFontA message:@"fontA changed"];
    [self assert:fontB equals:convertedFontB message:@"fontB changed"];

    // Add bold
    tag = CPBoldFontMask;
    [fontManager addFontTrait:self];

    [self assertTrue:[convertedFontA isBold] message:@"add bold to fontA"];
    [self assertFalse:[convertedFontA isItalic] message:@"maintain no italics fontA"];
    [self assert:8.0 equals:[convertedFontA size]];

    [self assertTrue:[convertedFontB isBold]];
    [self assertTrue:[convertedFontB isItalic]];
    [self assert:12.0 equals:[convertedFontB size]];

    // Remove bold, add italic
    tag = CPUnboldFontMask || CPItalicFontMask;
    [fontManager addFontTrait:self];

    [self assertFalse:[convertedFontA isBold] message:@"maintain no bold fontA with CPUnboldFontMask || CPItalicFontMask"];
    [self assertFalse:[convertedFontA isItalic] message:@"add italics fontA with CPUnboldFontMask || CPItalicFontMask"];
    [self assert:8.0 equals:[convertedFontA size] message:@"maintain size fontA with CPUnboldFontMask || CPItalicFontMask"];

    [self assertFalse:[convertedFontB isBold] message:@"remove bold fontB with CPUnboldFontMask || CPItalicFontMask"];
    [self assertTrue:[convertedFontB isItalic] message:@"maintain italics fontB with CPUnboldFontMask || CPItalicFontMask"];
    [self assert:12.0 equals:[convertedFontB size] message:@"maintain size fontB with CPUnboldFontMask || CPItalicFontMask"];

    // Remove italic
    tag = CPUnitalicFontMask;
    [fontManager addFontTrait:self];

    [self assertFalse:[convertedFontA isBold] message:@"maintain no bold fontA with CPUnitalicFontMask"];
    [self assertFalse:[convertedFontA isItalic] message:@"maintain no italics fontA with CPUnitalicFontMask"];
    [self assert:8.0 equals:[convertedFontA size] message:@"maintain size fontA with CPUnitalicFontMask"];

    [self assertTrue:[convertedFontB isBold] message:@"maintain bold fontB with CPUnitalicFontMask"];
    [self assertFalse:[convertedFontB isItalic] message:@"remove italics from fontB with CPUnitalicFontMask"];
    [self assert:12.0 equals:[convertedFontB size] message:@"maintain size fontB with CPUnitalicFontMask"];
}

- (void)testConvertFont_toFace_
{
    fontB = [CPFont boldFontWithName:@"Helvetica" size:12.0 italic:YES];

    convertedFontB = [[CPFontManager sharedFontManager] convertFont:fontB toFace:@"Arial"];

    [self assertTrue:[convertedFontB isBold] message:@"maintain bold fontB"];
    [self assertTrue:[convertedFontB isItalic] message:@"maintain italic fontB"];
    [self assert:12.0 equals:[convertedFontB size] message:@"maintain size fontB"];
    [self assert:@"Arial" equals:[convertedFontB familyName] message:@"change face fontB"];
}

- (@action)changeFont:(id)sender
{
    convertedFontA = [sender convertFont:fontA];
    convertedFontB = [sender convertFont:fontB];
}

@end
