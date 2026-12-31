/*
 *  CPTextViewClipboardTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-26.
 *  Copyright David Richardson 2026.
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 *
 * This library is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU
 * Lesser General Public License for more details.
 *
 * You should have received a copy of the GNU Lesser General Public
 * License along with this library; if not, write to the Free Software
 * Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA
 */

@import "_CPInputManagerTestCase.j"

@class _CPTextViewClipboardTestMenuView

@implementation CPTextViewClipboardTest : _CPInputManagerTestCase
{
    CPPasteboard    pasteboard;
    CPUndoManager   undoManager;
}

- (void)setUp
{
    [super setUp];
    [self setUpWindow];

    pasteboard = [CPPasteboard generalPasteboard];
    undoManager = [keyWindow undoManager];

    textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 200.0)];
    [textView setRichText:YES];
    [[keyWindow contentView] addSubview:textView];

    [self showText:@"one two three"];
    [self startWithFirstResponder:textView];
}

- (void)tearDown
{
    [textView removeFromSuperview];
    [pasteboard declareTypes:[] owner:nil];

    [super tearDown];
}

// MARK: - Text

- (void)showText:(CPString)aString
{
    var text = [[CPAttributedString alloc] initWithString:aString
                                               attributes:@{ CPFontAttributeName: [CPFont systemFontOfSize:12.0] }];

    [text addAttribute:CPFontAttributeName value:[CPFont systemFontOfSize:20.0] range:CPMakeRange(aString.indexOf(@"two"), 3)];
    [textView setString:text];
    [self moveToEndOfText];
}

- (void)moveToEndOfText
{
    [textView setSelectedRange:CPMakeRange([[textView string] length], 0)];
}

- (CPString)charactersOfText:(CPAttributedString)aText
{
    var result = @"";

    for (var i = 0; i < [aText length]; i++)
    {
        var character = [aText string].charAt(i),
            font = [aText attribute:CPFontAttributeName atIndex:i effectiveRange:nil];

        if ([aText attribute:CPAttachmentAttributeName atIndex:i effectiveRange:nil])
            character = @"@";

        result += [font size] === 20.0 ? character.toUpperCase() : character;
    }

    return result.replace(/\n/g, "\\n").replace(/\r/g, "\\r");
}

- (CPString)state
{
    return [self charactersOfText:[textView textStorage]] + @" " + CPStringFromRange([textView selectedRange]);
}

- (void)insertImageAtLocation:(int)aLocation
{
    var image = [[CPTextAttachment alloc] initWithData:[CPData dataWithRawString:@"image"] ofType:@"image/png"];

    [image setBounds:CGRectMake(0.0, 0.0, 20.0, 10.0)];
    [textView setSelectedRange:CPMakeRange(aLocation, 0)];
    [textView insertText:[CPAttributedString attributedStringWithAttachment:image]];
}

- (CPString)RTFWithText:(CPString)aString
{
    return @"{\\rtf1\\ansi{\\fonttbl\\f0\\fswiss Helvetica;}\\f0\\fs40 " + aString + @"}";
}

- (CPAttributedString)textInArchiveOnPasteboard
{
    return [pasteboard _objectFromArchiveForType:_CPASPboardType];
}

// MARK: - Events

- (JSObject)copyRange:(CPRange)aRange
{
    effects = [];
    [textView setSelectedRange:aRange];
    [self deliver:@"Copy" with:{}];
    [self endRunLoopPass];
    [self moveToEndOfText];

    var writes = [self effectsNamed:@"WriteClipboard"];

    [self assert:1 equals:writes.length];

    return writes[0].contents.strings;
}

- (void)pasteStrings:(JSObject)strings files:(CPArray)files
{
    [self deliver:@"Paste" with:{ contents: { strings: strings, files: files } }];
    [self endRunLoopPass];
}

- (void)pasteStrings:(JSObject)strings
{
    [self pasteStrings:strings files:[]];
}

- (void)pressCommandVWithStrings:(JSObject)strings
{
    [self deliver:@"PasteKey" forEvent:[self keyEventWithCharacters:@"v" modifierFlags:CPCommandKeyMask] with:{}];
    [self pasteStrings:strings];
}

- (void)sendPasteAction:(SEL)anAction withStrings:(JSObject)strings
{
    [self assertTrue:[CPApp sendAction:anAction to:nil from:nil]];
    [inputManager handleEvent:{ name: @"ClipboardRead", contents: { strings: strings, files: [] } }];
    [self endRunLoopPass];
}

// MARK: - Copy

- (void)testCopyWritesTheSelectedTextToThePasteboard
{
    [textView setSelectedRange:CPMakeRange(4, 3)];
    [textView copy:nil];

    var text = [[textView textStorage] attributedSubstringFromRange:CPMakeRange(4, 3)],
        rtf = [_CPRTFProducer produceRTF:text documentAttributes:@{}];

    [self assert:[CPStringPboardType, CPRTFPboardType, _CPSmartPboardType, _CPASPboardType] equals:[pasteboard types]];
    [self assert:@"two" equals:[pasteboard stringForType:CPStringPboardType]];
    [self assert:rtf equals:[pasteboard stringForType:CPRTFPboardType]];
    [self assert:@"TWO" equals:[self charactersOfText:[self textInArchiveOnPasteboard]]];

    [self insertImageAtLocation:7];
    [textView setSelectedRange:CPMakeRange(4, 4)];
    [textView copy:nil];
    [self assert:@"two" equals:[pasteboard stringForType:CPStringPboardType] message:@"no character for the image"];
    [self assert:@"TWO@" equals:[self charactersOfText:[self textInArchiveOnPasteboard]]];

    [textView setRichText:NO];
    [textView setSelectedRange:CPMakeRange(0, 3)];
    [textView copy:nil];
    [self assert:[CPStringPboardType, _CPSmartPboardType] equals:[pasteboard types]];
    [self assert:@"one" equals:[pasteboard stringForType:CPStringPboardType]];
}

- (void)testCopyIsOneChangeOfThePasteboard
{
    var changeCount = [pasteboard changeCount];

    [textView setSelectedRange:CPMakeRange(4, 3)];
    [textView copy:nil];
    [self assert:changeCount + 1 equals:[pasteboard changeCount]];
}

- (void)testCopyWritesTheTextAndItsRTFToTheClipboard
{
    var strings = [self copyRange:CPMakeRange(4, 3)];

    [self assertValue:{ "text/plain": @"two", "text/rtf": [pasteboard stringForType:CPRTFPboardType] } equals:strings];

    [textView setRichText:NO];
    [self assertValue:{ "text/plain": @"one" } equals:[self copyRange:CPMakeRange(0, 3)]];
}

- (void)testCopyWithoutASelectionLeavesThePasteboardAndTheClipboardUnchanged
{
    [self copyRange:CPMakeRange(4, 3)];

    var changeCount = [pasteboard changeCount];

    effects = [];
    [self deliver:@"Copy" with:{}];
    [self endRunLoopPass];

    [self assert:changeCount equals:[pasteboard changeCount]];
    [self assert:1 equals:[self effectsNamed:@"PreventDefault"].length];
    [self assert:[] equals:[self effectsNamed:@"WriteClipboard"]];
}

// MARK: - Cut

- (void)testCutCopiesAndDeletesTheSelectedText
{
    [undoManager removeAllActions];
    [textView setSelectedRange:CPMakeRange(4, 3)];

    [self deliver:@"Cut" with:{}];
    [self endRunLoopPass];

    [self assert:@"one  three {4, 0}" equals:[self state]];
    [self assert:@"two" equals:[self effectsNamed:@"WriteClipboard"][0].contents.strings["text/plain"]];

    var changeCount = [pasteboard changeCount];

    [self deliver:@"Cut" with:{}];
    [self assert:@"one  three {4, 0}" equals:[self state] message:@"without a selection"];
    [self assert:changeCount equals:[pasteboard changeCount]];

    [undoManager undo];
    [self assert:@"one TWO three {4, 3}" equals:[self state]];
}

- (void)testCutLeavesReadOnlyTextAndThePasteboardUnchanged
{
    var changeCount = [pasteboard changeCount];

    [textView setEditable:NO];
    [textView setSelectedRange:CPMakeRange(4, 3)];
    [textView cut:nil];

    [self assert:@"one TWO three {4, 3}" equals:[self state]];
    [self assert:changeCount equals:[pasteboard changeCount]];
}

// MARK: - Command-V

- (void)testCommandVPastesAWordInOnePieceAnyNumberOfTimes
{
    var kindsOfText = [
            {
                isRichText: YES,
                states: [
                    @"one TWO three {13, 0}",
                    @"one TWO three TWO {17, 0}",
                    @"one TWO three TWO TWO {21, 0}",
                    @"one TWO three TWO TWO TWO {25, 0}"
                ]
            },
            {
                isRichText: NO,
                states: [
                    @"one TWO three {13, 0}",
                    @"one TWO three two {17, 0}",
                    @"one TWO three two two {21, 0}",
                    @"one TWO three two two two {25, 0}"
                ]
            }
        ];

    textView._previousSelectionGranularity = CPSelectByWord;

    for (var i = 0; i < kindsOfText.length; i++)
    {
        var states = kindsOfText[i].states,
            kind = kindsOfText[i].isRichText ? @"rich text" : @"plain text";

        [self showText:@"one two three"];
        [textView setRichText:kindsOfText[i].isRichText];

        var strings = [self copyRange:CPMakeRange(4, 3)],
            changeCount = [pasteboard changeCount];

        [undoManager removeAllActions];

        for (var paste = 1; paste < states.length; paste++)
        {
            [self pressCommandVWithStrings:strings];

            [self assert:states[paste] equals:[self state] message:kind + @", paste " + paste];
            [self assert:changeCount equals:[pasteboard changeCount] message:kind + @", paste " + paste];
        }

        for (var paste = states.length - 1; paste > 0; paste--)
        {
            [undoManager undo];
            [self assert:states[paste - 1] equals:[self state] message:kind + @", Undo of paste " + paste];
        }

        [self assertFalse:[undoManager canUndo] message:kind];
    }
}

- (void)addMenuWithPaste
{
    var menu = [[CPMenu alloc] initWithTitle:@"Edit"],
        view = [[_CPTextViewClipboardTestMenuView alloc] initWithFrame:CGRectMakeZero()];

    [menu addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    [view setMenu:menu];
    [[keyWindow contentView] addSubview:view];
}

- (int)numberOfPasteMessagesDuring:(Function)aFunction
{
    var count = 0,
        paste = class_replaceMethod([CPTextView class], @selector(paste:), function(aReceiver, aSelector, aSender)
        {
            count++;

            return paste(aReceiver, aSelector, aSender);
        });

    try
    {
        aFunction();
    }
    finally
    {
        class_replaceMethod([CPTextView class], @selector(paste:), paste);
    }

    return count;
}

- (void)testCommandVSendsPasteOnce
{
    var strings = [self copyRange:CPMakeRange(4, 3)],
        press = function() { [self pressCommandVWithStrings:strings]; };

    [self assert:1 equals:[self numberOfPasteMessagesDuring:press] message:@"without a menu item"];
    [self assert:@"one TWO threeTWO {16, 0}" equals:[self state]];

    [self addMenuWithPaste];
    [self assert:1 equals:[self numberOfPasteMessagesDuring:press] message:@"with a menu item"];
    [self assert:@"one TWO threeTWOTWO {19, 0}" equals:[self state]];

    [textView setEditable:NO];
    [self assert:0 equals:[self numberOfPasteMessagesDuring:press] message:@"with a disabled menu item"];
    [self assert:@"one TWO threeTWOTWO {19, 0}" equals:[self state]];
}

- (void)testCommandVLeavesReadOnlyTextUnchanged
{
    var strings = [self copyRange:CPMakeRange(4, 3)];

    [textView setEditable:NO];
    [self pressCommandVWithStrings:strings];
    [self assert:@"one TWO three {13, 0}" equals:[self state]];
}

// MARK: - Paste from a menu

- (void)testPasteFromAMenuInsertsTheContentsOfTheClipboard
{
    var strings = [self copyRange:CPMakeRange(4, 3)];

    [self sendPasteAction:@selector(paste:) withStrings:strings];
    [self assert:@"one TWO threeTWO {16, 0}" equals:[self state]];

    [self showText:@"one two three"];
    [self sendPasteAction:@selector(pasteAsPlainText:) withStrings:strings];
    [self assert:@"one TWO threetwo {16, 0}" equals:[self state]];

    [self showText:@"one two three"];
    [self sendPasteAction:@selector(paste:) withStrings:{ "text/plain": @"other" }];
    [self assert:@"one TWO threeother {18, 0}" equals:[self state]];
}

// MARK: - Contents

/*
    CPTextView pastes the image from the archive on the general pasteboard. The
    string and the RTF on the clipboard omit the image.
*/
- (void)testAnImageCopiedInTheApplicationIsPasted
{
    [self insertImageAtLocation:7];

    var strings = [self copyRange:CPMakeRange(4, 4)];

    [self pasteStrings:strings];
    [self assert:@"one TWO@ threeTWO@ {18, 0}" equals:[self state]];

    [self pasteStrings:{ "text/plain": @"two" }];
    [self assert:@"one TWO@ threeTWO@TWO@ {22, 0}" equals:[self state]];

    strings = [self copyRange:CPMakeRange(7, 1)];
    [self assert:[@"text/rtf"] equals:Object.keys(strings)];

    [self pasteStrings:strings];
    [self assert:@"one TWO@ threeTWO@TWO@@ {23, 0}" equals:[self state] message:@"without a string"];

    [self pasteStrings:{}];
    [self assert:@"one TWO@ threeTWO@TWO@@@ {24, 0}" equals:[self state] message:@"without a string and RTF"];
}

- (void)testTextFromAnotherApplicationIsPasted
{
    [self copyRange:CPMakeRange(0, 3)];

    [self pasteStrings:{ "text/plain": @"one", "text/rtf": [self RTFWithText:@"one"] }];
    [self assert:@"one TWO threeONE {16, 0}" equals:[self state]];

    [self pasteStrings:{ "text/plain": @"big", "text/rtf": [self RTFWithText:@"big"] }];
    [self assert:@"one TWO threeONEBIG {19, 0}" equals:[self state]];
    [self assert:[CPStringPboardType, CPRTFPboardType] equals:[pasteboard types]];

    [self copyRange:CPMakeRange(4, 3)];
    [self pasteStrings:{ "text/plain": @"other" }];
    [self assert:@"one TWO threeONEBIGother {24, 0}" equals:[self state]];
    [self assert:[CPStringPboardType] equals:[pasteboard types]];
}

- (void)testPlainTextAcceptsOnlyTheCharacters
{
    var strings = [self copyRange:CPMakeRange(4, 3)];

    [textView setRichText:NO];
    [self pasteStrings:strings];
    [self assert:@"one TWO threetwo {16, 0}" equals:[self state]];
}

- (void)testTextCopiedInTheApplicationRetainsItsAttributesAndLineEndings
{
    var strings = { "text/plain": @"one\r\ntwo" };

    [self showText:@"one\ntwo"];
    [self copyRange:CPMakeRange(0, 7)];

    [self pasteStrings:strings];
    [self assert:@"one\\nTWOone\\nTWO {14, 0}" equals:[self state]];

    [self pasteStrings:strings];
    [self assert:@"one\\nTWOone\\nTWOone\\nTWO {21, 0}" equals:[self state]];

    [self showText:@"two\none"];
    [textView setRichText:NO];
    [self copyRange:CPMakeRange(0, 7)];
    [self pasteStrings:{ "text/plain": @"two\r\none" }];
    [self assert:@"TWO\\nonetwo\\none {14, 0}" equals:[self state] message:@"plain text"];
}

- (void)testImagesArePastedOnlyWithoutText
{
    var files = [{ type: "image/png", name: "image.png" }],
        pastedImages = [],
        insertImages = class_replaceMethod([CPTextView class], @selector(_insertImagesFromItemProviders:), function(aReceiver, aSelector, someItemProviders)
        {
            pastedImages.push(someItemProviders);
        });

    try
    {
        [textView setRichText:NO];
        [self pasteStrings:{} files:files];
        [self assert:0 equals:pastedImages.length message:@"plain text"];

        [textView setRichText:YES];
        [self pasteStrings:{} files:files];
        [self assert:1 equals:pastedImages.length];
        [self assert:1 equals:pastedImages[0].length];
        [self assertTrue:[pastedImages[0][0] hasItemConformingToTypeIdentifier:@"image/png"]];
        [self assert:@"one TWO three {13, 0}" equals:[self state]];

        [self pasteStrings:{ "text/plain": @"other" } files:files];
        [self assert:1 equals:pastedImages.length];
        [self assert:@"one TWO threeother {18, 0}" equals:[self state]];
    }
    finally
    {
        class_replaceMethod([CPTextView class], @selector(_insertImagesFromItemProviders:), insertImages);
    }
}

@end

@implementation _CPTextViewClipboardTestMenuView : CPView

- (BOOL)performKeyEquivalent:(CPEvent)anEvent
{
    return [[self menu] performKeyEquivalent:anEvent];
}

@end
