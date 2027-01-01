@import <AppKit/CPApplication.j>
@import <AppKit/CPClipView.j>
@import <AppKit/CPKeyBinding.j>
@import <AppKit/CPScrollView.j>
@import <AppKit/CPTextView.j>
@import <OJMoq/OJMoq.j>

@global CPApp

@implementation CPTextViewTest : OJTestCase
{
    CPWindow    theWindow;
    CPTextView  textView;

    CPString    stringValue;

    OJMoqSpy    delegateSpy;

    JSObject    measuringMethod;
}

- (void)setUp
{
    // This will init the global var CPApp which are used internally in the AppKit
    [[CPApplication alloc] init];

    // setup a reasonable table
    theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 1024.0, 768.0) styleMask:CPWindowNotSizable];

    textView = [[CPTextView alloc] initWithFrame:CGRectMake(0,0,300,300)];

    stringValue = @"My string  is here";

    [textView setString:stringValue];
    [textView setDelegate:self];

    [[theWindow contentView] addSubview:textView];

    delegateSpy = spy(self);

    /* Control key bindings exist only on macOS. */
    [CPKeyBinding _replaceKeyBindingsWithJSObject:_CPKeyboardForOperatingSystem(CPMacOperatingSystem).keyBindings];
}

- (void)tearDown
{
    [CPKeyBinding _replaceKeyBindingsWithJSObject:CPStandardKeyBindings];
    [delegateSpy reset];
    [[CPPasteboard generalPasteboard] declareTypes:[] owner:nil];

    if (measuringMethod)
        class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), measuringMethod);
}

- (void)testMakeCPTextViewInstance
{
    [self assertNotNull:textView];
}

- (void)testTextViewSetStringMethod
{
    [self assert:stringValue equals:[textView stringValue]];
}

- (void)testTextViewSelectionRange
{
    var range;

    [delegateSpy selector:@selector(textView:willChangeSelectionFromCharacterRange:toCharacterRange:) times:1 arguments:[textView, CPMakeRange(0,0), CPMakeRange(0, 18)]];
    [delegateSpy selector:@selector(textViewDidChangeSelection:) times:1];
    [delegateSpy selector:@selector(textView:shouldChangeTypingAttributes:toAttributes:) times:1];
    [delegateSpy selector:@selector(textViewDidChangeTypingAttributes:) times:1];
    [delegateSpy selector:@selector(textDidChange:) times:0];
    [delegateSpy selector:@selector(textShouldBeginEditing:) times:0];
    [delegateSpy selector:@selector(textDidBeginEditing:) times:0];
    [delegateSpy selector:@selector(textShouldEndEditing:) times:0];
    [delegateSpy selector:@selector(textDidEndEditing:) times:0];
    [textView selectAll:self];
    range = [[textView selectedRanges] firstObject];
    [self assert:0 equals:range.location];
    [self assert:18 equals:range.length];
    [delegateSpy verifyThatAllExpectationsHaveBeenMet];

    [delegateSpy reset];
    [delegateSpy selector:@selector(textView:willChangeSelectionFromCharacterRange:toCharacterRange:) times:1 arguments:[textView, CPMakeRange(0, 18), CPMakeRange(3, 6)]];
    [delegateSpy selector:@selector(textViewDidChangeSelection:) times:1];
    [delegateSpy selector:@selector(textView:shouldChangeTypingAttributes:toAttributes:) times:1];
    [delegateSpy selector:@selector(textViewDidChangeTypingAttributes:) times:1];
    [delegateSpy selector:@selector(textDidChange:) times:0];
    [delegateSpy selector:@selector(textShouldBeginEditing:) times:0];
    [delegateSpy selector:@selector(textDidBeginEditing:) times:0];
    [delegateSpy selector:@selector(textShouldEndEditing:) times:0];
    [delegateSpy selector:@selector(textDidEndEditing:) times:0];
    [textView setSelectedRange:CPMakeRange(3, 6)];
    range = [[textView selectedRanges] firstObject];
    [self assert:3 equals:range.location];
    [self assert:6 equals:range.length];
    [delegateSpy verifyThatAllExpectationsHaveBeenMet];

    // When selecting the same range again textView:shouldChangeTypingAttributes:toAttributes: or textViewDidChangeTypingAttributes: should not be triggered
    [delegateSpy reset];
    [delegateSpy selector:@selector(textView:willChangeSelectionFromCharacterRange:toCharacterRange:) times:1 arguments:[textView, CPMakeRange(3, 6), CPMakeRange(3, 6)]];
    [delegateSpy selector:@selector(textViewDidChangeSelection:) times:1];
    [delegateSpy selector:@selector(textView:shouldChangeTypingAttributes:toAttributes:) times:0];
    [delegateSpy selector:@selector(textViewDidChangeTypingAttributes:) times:0];
    [delegateSpy selector:@selector(textDidChange:) times:0];
    [delegateSpy selector:@selector(textShouldBeginEditing:) times:0];
    [delegateSpy selector:@selector(textDidBeginEditing:) times:0];
    [delegateSpy selector:@selector(textShouldEndEditing:) times:0];
    [delegateSpy selector:@selector(textDidEndEditing:) times:0];
    [textView setSelectedRange:CPMakeRange(3, 6)];
    range = [[textView selectedRanges] firstObject];
    [self assert:3 equals:range.location];
    [self assert:6 equals:range.length];
    [delegateSpy verifyThatAllExpectationsHaveBeenMet];
}

- (void)testTextDidChange
{
    [delegateSpy selector:@selector(textDidChange:) times:1];
    [delegateSpy selector:@selector(textShouldBeginEditing:) times:0];
    [delegateSpy selector:@selector(textDidBeginEditing:) times:0];
    [delegateSpy selector:@selector(textShouldEndEditing:) times:0];
    [delegateSpy selector:@selector(textDidEndEditing:) times:0];
    [textView setString:@"New text"];
    [delegateSpy verifyThatAllExpectationsHaveBeenMet];
}

- (void)testTextBeginEditing
{
    [delegateSpy selector:@selector(textDidChange:) times:1];
    [delegateSpy selector:@selector(textShouldBeginEditing:) times:1];
    [delegateSpy selector:@selector(textDidBeginEditing:) times:1];
    [delegateSpy selector:@selector(textShouldEndEditing:) times:0];
    [delegateSpy selector:@selector(textDidEndEditing:) times:0];
    [self assertTrue:[theWindow makeFirstResponder:textView]];
    [textView insertText:@"New text"];
    [delegateSpy verifyThatAllExpectationsHaveBeenMet];
}

- (void)testTextEndEditing
{
    [self assertTrue:[theWindow makeFirstResponder:textView]];
    [textView insertText:@"New text"];
    [delegateSpy selector:@selector(textDidChange:) times:0];
    [delegateSpy selector:@selector(textShouldBeginEditing:) times:0];
    [delegateSpy selector:@selector(textDidBeginEditing:) times:0];
    [delegateSpy selector:@selector(textShouldEndEditing:) times:1];
    [delegateSpy selector:@selector(textDidEndEditing:) times:1];
    [self assertFalse:[theWindow makeFirstResponder:nil]];
    [delegateSpy verifyThatAllExpectationsHaveBeenMet];
}

- (void)testTextViewRespondsToUndoOnlyWhenUndoIsAllowed
{
    [textView setAllowsUndo:YES];

    [self assertTrue:[textView respondsToSelector:@selector(undo:)]];
    [self assertTrue:[textView respondsToSelector:@selector(redo:)]];

    [textView setAllowsUndo:NO];

    [self assertFalse:[textView respondsToSelector:@selector(undo:)] message:@"undo: should continue to the window"];
    [self assertFalse:[textView respondsToSelector:@selector(redo:)] message:@"redo: should continue to the window"];
}

- (void)testTextViewRegistersUndoOnlyWhenUndoIsAllowed
{
    var undoManager = [theWindow undoManager];

    [self assertTrue:[theWindow makeFirstResponder:textView]];

    [textView setAllowsUndo:NO];
    [undoManager removeAllActions];
    [textView insertText:@"Not recorded"];

    [self assertFalse:[undoManager canUndo] message:@"a text view that does not allow undo should register nothing"];

    [textView setAllowsUndo:YES];
    [textView insertText:@"Recorded"];

    [self assertTrue:[undoManager canUndo] message:@"a text view that allows undo should register its change"];
}

- (void)testSuperscriptSubscriptAndUnscript
{
    [textView setRichText:YES];
    [self assertTrue:[theWindow makeFirstResponder:textView]];
    [textView setSelectedRange:CPMakeRange(0, 2)];

    [textView superscript:nil];
    [self assert:1 equals:[[textView textStorage] attribute:CPSuperscriptAttributeName atIndex:0 effectiveRange:nil]];

    [textView superscript:nil];
    [self assert:2 equals:[[textView textStorage] attribute:CPSuperscriptAttributeName atIndex:1 effectiveRange:nil]];

    [textView subscript:nil];
    [textView subscript:nil];
    [self assertTrue:([[textView textStorage] attribute:CPSuperscriptAttributeName atIndex:0 effectiveRange:nil] == nil) message:@"a level of zero removes the attribute"];

    [textView subscript:nil];
    [textView raiseBaseline:nil];
    [self assert:-1 equals:[[textView textStorage] attribute:CPSuperscriptAttributeName atIndex:0 effectiveRange:nil]];
    [self assert:1 equals:[[textView textStorage] attribute:CPBaselineOffsetAttributeName atIndex:0 effectiveRange:nil]];

    [textView unscript:nil];
    [self assertTrue:([[textView textStorage] attribute:CPSuperscriptAttributeName atIndex:0 effectiveRange:nil] == nil)];
    [self assertTrue:([[textView textStorage] attribute:CPBaselineOffsetAttributeName atIndex:0 effectiveRange:nil] == nil)];

    [self assertTrue:([[textView textStorage] attribute:CPSuperscriptAttributeName atIndex:5 effectiveRange:nil] == nil) message:@"text outside the selection is unchanged"];
}

- (void)testSuperscriptWithoutSelectionChangesTypingAttributes
{
    [textView setRichText:YES];
    [self assertTrue:[theWindow makeFirstResponder:textView]];
    [textView setSelectedRange:CPMakeRange(3, 0)];

    [textView superscript:nil];
    [self assert:1 equals:[[textView typingAttributes] objectForKey:CPSuperscriptAttributeName]];

    [textView unscript:nil];
    [self assertTrue:([[textView typingAttributes] objectForKey:CPSuperscriptAttributeName] == nil)];
}

- (void)testTypingAttributesComeFromTheCharacterBeforeTheInsertionPoint
{
    var font = [CPFont boldSystemFontOfSize:20.0],
        length = [stringValue length];

    [textView setRichText:YES];
    [self assertTrue:[theWindow makeFirstResponder:textView]];
    [[textView textStorage] addAttribute:CPFontAttributeName value:font range:CPMakeRange(length - 4, 4)];

    [textView setSelectedRange:CPMakeRange(length, 0)];
    [self assert:[font cssString] equals:[[[textView typingAttributes] objectForKey:CPFontAttributeName] cssString] message:@"at the end of the text"];

    [textView setSelectedRange:CPMakeRange(length - 4, 0)];
    [self assertFalse:[font cssString] === [[[textView typingAttributes] objectForKey:CPFontAttributeName] cssString] message:@"before the styled text"];

    [textView setSelectedRange:CPMakeRange(length - 4, 2)];
    [self assert:[font cssString] equals:[[[textView typingAttributes] objectForKey:CPFontAttributeName] cssString] message:@"for a selection"];
}

/*
    Selects each location in turn, and returns the font sizes of text that would be typed there.
*/
- (CPArray)typingFontSizesAtLocations:(CPArray)someLocations
{
    var sizes = [];

    for (var i = 0; i < someLocations.length; i++)
    {
        [textView setSelectedRange:CPMakeRange(someLocations[i], 0)];
        sizes.push([[[textView typingAttributes] objectForKey:CPFontAttributeName] size]);
    }

    return sizes;
}

/*
    The first paragraph is larger than the second. An empty last paragraph has no text of its own, so it takes the
    attributes of the line end before it.
*/
- (void)testTypingAttributesAtTheStartOfAParagraphAreItsOwn
{
    var lineEnds = [@"\n", @"\r", @"\u2029"],
        large = @{CPFontAttributeName: [CPFont systemFontOfSize:20.0]};

    [textView setRichText:YES];

    for (var i = 0; i < lineEnds.length; i++)
    {
        var text = [[CPAttributedString alloc] initWithString:@"one" + lineEnds[i] + @"two" attributes:large],
            message = @"character " + lineEnds[i].charCodeAt(0);

        [text addAttribute:CPFontAttributeName value:[CPFont systemFontOfSize:10.0] range:CPMakeRange(4, 3)];
        [textView setString:text];
        [self assert:[20.0, 10.0, 10.0, 20.0] equals:[self typingFontSizesAtLocations:[3, 4, 7, 0]] message:message];

        [textView setString:[[CPAttributedString alloc] initWithString:@"one" + lineEnds[i] attributes:large]];
        [self assert:[20.0] equals:[self typingFontSizesAtLocations:[4]] message:message + @", empty last paragraph"];
    }
}

- (void)testRepeatedFontChangeWithoutSelectionAccumulates
{
    var biggerSender = [[_CPTextViewTestBiggerFontSender alloc] init],
        startSize = [[textView font] size];

    [textView setRichText:YES];
    [textView setString:@""];
    [self assertTrue:[theWindow makeFirstResponder:textView]];
    [textView setSelectedRange:CPMakeRange(0, 0)];

    [textView changeFont:biggerSender];
    [textView changeFont:biggerSender];
    [textView changeFont:biggerSender];

    [self assert:startSize + 3.0 equals:[[[textView typingAttributes] objectForKey:CPFontAttributeName] size]];
}

- (void)testCopyAndPasteStyle
{
    var font = [CPFont boldSystemFontOfSize:20.0],
        color = [CPColor redColor],
        paragraphStyle = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [paragraphStyle setAlignment:CPCenterTextAlignment];

    [textView setRichText:YES];
    [self assertTrue:[theWindow makeFirstResponder:textView]];
    [[textView textStorage] addAttributes:@{CPFontAttributeName: font, CPForegroundColorAttributeName: color} range:CPMakeRange(0, 2)];
    [[textView textStorage] addAttribute:CPParagraphStyleAttributeName value:paragraphStyle range:CPMakeRange(0, [[textView textStorage] length])];

    [textView setSelectedRange:CPMakeRange(0, 2)];
    [textView copyFont:nil];

    [textView setSelectedRange:CPMakeRange(3, 6)];
    [textView pasteFont:nil];

    var storage = [textView textStorage];

    [self assert:[font cssString] equals:[[storage attribute:CPFontAttributeName atIndex:5 effectiveRange:nil] cssString]];
    [self assert:[color cssString] equals:[[storage attribute:CPForegroundColorAttributeName atIndex:5 effectiveRange:nil] cssString]];
    [self assert:CPCenterTextAlignment equals:[[storage attribute:CPParagraphStyleAttributeName atIndex:5 effectiveRange:nil] alignment] message:@"Paste Style keeps the paragraph style"];
    [self assertTrue:([storage attribute:CPForegroundColorAttributeName atIndex:9 effectiveRange:nil] == nil) message:@"Paste Style changes only the selection"];
}

- (void)testPasteStyleWithoutSelectionChangesTypingAttributes
{
    var font = [CPFont boldSystemFontOfSize:20.0];

    [textView setRichText:YES];
    [self assertTrue:[theWindow makeFirstResponder:textView]];
    [[textView textStorage] addAttribute:CPFontAttributeName value:font range:CPMakeRange(0, 2)];

    [textView setSelectedRange:CPMakeRange(0, 2)];
    [textView copyFont:nil];

    [textView setSelectedRange:CPMakeRange(5, 0)];
    [textView pasteFont:nil];

    [self assert:[font cssString] equals:[[[textView typingAttributes] objectForKey:CPFontAttributeName] cssString]];
}

- (void)testStyleActionsAreEnabledOnlyInRichText
{
    var copyItem = [[CPMenuItem alloc] initWithTitle:@"Copy Style" action:@selector(copyFont:) keyEquivalent:@""],
        pasteItem = [[CPMenuItem alloc] initWithTitle:@"Paste Style" action:@selector(pasteFont:) keyEquivalent:@""];

    [textView setRichText:NO];
    [self assertFalse:[textView validateUserInterfaceItem:copyItem]];
    [self assertFalse:[textView validateUserInterfaceItem:pasteItem]];

    [textView setRichText:YES];
    [textView copyFont:nil];
    [self assertTrue:[textView validateUserInterfaceItem:copyItem]];
    [self assertTrue:[textView validateUserInterfaceItem:pasteItem]];

    [textView setEditable:NO];
    [self assertFalse:[textView validateUserInterfaceItem:pasteItem]];
}

- (void)testBaselineActionsAreEnabledOnlyInEditableRichText
{
    var item = [[CPMenuItem alloc] initWithTitle:@"Superscript" action:@selector(superscript:) keyEquivalent:@""];

    [textView setRichText:NO];
    [self assertFalse:[textView validateUserInterfaceItem:item]];

    [textView setRichText:YES];
    [self assertTrue:[textView validateUserInterfaceItem:item]];

    [textView setEditable:NO];
    [self assertFalse:[textView validateUserInterfaceItem:item]];
}

/*
    Asserts whether the text view enables an item with each of someActions.
*/
- (void)assertActions:(CPArray)someActions areEnabled:(BOOL)shouldBeEnabled
{
    for (var i = 0; i < someActions.length; i++)
    {
        var item = [[CPMenuItem alloc] initWithTitle:@"" action:someActions[i] keyEquivalent:@""];

        [self assert:shouldBeEnabled equals:[textView validateUserInterfaceItem:item] message:CPStringFromSelector(someActions[i])];
    }
}

- (void)testCutAndDeleteNeedEditableTextAndASelection
{
    var actions = [@selector(cut:), @selector(delete:)];

    [textView setSelectedRange:CPMakeRange(3, 0)];
    [self assertActions:actions areEnabled:NO];

    [textView setSelectedRange:CPMakeRange(3, 6)];
    [self assertActions:actions areEnabled:YES];

    [textView setEditable:NO];
    [self assertActions:actions areEnabled:NO];
}

- (void)testCopyNeedsASelection
{
    [textView setSelectedRange:CPMakeRange(3, 0)];
    [self assertActions:[@selector(copy:)] areEnabled:NO];

    [textView setSelectedRange:CPMakeRange(3, 6)];
    [self assertActions:[@selector(copy:)] areEnabled:YES];

    [textView setEditable:NO];
    [self assertActions:[@selector(copy:)] areEnabled:YES];
}

- (void)testPasteFontAlignmentAndUnderlineNeedEditableText
{
    var actions = [@selector(paste:), @selector(pasteAsPlainText:), @selector(changeFont:), @selector(alignLeft:),
                   @selector(alignCenter:), @selector(alignRight:), @selector(alignJustified:), @selector(underline:)];

    [textView setSelectedRange:CPMakeRange(3, 0)];
    [self assertActions:actions areEnabled:YES];

    [textView setEditable:NO];
    [self assertActions:actions areEnabled:NO];

    [textView setSelectedRange:CPMakeRange(3, 6)];
    [self assertActions:actions areEnabled:NO];
}

/*
    Paste Ruler and Paste Style also need something to paste.
*/
- (void)testWhichActionsNeedRichText
{
    var changeStyles = [@selector(superscript:), @selector(subscript:), @selector(unscript:), @selector(raiseBaseline:),
                        @selector(lowerBaseline:), @selector(bold:), @selector(italic:), @selector(changeTextList:),
                        @selector(insertImage:), @selector(pasteRuler:), @selector(pasteFont:)],
        copyStyles = [@selector(copyRuler:), @selector(copyFont:)],
        settings = [YES, NO];

    [textView setRichText:YES];
    [textView copyRuler:nil];
    [textView copyFont:nil];

    for (var i = 0; i < settings.length; i++)
    {
        for (var j = 0; j < settings.length; j++)
        {
            [textView setRichText:settings[i]];
            [textView setEditable:settings[j]];

            [self assertActions:changeStyles areEnabled:settings[i] && settings[j]];
            [self assertActions:copyStyles areEnabled:settings[i]];
            [self assertActions:[@selector(selectAll:)] areEnabled:YES];
        }
    }
}

/*
    Returns the state of an item with the action when its menu opens.
*/
- (int)stateOfItemWithAction:(SEL)anAction
{
    var item = [[CPMenuItem alloc] initWithTitle:@"" action:anAction keyEquivalent:@""];

    [textView validateUserInterfaceItem:item];

    return [item state];
}

- (int)stateOfUnderlineItem
{
    return [self stateOfItemWithAction:@selector(underline:)];
}

/*
    The first word is bold, the second one is italic, and the third one is neither.
*/
- (void)testBoldAndItalicAreCheckedForTheStartOfTheSelection
{
    var selections = [CPMakeRange(0, 7), CPMakeRange(4, 9), CPMakeRange(8, 5)],
        boldStates = [CPOnState, CPOffState, CPOffState],
        italicStates = [CPOffState, CPOnState, CPOffState];

    [textView setRichText:YES];
    [textView setString:@"one two three"];
    [[textView textStorage] addAttribute:CPFontAttributeName value:[CPFont boldFontWithName:@"Arial" size:12.0] range:CPMakeRange(0, 3)];
    [[textView textStorage] addAttribute:CPFontAttributeName value:[CPFont fontWithName:@"Arial" size:12.0 italic:YES] range:CPMakeRange(4, 3)];

    for (var i = 0; i < selections.length; i++)
    {
        [textView setSelectedRange:selections[i]];

        [self assert:boldStates[i] equals:[self stateOfItemWithAction:@selector(bold:)] message:@"Bold, selection " + i];
        [self assert:italicStates[i] equals:[self stateOfItemWithAction:@selector(italic:)] message:@"Italic, selection " + i];
    }
}

- (void)testTheRulerItemSaysWhatItDoes
{
    var item = [[CPMenuItem alloc] initWithTitle:@"" action:@selector(toggleRuler:) keyEquivalent:@""],
        scrollView = [[CPScrollView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 100.0)];

    [self assertFalse:[textView validateUserInterfaceItem:item] message:@"without a scroll view"];

    [scrollView setDocumentView:textView];
    [self assertTrue:[textView validateUserInterfaceItem:item] message:@"in a scroll view"];
    [self assert:@"Show Ruler" equals:[item title]];

    [textView setRulerVisible:YES];
    [self assertTrue:[textView validateUserInterfaceItem:item] message:@"with the ruler in view"];
    [self assert:@"Hide Ruler" equals:[item title]];

    [textView setUsesRuler:NO];
    [self assertFalse:[textView validateUserInterfaceItem:item] message:@"without the use of rulers"];
    [self assert:@"Show Ruler" equals:[item title]];
}

/*
    A menu item has a state and a title. Other objects that send an action may have neither.
*/
- (void)testAnItemWithoutAStateAndATitleIsValidated
{
    var item = [[_CPTextViewTestItem alloc] init],
        scrollView = [[CPScrollView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 100.0)],
        actions = [@selector(underline:), @selector(bold:), @selector(italic:), @selector(changeTextList:), @selector(toggleRuler:)];

    [scrollView setDocumentView:textView];
    [textView setRichText:YES];

    for (var i = 0; i < actions.length; i++)
    {
        [item setAction:actions[i]];
        [self assertTrue:[textView validateUserInterfaceItem:item] message:CPStringFromSelector(actions[i])];
    }
}

- (void)testUnderlineIsCheckedForUnderlinedText
{
    [textView setRichText:YES];
    [self assertTrue:[theWindow makeFirstResponder:textView]];
    [textView setSelectedRange:CPMakeRange(3, 6)];
    [self assert:CPOffState equals:[self stateOfUnderlineItem] message:@"before the command"];

    [textView underline:nil];
    [self assert:CPOnState equals:[self stateOfUnderlineItem] message:@"after the command"];

    // The text at the start of the selection decides whether the command adds the underline or removes it.
    [textView setSelectedRange:CPMakeRange(0, 5)];
    [self assert:CPOffState equals:[self stateOfUnderlineItem] message:@"a selection that starts in other text"];

    [textView setSelectedRange:CPMakeRange(5, 8)];
    [self assert:CPOnState equals:[self stateOfUnderlineItem] message:@"a selection that starts in underlined text"];

    [textView setEditable:NO];
    [self assert:CPOnState equals:[self stateOfUnderlineItem] message:@"text that cannot be edited"];

    [textView setEditable:YES];
    [textView setSelectedRange:CPMakeRange(3, 6)];
    [textView underline:nil];
    [self assert:CPOffState equals:[self stateOfUnderlineItem] message:@"after the command was chosen again"];
}

- (void)testUnderlineIsCheckedForTheTextTypedNext
{
    [textView setRichText:YES];
    [self assertTrue:[theWindow makeFirstResponder:textView]];
    [textView setSelectedRange:CPMakeRange(3, 0)];
    [self assert:CPOffState equals:[self stateOfUnderlineItem] message:@"before the command"];

    [textView underline:nil];
    [self assert:CPOnState equals:[self stateOfUnderlineItem] message:@"after the command"];

    [textView underline:nil];
    [self assert:CPOffState equals:[self stateOfUnderlineItem] message:@"after the command was chosen again"];
}

// MARK: - Alignment of paragraphs

/*
    Three paragraphs: characters 0 to 3, 4 to 7 and 8 to 10. The first two end with a line break.
*/
- (void)setThreeParagraphs
{
    [textView setRichText:YES];
    [textView setString:@"One\nTwo\nSix"];
}

/*
    Returns one letter for each character of the text: "c" if it is centered, otherwise "-".
*/
- (CPString)centeredCharacters
{
    var storage = [textView textStorage],
        result = @"";

    for (var i = 0; i < [storage length]; i++)
        result += [[storage attribute:CPParagraphStyleAttributeName atIndex:i effectiveRange:nil] alignment] === CPCenterTextAlignment ? @"c" : @"-";

    return result;
}

- (void)testAligningPartOfAParagraphAlignsTheWholeParagraph
{
    [self setThreeParagraphs];
    [textView setSelectedRange:CPMakeRange(5, 1)];
    [textView alignCenter:nil];

    [self assert:@"----cccc---" equals:[self centeredCharacters]];
}

- (void)testAligningAtAnInsertionPointAlignsItsParagraph
{
    [self setThreeParagraphs];
    [textView setSelectedRange:CPMakeRange(5, 0)];
    [textView alignCenter:nil];

    [self assert:@"----cccc---" equals:[self centeredCharacters]];

    [textView setSelectedRange:CPMakeRange(11, 0)];
    [textView alignCenter:nil];

    [self assert:@"----ccccccc" equals:[self centeredCharacters] message:@"at the end of the text"];
}

- (void)testAligningAlignsEveryParagraphThatTheSelectionTouches
{
    [self setThreeParagraphs];
    [textView setSelectedRange:CPMakeRange(2, 4)];
    [textView alignCenter:nil];

    [self assert:@"cccccccc---" equals:[self centeredCharacters]];
}

- (void)testAligningLeavesTheParagraphAfterTheSelection
{
    [self setThreeParagraphs];
    [textView setSelectedRange:CPMakeRange(0, 4)];
    [textView alignCenter:nil];

    [self assert:@"cccc-------" equals:[self centeredCharacters]];
}

- (void)testAligningKeepsTheRestOfEachParagraphsStyle
{
    [self setThreeParagraphs];

    var storage = [textView textStorage],
        firstStyle = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        secondStyle = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [firstStyle setHeadIndent:10.0];
    [secondStyle setHeadIndent:20.0];
    [storage addAttribute:CPParagraphStyleAttributeName value:firstStyle range:CPMakeRange(0, 4)];
    [storage addAttribute:CPParagraphStyleAttributeName value:secondStyle range:CPMakeRange(4, 4)];

    [textView setSelectedRange:CPMakeRange(2, 4)];
    [textView alignCenter:nil];

    [self assert:@"cccccccc---" equals:[self centeredCharacters]];
    [self assert:10.0 equals:[[storage attribute:CPParagraphStyleAttributeName atIndex:0 effectiveRange:nil] headIndent]];
    [self assert:20.0 equals:[[storage attribute:CPParagraphStyleAttributeName atIndex:4 effectiveRange:nil] headIndent]];
}

- (void)testTextTypedAfterAligningHasTheAlignmentOfItsParagraph
{
    [self setThreeParagraphs];
    [textView setSelectedRange:CPMakeRange(5, 0)];
    [textView alignCenter:nil];
    [textView insertText:@"x"];

    [self assert:@"----ccccc---" equals:[self centeredCharacters]];
}

/*
    This test is the text view's delegate and returns the typing attributes that it is given. They
    must be a copy: a change to them is for the text typed next, not for the text that has them.
*/
- (void)testChangingTheTypingAttributesLeavesTheTextUnchanged
{
    [self setThreeParagraphs];
    [textView setSelectedRange:CPMakeRange(5, 0)];
    [textView superscript:nil];

    [self assert:1 equals:[[textView typingAttributes] objectForKey:CPSuperscriptAttributeName]];
    [self assertTrue:([[textView textStorage] attribute:CPSuperscriptAttributeName atIndex:5 effectiveRange:nil] == nil)];
}

/*
    Without characters in the last paragraph, the alignment waits for the text typed there.
*/
- (void)testAligningAnEmptyLastParagraphAlignsTheTextTypedInIt
{
    [textView setRichText:YES];
    [textView setString:@"One\n"];
    [textView setSelectedRange:CPMakeRange(4, 0)];
    [textView alignCenter:nil];

    [self assert:@"----" equals:[self centeredCharacters]];

    [textView insertText:@"x"];

    [self assert:@"----c" equals:[self centeredCharacters]];
}

- (void)testUndoOfAnAlignmentRestoresTheParagraphsThatWereAligned
{
    var undoManager = [theWindow undoManager];

    [self setThreeParagraphs];
    [undoManager removeAllActions];

    [textView setSelectedRange:CPMakeRange(5, 1)];
    [textView alignCenter:nil];
    [textView setSelectedRange:CPMakeRange(0, 3)];
    [undoManager undo];

    [self assert:@"-----------" equals:[self centeredCharacters] message:@"after Undo"];
    [self assertTrue:CPEqualRanges(CPMakeRange(5, 1), [textView selectedRange]) message:@"Undo selects the text again"];

    [undoManager redo];

    [self assert:@"----cccc---" equals:[self centeredCharacters] message:@"after Redo"];
}

- (void)testUndoOfAnAlignmentRestoresTheOnlyParagraph
{
    var undoManager = [theWindow undoManager];

    [textView setRichText:YES];
    [undoManager removeAllActions];

    [textView setSelectedRange:CPMakeRange(3, 6)];
    [textView alignCenter:nil];
    [self assert:@"cccccccccccccccccc" equals:[self centeredCharacters]];

    [undoManager undo];
    [self assert:@"------------------" equals:[self centeredCharacters]];
    [self assert:stringValue equals:[textView string]];
}

/*
    The insertion point is in the same place before and after Undo, so the selection does not
    change. The text typed next must still have the restored alignment.
*/
- (void)testTextTypedAfterUndoOfAnAlignmentHasTheRestoredAlignment
{
    var undoManager = [theWindow undoManager];

    [self setThreeParagraphs];
    [undoManager removeAllActions];

    [textView setSelectedRange:CPMakeRange(5, 0)];
    [textView alignCenter:nil];
    [undoManager undo];
    [textView insertText:@"x"];

    [self assert:@"------------" equals:[self centeredCharacters]];
}

/*
    A paragraph has the style of its first character. The centered second paragraph loses its style
    when it is joined to the first one, or when text without a style is put before it. Undo gives it
    back.
*/
- (void)testUndoRestoresTheStyleThatAParagraphLostThroughAChange
{
    var undoManager = [theWindow undoManager],
        letterWithoutStyle = [[CPAttributedString alloc] initWithString:@"x"],
        changes = [
            [@"Backspace at its start", CPMakeRange(4, 0),
                function() { [textView deleteBackward:nil]; },
                @"OneTwo/Six ----------"],
            [@"a letter typed over the line break before it", CPMakeRange(2, 3),
                function() { [textView insertText:@"x"]; },
                @"Onxwo/Six ---------"],
            [@"a letter without a style inserted at its start", CPMakeRange(4, 0),
                function() { [textView insertText:letterWithoutStyle]; },
                @"One/xTwo/Six ------------"]
        ];

    for (var i = 0; i < changes.length; i++)
    {
        var message = changes[i][0];

        [self setThreeParagraphs];
        [textView setSelectedRange:CPMakeRange(5, 0)];
        [textView alignCenter:nil];
        [textView setSelectedRange:changes[i][1]];
        [undoManager removeAllActions];

        changes[i][2]();
        [self assert:changes[i][3] equals:[self textAndCenteredCharacters] message:message];

        [undoManager undo];
        [self assert:@"One/Two/Six ----cccc---" equals:[self textAndCenteredCharacters] message:@"Undo of " + message];

        [undoManager redo];
        [self assert:changes[i][3] equals:[self textAndCenteredCharacters] message:@"Redo of " + message];

        [undoManager undo];
        [self assert:@"One/Two/Six ----cccc---" equals:[self textAndCenteredCharacters] message:@"the second Undo of " + message];
    }
}

/*
    Returns the text, with a slash for each line break, and the letters of -centeredCharacters.
*/
- (CPString)textAndCenteredCharacters
{
    return [textView string].replace(/\n/g, "/") + " " + [self centeredCharacters];
}

- (void)testAligningAnnouncesTheChange
{
    [self setThreeParagraphs];
    [textView setSelectedRange:CPMakeRange(5, 1)];
    [delegateSpy reset];
    [delegateSpy selector:@selector(textDidChange:) times:1];

    [textView alignCenter:nil];

    [delegateSpy verifyThatAllExpectationsHaveBeenMet];
}

/*
    The ruler changes the style of paragraphs too. Paste Ruler takes the same way as a marker
    that the user drags.
*/
- (void)testPasteRulerChangesTheWholeParagraphOfAPartialSelection
{
    [self setThreeParagraphs];
    [textView setSelectedRange:CPMakeRange(0, 0)];
    [textView alignCenter:nil];
    [textView copyRuler:nil];

    [textView setSelectedRange:CPMakeRange(5, 1)];
    [textView pasteRuler:nil];

    [self assert:@"cccccccc---" equals:[self centeredCharacters]];
}

/*
    The first line is indented by 20 points, and its ruler goes to the second line.
*/
- (void)testPasteRulerLaysOutAndDrawsTheLines
{
    [self showFourLinesInWidth:300.0];

    var delegate = [[_CPTextViewTestListeningDelegate alloc] init],
        origin = [textView textContainerOrigin],
        style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        startOfLine = function(anIndex)
        {
            return CGRectGetMinX([[textView layoutManager] boundingRectForGlyphRange:CPMakeRange(anIndex, 1) inTextContainer:[textView textContainer]]);
        };

    [style setFirstLineHeadIndent:20.0];
    [[textView textStorage] addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 14)];

    [textView setSelectedRange:CPMakeRange(1, 0)];
    [textView copyRuler:nil];
    [textView setSelectedRange:CPMakeRange(15, 0)];
    [textView setDelegate:delegate];
    textView._dirtyRect = nil;

    [self assert:5.0 equals:startOfLine(14)];
    [textView pasteRuler:nil];
    [self assert:25.0 equals:startOfLine(14)];
    [self assert:5.0 equals:startOfLine(29) message:@"the last line"];

    [self assertTrue:[textView needsDisplay] && CGRectContainsRect(textView._dirtyRect, CGRectOffset([self rectOfLineAtCharacterIndex:14], origin.x, origin.y))];
    [self assert:[@"typing attributes"] equals:[delegate messages].filter(function(aMessage) { return aMessage === @"typing attributes"; })];
}

- (void)testPasteRulerNeedsARulerOnThePasteboard
{
    [self setThreeParagraphs];
    [[CPPasteboard pasteboardWithName:CPRulerPboard] declareTypes:[] owner:nil];
    [[theWindow undoManager] removeAllActions];

    [textView setSelectedRange:CPMakeRange(5, 1)];
    [textView alignCenter:nil];
    [textView pasteRuler:nil];
    [self assert:@"----cccc---" equals:[self centeredCharacters]];

    [[theWindow undoManager] undo];
    [self assert:@"-----------" equals:[self centeredCharacters] message:@"the alignment was the last change"];
}

// MARK: - Context menu

- (CPArray)titlesOfEnabledItemsInMenu:(CPMenu)aMenu
{
    var titles = [];

    for (var i = 0; i < [aMenu numberOfItems]; i++)
        if ([[aMenu itemAtIndex:i] isEnabled])
            titles.push([[aMenu itemAtIndex:i] title]);

    return titles;
}

/*
    Returns the titles of the enabled items when the context menu opens. A menu updates its items
    as it opens.
*/
- (CPArray)titlesOfEnabledItemsInContextMenu
{
    var menu = [textView menuForEvent:nil];

    [menu update];

    return [self titlesOfEnabledItemsInMenu:menu];
}

/*
    The menu's items have no target, so the first responder of the key window validates them. Only a
    titled window can become the key window.
*/
- (void)testTheContextMenuOffersOnlyTheCommandsThatApply
{
    var titledWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 400.0) styleMask:CPTitledWindowMask];

    [[titledWindow contentView] addSubview:textView];
    [titledWindow makeKeyWindow];

    [self assert:titledWindow same:[CPApp keyWindow]];
    [self assertTrue:[titledWindow makeFirstResponder:textView]];

    [textView setSelectedRange:CPMakeRange(3, 0)];
    [self assert:[@"Paste"] equals:[self titlesOfEnabledItemsInContextMenu]];

    [textView setSelectedRange:CPMakeRange(3, 6)];
    [self assert:[@"Cut", @"Copy", @"Paste"] equals:[self titlesOfEnabledItemsInContextMenu]];

    [textView setEditable:NO];
    [self assert:[@"Copy"] equals:[self titlesOfEnabledItemsInContextMenu]];

    [textView setSelectedRange:CPMakeRange(3, 0)];
    [self assert:[] equals:[self titlesOfEnabledItemsInContextMenu]];
}

- (void)testTheTextViewLeavesTheItemsOfAMenuOfTheApplicationAlone
{
    var menu = [CPMenu new];

    [menu setAutoenablesItems:NO];
    [menu addItemWithTitle:@"Look Up" action:nil keyEquivalent:@""];
    [menu addItemWithTitle:@"Share" action:nil keyEquivalent:@""];
    [textView setMenu:menu];
    [textView setSelectedRange:CPMakeRange(3, 0)];

    [self assert:menu same:[textView menuForEvent:nil]];
    [self assert:[@"Look Up", @"Share"] equals:[self titlesOfEnabledItemsInMenu:menu]];
}

// MARK: - Colours and fonts in text that cannot be edited

- (CPColor)colorOfCharacterAtIndex:(unsigned)anIndex
{
    return [[textView textStorage] attribute:CPForegroundColorAttributeName atIndex:anIndex effectiveRange:nil];
}

- (float)fontSizeOfCharacterAtIndex:(unsigned)anIndex
{
    return [([[textView textStorage] attribute:CPFontAttributeName atIndex:anIndex effectiveRange:nil] || [textView font]) size];
}

- (void)testAColorFromThePanelChangesOnlyEditableText
{
    var panel = [[_CPTextViewTestColorSender alloc] init];

    [panel setColor:[CPColor redColor]];
    [textView setRichText:YES];
    [textView setSelectedRange:CPMakeRange(3, 6)];

    [textView setEditable:NO];
    [textView changeColor:panel];
    [self assertTrue:([self colorOfCharacterAtIndex:3] == nil) message:@"the text has no colour of its own"];

    [textView setEditable:YES];
    [textView changeColor:panel];
    [self assert:[[CPColor redColor] cssString] equals:[[self colorOfCharacterAtIndex:3] cssString]];
}

- (void)testADroppedColorChangesOnlyEditableText
{
    var pasteboard = [CPPasteboard pasteboardWithName:CPDragPboard],
        draggingInfo = [[_CPTextViewTestDraggingInfo alloc] init];

    [pasteboard declareTypes:[CPColorDragType] owner:nil];
    [pasteboard setData:[CPKeyedArchiver archivedDataWithRootObject:[CPColor redColor]] forType:CPColorDragType];
    [draggingInfo setDraggingPasteboard:pasteboard];
    [draggingInfo setDraggingLocation:CGPointMakeZero()];

    [textView setRichText:YES];
    [textView setSelectedRange:CPMakeRange(3, 6)];

    [textView setEditable:NO];
    [textView performDragOperation:draggingInfo];
    [self assertTrue:([self colorOfCharacterAtIndex:3] == nil) message:@"the text has no colour of its own"];

    [textView setEditable:YES];
    [textView performDragOperation:draggingInfo];
    [self assert:[[CPColor redColor] cssString] equals:[[self colorOfCharacterAtIndex:3] cssString]];
}

- (void)testAFontFromThePanelChangesOnlyEditableText
{
    var panel = [[_CPTextViewTestBiggerFontSender alloc] init],
        startSize = [self fontSizeOfCharacterAtIndex:3];

    [textView setRichText:YES];
    [textView setSelectedRange:CPMakeRange(3, 6)];

    [textView setEditable:NO];
    [textView changeFont:panel];
    [self assert:startSize equals:[self fontSizeOfCharacterAtIndex:3]];

    [textView setEditable:YES];
    [textView changeFont:panel];
    [self assert:startSize + 1.0 equals:[self fontSizeOfCharacterAtIndex:3]];
}

/*
    Only the user cannot change the text. The application still can.
*/
- (void)testTheApplicationCanColorTextThatCannotBeEdited
{
    [textView setEditable:NO];
    [textView setTextColor:[CPColor redColor] range:CPMakeRange(3, 6)];

    [self assert:[[CPColor redColor] cssString] equals:[[self colorOfCharacterAtIndex:3] cssString]];
}

- (void)testUndoItemIsEnabledOnlyWhenThereIsAChangeToUndo
{
    var undoManager = [theWindow undoManager],
        undoItem = [[CPMenuItem alloc] initWithTitle:@"Undo" action:@selector(undo:) keyEquivalent:@""],
        redoItem = [[CPMenuItem alloc] initWithTitle:@"Redo" action:@selector(redo:) keyEquivalent:@""];

    [self assertTrue:[theWindow makeFirstResponder:textView]];
    [undoManager removeAllActions];

    [self assertFalse:[textView validateUserInterfaceItem:undoItem]];
    [self assertFalse:[theWindow validateUserInterfaceItem:undoItem]];
    [self assertFalse:[textView validateUserInterfaceItem:redoItem]];

    [textView insertText:@"Recorded"];

    [self assertTrue:[textView validateUserInterfaceItem:undoItem]];
    [self assertTrue:[theWindow validateUserInterfaceItem:undoItem]];
}

/*
    The text view validates the Undo item as the window does, so the item names the change.
*/
- (void)testUndoItemNamesTheChangeWhenTheTextViewValidatesIt
{
    var undoManager = [theWindow undoManager],
        undoItem = [[CPMenuItem alloc] initWithTitle:@"Undo" action:@selector(undo:) keyEquivalent:@""];

    [self assertTrue:[theWindow makeFirstResponder:textView]];
    [undoManager setGroupsByEvent:NO];
    [undoManager removeAllActions];

    [undoManager beginUndoGrouping];
    [undoManager registerUndoWithTarget:[] selector:@selector(addObject:) object:@"Text"];
    [undoManager setActionName:@"Delete"];
    [undoManager endUndoGrouping];

    [self assertTrue:[textView validateUserInterfaceItem:undoItem]];
    [self assert:@"Undo Delete" equals:[undoItem title]];
}

// MARK: - Object value of rich text

- (void)testTheObjectValueOfARichTextViewIsACopyOfItsText
{
    [textView setRichText:YES];

    var value = [textView objectValue];

    [self assertTrue:[value isKindOfClass:[CPAttributedString class]]];
    [self assertFalse:value === [textView textStorage]];
    [self assert:stringValue equals:[value string]];
}

- (void)testTheObjectValueOfARichTextViewKeepsItsTextWhenTheViewShowsAnother
{
    [textView setRichText:YES];

    var value = [textView objectValue];

    [textView setString:@"Another string"];

    [self assert:stringValue equals:[value string]];
}

// MARK: - Extending the selection

/*
    Four lines: characters 0 to 13, 14 to 27, 28, which is an empty line, and 29 to 33. The first
    three end with a line break. The text has 34 characters.
*/
- (void)setFourLines
{
    [textView setRichText:YES];
    [textView setString:@"one two three\nfour five six\n\nseven"];
}

/*
    Selects aRange in the four lines, sends the commands one after the other, and returns the
    selection after each of them.
*/
- (CPArray)selectionsFrom:(CPRange)aRange afterCommands:(CPArray)someCommands
{
    var selections = [];

    [self setFourLines];
    [textView setSelectedRange:aRange];

    for (var i = 0; i < someCommands.length; i++)
    {
        [textView performSelector:someCommands[i] withObject:nil];
        selections.push(CPStringFromRange([textView selectedRange]));
    }

    return selections;
}

/*
    A selection made in code has no fixed end. The first command decides which end moves, and the
    commands after it move the same end.
*/
- (void)testTheFirstShiftCommandDecidesWhichEndOfTheSelectionMoves
{
    var left = @selector(moveLeftAndModifySelection:),
        right = @selector(moveRightAndModifySelection:);

    [self assert:[@"{3, 4}", @"{2, 5}", @"{3, 4}"] equals:[self selectionsFrom:CPMakeRange(4, 3) afterCommands:[left, left, right]]];
    [self assert:[@"{4, 4}", @"{4, 5}", @"{4, 4}"] equals:[self selectionsFrom:CPMakeRange(4, 3) afterCommands:[right, right, left]]];
    [self assert:[@"{3, 4}", @"{4, 3}", @"{5, 2}"] equals:[self selectionsFrom:CPMakeRange(4, 3) afterCommands:[left, right, right]]];
}

- (void)testShiftCommandsExtendTheSelectionToBothSidesOfTheInsertionPoint
{
    var left = @selector(moveLeftAndModifySelection:),
        right = @selector(moveRightAndModifySelection:);

    [self assert:[@"{4, 1}", @"{3, 2}", @"{4, 1}", @"{5, 0}", @"{5, 1}"]
          equals:[self selectionsFrom:CPMakeRange(5, 0) afterCommands:[left, left, right, right, right]]];
}

- (void)testShiftCommandsLeaveAllOfTheTextSelectedAfterSelectAll
{
    var all = @selector(selectAll:),
        left = @selector(moveLeftAndModifySelection:),
        right = @selector(moveRightAndModifySelection:);

    [self assert:[@"{0, 34}", @"{0, 34}", @"{0, 34}"] equals:[self selectionsFrom:CPMakeRange(34, 0) afterCommands:[all, left, left]]];
    [self assert:[@"{0, 34}", @"{0, 34}", @"{0, 34}"] equals:[self selectionsFrom:CPMakeRange(0, 0) afterCommands:[all, right, right]]];
}

- (void)testExtendingPastTheEndOfTheTextKeepsTheSelection
{
    var right = @selector(moveRightAndModifySelection:);

    [self assert:[@"{33, 1}", @"{33, 1}"] equals:[self selectionsFrom:CPMakeRange(33, 0) afterCommands:[right, right]]];
}

/*
    A command that would move the selection by a word past its fixed end stops there.
*/
- (void)testExtendingByWordStopsAtTheFixedEnd
{
    var left = @selector(moveWordLeftAndModifySelection:),
        right = @selector(moveWordRightAndModifySelection:);

    [self assert:[@"{0, 7}", @"{3, 4}"] equals:[self selectionsFrom:CPMakeRange(4, 3) afterCommands:[left, right]]];
    [self assert:[@"{4, 9}", @"{4, 4}"] equals:[self selectionsFrom:CPMakeRange(4, 3) afterCommands:[right, left]]];
    [self assert:[@"{4, 1}", @"{5, 0}"] equals:[self selectionsFrom:CPMakeRange(5, 0) afterCommands:[left, right]]];
}

- (void)testExtendingByParagraphStopsAtTheFixedEnd
{
    var left = @selector(moveLeftAndModifySelection:),
        right = @selector(moveRightAndModifySelection:),
        forward = @selector(moveParagraphForwardAndModifySelection:),
        backward = @selector(moveParagraphBackwardAndModifySelection:);

    [self assert:[@"{6, 1}", @"{5, 2}", @"{7, 0}"] equals:[self selectionsFrom:CPMakeRange(7, 0) afterCommands:[left, left, forward]]];
    [self assert:[@"{18, 1}", @"{18, 2}", @"{18, 0}"] equals:[self selectionsFrom:CPMakeRange(18, 0) afterCommands:[right, right, backward]]];
    [self assert:[@"{4, 10}", @"{4, 24}"] equals:[self selectionsFrom:CPMakeRange(4, 0) afterCommands:[forward, forward]]];
    [self assert:[@"{14, 4}", @"{0, 18}"] equals:[self selectionsFrom:CPMakeRange(18, 0) afterCommands:[backward, backward]]];
}

/*
    A command that extends the selection to the start or end of a line only makes it larger. The
    end that moved before still moves afterwards.
*/
- (void)testExtendingToTheEndsOfALineOnlyGrowsTheSelection
{
    var left = @selector(moveLeftAndModifySelection:),
        right = @selector(moveRightAndModifySelection:),
        lineStart = @selector(moveToLeftEndOfLineAndModifySelection:),
        lineEnd = @selector(moveToRightEndOfLineAndModifySelection:);

    [self assert:[@"{6, 1}", @"{5, 2}", @"{5, 8}", @"{4, 9}"] equals:[self selectionsFrom:CPMakeRange(7, 0) afterCommands:[left, left, lineEnd, left]]];
    [self assert:[@"{4, 1}", @"{4, 2}", @"{0, 6}", @"{0, 7}"] equals:[self selectionsFrom:CPMakeRange(4, 0) afterCommands:[right, right, lineStart, right]]];
    [self assert:[@"{0, 4}", @"{1, 3}"] equals:[self selectionsFrom:CPMakeRange(4, 0) afterCommands:[lineStart, right]] message:@"from an insertion point"];
}

/*
    The same for a paragraph and for the whole text, but the end that the command moves is the one
    that moves afterwards.
*/
- (void)testExtendingToTheEndsOfAParagraphOrTheTextOnlyGrowsTheSelection
{
    var left = @selector(moveLeftAndModifySelection:),
        right = @selector(moveRightAndModifySelection:),
        paragraphStart = @selector(moveToBeginningOfParagraphAndModifySelection:),
        paragraphEnd = @selector(moveToEndOfParagraphAndModifySelection:),
        textStart = @selector(moveToBeginningOfDocumentAndModifySelection:),
        textEnd = @selector(moveToEndOfDocumentAndModifySelection:);

    [self assert:[@"{6, 1}", @"{5, 2}", @"{5, 8}", @"{5, 7}"] equals:[self selectionsFrom:CPMakeRange(7, 0) afterCommands:[left, left, paragraphEnd, left]]];
    [self assert:[@"{4, 1}", @"{4, 2}", @"{0, 6}", @"{1, 5}"] equals:[self selectionsFrom:CPMakeRange(4, 0) afterCommands:[right, right, paragraphStart, right]]];
    [self assert:[@"{6, 1}", @"{5, 2}", @"{5, 29}", @"{5, 28}"] equals:[self selectionsFrom:CPMakeRange(7, 0) afterCommands:[left, left, textEnd, left]]];
    [self assert:[@"{4, 1}", @"{4, 2}", @"{0, 6}", @"{1, 5}"] equals:[self selectionsFrom:CPMakeRange(4, 0) afterCommands:[right, right, textStart, right]]];

    [self assert:[@"{4, 9}", @"{4, 9}"] equals:[self selectionsFrom:CPMakeRange(4, 0) afterCommands:[paragraphEnd, paragraphEnd]] message:@"without the line break"];
    [self assert:[@"{14, 4}", @"{14, 4}"] equals:[self selectionsFrom:CPMakeRange(18, 0) afterCommands:[paragraphStart, paragraphStart]]];
}

// MARK: - Selecting and moving by paragraph

- (void)assertParagraphsOfRange:(CPRange)aRange equal:(CPString)expectedRange
{
    var range = [textView selectionRangeForProposedRange:aRange granularity:CPSelectByParagraph];

    [self assert:expectedRange equals:CPStringFromRange(range) message:@"for " + CPStringFromRange(aRange)];
}

/*
    The paragraphs begin at the characters 0, 4, 14 and 15. The third is empty, and the fourth has one letter. Behind
    the last line break, at 17, there is an empty paragraph without characters.
*/
- (void)testAParagraphIsSelectedWithItsLineBreak
{
    [textView setString:@"one\ntwo three\n\nx\n"];

    [self assertParagraphsOfRange:CPMakeRange(0, 0) equal:@"{0, 4}"];
    [self assertParagraphsOfRange:CPMakeRange(3, 0) equal:@"{0, 4}"];
    [self assertParagraphsOfRange:CPMakeRange(4, 0) equal:@"{4, 10}"];
    [self assertParagraphsOfRange:CPMakeRange(8, 0) equal:@"{4, 10}"];
    [self assertParagraphsOfRange:CPMakeRange(13, 0) equal:@"{4, 10}"];
    [self assertParagraphsOfRange:CPMakeRange(14, 0) equal:@"{14, 1}"];
    [self assertParagraphsOfRange:CPMakeRange(15, 0) equal:@"{15, 2}"];
    [self assertParagraphsOfRange:CPMakeRange(16, 0) equal:@"{15, 2}"];
    [self assertParagraphsOfRange:CPMakeRange(17, 0) equal:@"{17, 0}"];

    [self assertParagraphsOfRange:CPMakeRange(2, 5) equal:@"{0, 14}"];
    [self assertParagraphsOfRange:CPMakeRange(4, 9) equal:@"{4, 10}"];
}

- (void)testALastParagraphOfOneLetterIsSelectedFromBehindIt
{
    [textView setString:@"one\nx"];

    [self assertParagraphsOfRange:CPMakeRange(4, 0) equal:@"{4, 1}"];
    [self assertParagraphsOfRange:CPMakeRange(5, 0) equal:@"{4, 1}"];
}

/*
    The first paragraph ends with a carriage return and a line feed, which are one line end, and the second with the
    paragraph separator.
*/
- (void)testAParagraphIsSelectedWithALineEndOfAnotherKind
{
    [textView setString:@"one\r\ntwo\u2029six"];

    [self assertParagraphsOfRange:CPMakeRange(1, 0) equal:@"{0, 5}"];
    [self assertParagraphsOfRange:CPMakeRange(3, 0) equal:@"{0, 5}"];
    [self assertParagraphsOfRange:CPMakeRange(4, 0) equal:@"{0, 5}"];
    [self assertParagraphsOfRange:CPMakeRange(6, 0) equal:@"{5, 4}"];
    [self assertParagraphsOfRange:CPMakeRange(10, 0) equal:@"{9, 3}"];
}

/*
    Moving the pointer after the third press extends the selection by whole paragraphs.
*/
- (void)testATripleClickSelectsAParagraph
{
    [self showFourLinesInWidth:300.0];

    [self assert:@"{14, 14}" equals:[self selectionAfterPressingAt:[20] modifierFlags:0 clickCount:3]];
    [self assert:@"{28, 1}" equals:[self selectionAfterPressingAt:[28] modifierFlags:0 clickCount:3] message:@"on the empty line"];
    [self assert:@"{0, 28}" equals:[self selectionAfterPressingAt:[20, 5] modifierFlags:0 clickCount:3] message:@"moved to the paragraph above"];
}

- (void)testTheInsertionPointMovesByParagraph
{
    var forward = @selector(moveParagraphForward:),
        backward = @selector(moveParagraphBackward:),
        toStart = @selector(moveToBeginningOfParagraph:),
        toEnd = @selector(moveToEndOfParagraph:);

    [self assert:[@"{14, 0}", @"{28, 0}"] equals:[self selectionsFrom:CPMakeRange(4, 0) afterCommands:[forward, forward]]];
    [self assert:[@"{14, 0}", @"{0, 0}"] equals:[self selectionsFrom:CPMakeRange(18, 0) afterCommands:[backward, backward]]];
    [self assert:[@"{14, 0}", @"{14, 0}"] equals:[self selectionsFrom:CPMakeRange(18, 0) afterCommands:[toStart, toStart]]];
    [self assert:[@"{0, 0}", @"{0, 0}"] equals:[self selectionsFrom:CPMakeRange(4, 0) afterCommands:[toStart, toStart]] message:@"at the start of the text"];
    [self assert:[@"{13, 0}", @"{13, 0}"] equals:[self selectionsFrom:CPMakeRange(4, 0) afterCommands:[toEnd, toEnd]] message:@"before the line break"];
    [self assert:[@"{34, 0}"] equals:[self selectionsFrom:CPMakeRange(30, 0) afterCommands:[toEnd]] message:@"at the end of the text"];
}

/*
    The commands count the last letter of a paragraph and an empty line like any other place. The first paragraph has its
    last letter at 12 and its line break at 13, and the empty line is at 28.
*/
- (void)testMovingByParagraphFromTheEndOfAParagraphAndFromAnEmptyLine
{
    var forward = @selector(moveParagraphForward:),
        backward = @selector(moveParagraphBackward:),
        toStart = @selector(moveToBeginningOfParagraph:),
        toEnd = @selector(moveToEndOfParagraph:),
        extendForward = @selector(moveParagraphForwardAndModifySelection:),
        extendBackward = @selector(moveParagraphBackwardAndModifySelection:);

    [self assert:[@"{14, 0}"] equals:[self selectionsFrom:CPMakeRange(12, 0) afterCommands:[forward]] message:@"before the last letter"];
    [self assert:[@"{14, 0}"] equals:[self selectionsFrom:CPMakeRange(13, 0) afterCommands:[forward]] message:@"behind the last letter"];
    [self assert:[@"{29, 0}"] equals:[self selectionsFrom:CPMakeRange(28, 0) afterCommands:[forward]] message:@"from the empty line"];
    [self assert:[@"{28, 0}", @"{14, 0}"] equals:[self selectionsFrom:CPMakeRange(29, 0) afterCommands:[backward, backward]]];

    [self assert:[@"{13, 0}"] equals:[self selectionsFrom:CPMakeRange(12, 0) afterCommands:[toEnd]]];
    [self assert:[@"{28, 0}", @"{28, 0}"] equals:[self selectionsFrom:CPMakeRange(28, 0) afterCommands:[toEnd, toStart]]];

    [self assert:[@"{12, 2}", @"{12, 16}"] equals:[self selectionsFrom:CPMakeRange(12, 0) afterCommands:[extendForward, extendForward]]];
    [self assert:[@"{28, 1}", @"{14, 15}"] equals:[self selectionsFrom:CPMakeRange(29, 0) afterCommands:[extendBackward, extendBackward]]];
}

/*
    With a selection, the commands for the ends of a paragraph take the paragraph in which the selection starts or ends.
*/
- (void)testMovingToTheEndsOfAParagraphFromASelection
{
    var toStart = @selector(moveToBeginningOfParagraph:),
        toEnd = @selector(moveToEndOfParagraph:);

    [self assert:[@"{14, 0}"] equals:[self selectionsFrom:CPMakeRange(14, 4) afterCommands:[toStart]]];
    [self assert:[@"{0, 0}"] equals:[self selectionsFrom:CPMakeRange(4, 14) afterCommands:[toStart]]];
    [self assert:[@"{27, 0}"] equals:[self selectionsFrom:CPMakeRange(13, 5) afterCommands:[toEnd]]];
    [self assert:[@"{27, 0}"] equals:[self selectionsFrom:CPMakeRange(4, 14) afterCommands:[toEnd]]];
}

- (void)testMovingToTheEndOfAParagraphIsReportedOnce
{
    var delegate = [[_CPTextViewTestListeningDelegate alloc] init];

    [self setFourLines];
    [textView setDelegate:delegate];
    [textView setSelectedRange:CPMakeRange(4, 0)];
    [delegate setMessages:[]];

    [textView moveToEndOfParagraph:nil];

    [self assert:[@"typing attributes", @"selection"] equals:[delegate messages]];
}

// MARK: - Extending the selection from the keyboard

/*
    Sends a key as the platform window does for the browser's events. The arrow and delete keys are
    action keys, and letters are not.
*/
- (void)pressKey:(CPString)aKey modifierFlags:(unsigned)someFlags
{
    var isLetter = /[a-z]/.test(aKey);

    [textView keyDown:[CPEvent keyEventWithType:CPKeyDown
                                       location:CGPointMakeZero()
                                  modifierFlags:someFlags
                                      timestamp:0
                                   windowNumber:[theWindow windowNumber]
                                        context:nil
                                     characters:aKey
                    charactersIgnoringModifiers:aKey
                                      isARepeat:NO
                                        keyCode:0
                                    isActionKey:!isLetter]];
}

/*
    Selects aRange in the four lines, presses the key, and returns the selection.
*/
- (CPString)selectionFrom:(CPRange)aRange afterKey:(CPString)aKey modifierFlags:(unsigned)someFlags
{
    [self setFourLines];
    [textView setSelectedRange:aRange];
    [self pressKey:aKey modifierFlags:someFlags];

    return CPStringFromRange([textView selectedRange]);
}

/*
    The "v" of "five" is selected.
*/
- (void)testTheKeysThatExtendTheSelectionBackward
{
    var range = CPMakeRange(21, 1),
        shift = CPShiftKeyMask;

    [self assert:@"{20, 2}" equals:[self selectionFrom:range afterKey:CPLeftArrowFunctionKey modifierFlags:shift]];
    [self assert:@"{19, 3}" equals:[self selectionFrom:range afterKey:CPLeftArrowFunctionKey modifierFlags:shift | CPAlternateKeyMask]];
    [self assert:@"{14, 8}" equals:[self selectionFrom:range afterKey:CPLeftArrowFunctionKey modifierFlags:shift | CPCommandKeyMask]];
    [self assert:@"{14, 8}" equals:[self selectionFrom:range afterKey:CPLeftArrowFunctionKey modifierFlags:shift | CPControlKeyMask]];
    [self assert:@"{14, 8}" equals:[self selectionFrom:range afterKey:CPUpArrowFunctionKey modifierFlags:shift | CPAlternateKeyMask]];
    [self assert:@"{0, 22}" equals:[self selectionFrom:range afterKey:CPUpArrowFunctionKey modifierFlags:shift | CPCommandKeyMask]];

    [self assert:@"{14, 8}" equals:[self selectionFrom:range afterKey:@"a" modifierFlags:shift | CPControlKeyMask]];
    [self assert:@"{20, 2}" equals:[self selectionFrom:range afterKey:@"b" modifierFlags:shift | CPControlKeyMask]];
    [self assert:@"{19, 3}" equals:[self selectionFrom:range afterKey:@"b" modifierFlags:shift | CPControlKeyMask | CPAlternateKeyMask]];
}

/*
    The "i" of "five" is selected.
*/
- (void)testTheKeysThatExtendTheSelectionForward
{
    var range = CPMakeRange(20, 1),
        shift = CPShiftKeyMask;

    [self assert:@"{20, 2}" equals:[self selectionFrom:range afterKey:CPRightArrowFunctionKey modifierFlags:shift]];
    [self assert:@"{20, 3}" equals:[self selectionFrom:range afterKey:CPRightArrowFunctionKey modifierFlags:shift | CPAlternateKeyMask]];
    [self assert:@"{20, 7}" equals:[self selectionFrom:range afterKey:CPRightArrowFunctionKey modifierFlags:shift | CPCommandKeyMask]];
    [self assert:@"{20, 7}" equals:[self selectionFrom:range afterKey:CPRightArrowFunctionKey modifierFlags:shift | CPControlKeyMask]];
    [self assert:@"{20, 8}" equals:[self selectionFrom:range afterKey:CPDownArrowFunctionKey modifierFlags:shift | CPAlternateKeyMask]];
    [self assert:@"{20, 14}" equals:[self selectionFrom:range afterKey:CPDownArrowFunctionKey modifierFlags:shift | CPCommandKeyMask]];

    [self assert:@"{20, 7}" equals:[self selectionFrom:range afterKey:@"e" modifierFlags:shift | CPControlKeyMask]];
    [self assert:@"{20, 3}" equals:[self selectionFrom:range afterKey:@"f" modifierFlags:shift | CPControlKeyMask | CPAlternateKeyMask]];
}

// MARK: - Extending the selection by position

/*
    Shows the four lines in a text view of aWidth. Without a browser, text has no size. Here each
    letter is 10 points wide, a line break has no width, and a line is 12 points high. -tearDown
    puts the method that measures text back.
*/
- (void)showFourLinesInWidth:(float)aWidth
{
    if (!measuringMethod)
        measuringMethod = class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), function(aReceiver, aSelector, aFont, aSpacing)
        {
            return 10.0 * aReceiver.replace(/\n/g, "").length;
        });

    // Fonts are shared, so this one has a name of its own. Its line height contains 2 points of leading.
    var font = [CPFont fontWithName:@"CPTextViewTest" size:10.0];

    font._ascender = 8.0;
    font._descender = -2.0;
    font._lineHeight = 12.0;

    textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, aWidth, 300.0)];

    [[theWindow contentView] addSubview:textView];
    [self setFourLines];
    [textView setFont:font];
}

/*
    The selection keeps its column, also across the empty line.
*/
- (void)testUpAndDownKeepTheColumn
{
    var right = @selector(moveRight:),
        up = @selector(moveUp:),
        down = @selector(moveDown:);

    [self showFourLinesInWidth:300.0];

    [self assert:[@"{2, 0}", @"{16, 0}", @"{28, 0}", @"{31, 0}", @"{28, 0}", @"{16, 0}"]
          equals:[self selectionsFrom:CPMakeRange(1, 0) afterCommands:[right, down, down, down, up, up]]];
}

- (void)testShiftUpAndShiftDownMoveOneEndOfTheSelection
{
    var left = @selector(moveLeftAndModifySelection:),
        right = @selector(moveRightAndModifySelection:),
        up = @selector(moveUpAndModifySelection:),
        down = @selector(moveDownAndModifySelection:);

    [self showFourLinesInWidth:300.0];

    [self assert:[@"{4, 14}", @"{18, 0}", @"{18, 10}"] equals:[self selectionsFrom:CPMakeRange(18, 0) afterCommands:[up, down, down]]];
    [self assert:[@"{5, 18}", @"{19, 4}"] equals:[self selectionsFrom:CPMakeRange(19, 4) afterCommands:[up, down]]];
    [self assert:[@"{19, 9}", @"{19, 8}"] equals:[self selectionsFrom:CPMakeRange(19, 4) afterCommands:[down, left]]];
    [self assert:[@"{31, 3}"] equals:[self selectionsFrom:CPMakeRange(31, 0) afterCommands:[down]] message:@"from the last line"];

    [self assert:[@"{16, 1}", @"{16, 2}", @"{4, 12}", @"{5, 11}"]
          equals:[self selectionsFrom:CPMakeRange(16, 0) afterCommands:[right, right, up, right]]
         message:@"past the fixed end"];
}

- (void)testShiftUpAndShiftDownLeaveAllOfTheTextSelectedAfterSelectAll
{
    [self showFourLinesInWidth:300.0];

    [self assert:[@"{0, 34}", @"{0, 34}", @"{0, 34}"]
          equals:[self selectionsFrom:CPMakeRange(34, 0) afterCommands:[@selector(selectAll:), @selector(moveUpAndModifySelection:), @selector(moveDownAndModifySelection:)]]];
}

- (void)testTheKeysThatExtendTheSelectionByALine
{
    var range = CPMakeRange(18, 0),
        shift = CPShiftKeyMask;

    [self showFourLinesInWidth:300.0];

    [self assert:@"{4, 14}" equals:[self selectionFrom:range afterKey:CPUpArrowFunctionKey modifierFlags:shift]];
    [self assert:@"{4, 14}" equals:[self selectionFrom:range afterKey:@"p" modifierFlags:shift | CPControlKeyMask]];
    [self assert:@"{18, 10}" equals:[self selectionFrom:range afterKey:CPDownArrowFunctionKey modifierFlags:shift]];
    [self assert:@"{18, 10}" equals:[self selectionFrom:range afterKey:@"n" modifierFlags:shift | CPControlKeyMask]];
}

/*
    Eleven letters fit on a line, so "one two three" and "four five six" break before their last
    word. The line that starts with "three" is not a paragraph.
*/
- (void)testWrappedLinesAreNotParagraphs
{
    var insideThree = CPMakeRange(10, 0);

    [self showFourLinesInWidth:125.0];

    [self assert:[@"{2, 8}"] equals:[self selectionsFrom:insideThree afterCommands:[@selector(moveUpAndModifySelection:)]]];
    [self assert:[@"{10, 6}"] equals:[self selectionsFrom:insideThree afterCommands:[@selector(moveDownAndModifySelection:)]]];
    [self assert:[@"{8, 2}"] equals:[self selectionsFrom:insideThree afterCommands:[@selector(moveToLeftEndOfLineAndModifySelection:)]]];
    [self assert:[@"{0, 10}"] equals:[self selectionsFrom:insideThree afterCommands:[@selector(moveToBeginningOfParagraphAndModifySelection:)]]];

    [self assert:@"one tthree/four five six//seven {5, 0}" equals:[self textAfter:@selector(deleteToEndOfLine:) withSelection:CPMakeRange(5, 0)]];
    [self assert:@"one t/four five six//seven {5, 0}" equals:[self textAfter:@selector(deleteToEndOfParagraph:) withSelection:CPMakeRange(5, 0)]];
    [self assert:@"one two ree/four five six//seven {8, 0}" equals:[self textAfter:@selector(deleteToBeginningOfLine:) withSelection:insideThree]];
    [self assert:@"ree/four five six//seven {0, 0}" equals:[self textAfter:@selector(deleteToBeginningOfParagraph:) withSelection:insideThree]];
    [self assert:@"one two three/four five six//seven {8, 0}" equals:[self textAfter:@selector(deleteToBeginningOfLine:) withSelection:CPMakeRange(8, 0)] message:@"at the start of the line"];
}

// MARK: - Moving the insertion point

/*
    "two" is selected. The first command goes to one of its ends, or extends the selection there.
*/
- (void)testMovingByCharacterStartsAtTheEndsOfTheSelection
{
    var two = CPMakeRange(4, 3),
        left = @selector(moveLeft:),
        right = @selector(moveRight:),
        backward = @selector(moveBackward:),
        extendBackward = @selector(moveBackwardAndModifySelection:);

    [self assert:[@"{4, 0}", @"{3, 0}"] equals:[self selectionsFrom:two afterCommands:[left, left]]];
    [self assert:[@"{7, 0}", @"{8, 0}"] equals:[self selectionsFrom:two afterCommands:[right, right]]];
    [self assert:[@"{4, 0}", @"{3, 0}"] equals:[self selectionsFrom:two afterCommands:[backward, backward]]];
    [self assert:[@"{3, 4}", @"{2, 5}"] equals:[self selectionsFrom:two afterCommands:[extendBackward, extendBackward]]];
}

/*
    Forward and Backward are other names for Right and Left.
*/
- (void)testMovingByWordStartsAtTheEndsOfTheSelection
{
    var two = CPMakeRange(4, 3),
        extendForward = @selector(moveWordForwardAndModifySelection:),
        extendBackward = @selector(moveWordBackwardAndModifySelection:);

    [self assert:[@"{0, 0}"] equals:[self selectionsFrom:two afterCommands:[@selector(moveWordLeft:)]]];
    [self assert:[@"{0, 0}"] equals:[self selectionsFrom:two afterCommands:[@selector(moveWordBackward:)]]];
    [self assert:[@"{13, 0}"] equals:[self selectionsFrom:two afterCommands:[@selector(moveWordRight:)]]];
    [self assert:[@"{13, 0}"] equals:[self selectionsFrom:two afterCommands:[@selector(moveWordForward:)]]];

    [self assert:[@"{4, 9}", @"{4, 14}"] equals:[self selectionsFrom:two afterCommands:[extendForward, extendForward]]];
    [self assert:[@"{0, 7}", @"{0, 7}"] equals:[self selectionsFrom:two afterCommands:[extendBackward, extendBackward]]];
}

/*
    Both commands take the column of the start of the selection. Up looks for the line above the start, and Down for
    the line below the end.
*/
- (void)testMovingByLineStartsAtTheEndsOfTheSelection
{
    var up = @selector(moveUp:),
        down = @selector(moveDown:);

    [self showFourLinesInWidth:300.0];

    [self assert:[@"{28, 0}", @"{33, 0}"] equals:[self selectionsFrom:CPMakeRange(4, 14) afterCommands:[down, down]]];
    [self assert:[@"{4, 0}", @"{4, 0}"] equals:[self selectionsFrom:CPMakeRange(18, 14) afterCommands:[up, up]]];
}

- (void)testMovingToTheEndsOfTheText
{
    var toStart = @selector(moveToBeginningOfDocument:),
        toEnd = @selector(moveToEndOfDocument:);

    [self assert:[@"{0, 0}", @"{0, 0}"] equals:[self selectionsFrom:CPMakeRange(18, 2) afterCommands:[toStart, toStart]]];
    [self assert:[@"{34, 0}", @"{34, 0}"] equals:[self selectionsFrom:CPMakeRange(18, 2) afterCommands:[toEnd, toEnd]]];
}

/*
    With a selection, both commands go to the ends of the line in which it starts. In the narrow text view, the line
    "one two " is wrapped. The place behind it is shown in front of "three", so the insertion point stays before the
    last space.
*/
- (void)testMovingToTheEndsOfALine
{
    var toLeftEnd = @selector(moveToLeftEndOfLine:),
        toRightEnd = @selector(moveToRightEndOfLine:),
        extendToRightEnd = @selector(moveToRightEndOfLineAndModifySelection:);

    [self showFourLinesInWidth:300.0];

    [self assert:[@"{0, 0}", @"{13, 0}", @"{13, 0}"] equals:[self selectionsFrom:CPMakeRange(4, 3) afterCommands:[toLeftEnd, toRightEnd, toRightEnd]]];
    [self assert:[@"{13, 0}"] equals:[self selectionsFrom:CPMakeRange(4, 14) afterCommands:[toRightEnd]] message:@"two lines"];
    [self assert:[@"{28, 0}", @"{28, 0}"] equals:[self selectionsFrom:CPMakeRange(28, 0) afterCommands:[toRightEnd, toLeftEnd]] message:@"an empty line"];
    [self assert:[@"{34, 0}", @"{29, 0}"] equals:[self selectionsFrom:CPMakeRange(34, 0) afterCommands:[toRightEnd, toLeftEnd]] message:@"the last line"];

    [self showFourLinesInWidth:125.0];

    [self assert:[@"{7, 0}", @"{7, 0}", @"{0, 0}"] equals:[self selectionsFrom:CPMakeRange(2, 0) afterCommands:[toRightEnd, toRightEnd, toLeftEnd]]];
    [self assert:[@"{8, 0}", @"{13, 0}"] equals:[self selectionsFrom:CPMakeRange(10, 0) afterCommands:[toLeftEnd, toRightEnd]]];
    [self assert:[@"{2, 5}"] equals:[self selectionsFrom:CPMakeRange(2, 0) afterCommands:[extendToRightEnd]]];
    [self assert:[@"{2, 11}"] equals:[self selectionsFrom:CPMakeRange(2, 9) afterCommands:[extendToRightEnd]] message:@"from the end of the selection"];
}

/*
    Each command changes the selection of two characters in the second line, unless the text cannot be selected.
*/
- (void)testTheMovementCommandsNeedSelectableText
{
    var commands = [@selector(moveLeft:), @selector(moveLeftAndModifySelection:),
                    @selector(moveRight:), @selector(moveRightAndModifySelection:),
                    @selector(moveBackward:), @selector(moveBackwardAndModifySelection:),
                    @selector(moveUp:), @selector(moveUpAndModifySelection:),
                    @selector(moveDown:), @selector(moveDownAndModifySelection:),
                    @selector(moveWordLeft:), @selector(moveWordLeftAndModifySelection:),
                    @selector(moveWordRight:), @selector(moveWordRightAndModifySelection:),
                    @selector(moveWordBackward:), @selector(moveWordBackwardAndModifySelection:),
                    @selector(moveWordForward:), @selector(moveWordForwardAndModifySelection:),
                    @selector(moveToLeftEndOfLine:), @selector(moveToLeftEndOfLineAndModifySelection:),
                    @selector(moveToRightEndOfLine:), @selector(moveToRightEndOfLineAndModifySelection:),
                    @selector(moveParagraphBackward:), @selector(moveParagraphBackwardAndModifySelection:),
                    @selector(moveParagraphForward:), @selector(moveParagraphForwardAndModifySelection:),
                    @selector(moveToBeginningOfParagraph:), @selector(moveToBeginningOfParagraphAndModifySelection:),
                    @selector(moveToEndOfParagraph:), @selector(moveToEndOfParagraphAndModifySelection:),
                    @selector(moveToBeginningOfDocument:), @selector(moveToBeginningOfDocumentAndModifySelection:),
                    @selector(moveToEndOfDocument:), @selector(moveToEndOfDocumentAndModifySelection:)];

    [self showFourLinesInWidth:300.0];

    for (var i = 0; i < commands.length; i++)
    {
        [textView setSelectable:YES];
        [self assertFalse:[self selectionsFrom:CPMakeRange(18, 2) afterCommands:[commands[i]]][0] === @"{18, 2}" message:commands[i]];

        [textView setSelectable:NO];
        [self assert:[@"{18, 2}"] equals:[self selectionsFrom:CPMakeRange(18, 2) afterCommands:[commands[i]]] message:commands[i] + " in text that cannot be selected"];
    }
}

/*
    Only the first line is in view. Each command moves an end of the selection in the second line, or into it.
*/
- (void)testMovingByCharacterOrLineScrollsToTheInsertionPoint
{
    [self showFourLinesInWidth:300.0];

    var clipView = [[CPClipView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 12.0)],
        commands = [@selector(moveLeft:), @selector(moveLeftAndModifySelection:), @selector(moveRight:),
                    @selector(moveUp:), @selector(moveUpAndModifySelection:),
                    @selector(moveDown:), @selector(moveDownAndModifySelection:)],
        locations = [28, 18, 13, 28, 28, 4, 4];

    [clipView setDocumentView:textView];
    [[theWindow contentView] addSubview:clipView];

    for (var i = 0; i < commands.length; i++)
    {
        [textView setSelectedRange:CPMakeRange(locations[i], 0)];
        [clipView setBoundsOrigin:CGPointMake(0.0, 0.0)];
        [textView performSelector:commands[i] withObject:nil];

        [self assert:12.0 equals:[clipView bounds].origin.y message:commands[i]];
    }
}

// MARK: - Extending the selection with the pointer

/*
    Returns the point in the window at the left side of a character. The lines may not be wrapped.
*/
- (CGPoint)windowPointOfCharacter:(int)aCharacter
{
    var origin = [textView textContainerOrigin],
        lines = [textView string].substring(0, aCharacter).split("\n"),
        column = lines[lines.length - 1].length,
        x = origin.x + [[textView textContainer] lineFragmentPadding] + 10.0 * column + 2.0,
        y = origin.y + 12.0 * (lines.length - 1) + 6.0;

    return [textView convertPoint:CGPointMake(x, y) toView:nil];
}

/*
    Presses at the first character, moves the pointer to the others in turn, releases it, and
    returns the selection.
*/
- (CPString)selectionAfterPressingAt:(CPArray)someCharacters modifierFlags:(unsigned)someFlags
{
    return [self selectionAfterPressingAt:someCharacters modifierFlags:someFlags clickCount:1];
}

- (CPString)selectionAfterPressingAt:(CPArray)someCharacters modifierFlags:(unsigned)someFlags clickCount:(int)aClickCount
{
    var types = [CPLeftMouseDown, CPLeftMouseDragged, CPLeftMouseUp],
        actions = [@selector(mouseDown:), @selector(mouseDragged:), @selector(mouseUp:)];

    for (var i = 0; i <= someCharacters.length; i++)
    {
        var phase = i === 0 ? 0 : (i < someCharacters.length ? 1 : 2),
            character = someCharacters[MIN(i, someCharacters.length - 1)],
            event = [CPEvent mouseEventWithType:types[phase]
                                       location:[self windowPointOfCharacter:character]
                                  modifierFlags:someFlags
                                      timestamp:0
                                   windowNumber:[theWindow windowNumber]
                                        context:nil
                                    eventNumber:0
                                     clickCount:aClickCount
                                       pressure:0];

        [textView performSelector:actions[phase] withObject:event];
    }

    return CPStringFromRange([textView selectedRange]);
}

- (void)testTheFirstShiftCommandAfterADragDecidesWhichEndMoves
{
    [self showFourLinesInWidth:300.0];

    [self assert:@"{4, 3}" equals:[self selectionAfterPressingAt:[4, 7] modifierFlags:0]];
    [textView moveLeftAndModifySelection:nil];
    [self assert:@"{3, 4}" equals:CPStringFromRange([textView selectedRange])];

    [textView setSelectedRange:CPMakeRange(34, 0)];
    [self assert:@"{4, 3}" equals:[self selectionAfterPressingAt:[7, 4] modifierFlags:0]];
    [textView moveRightAndModifySelection:nil];
    [self assert:@"{4, 4}" equals:CPStringFromRange([textView selectedRange])];
}

- (void)testAShiftPressMovesTheNearerEndOfTheSelection
{
    [self showFourLinesInWidth:300.0];

    var pressed = [2, 11, 5, 7, 6],
        expected = [@"{2, 6}", @"{4, 7}", @"{5, 3}", @"{4, 3}", @"{6, 2}"];

    for (var i = 0; i < pressed.length; i++)
    {
        [textView setSelectedRange:CPMakeRange(4, 4)];

        [self assert:expected[i] equals:[self selectionAfterPressingAt:[pressed[i]] modifierFlags:CPShiftKeyMask] message:@"pressed at " + pressed[i]];
    }
}

- (void)testMovingThePointerAfterAShiftPressKeepsTheFixedEnd
{
    [self showFourLinesInWidth:300.0];

    [textView setSelectedRange:CPMakeRange(7, 0)];
    [self assert:@"{1, 6}" equals:[self selectionAfterPressingAt:[2, 1] modifierFlags:CPShiftKeyMask]];

    [textView setSelectedRange:CPMakeRange(7, 0)];
    [self assert:@"{7, 3}" equals:[self selectionAfterPressingAt:[2, 5, 10] modifierFlags:CPShiftKeyMask]];
}

- (void)testDraggingAcrossLinesSelectsTheTextBetween
{
    [self showFourLinesInWidth:300.0];

    [self assert:@"{4, 14}" equals:[self selectionAfterPressingAt:[4, 18] modifierFlags:0]];
    [self assert:@"{5, 23}" equals:[self selectionAfterPressingAt:[28, 5] modifierFlags:0] message:@"from the empty line"];
}

/*
    A double-click selects "five". A Shift-press on "two" then keeps the end of "five".
*/
- (void)testAShiftPressExtendsAWordSelectedByADoubleClick
{
    [self showFourLinesInWidth:300.0];

    [self assert:@"{19, 4}" equals:[self selectionAfterPressingAt:[20] modifierFlags:0 clickCount:2]];
    [self assert:@"{5, 18}" equals:[self selectionAfterPressingAt:[5] modifierFlags:CPShiftKeyMask]];
    [self assert:@"{2, 21}" equals:[self selectionAfterPressingAt:[5, 2] modifierFlags:CPShiftKeyMask]];
}

/*
    From "two" to "five", and back.
*/
- (void)testADoubleClickAndADragSelectWholeWords
{
    [self showFourLinesInWidth:300.0];

    [self assert:@"{4, 19}" equals:[self selectionAfterPressingAt:[5, 20] modifierFlags:0 clickCount:2]];

    [textView setSelectedRange:CPMakeRange(34, 0)];
    [self assert:@"{4, 19}" equals:[self selectionAfterPressingAt:[20, 5] modifierFlags:0 clickCount:2]];
}

- (void)testThePointerSelectsOnlySelectableText
{
    [self showFourLinesInWidth:300.0];
    [textView setSelectedRange:CPMakeRange(18, 2)];
    [textView setSelectable:NO];

    [self assert:@"{18, 2}" equals:[self selectionAfterPressingAt:[4, 7] modifierFlags:0]];
    [self assert:@"{18, 2}" equals:[self selectionAfterPressingAt:[4, 7] modifierFlags:CPShiftKeyMask]];
}

- (CPEvent)mouseEventWithType:(CPEventType)aType atCharacter:(int)aCharacter modifierFlags:(unsigned)someFlags clickCount:(int)aClickCount
{
    return [CPEvent mouseEventWithType:aType
                              location:[self windowPointOfCharacter:aCharacter]
                         modifierFlags:someFlags
                             timestamp:0
                          windowNumber:[theWindow windowNumber]
                               context:nil
                           eventNumber:0
                            clickCount:aClickCount
                              pressure:0];
}

/*
    Presses at a character. The pointer stays down.
*/
- (void)pressAtCharacter:(int)aCharacter modifierFlags:(unsigned)someFlags clickCount:(int)aClickCount
{
    [textView mouseDown:[self mouseEventWithType:CPLeftMouseDown atCharacter:aCharacter modifierFlags:someFlags clickCount:aClickCount]];
}

/*
    Only the first line is in view.
*/
- (void)testTheTextScrollsToThePointerWhileItSelects
{
    [self showFourLinesInWidth:300.0];

    var clipView = [[CPClipView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 12.0)];

    [clipView setDocumentView:textView];
    [[theWindow contentView] addSubview:clipView];

    [self assert:@"{4, 14}" equals:[self selectionAfterPressingAt:[4, 18] modifierFlags:0]];
    [self assert:12.0 equals:[clipView bounds].origin.y];
}

/*
    A pointer that is held still sends no events. The text view looks for it again and again, so that the text goes on
    scrolling.
*/
- (void)testTheSelectionFollowsThePointerUntilItIsReleased
{
    [self showFourLinesInWidth:300.0];
    [self pressAtCharacter:4 modifierFlags:0 clickCount:1];

    var timer = textView._scrollingTimer;

    CPApp._currentEvent = [self mouseEventWithType:CPLeftMouseDragged atCharacter:18 modifierFlags:0 clickCount:1];
    [timer fire];
    [self assert:@"{4, 14}" equals:CPStringFromRange([textView selectedRange])];
    [self assertTrue:[timer isValid] message:@"while the pointer is down"];

    [textView mouseUp:nil];
    [self assertFalse:[timer isValid] message:@"after the release"];
    [self assert:@"{4, 14}" equals:CPStringFromRange([textView selectedRange])];
}

- (void)testTheInsertionPointIsHiddenWhileThePointerIsDown
{
    [self showFourLinesInWidth:300.0];

    var titledWindow = [self putTextViewInKeyWindow],
        insertionPoint = textView._caret;

    [self assertTrue:[insertionPoint isBlinking] message:@"at first"];

    [self pressAtCharacter:7 modifierFlags:0 clickCount:1];
    [self assertFalse:[insertionPoint isBlinking] message:@"while the pointer is down"];

    [textView mouseUp:nil];
    [self assertTrue:[insertionPoint isBlinking] message:@"after the release"];

    [titledWindow makeFirstResponder:nil];
}

// MARK: - The contextual menu

- (void)testTheContextualMenuHasTheCommandsOfTheClipboard
{
    var items = [[textView menuForEvent:nil] itemArray],
        actions = [];

    for (var i = 0; i < items.length; i++)
        actions.push([items[i] action]);

    [self assert:[@selector(cut:), @selector(copy:), @selector(paste:)] equals:actions];
}

/*
    The delegate returns no menu, so none opens.
*/
- (void)testARightPressMakesOnlySelectableTextFirstResponder
{
    [textView setDelegate:[[_CPTextViewTestDecidingDelegate alloc] init]];
    [textView setSelectable:NO];

    [textView rightMouseDown:nil];
    [self assertFalse:[theWindow firstResponder] === textView];

    [textView setSelectable:YES];

    [textView rightMouseDown:nil];
    [self assertTrue:[theWindow firstResponder] === textView];
}

// MARK: - Words

/*
    Spaces next to each other are selected together, and a line end alone. Of a range, the words at both ends are
    selected, and all text between them.
*/
- (void)testSelectingByWord
{
    var lineEnds = [@"\n", @"\r"],
        ranges = [CPMakeRange(1, 0), CPMakeRange(3, 0), CPMakeRange(4, 0), CPMakeRange(7, 0), CPMakeRange(8, 0),
                  CPMakeRange(9, 0), CPMakeRange(14, 0), CPMakeRange(1, 5), CPMakeRange(4, 2), CPMakeRange(1, 9)],
        expected = [@"{0, 3}", @"{3, 2}", @"{3, 2}", @"{5, 3}", @"{8, 1}",
                    @"{9, 5}", @"{9, 5}", @"{0, 8}", @"{3, 5}", @"{0, 14}"];

    for (var i = 0; i < lineEnds.length; i++)
    {
        [textView setString:@"one  two" + lineEnds[i] + @"three"];

        for (var j = 0; j < ranges.length; j++)
            [self assert:expected[j]
                  equals:CPStringFromRange([textView selectionRangeForProposedRange:ranges[j] granularity:CPSelectByWord])
                 message:CPStringFromRange(ranges[j])];
    }
}

/*
    The carriage return is at 3, the line feed at 4, and the line separator at 8.
*/
- (void)testSelectingByWordSelectsAnEntireLineTerminator
{
    var ranges = [CPMakeRange(3, 0), CPMakeRange(4, 0), CPMakeRange(8, 0)],
        expected = [@"{3, 2}", @"{3, 2}", @"{8, 1}"];

    [textView setString:@"one\r\ntwo\u2028six"];

    for (var i = 0; i < ranges.length; i++)
        [self assert:expected[i]
              equals:CPStringFromRange([textView selectionRangeForProposedRange:ranges[i] granularity:CPSelectByWord])
             message:CPStringFromRange(ranges[i])];
}

/*
    "well" begins at 5, the hyphen is at 9, the number begins at 17, the tab is at 26, and the last comma at 28. A
    double-click on a punctuation mark or a tab also selects the words next to it.
*/
- (CPString)stringWithPunctuation
{
    return @"say (well-known) 1,000.5 e\tf, no";
}

- (void)testSelectingByWordNextToPunctuation
{
    var ranges = [CPMakeRange(6, 0), CPMakeRange(9, 0), CPMakeRange(15, 0), CPMakeRange(20, 0), CPMakeRange(24, 0),
                  CPMakeRange(26, 0), CPMakeRange(27, 0), CPMakeRange(28, 0), CPMakeRange(32, 0), CPMakeRange(6, 5), CPMakeRange(9, 16)],
        expected = [@"{5, 4}", @"{5, 10}", @"{10, 6}", @"{17, 7}", @"{24, 1}",
                    @"{25, 3}", @"{27, 1}", @"{27, 2}", @"{30, 2}", @"{5, 10}", @"{5, 21}"];

    [textView setString:[self stringWithPunctuation]];

    for (var i = 0; i < ranges.length; i++)
        [self assert:expected[i]
              equals:CPStringFromRange([textView selectionRangeForProposedRange:ranges[i] granularity:CPSelectByWord])
             message:CPStringFromRange(ranges[i])];
}

/*
    The first character of a paragraph counts like any other: a bracket or a tab is not part of the word behind it. The
    text is tried as the first paragraph, after a line feed and after the paragraph separator.
*/
- (void)testSelectingTheFirstWordOfAParagraph
{
    var beginnings = [@"", @"one\n", @"one\u2029"],
        strings = [@"(hello) world", @"\thello", @"a b", @"a-b", @"x"],
        locations = [2, 3, 1, 1, 1],
        expected = [[1, 5], [1, 5], [1, 1], [0, 3], [0, 1]];

    for (var i = 0; i < beginnings.length; i++)
    {
        var start = beginnings[i].length;

        for (var j = 0; j < strings.length; j++)
        {
            [textView setString:beginnings[i] + strings[j]];

            var range = [textView selectionRangeForProposedRange:CPMakeRange(start + locations[j], 0) granularity:CPSelectByWord];

            [self assert:CPStringFromRange(CPMakeRange(start + expected[j][0], expected[j][1]))
                  equals:CPStringFromRange(range)
                 message:strings[j] + " after " + start + " characters"];
        }
    }
}

- (void)testMovingByWordAfterAParagraphSeparator
{
    var backward = @selector(moveWordBackward:);

    [self assert:[@"{4, 0}", @"{0, 0}"] equals:[self selectionsInString:@"one\u2029two" from:CPMakeRange(7, 0) afterCommands:[backward, backward]]];
}

/*
    The line separator is at 3, and the carriage return before "six" at 7.
*/
- (void)testALineAndAParagraphEndBeforeTheirTerminators
{
    var start = CPMakeRange(0, 0),
        toLineEnd = @selector(moveToRightEndOfLine:),
        toParagraphEnd = @selector(moveToEndOfParagraph:);

    [self assert:[@"{3, 0}"] equals:[self selectionsInString:@"one\u2028two\r\nsix" from:start afterCommands:[toLineEnd]]];
    [self assert:[@"{7, 0}"] equals:[self selectionsInString:@"one\u2028two\r\nsix" from:start afterCommands:[toParagraphEnd]]];
    [self assert:[@"{7, 0}"] equals:[self selectionsInString:@"one\u2028two\r\nsix" from:CPMakeRange(5, 0) afterCommands:[toLineEnd]]];
}

/*
    The commands stop at the end of each word on the way forward, and at its start on the way back.
*/
- (void)testMovingByWordNextToPunctuation
{
    var forward = @selector(moveWordForward:),
        backward = @selector(moveWordBackward:),
        string = [self stringWithPunctuation];

    [self assert:[@"{3, 0}", @"{9, 0}", @"{15, 0}", @"{24, 0}", @"{26, 0}", @"{28, 0}", @"{32, 0}"]
          equals:[self selectionsInString:string from:CPMakeRange(0, 0) afterCommands:[forward, forward, forward, forward, forward, forward, forward]]];
    [self assert:[@"{30, 0}", @"{27, 0}", @"{25, 0}", @"{17, 0}", @"{10, 0}", @"{5, 0}", @"{0, 0}"]
          equals:[self selectionsInString:string from:CPMakeRange(32, 0) afterCommands:[backward, backward, backward, backward, backward, backward, backward]]];
}

// MARK: - A new selection

- (void)testASelectionStaysInsideTheText
{
    [textView setSelectedRange:CPMakeRange(10, 100)];
    [self assert:@"{10, 8}" equals:CPStringFromRange([textView selectedRange])];

    [textView setString:@""];
    [textView setSelectedRange:CPMakeRange(3, 2)];
    [self assert:@"{0, 0}" equals:CPStringFromRange([textView selectedRange]) message:@"in an empty text"];
}

- (void)testSelectAllNeedsSelectableText
{
    [textView setSelectedRange:CPMakeRange(3, 6)];

    [textView setSelectable:NO];
    [textView selectAll:nil];
    [self assert:@"{3, 6}" equals:CPStringFromRange([textView selectedRange])];

    [textView setSelectable:YES];
    [textView selectAll:nil];
    [self assert:@"{0, 18}" equals:CPStringFromRange([textView selectedRange])];
}

/*
    The delegate is told when the pointer is released. The typing attributes change only if the selection is another
    one than before the press.
*/
- (void)testASelectionMadeWithThePointerIsReportedOnce
{
    var delegate = [[_CPTextViewTestListeningDelegate alloc] init],
        presses = [[4, 7, 9], [7], [4], [4, 7, 4]],
        expected = [
            [@"typing attributes", @"selection"],
            [@"typing attributes", @"selection"],
            [@"selection"],
            [@"selection"]
        ];

    [self showFourLinesInWidth:300.0];
    [textView setDelegate:delegate];

    for (var i = 0; i < presses.length; i++)
    {
        [textView setSelectedRange:CPMakeRange(4, 0)];
        [delegate setMessages:[]];
        [self selectionAfterPressingAt:presses[i] modifierFlags:0];

        [self assert:expected[i] equals:[delegate messages] message:@"pressed at " + presses[i].join(", ")];
    }
}

/*
    The delegate selects "two", whatever it is asked. While the pointer is down it is not asked.
*/
- (void)testTheDelegateDecidesTheSelection
{
    var delegate = [[_CPTextViewTestSelectingDelegate alloc] init];

    [self showFourLinesInWidth:300.0];
    [delegate setSelection:CPMakeRange(4, 3)];
    [textView setDelegate:delegate];

    [textView setSelectedRange:CPMakeRange(5, 0)];

    [self assert:[@"{0, 0} to {5, 0}"] equals:[delegate requests]];
    [self assert:@"{4, 3}" equals:CPStringFromRange([textView selectedRange])];

    [delegate setRequests:[]];

    [self assert:@"{4, 3}" equals:[self selectionAfterPressingAt:[9, 11, 12] modifierFlags:0]];
    [self assert:[@"{9, 3} to {9, 3}"] equals:[delegate requests] message:@"with the pointer"];
}

/*
    The first half of the text is blue, and the second half red. The first selected character counts. In plain text
    the color of the whole text is shown, and in another view than the first responder the color panel stays as it is.
*/
- (void)testTheColorPanelShowsTheColorAtTheSelection
{
    var colorPanel = [CPColorPanel sharedColorPanel],
        ranges = [CPMakeRange(0, 2), CPMakeRange(10, 2), CPMakeRange(3, 10), CPMakeRange(18, 0)],
        expected = [[CPColor blueColor], [CPColor redColor], [CPColor blueColor], [CPColor redColor]];

    [textView setRichText:YES];
    [textView setTextColor:[CPColor blueColor] range:CPMakeRange(0, 9)];
    [textView setTextColor:[CPColor redColor] range:CPMakeRange(9, 9)];
    [theWindow makeFirstResponder:textView];

    try
    {
        for (var i = 0; i < ranges.length; i++)
        {
            [textView setSelectedRange:ranges[i]];
            [self assert:[expected[i] cssString] equals:[[colorPanel color] cssString] message:CPStringFromRange(ranges[i])];
        }

        [textView setRichText:NO];
        [textView setTextColor:[CPColor greenColor]];
        [textView setTextColor:[CPColor redColor] range:CPMakeRange(0, 3)];
        [textView setSelectedRange:CPMakeRange(0, 2)];
        [self assert:[[CPColor greenColor] cssString] equals:[[colorPanel color] cssString] message:@"in plain text"];

        [theWindow makeFirstResponder:nil];
        [colorPanel setColor:[CPColor whiteColor]];
        [textView setSelectedRange:CPMakeRange(10, 2)];
        [self assert:[[CPColor whiteColor] cssString] equals:[[colorPanel color] cssString] message:@"in another view"];
    }
    finally
    {
        [colorPanel setColor:[CPColor whiteColor]];
    }
}

- (void)testTheColorPanelShowsTheColorOfTheTypingAttributes
{
    var colorPanel = [CPColorPanel sharedColorPanel],
        attributes = [CPDictionary dictionaryWithObject:[CPColor greenColor] forKey:CPForegroundColorAttributeName];

    [textView setRichText:YES];
    [theWindow makeFirstResponder:textView];

    try
    {
        [textView setSelectedRange:CPMakeRange(18, 0)];
        [textView setTypingAttributes:attributes];
        [self assert:[[CPColor greenColor] cssString] equals:[[colorPanel color] cssString]];
    }
    finally
    {
        [colorPanel setColor:[CPColor whiteColor]];
    }
}

// MARK: - Dragging the selection

/*
    The image of a dragged selection holds the lines that are in view. The letters in them that are not
    selected are invisible.

    The text is selected from "two" to "se". The part in view is 30 points high. It first holds the last
    three lines, and then the first two.
*/
- (void)testTheImageOfADraggedSelectionHidesTheTextAroundTheSelection
{
    theWindow = [[_CPTextViewTestDragWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 1024.0, 768.0) styleMask:CPWindowNotSizable];
    [self showFourLinesInWidth:300.0];

    var clipView = [[CPClipView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 30.0)];

    [clipView setDocumentView:textView];
    [[theWindow contentView] addSubview:clipView];
    [textView setSelectedRange:CPMakeRange(4, 27)];

    [clipView setBoundsOrigin:CGPointMake(0.0, 20.0)];
    [self assert:@"four five six//se..." equals:[self dragImageAfterPressingAt:20]];

    [clipView setBoundsOrigin:CGPointMake(0.0, 0.0)];
    [self assert:@"....two three/four five six/" equals:[self dragImageAfterPressingAt:20]];
}

/*
    Presses at a selected character, which starts a drag, and returns the text of the image. A dot
    stands for an invisible letter, and a slash for a line break.
*/
- (CPString)dragImageAfterPressingAt:(int)aCharacter
{
    [self pressAtCharacter:aCharacter modifierFlags:0 clickCount:1];

    var text = [[theWindow draggedView] textStorage],
        result = "";

    for (var i = 0; i < [text length]; i++)
    {
        var color = [text attribute:CPForegroundColorAttributeName atIndex:i effectiveRange:nil];

        result += color && [color alphaComponent] === 0 ? "." : [text string].charAt(i);
    }

    return result.replace(/\n/g, "/");
}

/*
    Shows the four lines in a window that keeps what is to be dragged.
*/
- (void)showFourLinesInDragWindow
{
    theWindow = [[_CPTextViewTestDragWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 1024.0, 768.0) styleMask:CPWindowNotSizable];
    [self showFourLinesInWidth:300.0];
}

/*
    Selects "two" in the first line, presses at a character and releases the pointer. Returns whether that starts a drag.
*/
- (BOOL)selectionIsDraggedAfterPressingAt:(int)aCharacter modifierFlags:(unsigned)someFlags clickCount:(int)aClickCount
{
    [theWindow setDraggedView:nil];
    [textView setSelectedRange:CPMakeRange(4, 3)];
    [self pressAtCharacter:aCharacter modifierFlags:someFlags clickCount:aClickCount];
    [textView mouseUp:nil];

    return [theWindow draggedView] !== nil;
}

/*
    The place after the last selected letter is not on the selection.
*/
- (void)testAPressOnTheSelectionStartsToDragIt
{
    [self showFourLinesInDragWindow];

    var characters = [3, 4, 6, 7],
        expected = [NO, YES, YES, NO];

    for (var i = 0; i < characters.length; i++)
        [self assert:expected[i] equals:[self selectionIsDraggedAfterPressingAt:characters[i] modifierFlags:0 clickCount:1] message:@"at " + characters[i]];

    [self assertFalse:[self selectionIsDraggedAfterPressingAt:5 modifierFlags:CPShiftKeyMask clickCount:1] message:@"with Shift"];
    [self assertFalse:[self selectionIsDraggedAfterPressingAt:5 modifierFlags:0 clickCount:2] message:@"with a double-click"];

    [textView setEditable:NO];
    [self assertTrue:[self selectionIsDraggedAfterPressingAt:5 modifierFlags:0 clickCount:1] message:@"in text that cannot be edited"];

    [textView setSelectable:NO];
    [self assertFalse:[self selectionIsDraggedAfterPressingAt:5 modifierFlags:0 clickCount:1] message:@"in text that cannot be selected"];
}

/*
    The pasteboard has the text with its attributes for a text view, and without them for others. While the text is
    dragged, the pointer does not select.
*/
- (void)testADragCarriesTheSelectedTextAndLeavesItSelected
{
    [self showFourLinesInDragWindow];
    [textView setTextColor:[CPColor redColor] range:CPMakeRange(4, 3)];
    [textView setSelectedRange:CPMakeRange(4, 3)];
    [self pressAtCharacter:5 modifierFlags:0 clickCount:1];

    var pasteboard = [CPPasteboard pasteboardWithName:CPDragPboard],
        text = [CPKeyedUnarchiver unarchiveObjectWithData:[CPData dataWithRawString:[pasteboard stringForType:_CPASPboardType]]];

    [self assert:@"two" equals:[pasteboard stringForType:CPStringPboardType]];
    [self assert:@"two" equals:[text string]];
    [self assert:[[CPColor redColor] cssString] equals:[[text attribute:CPForegroundColorAttributeName atIndex:0 effectiveRange:nil] cssString]];
    [self assertTrue:[theWindow dragSource] === textView];

    [textView mouseDragged:[self mouseEventWithType:CPLeftMouseDragged atCharacter:18 modifierFlags:0 clickCount:1]];
    [textView mouseUp:nil];
    [self assert:@"{4, 3}" equals:CPStringFromRange([textView selectedRange])];
}

/*
    Selects aRange in the four lines, drags it to a character and drops it there. Returns the text and the selection.
    The text has a slash for each line break.

    The text view inserts dropped text only after a moment. Here that happens at once.
*/
- (CPString)textAfterDragging:(CPRange)aRange toCharacter:(int)aCharacter
{
    var draggingInfo = [[_CPTextViewTestDraggingInfo alloc] init],
        savedSetTimeout = global.setTimeout;

    [self setFourLines];
    [textView setSelectedRange:aRange];
    [self pressAtCharacter:aRange.location modifierFlags:0 clickCount:1];

    [draggingInfo setDraggingPasteboard:[CPPasteboard pasteboardWithName:CPDragPboard]];
    [draggingInfo setDraggingLocation:[self windowPointOfCharacter:aCharacter]];
    [textView draggingUpdated:draggingInfo];

    global.setTimeout = function(aFunction) { aFunction(); };

    try
    {
        [textView performDragOperation:draggingInfo];
    }
    finally
    {
        global.setTimeout = savedSetTimeout;
    }

    return [textView string].replace(/\n/g, "/") + " " + CPStringFromRange([textView selectedRange]);
}

/*
    "two " is dragged. The insertion point stands behind the dropped text.
*/
- (void)testDroppedTextMovesToItsNewPlace
{
    [self showFourLinesInDragWindow];

    var two = CPMakeRange(4, 4);

    [self assert:@"two one three/four five six//seven {4, 0}" equals:[self textAfterDragging:two toCharacter:0]];
    [self assert:@"one three/two four five six//seven {14, 0}" equals:[self textAfterDragging:two toCharacter:14]];
    [self assert:@"one three/four five six/two /seven {28, 0}" equals:[self textAfterDragging:two toCharacter:28] message:@"on the empty line"];
    [self assert:@"one three/four five six//seventwo  {34, 0}" equals:[self textAfterDragging:two toCharacter:34] message:@"at the end of the text"];
    [self assert:@"one two three/four five six//seven {5, 0}" equals:[self textAfterDragging:two toCharacter:5] message:@"on the selection itself"];
}

- (void)testTextThatCannotBeEditedStaysWhenItIsDropped
{
    [self showFourLinesInDragWindow];
    [textView setEditable:NO];
    [self textAfterDragging:CPMakeRange(4, 4) toCharacter:0];

    [self assert:@"one two three\nfour five six\n\nseven" equals:[textView string]];
}

// MARK: - Deleting

/*
    Selects aRange in the four lines, sends the command, and returns the text and the selection.
    The text has a slash for each line break.
*/
- (CPString)textAfter:(SEL)aCommand withSelection:(CPRange)aRange
{
    [self setFourLines];
    [textView setSelectedRange:aRange];
    [textView performSelector:aCommand withObject:nil];

    return [textView string].replace(/\n/g, "/") + " " + CPStringFromRange([textView selectedRange]);
}

/*
    At the end of a line or paragraph, the command deletes the line break.
*/
- (void)testDeletingToTheEndOfALineOrParagraph
{
    var commands = [@selector(deleteToEndOfParagraph:), @selector(deleteToEndOfLine:)];

    for (var i = 0; i < commands.length; i++)
    {
        [self assert:@"one t/four five six//seven {5, 0}" equals:[self textAfter:commands[i] withSelection:CPMakeRange(5, 0)]];
        [self assert:@"one two threefour five six//seven {13, 0}" equals:[self textAfter:commands[i] withSelection:CPMakeRange(13, 0)]];
        [self assert:@"one two three///seven {14, 0}" equals:[self textAfter:commands[i] withSelection:CPMakeRange(14, 0)]];
        [self assert:@"one two three/four five six/seven {28, 0}" equals:[self textAfter:commands[i] withSelection:CPMakeRange(28, 0)]];
        [self assert:@"one two three/four five six//seven {34, 0}" equals:[self textAfter:commands[i] withSelection:CPMakeRange(34, 0)]];
    }
}

/*
    At the start of a line or paragraph, the command deletes nothing.
*/
- (void)testDeletingToTheStartOfALineOrParagraph
{
    var commands = [@selector(deleteToBeginningOfParagraph:), @selector(deleteToBeginningOfLine:)];

    for (var i = 0; i < commands.length; i++)
    {
        [self assert:@"one two three/four five six//seven {0, 0}" equals:[self textAfter:commands[i] withSelection:CPMakeRange(0, 0)]];
        [self assert:@"wo three/four five six//seven {0, 0}" equals:[self textAfter:commands[i] withSelection:CPMakeRange(5, 0)]];
        [self assert:@"/four five six//seven {0, 0}" equals:[self textAfter:commands[i] withSelection:CPMakeRange(13, 0)]];
        [self assert:@"one two three/four five six//seven {14, 0}" equals:[self textAfter:commands[i] withSelection:CPMakeRange(14, 0)]];
        [self assert:@"one two three/four five six//seven {28, 0}" equals:[self textAfter:commands[i] withSelection:CPMakeRange(28, 0)]];
        [self assert:@"one two three/four five six// {29, 0}" equals:[self textAfter:commands[i] withSelection:CPMakeRange(34, 0)]];
    }
}

- (void)testDeletingToTheStartOfAnEmptyLastLineLeavesTheLineAbove
{
    [textView setString:@"one\n"];
    [textView setSelectedRange:CPMakeRange(4, 0)];
    [textView deleteToBeginningOfLine:nil];

    [self assert:@"one\n" equals:[textView string]];
}

- (void)testDeletingInAnEmptyTextLeavesItEmpty
{
    var commands = [self deleteCommands];

    for (var i = 0; i < commands.length; i++)
    {
        [textView setString:@""];
        [textView performSelector:commands[i] withObject:nil];

        [self assert:@"" equals:[textView string]];
    }
}

- (void)testDeletingAWordBackward
{
    var command = @selector(deleteWordBackward:);

    [self assert:@"one two three/four five six//seven {0, 0}" equals:[self textAfter:command withSelection:CPMakeRange(0, 0)]];
    [self assert:@"one wo three/four five six//seven {4, 0}" equals:[self textAfter:command withSelection:CPMakeRange(5, 0)]];
    [self assert:@"one three/four five six//seven {4, 0}" equals:[self textAfter:command withSelection:CPMakeRange(8, 0)]];
    [self assert:@"one two /four five six//seven {8, 0}" equals:[self textAfter:command withSelection:CPMakeRange(13, 0)]];
    [self assert:@"one two four five six//seven {8, 0}" equals:[self textAfter:command withSelection:CPMakeRange(14, 0)]];
    [self assert:@"one two three/four five /seven {24, 0}" equals:[self textAfter:command withSelection:CPMakeRange(28, 0)]];
    [self assert:@"one two three/four five six// {29, 0}" equals:[self textAfter:command withSelection:CPMakeRange(34, 0)]];
}

- (void)testDeletingAWordForward
{
    var command = @selector(deleteWordForward:);

    [self assert:@" two three/four five six//seven {0, 0}" equals:[self textAfter:command withSelection:CPMakeRange(0, 0)]];
    [self assert:@"one three/four five six//seven {3, 0}" equals:[self textAfter:command withSelection:CPMakeRange(3, 0)]];
    [self assert:@"one t three/four five six//seven {5, 0}" equals:[self textAfter:command withSelection:CPMakeRange(5, 0)]];
    [self assert:@"one two three five six//seven {13, 0}" equals:[self textAfter:command withSelection:CPMakeRange(13, 0)]];
    [self assert:@"one two three/four five six/ {28, 0}" equals:[self textAfter:command withSelection:CPMakeRange(28, 0)]];
    [self assert:@"one two three/four five six//seven {34, 0}" equals:[self textAfter:command withSelection:CPMakeRange(34, 0)]];
}

/*
    The end of a word with one letter left, and a word that has only one letter.
*/
- (void)testDeletingTheLastLetterOfAWordForwardLeavesTheNextWord
{
    [self assert:@"one tw three/four five six//seven {6, 0}" equals:[self textAfter:@selector(deleteWordForward:) withSelection:CPMakeRange(6, 0)]];

    [textView setString:@"I am"];
    [textView setSelectedRange:CPMakeRange(0, 0)];
    [textView deleteWordForward:nil];

    [self assert:@" am" equals:[textView string]];
}

- (CPArray)deleteCommands
{
    return [
        @selector(deleteToEndOfParagraph:), @selector(deleteToEndOfLine:), @selector(deleteToBeginningOfParagraph:),
        @selector(deleteToBeginningOfLine:), @selector(deleteWordBackward:), @selector(deleteWordForward:)
    ];
}

- (void)testEveryDeleteCommandDeletesTheSelectedText
{
    var commands = [self deleteCommands];

    for (var i = 0; i < commands.length; i++)
        [self assert:@"one  three/four five six//seven {4, 0}" equals:[self textAfter:commands[i] withSelection:CPMakeRange(4, 3)] message:CPStringFromSelector(commands[i])];
}

- (void)testTheKeysThatDelete
{
    // "Delete" on the keyboard sends CPDeleteCharacter, and forward delete CPDeleteFunctionKey.
    var presses = [
        [CPDeleteCharacter, 0, 5, @"one wo three/four five six//seven {4, 0}"],
        [@"h", CPControlKeyMask, 5, @"one wo three/four five six//seven {4, 0}"],
        [CPDeleteFunctionKey, 0, 5, @"one to three/four five six//seven {5, 0}"],
        [@"d", CPControlKeyMask, 5, @"one to three/four five six//seven {5, 0}"],
        [CPDeleteCharacter, CPAlternateKeyMask, 8, @"one three/four five six//seven {4, 0}"],
        [CPDeleteFunctionKey, CPAlternateKeyMask, 5, @"one t three/four five six//seven {5, 0}"],
        [CPDeleteCharacter, CPCommandKeyMask, 5, @"wo three/four five six//seven {0, 0}"],
        [@"k", CPControlKeyMask, 5, @"one t/four five six//seven {5, 0}"]
    ];

    for (var i = 0; i < presses.length; i++)
    {
        var selection = [self selectionFrom:CPMakeRange(presses[i][2], 0) afterKey:presses[i][0] modifierFlags:presses[i][1]];

        [self assert:presses[i][3] equals:[textView string].replace(/\n/g, "/") + " " + selection];
    }
}

/*
    The word to delete starts from the insertion point that Undo restored, not from the place
    where the undone text ended.
*/
- (void)testDeletingAWordAfterUndoDeletesOnlyThatWord
{
    var undoManager = [theWindow undoManager];

    [textView setString:@"one two three"];
    [textView setSelectedRange:CPMakeRange(7, 0)];
    [undoManager removeAllActions];
    [textView insertText:@" and more"];
    [undoManager undo];
    [textView deleteWordBackward:nil];

    [self assert:@"one  three" equals:[textView string]];
}

- (void)testUndoOfADeletedWordSelectsTheWord
{
    var undoManager = [theWindow undoManager];

    [self setFourLines];
    [textView setSelectedRange:CPMakeRange(13, 0)];
    [undoManager removeAllActions];
    [textView deleteWordBackward:nil];
    [undoManager undo];

    [self assert:@"one two three\nfour five six\n\nseven" equals:[textView string]];
    [self assert:@"{8, 5}" equals:CPStringFromRange([textView selectedRange])];
}

/*
    The delegate is asked once, for the text that goes. If it refuses, the insertion point stays,
    and the delegate has heard of no selection that the user did not make.
*/
- (void)testADelegateThatRefusesADeletionLeavesTheTextAndTheSelection
{
    var delegate = [[_CPTextViewTestRefusingDelegate alloc] init];

    [self setFourLines];
    [textView setSelectedRange:CPMakeRange(5, 0)];
    [textView setDelegate:delegate];
    [textView deleteToEndOfParagraph:nil];

    [self assert:[@"{5, 8}"] equals:[delegate refusedRanges]];
    [self assert:0 equals:[delegate selectionChangeCount]];
    [self assert:@"one two three\nfour five six\n\nseven" equals:[textView string]];
    [self assert:@"{5, 0}" equals:CPStringFromRange([textView selectedRange])];
}

/*
    Backspace at the start of the text and forward delete at its end have nothing to delete. The
    change that was undone before can still be redone.
*/
- (void)testDeletingNothingIsNoChange
{
    var undoManager = [theWindow undoManager];

    [self setFourLines];
    [textView setSelectedRange:CPMakeRange(0, 0)];
    [undoManager removeAllActions];
    [textView insertText:@"x"];
    [undoManager undo];
    [delegateSpy reset];
    [delegateSpy selector:@selector(textDidChange:) times:0];

    [textView deleteBackward:nil];
    [textView setSelectedRange:CPMakeRange(34, 0)];
    [textView deleteForward:nil];

    [delegateSpy verifyThatAllExpectationsHaveBeenMet];
    [self assertTrue:[undoManager canRedo]];
}

// MARK: - Typing and deleting

/*
    Each line has the selection, the change and the result. Undo brings back the text and the selection, and Redo the
    result.
*/
- (void)testUndoAndRedoOfTypingAndDeleting
{
    var undoManager = [theWindow undoManager],
        typeLetter = function() { [textView insertText:@"x"]; },
        deleteBackward = function() { [textView deleteBackward:nil]; },
        deleteForward = function() { [textView deleteForward:nil]; },
        deleteSelection = function() { [textView delete:nil]; },
        changes = [
            [CPMakeRange(5, 0), typeLetter, @"one txwo three/four five six//seven {6, 0}"],
            [CPMakeRange(4, 3), typeLetter, @"one x three/four five six//seven {5, 0}"],
            [CPMakeRange(5, 0), deleteBackward, @"one wo three/four five six//seven {4, 0}"],
            [CPMakeRange(4, 3), deleteBackward, @"one  three/four five six//seven {4, 0}"],
            [CPMakeRange(5, 0), deleteForward, @"one to three/four five six//seven {5, 0}"],
            [CPMakeRange(4, 3), deleteForward, @"one  three/four five six//seven {4, 0}"],
            [CPMakeRange(4, 3), deleteSelection, @"one  three/four five six//seven {4, 0}"]
        ];

    for (var i = 0; i < changes.length; i++)
    {
        [self setFourLines];
        [textView setSelectedRange:CPMakeRangeCopy(changes[i][0])];
        [undoManager removeAllActions];

        changes[i][1]();
        [self assert:changes[i][2] equals:[self textAndSelection] message:@"change " + i];

        [undoManager undo];
        [self assert:@"one two three/four five six//seven " + CPStringFromRange(changes[i][0]) equals:[self textAndSelection] message:@"Undo of change " + i];

        [undoManager redo];
        [self assert:changes[i][2] equals:[self textAndSelection] message:@"Redo of change " + i];
    }
}

- (void)testTheCommandsThatInsertATabOrALineBreak
{
    var tabCommands = [@selector(insertTab:), @selector(insertTabIgnoringFieldEditor:)],
        lineBreakCommands = [@selector(insertNewline:), @selector(insertLineBreak:), @selector(insertNewlineIgnoringFieldEditor:)];

    for (var i = 0; i < tabCommands.length; i++)
        [self assert:@"one \t three/four five six//seven {5, 0}" equals:[self textAfter:tabCommands[i] withSelection:CPMakeRange(4, 3)] message:CPStringFromSelector(tabCommands[i])];

    for (var i = 0; i < lineBreakCommands.length; i++)
        [self assert:@"one / three/four five six//seven {5, 0}" equals:[self textAfter:lineBreakCommands[i] withSelection:CPMakeRange(4, 3)] message:CPStringFromSelector(lineBreakCommands[i])];
}

- (void)testInsertedTextKeepsItsAttributesOnlyInRichText
{
    var settings = [YES, NO];

    for (var i = 0; i < settings.length; i++)
    {
        [textView setRichText:settings[i]];
        [textView setString:@"one two"];
        [textView setSelectedRange:CPMakeRange(4, 0)];
        [textView insertText:[[CPAttributedString alloc] initWithString:@"red " attributes:@{CPForegroundColorAttributeName: [CPColor redColor]}]];

        [self assert:@"one red two {8, 0}" equals:[self textAndSelection]];
        [self assert:settings[i] equals:!![[self colorOfCharacterAtIndex:4] isEqual:[CPColor redColor]] message:settings[i] ? @"rich text" : @"plain text"];
    }
}

/*
    Superscript applies to the letters that are typed next, until the insertion point goes elsewhere or text is deleted.
*/
- (void)testTheTypingAttributesStayWhileTypingAndFollowTheTextAfterADeletion
{
    [self setFourLines];
    [textView setSelectedRange:CPMakeRange(5, 0)];
    [textView superscript:nil];

    [textView insertText:@"x"];
    [self assert:1 equals:[[textView textStorage] attribute:CPSuperscriptAttributeName atIndex:5 effectiveRange:nil]];
    [self assert:1 equals:[[textView typingAttributes] objectForKey:CPSuperscriptAttributeName] message:@"after typing"];

    [textView deleteBackward:nil];
    [self assertTrue:([[textView typingAttributes] objectForKey:CPSuperscriptAttributeName] == nil) message:@"after deleting"];
}

- (void)testAnObserverIsToldOfEachChangeOnce
{
    var observer = [[_CPTextViewTestObserver alloc] init];

    [textView setString:@"one two"];
    [textView setSelectedRange:CPMakeRange(7, 0)];
    [textView addObserver:observer forKeyPath:@"objectValue" options:CPKeyValueObservingOptionNew context:nil];

    [textView insertText:@"x"];
    [textView deleteBackward:nil];
    [textView deleteWordBackward:nil];
    [textView removeObserver:observer forKeyPath:@"objectValue"];

    [self assert:[@"one twox", @"one two", @"one "] equals:[observer values]];
}

- (void)testADelegateThatRefusesAnInsertionLeavesTheTextAndTheSelection
{
    var delegate = [[_CPTextViewTestRefusingDelegate alloc] init],
        undoManager = [theWindow undoManager];

    [self setFourLines];
    [textView setSelectedRange:CPMakeRange(4, 3)];
    [undoManager removeAllActions];
    [textView setDelegate:delegate];
    [textView insertText:@"x"];

    [self assert:[@"{4, 3}"] equals:[delegate refusedRanges]];
    [self assert:0 equals:[delegate selectionChangeCount]];
    [self assert:@"one two three/four five six//seven {4, 3}" equals:[self textAndSelection]];
    [self assertFalse:[undoManager canUndo]];
}

/*
    The delegate is asked before the first change after the text view became first responder.
*/
- (void)testNothingChangesIfTheDelegateDoesNotLetEditingBegin
{
    var commands = [@selector(insertTab:), @selector(deleteBackward:), @selector(deleteForward:), @selector(deleteWordBackward:)];

    [self setFourLines];
    [textView setSelectedRange:CPMakeRange(5, 0)];
    [textView setDelegate:[[_CPTextViewTestIdleDelegate alloc] init]];
    [theWindow makeFirstResponder:textView];

    for (var i = 0; i < commands.length; i++)
    {
        [textView performSelector:commands[i] withObject:nil];
        [self assert:@"one two three/four five six//seven {5, 0}" equals:[self textAndSelection] message:CPStringFromSelector(commands[i])];
    }

    [theWindow makeFirstResponder:nil];
}

/*
    Only one line is in view, at first the first one. The change is in the second line.
*/
- (void)testTypingAndDeletingScrollToTheInsertionPoint
{
    [self showFourLinesInWidth:300.0];

    var clipView = [[CPClipView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 12.0)],
        commands = [@selector(insertTab:), @selector(deleteBackward:), @selector(deleteForward:), @selector(deleteToEndOfParagraph:)];

    [clipView setDocumentView:textView];
    [[theWindow contentView] addSubview:clipView];

    for (var i = 0; i < commands.length; i++)
    {
        [self setFourLines];
        [textView setSelectedRange:CPMakeRange(20, 0)];
        [clipView setBoundsOrigin:CGPointMake(0.0, 0.0)];
        [textView performSelector:commands[i] withObject:nil];

        [self assert:12.0 equals:[clipView bounds].origin.y message:CPStringFromSelector(commands[i])];
    }
}

// MARK: - Fonts, colors and styles

/*
    Returns the value of an attribute for each character, and a dash for a character without it.
*/
- (CPString)valuesOfAttribute:(CPString)aName
{
    var storage = [textView textStorage],
        values = [];

    for (var i = 0; i < [storage length]; i++)
    {
        var value = [storage attribute:aName atIndex:i effectiveRange:nil];

        values.push(value == nil ? @"-" : value);
    }

    return values.join(@" ");
}

- (CPString)fontSizesOfText
{
    var sizes = [];

    for (var i = 0; i < [[textView textStorage] length]; i++)
        sizes.push([self fontSizeOfCharacterAtIndex:i]);

    return sizes.join(@" ");
}

/*
    Returns one letter for each character: "r" if it is red, "b" if it is blue, and a dash if it has no color.
*/
- (CPString)colorsOfText
{
    var colors = @"";

    for (var i = 0; i < [[textView textStorage] length]; i++)
    {
        var color = [self colorOfCharacterAtIndex:i];

        if (!color)
            colors += @"-";
        else
            colors += [color isEqual:[CPColor redColor]] ? @"r" : ([color isEqual:[CPColor blueColor]] ? @"b" : @"?");
    }

    return colors;
}

/*
    Seven characters with a superscript level and a baseline offset: two without, two with 1, and three with -1. The
    second character to the sixth are selected.
*/
- (void)setTextWithLevels
{
    [textView setRichText:YES];
    [textView setString:@"one two"];

    var storage = [textView textStorage];

    [storage setAttributes:@{} range:CPMakeRange(0, 7)];
    [storage addAttributes:@{CPSuperscriptAttributeName: 1, CPBaselineOffsetAttributeName: 1} range:CPMakeRange(2, 2)];
    [storage addAttributes:@{CPSuperscriptAttributeName: -1, CPBaselineOffsetAttributeName: -1} range:CPMakeRange(4, 3)];

    [textView setSelectedRange:CPMakeRange(1, 5)];
}

/*
    Returns the superscript levels of the characters, and after a comma their baseline offsets.
*/
- (CPString)levelsOfText
{
    return [self valuesOfAttribute:CPSuperscriptAttributeName] + @", " + [self valuesOfAttribute:CPBaselineOffsetAttributeName];
}

- (void)testTheBaselineCommandsChangeEachRunFromItsOwnLevel
{
    var undoManager = [theWindow undoManager],
        levels = @"- - 1 1 -1 -1 -1",
        changes = [
            [@selector(superscript:), @"- 1 2 2 - - -1, " + levels],
            [@selector(subscript:), @"- -1 - - -2 -2 -1, " + levels],
            [@selector(raiseBaseline:), levels + @", - 1 2 2 - - -1"],
            [@selector(lowerBaseline:), levels + @", - -1 - - -2 -2 -1"],
            [@selector(unscript:), @"- - - - - - -1, - - - - - - -1"]
        ];

    for (var i = 0; i < changes.length; i++)
    {
        var message = CPStringFromSelector(changes[i][0]);

        [self setTextWithLevels];
        [undoManager removeAllActions];

        [textView performSelector:changes[i][0] withObject:nil];
        [self assert:changes[i][1] equals:[self levelsOfText] message:message];

        [textView setSelectedRange:CPMakeRange(0, 0)];
        [undoManager undo];
        [self assert:levels + @", " + levels equals:[self levelsOfText] message:@"Undo of " + message];
        [self assert:@"{1, 5}" equals:CPStringFromRange([textView selectedRange]) message:@"Undo of " + message];

        [undoManager redo];
        [self assert:changes[i][1] equals:[self levelsOfText] message:@"Redo of " + message];
    }
}

- (void)testTheBaselineCommandsWithoutASelectionApplyToTheTextTypedNext
{
    var undoManager = [theWindow undoManager],
        delegate = [[_CPTextViewTestListeningDelegate alloc] init],
        commands = [@selector(superscript:), @selector(superscript:), @selector(subscript:), @selector(subscript:),
                    @selector(subscript:), @selector(raiseBaseline:), @selector(lowerBaseline:), @selector(unscript:)],
        expected = [@"1 -", @"2 -", @"1 -", @"- -", @"-1 -", @"-1 1", @"-1 -", @"- -"],
        expectedMessages = [];

    [self setTextWithLevels];
    [textView setSelectedRange:CPMakeRange(1, 0)];
    [textView setDelegate:delegate];
    [undoManager removeAllActions];

    for (var i = 0; i < commands.length; i++)
    {
        [textView performSelector:commands[i] withObject:nil];

        var attributes = [textView typingAttributes],
            level = [attributes objectForKey:CPSuperscriptAttributeName] || @"-",
            offset = [attributes objectForKey:CPBaselineOffsetAttributeName] || @"-";

        [self assert:expected[i] equals:level + @" " + offset message:@"command " + i];
        expectedMessages.push(@"typing attributes");
    }

    [self assert:expectedMessages equals:[delegate messages]];
    [self assert:@"- - 1 1 -1 -1 -1, - - 1 1 -1 -1 -1" equals:[self levelsOfText]];
    [self assertFalse:[undoManager canUndo]];
}

/*
    Copy Style takes the style of a character without a level. Paste Style would therefore remove the levels.
*/
- (void)testTheCharacterCommandsNeedEditableRichTextAndTheConsentOfTheDelegate
{
    var undoManager = [theWindow undoManager],
        delegate = [[_CPTextViewTestRefusingDelegate alloc] init],
        commands = [@selector(superscript:), @selector(subscript:), @selector(unscript:), @selector(raiseBaseline:),
                    @selector(lowerBaseline:), @selector(pasteFont:)],
        reasons = [@"plain text", @"text that cannot be edited", @"the delegate refuses"],
        expectedRanges = [];

    [self setTextWithLevels];
    [textView copyFont:nil];
    [undoManager removeAllActions];

    for (var i = 0; i < reasons.length; i++)
    {
        [textView setRichText:i !== 0];
        [textView setEditable:i !== 1];
        [textView setDelegate:i === 2 ? delegate : nil];

        for (var j = 0; j < commands.length; j++)
        {
            [textView performSelector:commands[j] withObject:nil];
            [self assert:@"- - 1 1 -1 -1 -1, - - 1 1 -1 -1 -1" equals:[self levelsOfText] message:CPStringFromSelector(commands[j]) + @", " + reasons[i]];
        }
    }

    for (var i = 0; i < commands.length; i++)
        expectedRanges.push(@"{1, 5}");

    [self assert:expectedRanges equals:[delegate refusedRanges]];
    [self assertFalse:[undoManager canUndo]];
}

- (void)testWhatTheDelegateIsToldOfANewStyle
{
    var commands = [
        [@selector(superscript:), [@"text"]],
        [@selector(unscript:), [@"text"]],
        [@selector(pasteFont:), [@"text"]],
        [@selector(alignCenter:), [@"typing attributes", @"text"]]
    ];

    for (var i = 0; i < commands.length; i++)
    {
        var delegate = [[_CPTextViewTestListeningDelegate alloc] init];

        [self setTextWithLevels];
        [textView copyFont:nil];
        [textView setDelegate:delegate];
        [textView performSelector:commands[i][0] withObject:nil];

        [self assert:commands[i][1] equals:[delegate messages] message:CPStringFromSelector(commands[i][0])];
    }
}

/*
    The first word is large. The style replaces an underline and a small font, and an attachment at the end stays.
*/
- (void)testPasteStyleReplacesTheStyleOfEachRunAndKeepsAnAttachment
{
    var undoManager = [theWindow undoManager],
        storage = [textView textStorage],
        view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 10.0)];

    [textView setRichText:YES];
    [textView setString:@"one two "];
    [storage setAttributes:@{CPFontAttributeName: [CPFont fontWithName:@"Arial" size:10.0]} range:CPMakeRange(0, 8)];
    [storage addAttribute:CPFontAttributeName value:[CPFont fontWithName:@"Arial" size:20.0] range:CPMakeRange(0, 3)];
    [storage addAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleSingle range:CPMakeRange(4, 2)];
    [storage appendAttributedString:[CPTextStorage attributedStringWithAttachment:view]];

    [textView setSelectedRange:CPMakeRange(0, 3)];
    [textView copyFont:nil];
    [textView setSelectedRange:CPMakeRange(4, 5)];
    [undoManager removeAllActions];

    [textView pasteFont:nil];
    [self assert:@"20 20 20 10 20 20 20 20 20" equals:[self fontSizesOfText]];
    [self assert:@"- - - - - - - - -" equals:[self valuesOfAttribute:CPUnderlineStyleAttributeName]];
    [self assert:view same:[storage attribute:_CPAttachmentView atIndex:8 effectiveRange:nil]];

    // The attachment had no font, and takes that of the text view, which has 12 points.
    [undoManager undo];
    [self assert:@"20 20 20 10 10 10 10 10 12" equals:[self fontSizesOfText] message:@"after Undo"];
    [self assert:@"- - - - 1 1 - - -" equals:[self valuesOfAttribute:CPUnderlineStyleAttributeName] message:@"after Undo"];
    [self assert:view same:[storage attribute:_CPAttachmentView atIndex:8 effectiveRange:nil] message:@"after Undo"];
}

- (void)testCopyStyleLeavesOutTheAttachmentAndTheParagraphStyle
{
    var storage = [textView textStorage],
        view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 10.0)];

    [textView setRichText:YES];
    [textView setString:@"one"];
    [storage setAttributes:@{} range:CPMakeRange(0, 3)];
    [storage appendAttributedString:[CPTextStorage attributedStringWithAttachment:view]];

    [textView setSelectedRange:CPMakeRange(3, 1)];
    [textView alignCenter:nil];
    [textView superscript:nil];
    [textView copyFont:nil];

    var data = [[CPPasteboard pasteboardWithName:CPFontPboard] dataForType:CPFontPboardType];

    [self assert:[CPSuperscriptAttributeName] equals:[[CPKeyedUnarchiver unarchiveObjectWithData:data] allKeys]];
}

- (void)testAFontChangeKeepsTheDifferencesBetweenTheFontsOfTheSelection
{
    var undoManager = [theWindow undoManager],
        storage = [textView textStorage],
        panel = [[_CPTextViewTestBiggerFontSender alloc] init];

    [textView setRichText:YES];
    [textView setString:@"one two"];
    [storage addAttribute:CPFontAttributeName value:[CPFont fontWithName:@"Arial" size:10.0] range:CPMakeRange(0, 3)];
    [storage addAttribute:CPFontAttributeName value:[CPFont fontWithName:@"Arial" size:20.0] range:CPMakeRange(3, 4)];
    [textView setSelectedRange:CPMakeRange(1, 4)];
    [undoManager removeAllActions];

    [textView changeFont:panel];
    [self assert:@"10 11 11 21 21 20 20" equals:[self fontSizesOfText]];

    [undoManager undo];
    [self assert:@"10 10 10 20 20 20 20" equals:[self fontSizesOfText] message:@"after Undo"];
    [self assertFalse:[undoManager canUndo] message:@"the change is one step"];

    [undoManager redo];
    [self assert:@"10 11 11 21 21 20 20" equals:[self fontSizesOfText] message:@"after Redo"];
}

/*
    Each command gives the first word the attributes that the second one had before. The second word changes once, too.
*/
- (void)testACommandChangesEachRunOnceIfItBecomesEqualToTheNextOne
{
    var storage = [textView textStorage],
        small = [CPFont fontWithName:@"Arial" size:12.0],
        large = [CPFont fontWithName:@"Arial" size:13.0],
        commands = [@selector(superscript:), @selector(raiseBaseline:)],
        names = [CPSuperscriptAttributeName, CPBaselineOffsetAttributeName];

    [textView setRichText:YES];
    [textView setString:@"onetwo"];
    [storage setAttributes:@{CPFontAttributeName: small} range:CPMakeRange(0, 3)];
    [storage setAttributes:@{CPFontAttributeName: large} range:CPMakeRange(3, 3)];
    [textView setSelectedRange:CPMakeRange(0, 6)];

    [textView changeFont:[[_CPTextViewTestBiggerFontSender alloc] init]];
    [self assert:@"13 13 13 14 14 14" equals:[self fontSizesOfText]];

    for (var i = 0; i < commands.length; i++)
    {
        [storage setAttributes:@{} range:CPMakeRange(0, 6)];
        [storage addAttribute:names[i] value:1 range:CPMakeRange(3, 3)];
        [textView performSelector:commands[i] withObject:nil];
        [self assert:@"1 1 1 2 2 2" equals:[self valuesOfAttribute:names[i]] message:CPStringFromSelector(commands[i])];
    }
}

/*
    The storage tells its delegate of one change, although the selected text has three levels.
*/
- (void)testABaselineCommandIsOneChangeOfTheTextStorage
{
    var commands = [@selector(superscript:), @selector(lowerBaseline:), @selector(unscript:)];

    for (var i = 0; i < commands.length; i++)
    {
        var delegate = [[_CPTextViewTestStorageDelegate alloc] init];

        [self setTextWithLevels];
        [[textView textStorage] setDelegate:delegate];
        [textView performSelector:commands[i] withObject:nil];
        [[textView textStorage] setDelegate:nil];

        [self assert:1 equals:[delegate changeCount] message:CPStringFromSelector(commands[i])];
    }
}

- (void)testAFontChangeInPlainTextChangesAllOfTheText
{
    var undoManager = [theWindow undoManager];

    [textView setString:@"one two"];
    [textView setFont:[CPFont fontWithName:@"Arial" size:10.0]];
    [textView setSelectedRange:CPMakeRange(1, 2)];
    [undoManager removeAllActions];

    [textView changeFont:[[_CPTextViewTestBiggerFontSender alloc] init]];
    [self assert:@"11 11 11 11 11 11 11" equals:[self fontSizesOfText]];
    [self assert:11.0 equals:[[textView font] size]];

    [undoManager undo];
    [self assert:@"10 10 10 10 10 10 10" equals:[self fontSizesOfText] message:@"after Undo"];
    [self assert:10.0 equals:[[textView font] size] message:@"after Undo"];

    [undoManager redo];
    [self assert:@"11 11 11 11 11 11 11" equals:[self fontSizesOfText] message:@"after Redo"];
}

- (void)testTheColorOfARange
{
    var undoManager = [theWindow undoManager];

    [textView setRichText:YES];
    [textView setString:@"one two"];
    [textView setTextColor:[CPColor blueColor]];
    [undoManager removeAllActions];

    [textView setTextColor:[CPColor redColor] range:CPMakeRange(1, 2)];
    [self assert:@"brrbbbb" equals:[self colorsOfText]];

    [undoManager undo];
    [self assert:@"bbbbbbb" equals:[self colorsOfText] message:@"after Undo"];

    [undoManager redo];
    [self assert:@"brrbbbb" equals:[self colorsOfText] message:@"after Redo"];

    [textView setTextColor:nil range:CPMakeRange(1, 2)];
    [self assert:@"b--bbbb" equals:[self colorsOfText] message:@"without a color"];
}

- (void)testTheColorOfTheTextTypedNext
{
    var panel = [[_CPTextViewTestColorSender alloc] init];

    [textView setRichText:YES];
    [textView setString:@"one two"];
    [textView setTextColor:[CPColor blueColor]];

    [self assertTrue:[[textView textColor] isEqual:[CPColor blueColor]]];
    [self assertTrue:[[[textView typingAttributes] objectForKey:CPForegroundColorAttributeName] isEqual:[CPColor blueColor]]];

    [panel setColor:[CPColor redColor]];
    [textView setSelectedRange:CPMakeRange(3, 0)];
    [textView changeColor:panel];
    [self assert:@"bbbbbbb" equals:[self colorsOfText]];

    [textView insertText:@"x"];
    [self assert:@"bbbrbbbb" equals:[self colorsOfText]];
}

/*
    The text at the start of the selection decides whether the underline is added or removed.
*/
- (void)testUnderlineChangesOnlyTheSelection
{
    var delegate = [[_CPTextViewTestRefusingDelegate alloc] init],
        changes = [
            [CPMakeRange(1, 3), @"- 1 1 1 - - -"],
            [CPMakeRange(3, 3), @"- 1 1 - - - -"],
            [CPMakeRange(0, 3), @"1 1 1 - - - -"]
        ];

    [textView setRichText:YES];
    [textView setString:@"one two"];

    for (var i = 0; i < changes.length; i++)
    {
        [textView setSelectedRange:changes[i][0]];
        [textView underline:nil];
        [self assert:changes[i][1] equals:[self valuesOfAttribute:CPUnderlineStyleAttributeName] message:@"change " + i];
    }

    [textView setSelectedRange:CPMakeRange(4, 2)];
    [textView setDelegate:delegate];
    [textView underline:nil];
    [self assert:[@"{4, 2}"] equals:[delegate refusedRanges]];
    [self assert:@"1 1 1 - - - -" equals:[self valuesOfAttribute:CPUnderlineStyleAttributeName] message:@"the delegate refuses"];

    [textView setDelegate:nil];
    [textView setEditable:NO];
    [textView underline:nil];
    [self assert:@"1 1 1 - - - -" equals:[self valuesOfAttribute:CPUnderlineStyleAttributeName] message:@"text that cannot be edited"];
}

/*
    The last line gets a color, an underline and a font that is twice as high.
*/
- (void)testAChangeOfColorUnderlineAndFontIsLaidOutAndDrawn
{
    [self showFourLinesInWidth:300.0];

    var font = [CPFont fontWithName:@"CPTextViewTestLarge" size:20.0],
        range = CPMakeRange(29, 5),
        origin = [textView textContainerOrigin],
        changes = [
            function() { [textView setTextColor:[CPColor redColor] range:range]; },
            function() { [textView underline:nil]; },
            function() { [textView setFont:font range:range]; }
        ];

    font._ascender = 16.0;
    font._descender = -4.0;
    font._lineHeight = 24.0;

    [textView setMinSize:CGSizeMakeZero()];
    [textView sizeToFit];
    [textView setSelectedRange:range];

    var height = [textView frameSize].height;

    for (var i = 0; i < changes.length; i++)
    {
        textView._dirtyRect = nil;
        changes[i]();

        [self assertTrue:[textView needsDisplay] && CGRectContainsRect(textView._dirtyRect, CGRectOffset([self rectOfLineAtCharacterIndex:29], origin.x, origin.y))
                 message:@"change " + i];
    }

    var run = [textView layoutManager]._lineFragments[3]._runs[0],
        lineRect = [self rectOfLineAtCharacterIndex:29],
        bottom = origin.y + CGRectGetMaxY(lineRect);

    [self assert:@"seven" equals:[run string]];
    [self assert:[CPColor redColor] equals:[run color]];
    [self assert:font equals:[run font]];
    [self assert:24.0 equals:CGRectGetHeight(lineRect)];

    // The text view was too low for the new height of the line, and has grown.
    [self assertTrue:height < bottom message:@"height before: " + height];
    [self assertTrue:[textView frameSize].height >= bottom message:@"height after: " + [textView frameSize].height];
}

/*
    Only one line is in view, at first the first one. The selection ends in the second line. In plain text all of the
    text changes, and the last line comes into view.
*/
- (void)testAFontChangeScrollsToTheEndOfTheChangedText
{
    [self showFourLinesInWidth:300.0];

    var clipView = [[CPClipView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 12.0)],
        panel = [[_CPTextViewTestFontSender alloc] init];

    [panel setFont:[CPFont fontWithName:@"CPTextViewTest" size:10.0]];
    [clipView setDocumentView:textView];
    [[theWindow contentView] addSubview:clipView];

    [textView setSelectedRange:CPMakeRange(18, 4)];
    [clipView setBoundsOrigin:CGPointMake(0.0, 0.0)];
    [textView changeFont:panel];
    [self assert:12.0 equals:[clipView bounds].origin.y];

    [textView setRichText:NO];
    [clipView setBoundsOrigin:CGPointMake(0.0, 0.0)];
    [textView changeFont:panel];
    [self assert:36.0 equals:[clipView bounds].origin.y message:@"in plain text"];
}

// MARK: - Spaces around pasted and deleted words

/*
    Puts a word on the pasteboard, as a double-click and Copy do. -tearDown empties the pasteboard, which all tests
    share.
*/
- (void)copyWord:(CPString)aString
{
    var pasteboard = [CPPasteboard generalPasteboard];

    [pasteboard declareTypes:[CPStringPboardType, _CPSmartPboardType] owner:nil];
    [pasteboard setString:aString forType:CPStringPboardType];
    [pasteboard setString:CPSelectByWord + @"" forType:_CPSmartPboardType];
}

/*
    Returns the text and the selection. The text has a slash for each line end.
*/
- (CPString)textAndSelection
{
    return [textView string].replace(/[\n\r]/g, "/") + " " + CPStringFromRange([textView selectedRange]);
}

/*
    Each line has the insertion point, the pasted text and the result. A line end next to the pasted word does the
    same as a space.
*/
- (void)testAPastedWordIsSetApartWithSpaces
{
    var lineEnds = [@"\n", @"\r"],
        pastes = [
            [0, @"x", @"x one two/three {2, 0}"],
            [3, @"x", @"one x two/three {5, 0}"],
            [4, @"x", @"one x two/three {6, 0}"],
            [4, @" x", @"one x two/three {6, 0}"],
            [7, @"x", @"one two x/three {9, 0}"],
            [8, @"x", @"one two/x three {10, 0}"],
            [8, @"x\n", @"one two/x/three {10, 0}"],
            [13, @"x", @"one two/three x {15, 0}"]
        ];

    for (var i = 0; i < lineEnds.length; i++)
    {
        for (var j = 0; j < pastes.length; j++)
        {
            [self copyWord:pastes[j][1].replace("\n", lineEnds[i])];
            [textView setString:@"one two" + lineEnds[i] + @"three"];
            [textView setSelectedRange:CPMakeRange(pastes[j][0], 0)];
            [textView pasteAsPlainText:nil];

            [self assert:pastes[j][2] equals:[self textAndSelection]];
        }
    }
}

/*
    Each line has the selected range and the result. A line end before the word does the same as a space.
*/
- (void)testADeletedWordTakesTheSpaceBehindItAlong
{
    var lineEnds = [@"\n", @"\r"],
        deletions = [
            [CPMakeRange(0, 3), @" two three/four five {0, 0}"],
            [CPMakeRange(4, 3), @"one three/four five {4, 0}"],
            [CPMakeRange(5, 1), @"one to three/four five {5, 0}"],
            [CPMakeRange(14, 4), @"one two three/five {14, 0}"],
            [CPMakeRange(19, 4), @"one two three/four  {19, 0}"]
        ];

    [self copyWord:@"x"];

    for (var i = 0; i < lineEnds.length; i++)
    {
        for (var j = 0; j < deletions.length; j++)
        {
            [textView setString:@"one two three" + lineEnds[i] + @"four five"];
            [textView setSelectedRange:CPMakeRangeCopy(deletions[j][0])];
            [textView deleteBackward:nil];

            [self assert:deletions[j][1] equals:[self textAndSelection]];
        }
    }
}

- (void)testUndoOfADeletedWordBringsItsSpaceBack
{
    var undoManager = [theWindow undoManager];

    [self copyWord:@"x"];
    [self setFourLines];
    [textView setSelectedRange:CPMakeRange(4, 3)];
    [undoManager removeAllActions];

    [textView deleteBackward:nil];
    [self assert:@"one three/four five six//seven {4, 0}" equals:[self textAndSelection]];

    [undoManager undo];
    [self assert:@"one two three/four five six//seven {4, 4}" equals:[self textAndSelection]];
}

/*
    The delegate is asked for the word and its space, and refuses. Then the text cannot be edited at all.
*/
- (void)testAWordThatIsNotDeletedStaysSelectedWithoutItsSpace
{
    var delegate = [[_CPTextViewTestRefusingDelegate alloc] init];

    [self copyWord:@"x"];
    [self setFourLines];
    [textView setSelectedRange:CPMakeRange(4, 3)];
    [textView setDelegate:delegate];

    [textView deleteBackward:nil];
    [self assert:[@"{4, 4}"] equals:[delegate refusedRanges]];
    [self assert:@"one two three/four five six//seven {4, 3}" equals:[self textAndSelection]];

    [textView setEditable:NO];
    [textView deleteBackward:nil];
    [self assert:@"one two three/four five six//seven {4, 3}" equals:[self textAndSelection] message:@"in text that cannot be edited"];
}

/*
    A double-click selects a word, and a drag selects letters.
*/
- (void)testACutWordTakesTheSpaceBehindItAlong
{
    [self showFourLinesInWidth:300.0];

    [self assert:@"{4, 3}" equals:[self selectionAfterPressingAt:[5] modifierFlags:0 clickCount:2]];
    [textView cut:nil];
    [self assert:@"one three/four five six//seven {4, 0}" equals:[self textAndSelection]];

    [self setFourLines];
    [self assert:@"{4, 3}" equals:[self selectionAfterPressingAt:[4, 7] modifierFlags:0]];
    [textView cut:nil];
    [self assert:@"one  three/four five six//seven {4, 0}" equals:[self textAndSelection]];
}

// MARK: - Carriage returns

/*
    A carriage return ends a line and a paragraph like a line feed. So each command that moves the insertion point or
    deletes text does the same in both texts, from every location.
*/
- (void)testACarriageReturnEndsALineLikeALineFeed
{
    var string = @"ab cd\n\nef\n",
        commands = [self deleteCommands].concat([
            @selector(moveToBeginningOfParagraph:), @selector(moveToEndOfParagraph:), @selector(moveToLeftEndOfLine:),
            @selector(moveToRightEndOfLine:), @selector(moveWordLeft:), @selector(moveWordRight:)
        ]);

    for (var i = 0; i < commands.length; i++)
    {
        for (var location = 0; location <= string.length; location++)
        {
            var expected = [self textAfter:commands[i] inString:string atLocation:location],
                result = [self textAfter:commands[i] inString:string.replace(/\n/g, "\r") atLocation:location];

            [self assert:expected equals:result.replace(/\r/g, "\n") message:CPStringFromSelector(commands[i]) + @" at " + location];
        }
    }
}

// MARK: - Tab stops on the ruler

/*
    Drags a tab stop to the left edge of the ruler, and returns where the text view stops it. The text begins at 7:
    after the inset of 2 and the line fragment padding of 5.
    @param aTab a tab stop of the selected text, or another one, which is then added
    @param aRange the selection
*/
- (float)leftmostLocationOfTabStop:(CPTextTab)aTab withSelection:(CPRange)aRange
{
    var ruler = [[CPRulerView alloc] initWithScrollView:nil orientation:CPHorizontalRuler],
        marker = [[CPRulerMarker alloc] initWithRulerView:ruler markerLocation:0.0 image:nil imageOrigin:CGPointMakeZero()];

    [marker setRepresentedObject:aTab];
    [ruler addMarker:marker];
    [textView setSelectedRange:aRange];

    return [textView rulerView:ruler willMoveMarker:marker toLocation:0.0];
}

- (void)setString:(CPString)aString paragraphStyle:(CPParagraphStyle)aStyle
{
    [textView setString:aString];
    [[textView textStorage] addAttribute:CPParagraphStyleAttributeName value:aStyle range:CPMakeRange(0, aString.length)];
}

/*
    Letters are 10 points wide; first lines are indented by 20 points and later lines by 60. A moved tab stop must clear
    the text before its own tabs, and a new one the text before every tab, each measured on the line of the tab.
*/
- (void)testATabStopStaysBehindTheTextBeforeItsTab
{
    var lineEnds = [@"\n", @"\r"],
        style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        first = [[CPTextTab alloc] initWithType:CPLeftTabStopType location:200.0],
        second = [[CPTextTab alloc] initWithType:CPLeftTabStopType location:250.0],
        added = [[CPTextTab alloc] initWithType:CPLeftTabStopType location:0.0];

    [style setFirstLineHeadIndent:20.0];
    [style setHeadIndent:60.0];
    [style setTabStops:[first, second]];
    [self showFourLinesInWidth:300.0];

    for (var i = 0; i < lineEnds.length; i++)
    {
        [self setString:@"ab\ttwo" + lineEnds[i] + @"\tone" paragraphStyle:style];
        [self assert:54.0 equals:[self leftmostLocationOfTabStop:added withSelection:CPMakeRange(0, 0)]];
        [self assert:29.0 equals:[self leftmostLocationOfTabStop:added withSelection:CPMakeRange(8, 0)] message:@"a tab at the start of a paragraph"];
        [self assert:54.0 equals:[self leftmostLocationOfTabStop:added withSelection:CPMakeRange(0, 11)]];

        [self setString:@"one" + lineEnds[i] + @"\ttwo" paragraphStyle:style];
        [self assert:29.0 equals:[self leftmostLocationOfTabStop:added withSelection:CPMakeRange(0, 8)]];

        [self setString:@"a\tb\tc" + lineEnds[i] + @"abc\td" paragraphStyle:style];
        [self assert:44.0 equals:[self leftmostLocationOfTabStop:first withSelection:CPMakeRange(0, 0)]];
        [self assert:64.0 equals:[self leftmostLocationOfTabStop:first withSelection:CPMakeRange(0, 11)] message:@"the longer text of two paragraphs"];
        [self assert:224.0 equals:[self leftmostLocationOfTabStop:second withSelection:CPMakeRange(0, 11)]];
    }

    [self setString:@"one\u2029\ttwo" paragraphStyle:style];
    [self assert:29.0 equals:[self leftmostLocationOfTabStop:added withSelection:CPMakeRange(5, 0)] message:@"after a paragraph separator"];

    [self setString:@"ab\u2028\ttwo" paragraphStyle:style];
    [self assert:69.0 equals:[self leftmostLocationOfTabStop:first withSelection:CPMakeRange(5, 0)] message:@"after a line separator"];
}

// MARK: - Keys as the browser reports them

/*
    Puts the text view in the key window, where key presses go, and returns the window. Only a
    titled window can become the key window.
*/
- (CPWindow)putTextViewInKeyWindow
{
    var titledWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 400.0) styleMask:CPTitledWindowMask];

    [[titledWindow contentView] addSubview:textView];
    [titledWindow makeKeyWindow];
    [self assertTrue:[titledWindow makeFirstResponder:textView]];

    return titledWindow;
}

- (void)pressBrowserKey:(CPString)aName keyCode:(int)aKeyCode shiftKey:(BOOL)hasShift
{
    var platformWindow = [[CPPlatformWindow alloc] _init],
        browserEvent = {
            type: "keydown",
            key: aName,
            keyCode: aKeyCode,
            shiftKey: hasShift
        };

    [CPApp sendEvent:[platformWindow _applicationEventForBrowserEvent:browserEvent]];
    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
}

/*
    F6, Insert and a media key describe no change of the text, and a dead key describes none until
    the next key completes the letter. The selected text stays, and the change that was undone
    before can still be redone.
*/
- (void)testAKeyThatStandsForNoTextIsNoChange
{
    var keys = [[@"F6", 117], [@"Insert", 45], [@"AudioVolumeUp", 175], [@"Dead", 229]],
        undoManager = [[self putTextViewInKeyWindow] undoManager];

    [self setFourLines];
    [textView setSelectedRange:CPMakeRange(0, 0)];
    [undoManager removeAllActions];
    [textView insertText:@"x"];
    [undoManager undo];
    [textView setSelectedRange:CPMakeRange(4, 3)];
    [delegateSpy reset];
    [delegateSpy selector:@selector(textDidChange:) times:0];

    for (var i = 0; i < keys.length; i++)
    {
        [self pressBrowserKey:keys[i][0] keyCode:keys[i][1] shiftKey:NO];
        [self pressBrowserKey:keys[i][0] keyCode:keys[i][1] shiftKey:YES];

        [self assert:@"one two three\nfour five six\n\nseven" equals:[textView string] message:keys[i][0]];
        [self assert:@"{4, 3}" equals:CPStringFromRange([textView selectedRange]) message:keys[i][0]];
        [self assertTrue:[undoManager canRedo] message:keys[i][0]];
        [self assertFalse:[undoManager canUndo] message:keys[i][0]];
    }

    [delegateSpy verifyThatAllExpectationsHaveBeenMet];
}

/*
    With Shift, Backspace and Return do what they do without it.
*/
- (void)testShiftChangesNeitherBackspaceNorReturn
{
    var shift = [NO, YES];

    [self putTextViewInKeyWindow];

    for (var i = 0; i < shift.length; i++)
    {
        [self setFourLines];
        [textView setSelectedRange:CPMakeRange(5, 0)];
        [self pressBrowserKey:@"Backspace" keyCode:8 shiftKey:shift[i]];

        [self assert:@"one wo three\nfour five six\n\nseven" equals:[textView string]];
        [self assert:@"{4, 0}" equals:CPStringFromRange([textView selectedRange])];

        [self pressBrowserKey:@"Enter" keyCode:13 shiftKey:shift[i]];

        [self assert:@"one \nwo three\nfour five six\n\nseven" equals:[textView string]];
        [self assert:@"{5, 0}" equals:CPStringFromRange([textView selectedRange])];
    }
}

// MARK: - Text changed through the text storage

- (CGRect)rectOfLineAtCharacterIndex:(unsigned)anIndex
{
    return [[textView layoutManager] lineFragmentRectForGlyphAtIndex:anIndex effectiveRange:nil];
}

/*
    An application can add text to the text storage, as a log does. The new line is laid out below
    the last one and marked for drawing. The height of the view stays the same, so the new size does
    not mark it.
*/
- (void)testALineAppendedToTheTextStorageIsLaidOutAndDrawn
{
    [self showFourLinesInWidth:300.0];

    var line = [[CPAttributedString alloc] initWithString:@"\neight" attributes:@{CPFontAttributeName: [textView font]}],
        size = CGSizeMakeCopy([textView frameSize]);

    textView._dirtyRect = nil;
    [[textView textStorage] appendAttributedString:line];

    var lastRect = [self rectOfLineAtCharacterIndex:29],
        newRect = [self rectOfLineAtCharacterIndex:35],
        origin = [textView textContainerOrigin];

    // Five letters, and the padding at both ends.
    [self assert:60.0 equals:CGRectGetWidth([[textView layoutManager] lineFragmentUsedRectForGlyphAtIndex:35 effectiveRange:nil])];
    [self assert:CGRectGetMaxY(lastRect) equals:CGRectGetMinY(newRect)];
    [self assertTrue:CGSizeEqualToSize(size, [textView frameSize])];

    // A view is marked for drawing in its own coordinate system, and a line has that of the text container.
    [self assertTrue:[textView needsDisplay] && CGRectContainsRect(textView._dirtyRect, CGRectOffset(newRect, origin.x, origin.y))];
}

- (void)testALineIsMarkedForDrawingWhereTheTextContainerStands
{
    [self showString:@"one\ntwo"];
    [textView setTextContainerInset:CGSizeMake(10.0, 20.0)];

    var layoutManager = [textView layoutManager],
        secondLine = CPMakeRange(4, 3);

    textView._dirtyRect = nil;
    [layoutManager invalidateDisplayForGlyphRange:secondLine];

    [self assert:CPStringFromRect(CGRectOffset([self rectOfLineAtCharacterIndex:4], 10.0, 20.0))
          equals:CPStringFromRect(textView._dirtyRect)];
}

/*
    The second line is no longer selected, and has to lose its highlight.
*/
- (void)testTheFormerSelectionIsMarkedForDrawing
{
    [self showString:@"one\ntwo"];
    [textView setSelectedRange:CPMakeRange(0, 7)];

    var origin = [textView textContainerOrigin];

    textView._dirtyRect = nil;
    [textView setSelectedRange:CPMakeRange(0, 2)];

    [self assertTrue:CGRectContainsRect(textView._dirtyRect, CGRectOffset([self rectOfLineAtCharacterIndex:4], origin.x, origin.y))];
}

- (void)testRightAlignedTextIsMarkedForDrawingWhereItStands
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        layoutManager,
        range = CPMakeRange(0, 3);

    [self showString:@"abc"];
    [style setAlignment:CPRightTextAlignment];
    [[textView textStorage] addAttribute:CPParagraphStyleAttributeName value:style range:range];

    layoutManager = [textView layoutManager];
    textView._dirtyRect = nil;
    [layoutManager invalidateDisplayForGlyphRange:range];

    [self assertTrue:CGRectContainsRect(textView._dirtyRect, [layoutManager boundingRectForGlyphRange:range inTextContainer:[textView textContainer]])];
}

- (void)testATextSetInTheTextStorageReplacesAllLines
{
    [self showFourLinesInWidth:300.0];

    var text = [[CPAttributedString alloc] initWithString:@"eight\nnine" attributes:@{CPFontAttributeName: [textView font]}],
        lineRange = CPMakeRange(0, 0);

    [[textView textStorage] setAttributedString:text];
    [[textView layoutManager] lineFragmentRectForGlyphAtIndex:6 effectiveRange:lineRange];

    [self assert:@"{6, 4}" equals:CPStringFromRange(lineRange)];
    [self assertTrue:CGRectIsEmpty([self rectOfLineAtCharacterIndex:20])];
}

/*
    The larger font makes the last line twice as high as the others.
*/
- (void)testAttributesSetInTheTextStorageAreLaidOut
{
    [self showFourLinesInWidth:300.0];

    var font = [CPFont fontWithName:@"CPTextViewTestLarge" size:20.0];

    font._ascender = 16.0;
    font._descender = -4.0;
    font._lineHeight = 24.0;

    [self assert:12.0 equals:CGRectGetHeight([self rectOfLineAtCharacterIndex:29])];
    [[textView textStorage] setAttributes:@{CPFontAttributeName: font} range:CPMakeRange(29, 5)];

    [self assert:24.0 equals:CGRectGetHeight([self rectOfLineAtCharacterIndex:29])];
}

/*
    The last line changes first, then the first. The two lines between them stay as they are. The
    layout keeps lines that follow the last change, and may not keep the last line as it was before.
*/
- (void)testEveryLineShowsTheTextAfterAGroupOfChanges
{
    [self showFourLinesInWidth:300.0];

    var textStorage = [textView textStorage],
        insertedText = [[CPAttributedString alloc] initWithString:@"zero and " attributes:@{CPFontAttributeName: [textView font]}],
        lines = [];

    [textStorage beginEditing];
    [textStorage replaceCharactersInRange:CPMakeRange(29, 5) withString:@"eight"];
    [textStorage insertAttributedString:insertedText atIndex:0];
    [textStorage endEditing];

    var lineFragments = [textView layoutManager]._lineFragments;

    for (var i = 0; i < lineFragments.length; i++)
        lines.push([lineFragments[i]._runs[0] string]);

    [self assert:[@"zero and one two three\n", @"four five six\n", @"\n", @"eight"] equals:lines];
}

/*
    The user types in the last line, and the delegate of the text storage colors the first word. The
    first line shows the color at once.
*/
- (void)testAColorSetByTheDelegateOfTheTextStorageIsLaidOut
{
    [self showFourLinesInWidth:300.0];

    [[textView textStorage] setDelegate:[[_CPTextViewTestColoringDelegate alloc] init]];
    [textView setSelectedRange:CPMakeRange(34, 0)];
    [textView insertText:@"!"];

    var firstRun = [textView layoutManager]._lineFragments[0]._runs[0];

    [self assert:@"one" equals:[firstRun string]];
    [self assert:[CPColor redColor] equals:[firstRun color]];
}

/*
    After a change, the lines below it that look the same are moved and not laid out again. The empty line
    after the final line break has to move with them. A complete layout of the same text shows where it
    belongs.
*/
- (void)testTheEmptyLastLineMovesWithTheLinesAboveIt
{
    // The characters that are replaced, and the text that takes their place.
    var changes = [
        [CPMakeRange(0, 0), @"x"],
        [CPMakeRange(0, 0), @"\n"],
        [CPMakeRange(14, 14), @""],
        [CPMakeRange(28, 1), @""],
        [CPMakeRange(29, 0), @"\n"]
    ];

    for (var i = 0; i < changes.length; i++)
    {
        [self showFourLinesInWidth:300.0];
        [textView setMinSize:CGSizeMakeZero()];

        var text = [[CPAttributedString alloc] initWithString:@"one two three\nfour five six\n\nseven\n" attributes:@{CPFontAttributeName: [textView font]}],
            layoutManager = [textView layoutManager],
            message = @"change " + i;

        [[textView textStorage] setAttributedString:text];
        [[textView textStorage] replaceCharactersInRange:changes[i][0] withString:changes[i][1]];

        var emptyLine = CPStringFromRect([layoutManager extraLineFragmentRect]),
            height = [textView frameSize].height;

        [self assert:0.0 equals:[self rectOfLineAtCharacterIndex:0].origin.y message:message];

        // Lays out the whole text.
        [layoutManager textContainerChangedGeometry:[textView textContainer]];

        [self assert:CPStringFromRect([layoutManager extraLineFragmentRect]) equals:emptyLine message:message];
        [self assert:[textView frameSize].height equals:height message:message];
    }
}

// MARK: - Height

/*
    Without a browser, letters have no height, so views of a fixed size stand for the text. The
    first is small, and stands at the bottom of a line that the second makes 600 points high, as
    the marker of a list item does beside a tall image. The lines after it are 30 points high.
*/
- (void)testTheViewReachesTheEndOfItsTextWhenTheFirstLineIsTall
{
    var text = [[CPAttributedString alloc] initWithString:@""],
        heights = [20.0, 600.0, 30.0, 30.0];

    for (var i = 0; i < heights.length; i++)
    {
        var view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 20.0, heights[i])];

        // The first two views share a line.
        if (i > 1)
            [text appendAttributedString:[[CPAttributedString alloc] initWithString:@"\n"]];

        [text appendAttributedString:[CPTextStorage attributedStringWithAttachment:view]];
    }

    [textView setMinSize:CGSizeMakeZero()];
    [textView setRichText:YES];
    [textView setString:@""];
    [textView insertText:text];

    [self assert:660.0 + 2.0 * [textView textContainerInset].height equals:[textView frameSize].height];
}

/*
    Verifies that a text view's height is the sum of its line heights, including
    the empty line after a line terminator and the only line of an empty text.
*/
- (void)testTheTextViewIsAsHighAsItsLines
{
    // One and two lines in the test font, whose line height showFourLinesInWidth: sets to 12 points.
    var strings = [@"abc", @"abc\n"],
        expectedHeights = [12.0, 24.0];

    for (var i = 0; i < strings.length; i++)
    {
        [self showString:strings[i]];
        [textView setSelectedRange:CPMakeRange(1, 0)];
        [textView setMinSize:CGSizeMakeZero()];
        [textView sizeToFit];

        [self assert:expectedHeights[i] equals:[textView frameSize].height message:@"text " + i];
    }

    [textView setString:@""];
    [self assert:12.0 equals:[textView frameSize].height message:@"an empty text"];
}

/*
    The text is 144 points wide with its padding and inset, and about 50 points high.
*/
- (void)testTheTextViewStaysWithinItsSizeLimits
{
    [self showFourLinesInWidth:300.0];
    [textView setHorizontallyResizable:YES];

    [textView setMinSize:CGSizeMake(400.0, 500.0)];
    [textView setMaxSize:CGSizeMake(600.0, 700.0)];
    [textView sizeToFit];
    [self assert:CPStringFromSize(CGSizeMake(400.0, 500.0)) equals:CPStringFromSize([textView frameSize]) message:@"minimum"];

    [textView setMinSize:CGSizeMakeZero()];
    [textView setMaxSize:CGSizeMake(50.0, 20.0)];
    [textView sizeToFit];
    [self assert:CPStringFromSize(CGSizeMake(50.0, 20.0)) equals:CPStringFromSize([textView frameSize]) message:@"maximum"];

    // A text view that does not follow its text takes the size it is given.
    [textView setHorizontallyResizable:NO];
    [textView setVerticallyResizable:NO];
    [textView setFrameSize:CGSizeMake(70.0, 80.0)];
    [self assert:CPStringFromSize(CGSizeMake(70.0, 80.0)) equals:CPStringFromSize([textView frameSize]) message:@"not resizable"];
}

// MARK: - The part in view

- (void)testATextViewFillsTheClipViewThatItIsIn
{
    var clipView = [[CPClipView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 200.0)];

    [textView setMinSize:CGSizeMakeZero()];
    [clipView setDocumentView:textView];
    [[theWindow contentView] addSubview:clipView];

    [clipView setFrameSize:CGSizeMake(500.0, 400.0)];
    [self assert:CPStringFromSize(CGSizeMake(500.0, 400.0)) equals:CPStringFromSize([textView frameSize])];

    [[theWindow contentView] addSubview:textView];
    [clipView setFrameSize:CGSizeMake(600.0, 700.0)];
    [self assert:CPStringFromSize(CGSizeMake(500.0, 400.0)) equals:CPStringFromSize([textView frameSize]) message:@"after it has left the clip view"];
}

/*
    Only the lines in this part are drawn.
*/
- (void)testThePartInViewFollowsTheClipView
{
    var clipView = [[CPClipView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 200.0)];

    [textView setMinSize:CGSizeMake(0.0, 1000.0)];
    [clipView setDocumentView:textView];
    [[theWindow contentView] addSubview:clipView];
    [textView sizeToFit];
    [self assert:CPStringFromRect(CGRectMake(0.0, 0.0, 300.0, 200.0)) equals:CPStringFromRect([textView exposedRect])];

    [clipView setBoundsOrigin:CGPointMake(0.0, 50.0)];
    [self assert:CPStringFromRect(CGRectMake(0.0, 50.0, 300.0, 200.0)) equals:CPStringFromRect([textView exposedRect]) message:@"after scrolling"];

    [clipView setFrameSize:CGSizeMake(300.0, 100.0)];
    [self assert:CPStringFromRect(CGRectMake(0.0, 50.0, 300.0, 100.0)) equals:CPStringFromRect([textView exposedRect]) message:@"after a change of size"];
}

/*
    The part in view is one line high, and first lies above or below the text that is to be shown.
*/
- (void)testScrollingShowsARangeOrAPlaceInTheText
{
    [self showString:@"one two three\nfour five six\n\nseven\n"];

    var clipView = [[CPClipView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 12.0)],
        emptyLastLine = [[textView layoutManager] extraLineFragmentRect],
        ranges = [CPMakeRange(14, 4), CPMakeRange(14, 0), CPMakeRange(27, 0), CPMakeRange(28, 0), CPMakeRange(35, 0)],
        expectedTops = [12.0, 12.0, 12.0, 24.0, CGRectGetMinY(emptyLastLine)],
        tops = [0.0, 100.0];

    [clipView setDocumentView:textView];
    [[theWindow contentView] addSubview:clipView];

    for (var i = 0; i < ranges.length; i++)
    {
        for (var j = 0; j < tops.length; j++)
        {
            [clipView setBoundsOrigin:CGPointMake(0.0, tops[j])];
            [textView scrollRangeToVisible:ranges[i]];

            [self assert:expectedTops[i] equals:[clipView bounds].origin.y message:CPStringFromRange(ranges[i]) + " from " + tops[j]];
        }
    }
}

/*
    The part in view is 100 points wide. The insertion point is 1 point wide, and stands after an inset of 2 points, a
    padding of 5 points and 33 letters of 10 points.
*/
- (void)testScrollingToTheEndOfALongLineShowsTheInsertionPoint
{
    [self showString:@"one two three four five six seven"];
    [[textView textContainer] setContainerSize:CGSizeMake(1e7, 1e7)];
    [textView setMaxSize:CGSizeMake(1e7, 1e7)];
    [textView setHorizontallyResizable:YES];
    [textView sizeToFit];

    var clipView = [[CPClipView alloc] initWithFrame:CGRectMake(0.0, 0.0, 100.0, 12.0)];

    [clipView setDocumentView:textView];
    [[theWindow contentView] addSubview:clipView];
    [textView scrollRangeToVisible:CPMakeRange(33, 0)];

    [self assert:CPStringFromPoint(CGPointMake(238.0, 0.0)) equals:CPStringFromPoint([clipView bounds].origin)];
}

// MARK: - The insertion point

/*
    The lines are 12 points high and the letters 10 points wide. The text begins after an inset of 2 points and a
    padding of 5 points. The insertion point is 2 points higher than the font size, which is 10.
*/
- (void)testTheInsertionPointStandsBeforeItsCharacter
{
    var locations = [0, 4, 13, 14, 27, 28, 29, 34],
        lefts = [7.0, 47.0, 137.0, 7.0, 137.0, 7.0, 7.0, 57.0],
        tops = [0.0, 0.0, 0.0, 12.0, 12.0, 24.0, 36.0, 36.0];

    [self showFourLinesInWidth:300.0];

    for (var i = 0; i < locations.length; i++)
    {
        [textView setSelectedRange:CPMakeRange(locations[i], 0)];

        var rect = [textView _caretRect];

        [self assert:CPStringFromPoint(CGPointMake(lefts[i], tops[i])) equals:CPStringFromPoint(rect.origin) message:@"at " + locations[i]];
        [self assert:12.0 equals:CGRectGetHeight(rect) message:@"at " + locations[i]];
    }
}

/*
    In the first line, "two" is twice as large as the text around it. All letters of a line stand on the same baseline,
    so the smaller ones begin 8 points lower.
*/
- (void)testTheInsertionPointHasTheHeightOfItsCharacter
{
    [self showFourLinesInWidth:300.0];

    var largeFont = [CPFont fontWithName:@"CPTextViewTest" size:20.0];

    largeFont._ascender = 16.0;
    largeFont._descender = -4.0;
    largeFont._lineHeight = 24.0;

    [[textView textStorage] addAttribute:CPFontAttributeName value:largeFont range:CPMakeRange(4, 3)];

    var locations = [0, 4, 7],
        expectedTops = [8.0, 0.0, 8.0],
        expectedHeights = [12.0, 22.0, 12.0];

    for (var i = 0; i < locations.length; i++)
    {
        [textView setSelectedRange:CPMakeRange(locations[i], 0)];

        var rect = [textView _caretRect];

        [self assert:expectedTops[i] equals:CGRectGetMinY(rect) message:@"top at " + locations[i]];
        [self assert:expectedHeights[i] equals:CGRectGetHeight(rect) message:@"height at " + locations[i]];
    }
}

/*
    The lines are limited to 6 points, and the letters need 12. The letters of the second line therefore begin 6 points
    above their line, which is at the top of the text.
*/
- (void)testTheInsertionPointStandsBesideLettersThatAreHigherThanTheirLine
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [self showString:@"abc\ndef"];
    [style setMaximumLineHeight:6.0];
    [[textView textStorage] addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 7)];
    [textView setSelectedRange:CPMakeRange(5, 0)];

    [self assert:0.0 equals:CGRectGetMinY([textView _caretRect])];
}

- (void)testTheInsertionPointIsDrawnOnlyWhereTextCanBeTyped
{
    [textView setSelectedRange:CPMakeRange(3, 0)];
    [self assertFalse:[textView shouldDrawInsertionPoint] message:@"without the focus"];

    [self putTextViewInKeyWindow];
    [self assertTrue:[textView shouldDrawInsertionPoint] message:@"with the focus"];

    [textView setSelectedRange:CPMakeRange(3, 6)];
    [self assertFalse:[textView shouldDrawInsertionPoint] message:@"with a selection"];

    [textView setSelectedRange:CPMakeRange(3, 0)];
    [textView setEditable:NO];
    [self assertFalse:[textView shouldDrawInsertionPoint] message:@"in text that cannot be edited"];
}

- (void)testTheInsertionPointBlinksOnlyWithTheFocusAndWithoutASelection
{
    var titledWindow = [self putTextViewInKeyWindow],
        insertionPoint = textView._caret;

    [self assertTrue:[insertionPoint isBlinking] message:@"with the focus"];

    [textView setSelectedRange:CPMakeRange(3, 6)];
    [self assertFalse:[insertionPoint isBlinking] message:@"with a selection"];

    [textView setSelectedRange:CPMakeRange(3, 0)];
    [self assertTrue:[insertionPoint isBlinking] message:@"without a selection"];

    [titledWindow makeFirstResponder:nil];
    [self assertFalse:[insertionPoint isBlinking] message:@"without the focus"];
}

/*
    While a key is down, and for a second after it, the insertion point does not go out.
*/
- (void)testABlinkMarksOnlyThePlaceOfTheInsertionPointForDrawing
{
    [self showFourLinesInWidth:300.0];

    var titledWindow = [self putTextViewInKeyWindow],
        insertionPoint = textView._caret;

    [textView setSelectedRange:CPMakeRange(14, 0)];
    [self assertTrue:[insertionPoint isTurnedOn] message:@"at first"];

    textView._dirtyRect = nil;
    [insertionPoint _blinkCaret:nil];
    [self assert:CPStringFromRect([textView _caretRect]) equals:CPStringFromRect(textView._dirtyRect)];
    [self assertFalse:[insertionPoint isTurnedOn] message:@"after a blink"];

    [insertionPoint setPermanentlyVisible:YES];

    for (var i = 0; i < 2; i++)
    {
        [insertionPoint _blinkCaret:nil];
        [self assertTrue:[insertionPoint isTurnedOn] message:@"while a key is down"];
    }

    [titledWindow makeFirstResponder:nil];
}

// MARK: - Zoomed text

/*
    A text view that is wider than the visible part of it has lines that run past the edge of the window.
    The text is short, so the text view is as high as the visible part.
*/
- (void)testZoomedTextIsAsLargeAsTheVisiblePart
{
    var scrollView = [[CPScrollView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 200.0)],
        clipView = [scrollView contentView],
        magnifications = [0.5, 1.0, 1.5, 2.0];

    [textView setMinSize:CGSizeMakeZero()];
    [textView setAutoresizingMask:CPViewWidthSizable];
    [scrollView setScrollerStyle:CPScrollerStyleOverlay];
    [scrollView setDocumentView:textView];
    [[theWindow contentView] addSubview:scrollView];

    for (var i = 0; i < magnifications.length; i++)
    {
        var message = "at " + magnifications[i];

        [scrollView setMagnification:magnifications[i]];
        [self assert:300.0 / magnifications[i] equals:[textView frameSize].width message:message];
        [self assert:CPStringFromSize([clipView boundsSize]) equals:CPStringFromSize([textView frameSize]) message:message];

        [scrollView setFrameSize:CGSizeMake(450.0, 320.0)];
        [self assert:450.0 / magnifications[i] equals:[textView frameSize].width message:message];
        [self assert:CPStringFromSize([clipView boundsSize]) equals:CPStringFromSize([textView frameSize]) message:message];

        [scrollView setFrameSize:CGSizeMake(300.0, 200.0)];
    }
}

// MARK: - Text that is not laid out

/*
    Shows the first two of the four lines. The empty line and "seven", which are characters 28 to 33,
    are not laid out.
*/
- (void)showTwoOfFourLines
{
    [self showFourLinesInWidth:300.0];
    [[textView textContainer] setMaximumNumberOfLines:2];
}

/*
    Returns the rectangle of the insertion point at a character.
*/
- (CPString)insertionPointAtCharacter:(int)aCharacter
{
    [textView setSelectedRange:CPMakeRange(aCharacter, 0)];

    return CPStringFromRect([textView _caretRect]);
}

/*
    Returns the rectangle of the insertion point that shows where dragged text would be dropped.
*/
- (CPString)insertionPointWhenDraggingToCharacter:(int)aCharacter
{
    var draggingInfo = [[_CPTextViewTestDraggingInfo alloc] init];

    [draggingInfo setDraggingLocation:[self windowPointOfCharacter:aCharacter]];
    [textView draggingUpdated:draggingInfo];

    return CPStringFromRect([textView._caret rect]);
}

/*
    Verifies that the insertion point on the empty last line stands after the
    text container inset and the line fragment padding, as it does beside a
    character.
*/
- (void)testTheInsertionPointOnTheEmptyLastLineStandsAfterThePadding
{
    // Each distance is a padding plus the default inset of CPTextView, which is 2 points wide.
    var paddings = [5.0, 0.0],
        expectedDistances = [7.0, 2.0];

    [self showString:@"abc\n"];
    [textView setSelectedRange:CPMakeRange(4, 0)];

    for (var i = 0; i < paddings.length; i++)
    {
        [[textView textContainer] setLineFragmentPadding:paddings[i]];

        [self assert:expectedDistances[i] equals:CGRectGetMinX([textView _caretRect]) message:@"padding " + paddings[i]];
    }
}

/*
    Verifies that typing on the empty last line leaves the insertion point's
    place and height unchanged, including a line height and spacing that exceed
    the font's: before the new letter at the left, and after it at the right.
*/
- (void)testTheInsertionPointOnTheEmptyLastLineStandsWhereTextIsTyped
{
    var alignments = [CPLeftTextAlignment, CPRightTextAlignment],
        locations = [4, 5];

    for (var i = 0; i < alignments.length; i++)
    {
        var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

        [style setAlignment:alignments[i]];
        [style setFirstLineHeadIndent:20.0];
        [style setLineHeightMultiple:2.0];
        [style setLineSpacing:6.0];
        [style setParagraphSpacingBefore:3.0];

        [self showString:@"abc\n"];
        [[textView textStorage] addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 4)];
        [textView setSelectedRange:CPMakeRange(4, 0)];

        var emptyLineRect = [textView _caretRect];

        [textView insertText:@"x"];
        [textView setSelectedRange:CPMakeRange(locations[i], 0)];

        var rect = [textView _caretRect];

        [self assert:CPStringFromPoint(rect.origin) equals:CPStringFromPoint(emptyLineRect.origin) message:@"alignment " + alignments[i]];
        [self assert:CGRectGetHeight(rect) equals:CGRectGetHeight(emptyLineRect) message:@"alignment " + alignments[i]];
    }
}

/*
    Verifies that the empty last line takes the height of the typing attributes'
    font while the insertion point is on it, and that of the last character's
    font otherwise, including an empty text.
*/
- (void)testTheEmptyLastLineHasTheFontOfTextTypedOnIt
{
    [self showString:@"abc\n"];

    var layoutManager = [textView layoutManager],
        textContainer = [textView textContainer],
        largeFont = [CPFont fontWithName:@"CPTextViewTest" size:20.0],
        heightOfEmptyLine = function()
        {
            [layoutManager ensureLayoutForTextContainer:textContainer];

            return CGRectGetHeight([layoutManager extraLineFragmentRect]);
        };

    // Doubles the test font's metrics, including its line height of 12 points; see showFourLinesInWidth:.
    largeFont._ascender = 16.0;
    largeFont._descender = -4.0;
    largeFont._lineHeight = 24.0;

    [textView setSelectedRange:CPMakeRange(4, 0)];
    [self assert:12.0 equals:heightOfEmptyLine() message:@"at the end"];

    [textView setTypingAttributes:@{CPFontAttributeName: largeFont}];
    [self assert:24.0 equals:heightOfEmptyLine() message:@"after a change of the typing attributes"];

    [textView setSelectedRange:CPMakeRange(1, 0)];
    [self assert:12.0 equals:heightOfEmptyLine() message:@"on another line"];

    [textView setString:@""];
    [textView setTypingAttributes:@{CPFontAttributeName: largeFont}];
    [self assert:24.0 equals:heightOfEmptyLine() message:@"in an empty text"];
}

- (void)testTheInsertionPointStandsAfterTheLastLineInTextThatIsNotLaidOut
{
    [self showTwoOfFourLines];

    var endOfTheLastLine = [self insertionPointAtCharacter:27];

    [self assert:endOfTheLastLine equals:[self insertionPointAtCharacter:28]];
    [self assert:endOfTheLastLine equals:[self insertionPointAtCharacter:33]];
    [self assert:endOfTheLastLine equals:[self insertionPointAtCharacter:34]];

    [textView setSelectedRange:CPMakeRange(0, 0)];

    // Character 29 would be on the fourth line, below the lines that are laid out.
    [self assert:[self insertionPointWhenDraggingToCharacter:27] equals:[self insertionPointWhenDraggingToCharacter:29]];
}

- (void)testTheInsertionPointForDraggedTextStandsOnTheEmptyLastLine
{
    [self showString:@"one\n"];

    [self assert:[self insertionPointAtCharacter:4] equals:[self insertionPointWhenDraggingToCharacter:4]];
}

- (void)testUpAndDownDoNothingWithoutATextContainer
{
    textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 300.0) textContainer:nil];
    [[theWindow contentView] addSubview:textView];

    [textView moveUp:nil];
    [textView moveDown:nil];

    [self assert:@"{0, 0}" equals:CPStringFromRange([textView selectedRange])];
}

/*
    "one two three" needs 130 points, and the line is shorter. The last letter is past the end of the line.
*/
- (void)testTheInsertionPointInTextThatIsClippedStandsAtTheEndOfTheLine
{
    [self showFourLinesInWidth:125.0];

    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        textContainer = [textView textContainer],
        endOfLine = [textView textContainerOrigin].x + [textContainer size].width - [textContainer lineFragmentPadding];

    [style setLineBreakMode:CPLineBreakByClipping];
    [[textView textStorage] addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 34)];

    [self assert:[self insertionPointAtCharacter:12] equals:[self insertionPointAtCharacter:13]];
    [self assert:endOfLine equals:CGRectGetMinX([textView _caretRect])];
}

/*
    The line shows "one two th" and the ellipsis, which ends 110 points from its beginning.
*/
- (void)testTheInsertionPointInMissingTextStandsAfterTheEllipsis
{
    [self showFourLinesInWidth:125.0];

    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        endOfEllipsis = [textView textContainerOrigin].x + [[textView textContainer] lineFragmentPadding] + 110.0;

    [style setLineBreakMode:CPLineBreakByTruncatingTail];
    [[textView textStorage] addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 34)];

    [self assert:[self insertionPointAtCharacter:11] equals:[self insertionPointAtCharacter:13]];
    [self assert:endOfEllipsis equals:CGRectGetMinX([textView _caretRect])];

    [textView setSelectedRange:CPMakeRange(10, 0)];
    [self assert:endOfEllipsis - 10.0 equals:CGRectGetMinX([textView _caretRect])];
}

/*
    The part in view is one line high and first shows the first line.
*/
- (void)testScrollingToTextThatIsNotLaidOutShowsTheLastLine
{
    [self showTwoOfFourLines];

    var clipView = [[CPClipView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 12.0)],
        ranges = [CPMakeRange(27, 0), CPMakeRange(28, 0), CPMakeRange(33, 0), CPMakeRange(34, 0), CPMakeRange(29, 3)];

    [clipView setDocumentView:textView];
    [[theWindow contentView] addSubview:clipView];

    for (var i = 0; i < ranges.length; i++)
    {
        [clipView setBoundsOrigin:CGPointMake(0.0, 0.0)];
        [textView scrollRangeToVisible:ranges[i]];

        [self assert:12.0 equals:[clipView bounds].origin.y message:CPStringFromRange(ranges[i])];
    }
}

/*
    Down stops at the end of the text that is laid out, and never goes back. Up goes to the line above the
    last one, because the insertion point stands in the last one.
*/
- (void)testUpAndDownInTextThatIsNotLaidOut
{
    var left = @selector(moveLeft:),
        right = @selector(moveRight:),
        up = @selector(moveUp:),
        down = @selector(moveDown:);

    [self showTwoOfFourLines];

    [self assert:[@"{2, 0}", @"{16, 0}", @"{28, 0}", @"{28, 0}", @"{2, 0}"]
          equals:[self selectionsFrom:CPMakeRange(1, 0) afterCommands:[right, down, down, down, up]]];
    [self assert:[@"{32, 0}", @"{32, 0}", @"{13, 0}"] equals:[self selectionsFrom:CPMakeRange(33, 0) afterCommands:[left, down, up]]];

    [self assert:[@"{16, 12}"] equals:[self selectionsFrom:CPMakeRange(16, 0) afterCommands:[@selector(moveDownAndModifySelection:)]]];
    [self assert:[@"{13, 20}"] equals:[self selectionsFrom:CPMakeRange(33, 0) afterCommands:[@selector(moveUpAndModifySelection:)]]];
}

- (void)testTheEndsOfTheLineInTextThatIsNotLaidOut
{
    var toLeftEnd = @selector(moveToLeftEndOfLine:),
        toRightEnd = @selector(moveToRightEndOfLine:);

    [self showTwoOfFourLines];

    [self assert:[@"{30, 0}", @"{14, 0}", @"{27, 0}"] equals:[self selectionsFrom:CPMakeRange(30, 0) afterCommands:[toRightEnd, toLeftEnd, toRightEnd]]];

    // At the end of a line, the command deletes the next character.
    [self assert:@"one two three/four five six//sven {30, 0}" equals:[self textAfter:@selector(deleteToEndOfLine:) withSelection:CPMakeRange(30, 0)]];
    [self assert:@"one two three/even {14, 0}" equals:[self textAfter:@selector(deleteToBeginningOfLine:) withSelection:CPMakeRange(30, 0)]];

    // Only "one two " is laid out. There is no next line on which the end of this line could be shown.
    [self showFourLinesInWidth:125.0];
    [[textView textContainer] setMaximumNumberOfLines:1];

    [self assert:[@"{8, 0}", @"{0, 0}"] equals:[self selectionsFrom:CPMakeRange(2, 0) afterCommands:[toRightEnd, toLeftEnd]]];
}

/*
    The text ends with a line break, and both of its lines are laid out. The empty line after the line break
    would be the third.
*/
- (void)testALineBreakAfterTheMaximumNumberOfLinesStartsNoLine
{
    [self showTwoOfFourLines];
    [textView setString:@"one two\nthree four\n"];

    [self assert:[self insertionPointAtCharacter:18] equals:[self insertionPointAtCharacter:19]];

    [textView moveUpAndModifySelection:nil];
    [self assert:@"{7, 12}" equals:CPStringFromRange([textView selectedRange])];

    [textView setSelectedRange:CPMakeRange(19, 0)];
    [textView moveToLeftEndOfLine:nil];
    [self assert:@"{8, 0}" equals:CPStringFromRange([textView selectedRange])];
}

/*
    No selected text is under the pointer below the last line, so a press there starts no drag, but selects.
*/
- (void)testAPressBelowTheLastLineStartsNoDragOfTextThatIsNotLaidOut
{
    [self showTwoOfFourLines];

    [textView setSelectedRange:CPMakeRange(28, 6)];
    [self assert:@"{28, 0}" equals:[self selectionAfterPressingAt:[29] modifierFlags:0]];

    [textView setSelectedRange:CPMakeRange(0, 34)];
    [self assert:@"{28, 0}" equals:[self selectionAfterPressingAt:[29] modifierFlags:0]];
}

// MARK: - Characters that take up several places in the text

/*
    Selects aRange in aString, sends the commands one after the other, and returns the selection after each of
    them.
*/
- (CPArray)selectionsInString:(CPString)aString from:(CPRange)aRange afterCommands:(CPArray)someCommands
{
    var selections = [];

    [textView setString:aString];
    [textView setSelectedRange:aRange];

    for (var i = 0; i < someCommands.length; i++)
    {
        [textView performSelector:someCommands[i] withObject:nil];
        selections.push(CPStringFromRange([textView selectedRange]));
    }

    return selections;
}

/*
    "e" with a separate accent takes up 1 and 2, and the thumb with a skin tone 3 to 6. The line break is at 8.
*/
- (CPString)stringWithAnAccentAndAnEmoji
{
    return @"ae\u0301\uD83D\uDC4D\uD83C\uDFFDb\nc";
}

- (void)testArrowKeysPassAWholeCharacter
{
    var left = @selector(moveLeft:),
        right = @selector(moveRight:),
        string = [self stringWithAnAccentAndAnEmoji];

    [self assert:[@"{1, 0}", @"{3, 0}", @"{7, 0}", @"{8, 0}", @"{9, 0}", @"{10, 0}", @"{10, 0}"]
          equals:[self selectionsInString:string from:CPMakeRange(0, 0) afterCommands:[right, right, right, right, right, right, right]]];
    [self assert:[@"{9, 0}", @"{8, 0}", @"{7, 0}", @"{3, 0}", @"{1, 0}", @"{0, 0}", @"{0, 0}"]
          equals:[self selectionsInString:string from:CPMakeRange(10, 0) afterCommands:[left, left, left, left, left, left, left]]];
}

- (void)testShiftCommandsExtendTheSelectionByAWholeCharacter
{
    var left = @selector(moveLeftAndModifySelection:),
        right = @selector(moveRightAndModifySelection:),
        string = [self stringWithAnAccentAndAnEmoji];

    [self assert:[@"{1, 2}", @"{1, 6}", @"{1, 2}", @"{1, 0}"]
          equals:[self selectionsInString:string from:CPMakeRange(1, 0) afterCommands:[right, right, left, left]]];
    [self assert:[@"{3, 4}", @"{1, 6}", @"{3, 4}", @"{7, 0}"]
          equals:[self selectionsInString:string from:CPMakeRange(7, 0) afterCommands:[left, left, right, right]]];
}

/*
    Sends the command at aLocation in aString, and returns the text and the selection.
*/
- (CPString)textAfter:(SEL)aCommand inString:(CPString)aString atLocation:(int)aLocation
{
    [textView setString:aString];
    [textView setSelectedRange:CPMakeRange(aLocation, 0)];
    [textView performSelector:aCommand withObject:nil];

    return [textView string] + " " + CPStringFromRange([textView selectedRange]);
}

- (void)testDeleteRemovesAWholeCharacter
{
    var string = [self stringWithAnAccentAndAnEmoji],
        backward = @selector(deleteBackward:),
        forward = @selector(deleteForward:),
        withoutAccent = @"a\uD83D\uDC4D\uD83C\uDFFDb\nc",
        withoutEmoji = @"ae\u0301b\nc";

    [self assert:withoutAccent + @" {1, 0}" equals:[self textAfter:backward inString:string atLocation:3]];
    [self assert:withoutEmoji + @" {3, 0}" equals:[self textAfter:backward inString:string atLocation:7]];
    [self assert:withoutAccent + @" {1, 0}" equals:[self textAfter:forward inString:string atLocation:1]];
    [self assert:withoutEmoji + @" {3, 0}" equals:[self textAfter:forward inString:string atLocation:3]];

    // A family of three emoji, and an emoji at the end of the text.
    [self assert:@"ab {1, 0}" equals:[self textAfter:backward inString:@"a\uD83D\uDC68\u200D\uD83D\uDC69\u200D\uD83D\uDC67b" atLocation:9]];
    [self assert:@"a {1, 0}" equals:[self textAfter:backward inString:@"a\uD83D\uDE00" atLocation:3]];
}

/*
    In some scripts the Delete key removes the last mark of a character and leaves the rest, as on the Mac. Forward
    delete removes the whole character there as well.
*/
- (void)testDeleteRemovesOneMarkInScriptsThatAreTypedMarkByMark
{
    var backward = @selector(deleteBackward:),
        forward = @selector(deleteForward:);

    // Hebrew: shin and a vowel point.
    [self assert:@"\u05E9 {1, 0}" equals:[self textAfter:backward inString:@"\u05E9\u05B8" atLocation:2]];
    [self assert:@" {0, 0}" equals:[self textAfter:forward inString:@"\u05E9\u05B8" atLocation:0]];

    // Hindi: ka and a vowel sign.
    [self assert:@"\u0915 {1, 0}" equals:[self textAfter:backward inString:@"\u0915\u093F" atLocation:2]];

    // Thai: a consonant, a vowel and a tone mark.
    [self assert:@"\u0E17\u0E35 {2, 0}" equals:[self textAfter:backward inString:@"\u0E17\u0E35\u0E48" atLocation:3]];

    // Cyrillic with a separate accent, and a Korean syllable in separate letters, are deleted as a whole.
    [self assert:@" {0, 0}" equals:[self textAfter:backward inString:@"\u0438\u0306" atLocation:2]];
    [self assert:@" {0, 0}" equals:[self textAfter:backward inString:@"\u1112\u1161\u11AB" atLocation:3]];
}

/*
    An insertion point inside a character moves to its beginning. A delegate is asked about the adjusted range.
*/
- (void)testASelectionHoldsWholeCharacters
{
    var ranges = [CPMakeRange(2, 0), CPMakeRange(5, 0), CPMakeRange(3, 0), CPMakeRange(10, 0), CPMakeRange(0, 2), CPMakeRange(4, 1), CPMakeRange(2, 2), CPMakeRange(7, 2)],
        expected = [@"{1, 0}", @"{3, 0}", @"{3, 0}", @"{10, 0}", @"{0, 3}", @"{3, 4}", @"{1, 6}", @"{7, 2}"],
        delegates = [self, nil];

    [textView setString:[self stringWithAnAccentAndAnEmoji]];

    for (var i = 0; i < delegates.length; i++)
    {
        [textView setDelegate:delegates[i]];

        for (var j = 0; j < ranges.length; j++)
        {
            [textView setSelectedRange:ranges[j]];
            [self assert:expected[j] equals:CPStringFromRange([textView selectedRange]) message:CPStringFromRange(ranges[j]) + (i ? " without" : " with") + " a delegate"];
        }
    }

    [self assert:@"{3, 4}" equals:CPStringFromRange([textView selectionRangeForProposedRange:CPMakeRange(4, 1) granularity:CPSelectByCharacter])];
}

/*
    Shows aString in lines that are 12 points high. Each place in the text is 10 points wide, so the thumb with a
    skin tone is 40 points wide.
*/
- (void)showString:(CPString)aString
{
    [self showFourLinesInWidth:300.0];
    [textView setString:aString];
    [textView setFont:[CPFont fontWithName:@"CPTextViewTest" size:10.0]];
}

/*
    Presses at the first distance from the beginning of the first line, moves the pointer to the others in turn,
    releases it, and returns the selection.
*/
- (CPString)selectionAfterPressingAtDistances:(CPArray)someDistances
{
    return [self selectionAfterPressingAtDistances:someDistances clickCount:1];
}

- (CPString)selectionAfterPressingAtDistances:(CPArray)someDistances clickCount:(int)aClickCount
{
    var origin = [textView textContainerOrigin],
        padding = [[textView textContainer] lineFragmentPadding],
        types = [CPLeftMouseDown, CPLeftMouseDragged, CPLeftMouseUp],
        actions = [@selector(mouseDown:), @selector(mouseDragged:), @selector(mouseUp:)];

    for (var i = 0; i <= someDistances.length; i++)
    {
        var phase = i === 0 ? 0 : (i < someDistances.length ? 1 : 2),
            distance = someDistances[MIN(i, someDistances.length - 1)],
            point = CGPointMake(origin.x + padding + distance, origin.y + 6.0);

        [textView performSelector:actions[phase]
                       withObject:[CPEvent mouseEventWithType:types[phase]
                                                     location:[textView convertPoint:point toView:nil]
                                                modifierFlags:0
                                                    timestamp:0
                                                 windowNumber:[theWindow windowNumber]
                                                      context:nil
                                                  eventNumber:0
                                                   clickCount:aClickCount
                                                     pressure:0]];
    }

    return CPStringFromRange([textView selectedRange]);
}

- (void)testADoubleClickSelectsTheWordUnderThePointer
{
    var distances = [2, 28, 32, 38, 42, 68, 78],
        expected = [@"{0, 3}", @"{0, 3}", @"{3, 1}", @"{3, 1}", @"{4, 3}", @"{4, 3}", @"{4, 4}"];

    [self showString:@"one two."];

    for (var i = 0; i < distances.length; i++)
        [self assert:expected[i] equals:[self selectionAfterPressingAtDistances:[distances[i]] clickCount:2] message:@"at " + distances[i]];
}

- (void)testADragAfterADoubleClickSelectsToTheWordUnderThePointer
{
    [self showString:@"one two six"];

    [self assert:@"{0, 7}" equals:[self selectionAfterPressingAtDistances:[2, 68] clickCount:2]];
    [self assert:@"{0, 11}" equals:[self selectionAfterPressingAtDistances:[88, 28] clickCount:2] message:@"backward"];
}

/*
    The first line is "one two ", 80 points wide.
*/
- (void)testADoubleClickBesideAWrappedLineSelectsInThatLine
{
    [self showFourLinesInWidth:100.0];

    [self assert:@"{7, 1}" equals:[self selectionAfterPressingAtDistances:[90] clickCount:2]];
}

- (void)testADoubleClickAfterTheTextPlacesTheInsertionPoint
{
    [self showString:@"one\n"];

    [self assert:@"{4, 0}" equals:[self selectionAfterPressingAt:[4] modifierFlags:0 clickCount:2]];
}

/*
    The emoji begins 10 points from the beginning of the line and is 40 points wide.
*/
- (void)testAPressOnAnEmojiGoesToItsNearerSide
{
    var distances = [2, 12, 28, 32, 48, 52],
        expected = [@"{0, 0}", @"{1, 0}", @"{1, 0}", @"{5, 0}", @"{5, 0}", @"{5, 0}"];

    [self showString:@"a\uD83D\uDC4D\uD83C\uDFFDb"];

    for (var i = 0; i < distances.length; i++)
        [self assert:expected[i] equals:[self selectionAfterPressingAtDistances:[distances[i]]] message:"at " + distances[i]];

    [self assert:@"{0, 1}" equals:[self selectionAfterPressingAtDistances:[2, 28]] message:@"dragged to the first half"];

    // A press on selected text would drag the text.
    [textView setSelectedRange:CPMakeRange(6, 0)];
    [self assert:@"{0, 5}" equals:[self selectionAfterPressingAtDistances:[2, 32]] message:@"dragged to the second half"];
}

/*
    The emoji on the other line is as wide as four letters. The insertion point goes to its nearer side.
*/
- (void)testUpAndDownGoToTheNearerSideOfAnEmoji
{
    var right = @selector(moveRight:),
        up = @selector(moveUp:),
        down = @selector(moveDown:),
        emoji = @"\uD83D\uDC4D\uD83C\uDFFD";

    [self showString:@"abcdef\n" + emoji];

    [self assert:[@"{1, 0}", @"{7, 0}"] equals:[self selectionsInShownStringFrom:CPMakeRange(0, 0) afterCommands:[right, down]]];
    [self assert:[@"{3, 0}", @"{11, 0}"] equals:[self selectionsInShownStringFrom:CPMakeRange(2, 0) afterCommands:[right, down]]];

    [self showString:emoji + @"\nabcdef"];

    [self assert:[@"{6, 0}", @"{0, 0}"] equals:[self selectionsInShownStringFrom:CPMakeRange(5, 0) afterCommands:[right, up]]];
    [self assert:[@"{8, 0}", @"{4, 0}"] equals:[self selectionsInShownStringFrom:CPMakeRange(7, 0) afterCommands:[right, up]]];
}

- (CPArray)selectionsInShownStringFrom:(CPRange)aRange afterCommands:(CPArray)someCommands
{
    return [self selectionsInString:[textView string] from:aRange afterCommands:someCommands];
}

// MARK: - Lines with spacing, tabs or attachments

- (void)testUpAndDownInTextWithLineSpacing
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        commands = [@selector(moveRight:), @selector(moveDown:), @selector(moveDown:), @selector(moveUp:), @selector(moveUp:)],
        expected = [@"{1, 0}", @"{5, 0}", @"{9, 0}", @"{5, 0}", @"{1, 0}"];

    [self showString:@"abc\ndef\nghi"];
    [style setLineSpacing:10.0];
    [[textView textStorage] addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 11)];
    [textView setSelectedRange:CPMakeRange(0, 0)];

    for (var i = 0; i < commands.length; i++)
    {
        [textView performSelector:commands[i] withObject:nil];
        [self assert:expected[i] equals:CPStringFromRange([textView selectedRange]) message:@"command " + i];
    }
}

/*
    "one" begins at 7 and "two" at 11. The tab ends 56 points from the beginning of the line, where the sixth
    letter of the first line stands.
*/
- (void)testUpAndDownInALineWithATab
{
    var right = @selector(moveRight:),
        up = @selector(moveUp:),
        down = @selector(moveDown:);

    [self showString:@"abcdef\none\ttwo"];

    [self assert:[@"{9, 0}", @"{2, 0}", @"{9, 0}"] equals:[self selectionsInShownStringFrom:CPMakeRange(8, 0) afterCommands:[right, up, down]]];
    [self assert:[@"{11, 0}", @"{6, 0}", @"{11, 0}"] equals:[self selectionsInShownStringFrom:CPMakeRange(10, 0) afterCommands:[right, up, down]]];
}

/*
    Eleven letters fit on a line, so the lines begin at 0, 3, 14 and 17. The first and the third are shorter
    than the others and end with a space. The place after that space is the start of the next line.
*/
- (void)testUpAndDownStayOnAShorterLineThatIsWrapped
{
    var right = @selector(moveRight:),
        up = @selector(moveUp:),
        down = @selector(moveDown:);

    [self showFourLinesInWidth:125.0];

    [self assert:[@"{12, 0}", @"{2, 0}", @"{12, 0}", @"{16, 0}", @"{26, 0}"]
          equals:[self selectionsInString:@"aa bbbbbbbbbb cc dddddddddd" from:CPMakeRange(11, 0) afterCommands:[right, up, down, down, down]]];
}

/*
    Both lines are centered, and begin 40 points further on than without the indent. "a" in the second line is
    below "c" in the first.
*/
- (void)testUpAndDownFromTheStartOfACenteredLine
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [self showString:@"abcdef\nab"];
    [style setFirstLineHeadIndent:40.0];
    [style setAlignment:CPCenterTextAlignment];
    [[textView textStorage] addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(0, 9)];

    [textView setSelectedRange:CPMakeRange(6, 0)];
    [textView moveRight:nil];
    [textView moveUp:nil];
    [self assert:@"{2, 0}" equals:CPStringFromRange([textView selectedRange])];

    [textView moveDown:nil];
    [self assert:@"{7, 0}" equals:CPStringFromRange([textView selectedRange])];

    [textView moveUpAndModifySelection:nil];
    [self assert:@"{2, 5}" equals:CPStringFromRange([textView selectedRange])];
}

/*
    At the end of the text, the insertion point stands after the last letter. On an empty last line, it stands
    at the start of the line.
*/
- (void)testUpAndDownFromTheEndOfTheText
{
    var right = @selector(moveRight:),
        up = @selector(moveUp:),
        down = @selector(moveDown:);

    [self showString:@"abcdef\nabc"];
    [self assert:[@"{10, 0}", @"{3, 0}", @"{10, 0}"] equals:[self selectionsInShownStringFrom:CPMakeRange(9, 0) afterCommands:[right, up, down]]];

    [self showString:@"abc\n"];
    [self assert:[@"{4, 0}", @"{0, 0}", @"{4, 0}"] equals:[self selectionsInShownStringFrom:CPMakeRange(3, 0) afterCommands:[right, up, down]]];
}

/*
    The text begins 20 points further on in the text view, but not in its text container.
*/
- (void)testUpAfterTypingAndAfterDeletingInATextViewWithAnInset
{
    [self showString:@"abcdef\nab"];
    [textView setTextContainerInset:CGSizeMake(20.0, 0.0)];
    [textView setSelectedRange:CPMakeRange(9, 0)];

    [textView insertText:@"c"];
    [textView moveUp:nil];
    [self assert:@"{3, 0}" equals:CPStringFromRange([textView selectedRange]) message:@"after typing"];

    [textView setSelectedRange:CPMakeRange(10, 0)];
    [textView deleteBackward:nil];
    [textView moveUp:nil];
    [self assert:@"{2, 0}" equals:CPStringFromRange([textView selectedRange]) message:@"after deleting"];
}

/*
    Without padding, the first line begins at the left edge of the text container. The second is indented and
    begins below "c".
*/
- (void)testUpReturnsToTheLeftEdgeOfTheTextContainer
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [self showString:@"abcd\nef"];
    [[textView textContainer] setLineFragmentPadding:0.0];
    [style setFirstLineHeadIndent:20.0];
    [[textView textStorage] addAttribute:CPParagraphStyleAttributeName value:style range:CPMakeRange(5, 2)];
    [textView setSelectedRange:CPMakeRange(0, 0)];

    [textView moveDown:nil];
    [self assert:@"{5, 0}" equals:CPStringFromRange([textView selectedRange])];

    [textView moveUp:nil];
    [self assert:@"{0, 0}" equals:CPStringFromRange([textView selectedRange])];
}

- (void)testDownAfterASelectionSetInCodeKeepsTheColumnOfThatSelection
{
    [self showString:@"abcdef\nabcdef"];
    [textView setSelectedRange:CPMakeRange(4, 0)];
    [textView moveRight:nil];

    [textView setSelectedRange:CPMakeRange(1, 0)];
    [textView moveDown:nil];
    [self assert:@"{8, 0}" equals:CPStringFromRange([textView selectedRange])];
}

/*
    The second line is shorter than the others. In the last case there is no line above, so Shift-Up does
    nothing, and Shift-Down moves the other end of the selection.
*/
- (void)testShiftUpAndShiftDownKeepTheColumn
{
    var up = @selector(moveUpAndModifySelection:),
        down = @selector(moveDownAndModifySelection:);

    [self showString:@"abcdef\nab\nabcdef"];
    [self assert:[@"{5, 4}", @"{5, 10}", @"{5, 4}", @"{5, 0}"]
          equals:[self selectionsInShownStringFrom:CPMakeRange(5, 0) afterCommands:[down, down, up, up]]];

    [self showString:@"abcdef\nabcdef"];
    [self assert:[@"{1, 3}", @"{1, 10}"] equals:[self selectionsInShownStringFrom:CPMakeRange(1, 3) afterCommands:[up, down]]];
}

- (void)testAPressToTheLeftOfALineWithATabGoesToItsStart
{
    [self showString:@"one\ttwo"];
    [textView setSelectedRange:CPMakeRange(7, 0)];

    [self assert:@"{0, 0}" equals:[self selectionAfterPressingAtDistances:[-3]]];
}

/*
    The view is 50 points high. The letters stand at the bottom of its line, far below the first line.
*/
- (void)testDownToALineWithAHighAttachment
{
    var view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 40.0, 50.0)];

    [self showString:@"abc\none\t"];
    [[textView textStorage] appendAttributedString:[CPTextStorage attributedStringWithAttachment:view]];

    [textView setSelectedRange:CPMakeRange(0, 0)];
    [textView moveRight:nil];
    [textView moveDown:nil];

    [self assert:@"{5, 0}" equals:CPStringFromRange([textView selectedRange])];
}

// MARK: - The delegate

/*
    Selects three letters, types another one in their place, and ends the editing.
*/
- (void)replaceThreeLettersAndEndEditing
{
    [theWindow makeFirstResponder:textView];
    [textView setSelectedRange:CPMakeRange(0, 3)];
    [textView insertText:@"x"];
    [theWindow makeFirstResponder:nil];
}

/*
    The selection changes twice: when the letters are selected, and when the insertion point moves behind the typed one.
*/
- (void)testTheDelegateIsToldOfEachChange
{
    var delegate = [[_CPTextViewTestListeningDelegate alloc] init];

    [textView setDelegate:delegate];
    [self replaceThreeLettersAndEndEditing];

    [self assert:[@"typing attributes", @"selection", @"begin", @"selection", @"text", @"end"] equals:[delegate messages]];
}

- (void)testAFormerDelegateIsToldNothing
{
    var former = [[_CPTextViewTestListeningDelegate alloc] init],
        present = [[_CPTextViewTestListeningDelegate alloc] init];

    [textView setDelegate:former];
    [textView setDelegate:present];
    [self replaceThreeLettersAndEndEditing];

    [self assert:[] equals:[former messages]];
    [self assert:[@"typing attributes", @"selection", @"begin", @"selection", @"text", @"end"] equals:[present messages]];

    [textView setDelegate:nil];
    [present setMessages:[]];
    [self replaceThreeLettersAndEndEditing];

    [self assert:[] equals:[present messages]];
}

/*
    The second delegate is set while the text view has no superview.
*/
- (void)testTheDelegateIsToldOnceAfterTheTextViewIsMoved
{
    var first = [[_CPTextViewTestListeningDelegate alloc] init],
        second = [[_CPTextViewTestListeningDelegate alloc] init];

    [textView setDelegate:first];
    [textView removeFromSuperview];
    [[theWindow contentView] addSubview:textView];
    [textView setString:@"one"];

    [self assert:[@"text"] equals:[first messages]];

    [first setMessages:[]];
    [textView removeFromSuperview];
    [textView setDelegate:second];
    [[theWindow contentView] addSubview:textView];
    [textView setString:@"two"];

    [self assert:[] equals:[first messages]];
    [self assert:[@"text"] equals:[second messages]];
}

- (void)testTheDelegateCanReplaceTheContextMenu
{
    var delegate = [[_CPTextViewTestDecidingDelegate alloc] init],
        menu = [CPMenu new],
        otherMenu = [CPMenu new];

    [delegate setMenu:otherMenu];
    [textView setMenu:menu];
    [textView setDelegate:delegate];
    [textView setSelectedRange:CPMakeRange(3, 6)];

    [self assert:otherMenu same:[textView menuForEvent:nil]];
    [self assert:menu same:[delegate proposedMenu]];
    [self assert:3 equals:[delegate characterIndex]];
}

/*
    The delegate carries out the command for the right arrow key, and leaves the others to the text view.
*/
- (void)testTheDelegateCanCarryOutACommand
{
    [self setFourLines];
    [textView setSelectedRange:CPMakeRange(0, 0)];
    [textView setDelegate:[[_CPTextViewTestDecidingDelegate alloc] init]];

    [textView doCommandBySelector:@selector(moveRight:)];
    [self assert:@"{0, 0}" equals:CPStringFromRange([textView selectedRange])];

    [textView doCommandBySelector:@selector(moveToEndOfDocument:)];
    [self assert:@"{34, 0}" equals:CPStringFromRange([textView selectedRange])];
}

// MARK: - Bindings

/*
    Plain text is bound to a string, and rich text to an attributed string.
*/
- (void)testABoundTextViewStoresItsTextWhenEditingEnds
{
    var bindings = [CPValueBinding, CPAttributedStringBinding],
        values = [@"one", [[CPAttributedString alloc] initWithString:@"one"]];

    for (var i = 0; i < bindings.length; i++)
    {
        var model = [[_CPTextViewTestModel alloc] init];

        [model setText:values[i]];
        [textView setRichText:(i === 1)];
        [textView bind:bindings[i] toObject:model withKeyPath:@"text" options:nil];

        [self assert:@"one" equals:[textView string] message:bindings[i]];

        [theWindow makeFirstResponder:textView];
        [textView setSelectedRange:CPMakeRange(3, 0)];
        [textView insertText:@" two"];

        [self assert:values[i] same:[model text] message:bindings[i] + " while the text is typed"];

        [theWindow makeFirstResponder:nil];

        var storedText = [model text],
            isAttributed = [storedText isKindOfClass:[CPAttributedString class]];

        [self assert:(i === 1) equals:isAttributed message:bindings[i] + " keeps the kind of its value"];
        [self assert:@"one two" equals:(isAttributed ? [storedText string] : storedText) message:bindings[i] + " after the text is typed"];

        [textView unbind:bindings[i]];
    }
}

- (void)testAContinuousBindingStoresTheTextWhileItIsTyped
{
    var model = [[_CPTextViewTestModel alloc] init];

    [model setText:@"one"];
    [textView bind:CPValueBinding toObject:model withKeyPath:@"text" options:@{ CPContinuouslyUpdatesValueBindingOption: YES }];

    [theWindow makeFirstResponder:textView];
    [textView setSelectedRange:CPMakeRange(3, 0)];
    [textView insertText:@" two"];
    [self assert:@"one two" equals:[model text]];

    [textView deleteBackward:nil];
    [self assert:@"one tw" equals:[model text]];

    [textView unbind:CPValueBinding];
}

/*
    The text view shows a placeholder as its text. It is not a value, and the user cannot change it.
*/
- (void)testATextViewShowsThePlaceholderOfItsBinding
{
    var model = [[_CPTextViewTestModel alloc] init];

    [model setText:CPNoSelectionMarker];
    [textView bind:CPValueBinding toObject:model withKeyPath:@"text" options:@{ CPNoSelectionPlaceholderBindingOption: @"Nothing is selected" }];

    [self assert:@"Nothing is selected" equals:[textView string]];
    [self assertNull:[textView objectValue]];
    [self assertFalse:[textView isEditable]];

    [model setText:@"one"];

    [self assert:@"one" equals:[textView string]];
    [self assert:@"one" equals:[textView objectValue]];
    [self assertTrue:[textView isEditable]];

    [model setText:nil];

    [self assert:@"" equals:[textView string]];
    [self assertTrue:[textView isEditable]];

    [textView unbind:CPValueBinding];
}

// MARK: - Archiving

/*
    Every setting has another value than in a new text view.
*/
- (void)testADecodedTextViewHasItsSettings
{
    var font = [CPFont boldSystemFontOfSize:20.0],
        original = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0)];

    [original setRichText:YES];
    [original setString:[[CPAttributedString alloc] initWithString:@"one" attributes:@{ CPFontAttributeName: font, CPForegroundColorAttributeName: [CPColor redColor] }]];
    [original setAllowsUndo:NO];
    [original setUsesFontPanel:NO];
    [original setUsesRuler:NO];
    [original setInsertionPointColor:[CPColor greenColor]];
    [original setSelectedTextAttributes:@{ CPBackgroundColorAttributeName: [CPColor yellowColor], CPForegroundColorAttributeName: [CPColor blueColor] }];
    [original setMaxSize:CGSizeMake(400.0, 500.0)];
    [original setHorizontallyResizable:YES];
    [original setVerticallyResizable:NO];

    var decoded = [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:original]],
        selectedTextAttributes = [decoded selectedTextAttributes],
        typingAttributes = [decoded typingAttributes];

    [self assertTrue:[decoded isRichText]];
    [self assert:@"one" equals:[decoded string]];
    [self assertFalse:[decoded allowsUndo]];
    [self assertFalse:[decoded usesFontPanel]];
    [self assertFalse:[decoded usesRuler]];
    [self assertTrue:[[CPColor greenColor] isEqual:[decoded insertionPointColor]]];
    [self assertTrue:[[CPColor yellowColor] isEqual:[selectedTextAttributes objectForKey:CPBackgroundColorAttributeName]]];
    [self assertTrue:[[CPColor blueColor] isEqual:[selectedTextAttributes objectForKey:CPForegroundColorAttributeName]]];
    [self assert:@"{400, 500}" equals:CPStringFromSize([decoded maxSize])];
    [self assertTrue:[decoded isHorizontallyResizable]];
    [self assertFalse:[decoded isVerticallyResizable]];

    // The text begins in this font and color, and so does the text that is typed next.
    [self assert:[font cssString] equals:[[decoded font] cssString]];
    [self assertTrue:[[CPColor redColor] isEqual:[decoded textColor]]];
    [self assert:[font cssString] equals:[[typingAttributes objectForKey:CPFontAttributeName] cssString]];
    [self assertTrue:[[CPColor redColor] isEqual:[typingAttributes objectForKey:CPForegroundColorAttributeName]]];
}

@end

@implementation CPTextViewTest (CPTextViewTestDelegate)

- (CPRange)textView:(CPTextView)aTextView willChangeSelectionFromCharacterRange:(CPRange)oldSelectedCharRange toCharacterRange:(CPRange)newSelectedCharRange
{
    return newSelectedCharRange;
}

- (CPDictionary)textView:(CPTextView)textView shouldChangeTypingAttributes:(CPDictionary)oldTypingAttributes toAttributes:(CPDictionary)newTypingAttributes
{
    return newTypingAttributes;
}

- (void)textViewDidChangeSelection:(CPNotification)aNotification
{

}

- (void)textViewDidChangeTypingAttributes:(CPNotification)aNotification
{

}

- (void)textDidChange:(CPNotification)aNotification
{

}

- (BOOL)textShouldBeginEditing:(CPText)aTextObject
{
    return YES;
}

- (void)textDidBeginEditing:(CPNotification)aNotification
{

}

- (BOOL)textShouldEndEditing:(CPText)aTextObject
{
    return YES;
}

- (void)textDidEndEditing:(CPNotification)aNotification
{

}

@end

/*
    Converts a font as the font manager's Bigger action does, one point larger.
*/
@implementation _CPTextViewTestBiggerFontSender : CPObject

- (CPFont)convertFont:(CPFont)aFont
{
    return [[CPFontManager sharedFontManager] convertFont:aFont toSize:[aFont size] + 1.0];
}

@end

/*
    Refuses every change of the text, and records what it is asked and told.
*/
@implementation _CPTextViewTestRefusingDelegate : CPObject
{
    CPArray refusedRanges @accessors;
    int     selectionChangeCount @accessors;
}

- (id)init
{
    if (self = [super init])
    {
        refusedRanges = [];
        selectionChangeCount = 0;
    }

    return self;
}

- (BOOL)textView:(CPTextView)aTextView shouldChangeTextInRange:(CPRange)aRange replacementString:(CPString)aString
{
    refusedRanges.push(CPStringFromRange(aRange));

    return NO;
}

- (void)textViewDidChangeSelection:(CPNotification)aNotification
{
    selectionChangeCount++;
}

@end

/*
    Counts the changes that a text storage tells it of.
*/
@implementation _CPTextViewTestStorageDelegate : CPObject
{
    int changeCount @accessors;
}

- (id)init
{
    if (self = [super init])
        changeCount = 0;

    return self;
}

- (void)textStorageDidProcessEditing:(CPNotification)aNotification
{
    changeCount++;
}

@end

/*
    Stands for a font panel in which a font was chosen.
*/
@implementation _CPTextViewTestFontSender : CPObject
{
    CPFont font @accessors;
}

- (CPFont)convertFont:(CPFont)aFont
{
    return font;
}

@end

/*
    Does not let editing begin.
*/
@implementation _CPTextViewTestIdleDelegate : CPObject

- (BOOL)textShouldBeginEditing:(CPText)aTextObject
{
    return NO;
}

@end

/*
    Writes down each new value that it is told of.
*/
@implementation _CPTextViewTestObserver : CPObject
{
    CPArray values @accessors;
}

- (id)init
{
    if (self = [super init])
        values = [];

    return self;
}

- (void)observeValueForKeyPath:(CPString)aKeyPath ofObject:(id)anObject change:(CPDictionary)aChange context:(id)aContext
{
    values.push([aChange objectForKey:CPKeyValueChangeNewKey]);
}

@end

/*
    Sends an action, and has neither a state nor a title.
*/
@implementation _CPTextViewTestItem : CPObject
{
    SEL action @accessors;
}

@end

/*
    Writes down what a text view tells its delegate, in the order in which it does.
*/
@implementation _CPTextViewTestListeningDelegate : CPObject
{
    CPArray messages @accessors;
}

- (id)init
{
    if (self = [super init])
        messages = [];

    return self;
}

- (void)textDidBeginEditing:(CPNotification)aNotification
{
    messages.push(@"begin");
}

- (void)textDidChange:(CPNotification)aNotification
{
    messages.push(@"text");
}

- (void)textDidEndEditing:(CPNotification)aNotification
{
    messages.push(@"end");
}

- (void)textViewDidChangeSelection:(CPNotification)aNotification
{
    messages.push(@"selection");
}

- (void)textViewDidChangeTypingAttributes:(CPNotification)aNotification
{
    messages.push(@"typing attributes");
}

@end

/*
    Has a context menu of its own, and carries out the command for the right arrow key without doing anything.
*/
@implementation _CPTextViewTestDecidingDelegate : CPObject
{
    CPMenu      menu @accessors;
    CPMenu      proposedMenu @accessors;
    unsigned    characterIndex @accessors;
}

- (CPMenu)textView:(CPTextView)aTextView menu:(CPMenu)aMenu forEvent:(CPEvent)anEvent atIndex:(unsigned)anIndex
{
    proposedMenu = aMenu;
    characterIndex = anIndex;

    return menu;
}

- (BOOL)textView:(CPTextView)aTextView doCommandBySelector:(SEL)aSelector
{
    return aSelector === @selector(moveRight:);
}

@end

/*
    Answers every new selection with its own, and writes down the former and the proposed one.
*/
@implementation _CPTextViewTestSelectingDelegate : CPObject
{
    CPArray requests @accessors;
    CPRange selection @accessors;
}

- (id)init
{
    if (self = [super init])
        requests = [];

    return self;
}

- (CPRange)textView:(CPTextView)aTextView willChangeSelectionFromCharacterRange:(CPRange)aRange toCharacterRange:(CPRange)aNewRange
{
    requests.push(CPStringFromRange(aRange) + @" to " + CPStringFromRange(aNewRange));

    return CPMakeRangeCopy(selection);
}

@end

/*
    Holds the value that a text view is bound to.
*/
@implementation _CPTextViewTestModel : CPObject
{
    id text @accessors;
}

@end

/*
    Colors the first three characters of a text storage whenever it is told of a change.
*/
@implementation _CPTextViewTestColoringDelegate : CPObject <CPTextStorageDelegate>

- (void)textStorage:(CPTextStorage)aTextStorage didProcessEditing:(CPTextStorageEditActions)aMask range:(CPRange)aRange changeInLength:(CPInteger)aChange
{
    [aTextStorage addAttribute:CPForegroundColorAttributeName value:[CPColor redColor] range:CPMakeRange(0, 3)];
}

@end

/*
    Has a color, as the color panel has when it sends -changeColor:.
*/
@implementation _CPTextViewTestColorSender : CPObject
{
    CPColor color @accessors;
}

@end

/*
    Describes a drop, as the drag server does.
*/
@implementation _CPTextViewTestDraggingInfo : CPObject
{
    CPPasteboard    draggingPasteboard @accessors;
    CGPoint         draggingLocation @accessors;
}

@end

/*
    Keeps the view that is to be dragged and the object that it comes from, and starts no drag.
*/
@implementation _CPTextViewTestDragWindow : CPWindow
{
    CPView  draggedView @accessors;
    id      dragSource @accessors;
}

- (void)dragView:(CPView)aView at:(CGPoint)viewLocation offset:(CGSize)mouseOffset event:(CPEvent)anEvent pasteboard:(CPPasteboard)aPasteboard source:(id)aSourceObject slideBack:(BOOL)slideBack
{
    draggedView = aView;
    dragSource = aSourceObject;
}

@end
