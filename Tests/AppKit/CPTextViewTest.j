@import <AppKit/CPApplication.j>
@import <AppKit/CPTextView.j>
@import <OJMoq/OJMoq.j>

@class _CPNativeInputManager

@global CPApp

@implementation CPTextViewTest : OJTestCase
{
    CPWindow    theWindow;
    CPTextView  textView;

    CPString    stringValue;

    OJMoqSpy    delegateSpy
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
}

- (void)tearDown
{
    [delegateSpy reset];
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

- (void)testPasteOfSystemClipboardText
{
    var font = [CPFont boldSystemFontOfSize:20.0],
        length = [stringValue length];

    [textView setRichText:YES];
    [self assertTrue:[theWindow makeFirstResponder:textView]];
    [[textView textStorage] addAttribute:CPFontAttributeName value:font range:CPMakeRange(0, 2)];

    [textView setSelectedRange:CPMakeRange(0, 2)];
    [textView copy:nil];

    // The system clipboard still holds the copied text, so the rich text is pasted.
    [textView setSelectedRange:CPMakeRange(length, 0)];
    [textView _pasteSystemClipboardString:@"My" asPlainText:NO];

    [self assert:stringValue + @"My" equals:[textView stringValue]];
    [self assert:[font cssString] equals:[[[textView textStorage] attribute:CPFontAttributeName atIndex:length effectiveRange:nil] cssString]];

    // Text copied elsewhere replaces the internal pasteboard, and is pasted as plain text.
    [textView _pasteSystemClipboardString:@"other" asPlainText:NO];

    [self assert:stringValue + @"Myother" equals:[textView stringValue]];
    [self assert:@"other" equals:[[CPPasteboard generalPasteboard] stringForType:CPStringPboardType]];
    [self assertTrue:([[CPPasteboard generalPasteboard] stringForType:_CPASPboardType] == nil) message:@"the out of date rich text is removed"];
}

/*
    The browser copies from a hidden element of the page. The tests give the
    text view a stand-in for that element.
*/
- (void)testSelectedTextReachesTheBrowserAsPlainText
{
    var markup = @"<img src=x onerror=alert(1)>",
        element = { textContent: @"", innerHTML: @"" };

    [textView setString:@"Text " + markup + @" &amp; more"];

    [textView setSelectedRange:CPMakeRange(5, markup.length)];
    [_CPNativeInputManager _putSelectionOfTextView:textView inElement:element];

    [self assert:markup equals:element.textContent];
    [self assert:@"" equals:element.innerHTML message:@"no text becomes HTML"];

    [textView setSelectedRange:CPMakeRange(5 + markup.length, 11)];
    [_CPNativeInputManager _putSelectionOfTextView:textView inElement:element];

    [self assert:@" &amp; more" equals:element.textContent];
    [self assert:@"" equals:element.innerHTML message:@"no text becomes HTML"];
}

- (void)testTheBrowserGetsAPlaceholderWhenNoTextIsSelected
{
    var element = { textContent: @"", innerHTML: @"" };

    [textView setSelectedRange:CPMakeRange(3, 0)];
    [_CPNativeInputManager _putSelectionOfTextView:textView inElement:element];

    [self assertTrue:element.textContent.length > 0 message:@"the browser pastes only where it can select something"];
    [self assert:@"" equals:element.innerHTML];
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
    [[textView textStorage] addAttribute:CPParagraphStyleAttributeName value:paragraphStyle range:CPMakeRange(3, 6)];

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
