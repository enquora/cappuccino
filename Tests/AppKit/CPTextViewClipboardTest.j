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

/*
    Tests of Copy, Cut and Paste in a text view. Text reaches the system clipboard in two ways. For a key, the browser
    sends a clipboard event to the hidden element in which text views type. For a menu item it sends none, and the
    asynchronous Clipboard API is used.

    The tests need no DOM. Plain objects stand for the element, the browser's events and the Clipboard API.
*/

@import <AppKit/AppKit.j>

@class CPPlatformPasteboard
@class _CPNativeInputManager
@class _CPTextViewClipboardTestField

@global CPApp

@implementation CPTextViewClipboardTest : OJTestCase
{
    CPWindow    theWindow;
    CPTextView  textView;

    /* What the hidden element listens to: pairs of an event's name and a function. */
    CPArray     listeners;
    JSObject    element;

    /* The questions for the text on the system clipboard, and the texts written to it. */
    CPArray     readings;
    CPArray     writtenStrings;

    /* What the browser's events have put off for a moment. */
    CPArray     delayedFunctions;
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];

    /* Titled, so that it can become the key window. */
    theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 300.0) styleMask:CPTitledWindowMask];
    [theWindow makeKeyWindow];

    textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 200.0)];
    [textView setRichText:YES];
    [[theWindow contentView] addSubview:textView];
    [theWindow makeFirstResponder:textView];

    readings = [];
    writtenStrings = [];
    delayedFunctions = [];

    [[CPPasteboard generalPasteboard] declareTypes:[] owner:nil];

    [self showText:@"one two three"];
    [self makeElement];
}

- (void)tearDown
{
    [textView removeFromSuperview];
    [[CPPasteboard generalPasteboard] declareTypes:[] owner:nil];
}

/*
    Shows a text in which "two" has 20 points and the rest 12, with the insertion point at its end.
*/
- (void)showText:(CPString)aString
{
    var text = [[CPAttributedString alloc] initWithString:aString attributes:@{CPFontAttributeName: [CPFont systemFontOfSize:12.0]}];

    [text addAttribute:CPFontAttributeName value:[CPFont systemFontOfSize:20.0] range:CPMakeRange(aString.indexOf(@"two"), 3)];
    [textView setString:text];
    [textView setSelectedRange:CPMakeRange(aString.length, 0)];
}

/*
    Returns the characters of a text. Those with 20 points are capital letters. An image is shown as @, and the
    characters that end a line as \n and \r.
*/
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

/*
    Returns RTF as another application writes it, with a text of 20 points.
*/
- (CPString)RTFWithText:(CPString)aString
{
    return @"{\\rtf1\\ansi{\\fonttbl\\f0\\fswiss Helvetica;}\\f0\\fs40 " + aString + @"}";
}

/*
    From now on, the action that is sent comes from a key.
*/
- (void)pressKeyWithModifierFlags:(unsigned)someFlags
{
    CPApp._currentEvent = [CPEvent keyEventWithType:CPKeyDown
                                           location:CGPointMakeZero()
                                      modifierFlags:someFlags
                                          timestamp:0
                                       windowNumber:[theWindow windowNumber]
                                            context:nil
                                         characters:@"c"
                        charactersIgnoringModifiers:@"c"
                                          isARepeat:NO
                                            keyCode:0
                                        isActionKey:YES];
}

// MARK: - Stand-ins for the browser

/*
    Has the hidden element made for typing, from a document that is a plain object.
*/
- (void)makeElement
{
    var savedDOMAvailable = CPDOMAvailable,
        hadDocument = global.hasOwnProperty("document"),
        savedDocument = global.document;

    CPDOMAvailable = YES;
    global.document = {
        body: { appendChild: function(aChild) {} },
        createElement: function(aName)
        {
            listeners = [];
            element = {
                style: {},
                innerHTML: "",
                addEventListener: function(aType, aFunction) { listeners.push([aType, aFunction]); }
            };

            return element;
        }
    };

    try
    {
        [_CPNativeInputManager initialize];
    }
    finally
    {
        CPDOMAvailable = savedDOMAvailable;

        if (hadDocument)
            global.document = savedDocument;
        else
            delete global.document;
    }
}

/*
    Sends the hidden element a clipboard event. someData holds the clipboard's strings by their type. Returns what the
    application has put on the clipboard, in the same form.
*/
- (JSObject)sendEvent:(CPString)aType withData:(JSObject)someData files:(CPArray)someFiles
{
    var result = {},
        isPrevented = NO,
        savedSetTimeout = global.setTimeout,
        event = {
            type: aType,
            preventDefault: function() { isPrevented = YES; },
            clipboardData: {
                files: someFiles,
                getData: function(aFormat) { return someData[aFormat] || ""; },
                setData: function(aFormat, aString) { result[aFormat] = aString; }
            }
        };

    global.setTimeout = function(aFunction) { delayedFunctions.push(aFunction); };

    try
    {
        if (element["on" + aType])
            element["on" + aType](event);

        listeners.forEach(function(aListener)
        {
            if (aListener[0] === aType)
                aListener[1](event);
        });
    }
    finally
    {
        global.setTimeout = savedSetTimeout;
    }

    [self assertTrue:isPrevented message:@"the browser must not change the element itself"];

    return result;
}

- (void)runDelayedFunctions
{
    var functions = delayedFunctions;

    delayedFunctions = [];
    functions.forEach(function(aFunction) { aFunction(); });
}

/*
    Calls aFunction as in a browser that has the Clipboard API. A question for the text is kept, and the test answers it
    later. Views would look for their elements while aFunction runs, so it must not change what they show.
*/
- (void)withClipboardAPIPerform:(Function)aFunction
{
    var savedDOMAvailable = CPDOMAvailable,
        savedNavigator = Object.getOwnPropertyDescriptor(global, "navigator"),
        clipboard = {
            readText: function()
            {
                return { then: function(anAnswer, aRefusal) { readings.push({ answer: anAnswer, refuse: aRefusal }); } };
            },
            writeText: function(aString)
            {
                writtenStrings.push(aString);

                return { then: function(anAnswer, aRefusal) {} };
            }
        };

    CPDOMAvailable = YES;
    Object.defineProperty(global, "navigator", { value: { clipboard: clipboard }, configurable: true, writable: true });

    try
    {
        aFunction();
    }
    finally
    {
        CPDOMAvailable = savedDOMAvailable;

        if (savedNavigator)
            Object.defineProperty(global, "navigator", savedNavigator);
        else
            delete global.navigator;
    }
}

// MARK: - Copy

- (void)testCopyPutsTheSelectedTextOnThePasteboard
{
    var pasteboard = [CPPasteboard generalPasteboard];

    [textView setSelectedRange:CPMakeRange(4, 3)];
    [textView copy:nil];

    var rtf = [_CPRTFProducer produceRTF:[[textView textStorage] attributedSubstringFromRange:CPMakeRange(4, 3)] documentAttributes:@{}];

    [self assert:[CPStringPboardType, CPRTFPboardType, _CPSmartPboardType, _CPASPboardType] equals:[pasteboard types]];
    [self assert:@"two" equals:[pasteboard stringForType:CPStringPboardType]];
    [self assert:rtf equals:[pasteboard stringForType:CPRTFPboardType]];
    [self assert:@"TWO" equals:[self charactersOfText:[self textInArchiveOnPasteboard]]];

    [self insertImageAtLocation:7];
    [textView setSelectedRange:CPMakeRange(4, 4)];
    [textView copy:nil];
    [self assert:@"two" equals:[pasteboard stringForType:CPStringPboardType] message:@"the string has no character for the image"];
    [self assert:@"TWO@" equals:[self charactersOfText:[self textInArchiveOnPasteboard]]];

    [textView setRichText:NO];
    [textView setSelectedRange:CPMakeRange(0, 3)];
    [textView copy:nil];
    [self assert:[CPStringPboardType, _CPSmartPboardType] equals:[pasteboard types]];
    [self assert:@"one" equals:[pasteboard stringForType:CPStringPboardType]];
}

- (CPAttributedString)textInArchiveOnPasteboard
{
    return [CPKeyedUnarchiver unarchiveObjectWithData:[CPData dataWithRawString:[[CPPasteboard generalPasteboard] stringForType:_CPASPboardType]]];
}

- (void)testCopyFromAMenuAlsoWritesToTheSystemClipboard
{
    var copy = function() { [textView copy:nil]; };

    [textView setSelectedRange:CPMakeRange(4, 3)];
    [self withClipboardAPIPerform:copy];
    [self assert:[@"two"] equals:writtenStrings];

    [textView setSelectedRange:CPMakeRange(4, 0)];
    [self withClipboardAPIPerform:copy];
    [self assert:[@"two"] equals:writtenStrings message:@"without a selection"];

    [self pressKeyWithModifierFlags:CPCommandKeyMask];
    [textView setSelectedRange:CPMakeRange(0, 3)];
    [self withClipboardAPIPerform:copy];
    [self assert:[@"two"] equals:writtenStrings message:@"with a key, the browser sends an event of its own"];
    [self assert:@"one" equals:[[CPPasteboard generalPasteboard] stringForType:CPStringPboardType]];
}

/*
    Some browsers let a page write to the clipboard, but not read it.
*/
- (void)testCopyFromAMenuDoesNotDependOnReadingTheClipboard
{
    [textView setSelectedRange:CPMakeRange(4, 3)];
    [self withClipboardAPIPerform:function()
    {
        delete global.navigator.clipboard.readText;
        [textView copy:nil];
    }];

    [self assert:[@"two"] equals:writtenStrings];
}

- (void)testCopyIsOneChangeOfThePasteboard
{
    var pasteboard = [CPPasteboard generalPasteboard],
        changeCount = [pasteboard changeCount];

    [textView setSelectedRange:CPMakeRange(4, 3)];
    [textView copy:nil];
    [self assert:changeCount + 1 equals:[pasteboard changeCount]];
}

/*
    A field is edited in the window's field editor. Some fields, such as a token field, have an element of their own.
*/
- (void)testFieldsCopyToTheSystemClipboardInTheSameWay
{
    var editor = [theWindow fieldEditor:YES forObject:nil],
        field = [[_CPTextViewClipboardTestField alloc] initWithFrame:CGRectMake(0.0, 0.0, 100.0, 24.0)],
        responders = [editor, field];

    [[theWindow contentView] addSubview:editor];
    [editor setString:@"Original"];
    [editor setSelectedRange:CPMakeRange(1, 3)];
    [field setEditable:YES];
    [field setStringValue:@"Original"];

    for (var i = 0; i < responders.length; i++)
    {
        var message = [responders[i] className],
            copy = function() { [responders[i] copy:nil]; };

        writtenStrings = [];
        CPApp._currentEvent = nil;
        [self withClipboardAPIPerform:copy];
        [self assert:[@"rig"] equals:writtenStrings message:message];

        [self pressKeyWithModifierFlags:CPCommandKeyMask];
        [self withClipboardAPIPerform:copy];
        [self assert:[@"rig"] equals:writtenStrings message:message + @", with a key"];
    }

    [editor removeFromSuperview];
}

/*
    Without the Clipboard API, Cut and Copy in the menu of a field could not reach the system clipboard.
*/
- (void)testTheMenuOfAFieldOffersCutAndCopyIfThePageCanWriteToTheClipboard
{
    var field = [[_CPTextViewClipboardTestField alloc] initWithFrame:CGRectMake(0.0, 0.0, 100.0, 24.0)],
        menu = nil;

    [field setEditable:YES];
    [field setStringValue:@"Original"];

    menu = [field menuForEvent:nil];
    [self assertFalse:[[menu itemAtIndex:0] isEnabled]];
    [self assertFalse:[[menu itemAtIndex:1] isEnabled]];

    [self withClipboardAPIPerform:function() { menu = [field menuForEvent:nil]; }];
    [self assertTrue:[[menu itemAtIndex:0] isEnabled]];
    [self assertTrue:[[menu itemAtIndex:1] isEnabled]];
}

// MARK: - Cut

- (void)testCutFromAMenuDeletesTheSelectedText
{
    var pasteboard = [CPPasteboard generalPasteboard];

    [textView setSelectedRange:CPMakeRange(4, 3)];
    [self pressKeyWithModifierFlags:CPCommandKeyMask];
    [textView cut:nil];
    [self assert:@"one TWO three {4, 3}" equals:[self state] message:@"with a key, the browser sends an event of its own"];
    [self assertNull:[pasteboard stringForType:CPStringPboardType]];

    CPApp._currentEvent = nil;
    [textView cut:nil];
    [self assert:@"one  three {4, 0}" equals:[self state]];
    [self assert:@"two" equals:[pasteboard stringForType:CPStringPboardType]];

    [textView cut:nil];
    [self assert:@"one  three {4, 0}" equals:[self state] message:@"without a selection"];
    [self assert:@"two" equals:[pasteboard stringForType:CPStringPboardType]];
}

// MARK: - Paste from a menu

/*
    Sends the text view an action that asks for the text on the system clipboard once. Returns the question.
*/
- (JSObject)questionAfterAction:(SEL)anAction
{
    readings = [];
    [self withClipboardAPIPerform:function() { [textView performSelector:anAction withObject:nil]; }];
    [self assert:1 equals:readings.length];

    return readings[0];
}

- (void)testPasteFromAMenuReadsTheSystemClipboard
{
    var pasteboard = [CPPasteboard generalPasteboard],
        undoManager = [theWindow undoManager];

    [textView setSelectedRange:CPMakeRange(4, 3)];
    [textView copy:nil];
    [textView setSelectedRange:CPMakeRange(13, 0)];

    [self questionAfterAction:@selector(paste:)].answer(@"two");
    [self assert:@"one TWO threeTWO {16, 0}" equals:[self state] message:@"text that was copied here"];
    [self assert:0 equals:[undoManager groupingLevel] message:@"the paste is a step of its own for Undo"];

    [self showText:@"one two three"];
    [self questionAfterAction:@selector(pasteAsPlainText:)].answer(@"two");
    [self assert:@"one TWO threetwo {16, 0}" equals:[self state]];

    [self showText:@"one two three"];
    [self questionAfterAction:@selector(paste:)].answer(@"");
    [self questionAfterAction:@selector(paste:)].refuse(@"refused by the test");
    [self assert:@"one TWO three {13, 0}" equals:[self state] message:@"no text, or no permission to read it"];
    [self assert:@"two" equals:[pasteboard stringForType:CPStringPboardType]];

    [self questionAfterAction:@selector(paste:)].answer(@"other");
    [self assert:@"one TWO threeother {18, 0}" equals:[self state] message:@"text from elsewhere"];
    [self assert:[CPStringPboardType] equals:[pasteboard types]];
    [self assert:@"other" equals:[pasteboard stringForType:CPStringPboardType]];
}

- (void)testTextCopiedHereIsRecognizedIfTheSystemClipboardChangesItsLineEnds
{
    [self showText:@"one\ntwo"];
    [textView setSelectedRange:CPMakeRange(0, 7)];
    [textView copy:nil];
    [textView setSelectedRange:CPMakeRange(7, 0)];

    [self questionAfterAction:@selector(paste:)].answer(@"one\r\ntwo");
    [self assert:@"one\\nTWOone\\nTWO {14, 0}" equals:[self state]];
}

- (void)testPasteWithoutTheClipboardAPITakesThePasteboard
{
    [textView setSelectedRange:CPMakeRange(4, 3)];
    [textView copy:nil];
    [textView setSelectedRange:CPMakeRange(13, 0)];

    [textView paste:nil];
    [self assert:@"one TWO threeTWO {16, 0}" equals:[self state]];

    [self showText:@"one two three"];
    [textView pasteAsPlainText:nil];
    [self assert:@"one TWO threetwo {16, 0}" equals:[self state]];
}

- (void)testPasteWithAKeyIsLeftToTheBrowser
{
    [textView setSelectedRange:CPMakeRange(4, 3)];
    [textView copy:nil];
    [textView setSelectedRange:CPMakeRange(13, 0)];
    [self pressKeyWithModifierFlags:CPCommandKeyMask];

    [self withClipboardAPIPerform:function()
    {
        [textView paste:nil];
        [textView pasteAsPlainText:nil];
    }];

    [self assert:0 equals:readings.length];
    [self assert:@"one TWO three {13, 0}" equals:[self state]];
}

// MARK: - The browser's events

/*
    Selects a range, and sends the events of Copy from the browser. Returns what is then on the clipboard. The insertion
    point goes to the end of the text.
*/
- (JSObject)dataAfterCopyingRange:(CPRange)aRange
{
    [textView setSelectedRange:aRange];

    var result = [self sendEvent:@"copy" withData:{} files:[]];

    [textView setSelectedRange:CPMakeRange([[textView string] length], 0)];

    return result;
}

- (void)testTheBrowsersCopyEventCarriesTheTextAndItsRTF
{
    var pasteboard = [CPPasteboard generalPasteboard],
        data = nil;

    [textView setSelectedRange:CPMakeRange(4, 3)];
    [self withClipboardAPIPerform:function() { data = [self sendEvent:@"copy" withData:{} files:[]]; }];
    [self assert:@"two" equals:data["text/plain"]];
    [self assert:0 equals:data["text/rtf"].indexOf("{\\rtf1")];
    [self assert:[pasteboard stringForType:CPRTFPboardType] equals:data["text/rtf"]];
    [self assert:[] equals:writtenStrings message:@"the event is enough"];

    [textView setRichText:NO];
    data = [self dataAfterCopyingRange:CPMakeRange(0, 3)];
    [self assert:[@"text/plain"] equals:Object.keys(data)];
    [self assert:@"one" equals:data["text/plain"]];
}

- (void)testTheBrowsersCutEventCopiesAtOnceAndDeletesAfterAMoment
{
    [textView setSelectedRange:CPMakeRange(4, 3)];

    var data = [self sendEvent:@"cut" withData:{} files:[]];

    [self assert:@"two" equals:data["text/plain"]];
    [self assert:[[CPPasteboard generalPasteboard] stringForType:CPRTFPboardType] equals:data["text/rtf"]];
    [self assert:@"one TWO three {4, 3}" equals:[self state]];

    [self runDelayedFunctions];
    [self assert:@"one  three {4, 0}" equals:[self state]];
}

/*
    RTF does not carry images. The pasteboard of the application does, and is used for text that was copied here.
*/
- (void)testTheBrowsersPasteEventBringsBackWhatWasCopiedHere
{
    [self insertImageAtLocation:7];

    var data = [self dataAfterCopyingRange:CPMakeRange(4, 4)];

    [self sendEvent:@"paste" withData:data files:[]];
    [self assert:@"one TWO@ threeTWO@ {18, 0}" equals:[self state]];

    [self sendEvent:@"paste" withData:{ "text/plain": @"two" } files:[]];
    [self assert:@"one TWO@ threeTWO@TWO@ {22, 0}" equals:[self state] message:@"if the clipboard has lost the RTF"];
}

/*
    The first text is the same as the one that was copied here, but another application has copied it since.
*/
- (void)testTheBrowsersPasteEventBringsTextFromElsewhere
{
    var pasteboard = [CPPasteboard generalPasteboard];

    [self dataAfterCopyingRange:CPMakeRange(0, 3)];

    [self sendEvent:@"paste" withData:{ "text/plain": @"one", "text/rtf": [self RTFWithText:@"one"] } files:[]];
    [self assert:@"one TWO threeONE {16, 0}" equals:[self state]];

    [self sendEvent:@"paste" withData:{ "text/plain": @"big", "text/rtf": [self RTFWithText:@"big"] } files:[]];
    [self assert:@"one TWO threeONEBIG {19, 0}" equals:[self state]];
    [self assert:[CPStringPboardType] equals:[pasteboard types]];
    [self assert:@"big" equals:[pasteboard stringForType:CPStringPboardType]];

    [self dataAfterCopyingRange:CPMakeRange(4, 3)];
    [self sendEvent:@"paste" withData:{ "text/plain": @"other" } files:[]];
    [self assert:@"one TWO threeONEBIG {19, 0}" equals:[self state]];

    [self runDelayedFunctions];
    [self assert:@"one TWO threeONEBIGother {24, 0}" equals:[self state]];
    [self assert:[CPStringPboardType] equals:[pasteboard types]];
}

- (void)testShiftOrOptionPastesTheTextWithoutItsAttributes
{
    var data = [self dataAfterCopyingRange:CPMakeRange(4, 3)],
        modifierFlags = [CPShiftKeyMask, CPAlternateKeyMask];

    for (var i = 0; i < modifierFlags.length; i++)
    {
        [self showText:@"one two three"];
        [self pressKeyWithModifierFlags:CPCommandKeyMask | modifierFlags[i]];
        [self sendEvent:@"paste" withData:data files:[]];
        [self assert:@"one TWO threetwo {16, 0}" equals:[self state]];
    }
}

- (void)testPlainTextTakesOnlyTheCharactersOfAPasteEvent
{
    var data = [self dataAfterCopyingRange:CPMakeRange(4, 3)];

    [textView setRichText:NO];

    [self sendEvent:@"paste" withData:data files:[]];
    [self assert:@"one TWO three {13, 0}" equals:[self state]];

    [self runDelayedFunctions];
    [self assert:@"one TWO threetwo {16, 0}" equals:[self state]];

    [self sendEvent:@"paste" withData:{} files:[]];
    [self runDelayedFunctions];
    [self assert:@"one TWO threetwotwo {19, 0}" equals:[self state] message:@"an event without a text brings what was copied here"];
}

/*
    From now on, the window handles each paste event after the hidden element, as it does in a page.
*/
- (void)letTheWindowHandlePasteEvents
{
    var windowPasteboard = [[CPPlatformPasteboard alloc] init];

    windowPasteboard.supportsNativeCopyAndPaste = YES;
    listeners.push(["paste", function(anEvent) { [windowPasteboard nativePasteEvent:anEvent]; }]);
}

/*
    A paste only reads the pasteboard, so the same text can be pasted any number of times. A word that was selected by a
    double-click gets a space in front of it each time.
*/
- (void)testPasteWithAKeyLeavesThePasteboardAsItIs
{
    var pasteboard = [CPPasteboard generalPasteboard],
        expectedStates = [
            [YES, @"one TWO three TWO {17, 0}", @"one TWO three TWO TWO {21, 0}"],
            [NO,  @"one TWO three two {17, 0}", @"one TWO three two two {21, 0}"]
        ];

    [self letTheWindowHandlePasteEvents];
    [self pressKeyWithModifierFlags:CPCommandKeyMask];
    textView._previousSelectionGranularity = CPSelectByWord;

    for (var i = 0; i < expectedStates.length; i++)
    {
        var isRichText = expectedStates[i][0],
            message = isRichText ? @"rich text" : @"plain text";

        [self showText:@"one two three"];
        [textView setRichText:isRichText];

        var data = [self dataAfterCopyingRange:CPMakeRange(4, 3)],
            types = [[pasteboard types] copy],
            changeCount = [pasteboard changeCount];

        for (var paste = 1; paste <= 2; paste++)
        {
            [self sendEvent:@"paste" withData:data files:[]];
            [self runDelayedFunctions];

            [self assert:expectedStates[i][paste] equals:[self state] message:message + @", paste " + paste];
            [self assert:changeCount equals:[pasteboard changeCount] message:message + @", paste " + paste];
            [self assert:types equals:[pasteboard types] message:message + @", paste " + paste];
            [self assert:@"two" equals:[pasteboard stringForType:CPStringPboardType] message:message + @", paste " + paste];
        }
    }
}

/*
    A system clipboard can change the line ends of a text. It is still the text that was copied here, so it keeps its
    attributes. The window handles the same event after the hidden element, and must see that too, or the text would
    lose its attributes for the next time.
*/
- (void)testTextCopiedHereKeepsItsAttributesIfAPasteEventHasOtherLineEnds
{
    var data = { "text/plain": @"one\r\ntwo" };

    [self letTheWindowHandlePasteEvents];
    [self showText:@"one\ntwo"];
    [self pressKeyWithModifierFlags:CPCommandKeyMask];
    [self dataAfterCopyingRange:CPMakeRange(0, 7)];

    [self sendEvent:@"paste" withData:data files:[]];
    [self assert:@"one\\nTWOone\\nTWO {14, 0}" equals:[self state]];

    [self sendEvent:@"paste" withData:data files:[]];
    [self assert:@"one\\nTWOone\\nTWOone\\nTWO {21, 0}" equals:[self state] message:@"for the second time"];
}

- (void)testPlainTextCopiedHereKeepsItsLineEndsIfAPasteEventHasOthers
{
    [self showText:@"two\none"];
    [textView setRichText:NO];
    [self dataAfterCopyingRange:CPMakeRange(0, 7)];

    [self sendEvent:@"paste" withData:{ "text/plain": @"two\r\none" } files:[]];
    [self runDelayedFunctions];
    [self assert:@"TWO\\nonetwo\\none {14, 0}" equals:[self state]];
}

/*
    Such as a screenshot. If there is also a text, that is pasted.
*/
- (void)testTheBrowsersPasteEventBringsAnImage
{
    var files = [{ type: "image/png", name: "image.png" }],
        insertedItems = [],
        insertImages = class_replaceMethod([CPTextView class], @selector(_insertImagesFromItemProviders:), function(aReceiver, aSelector, someItemProviders)
        {
            insertedItems.push(someItemProviders);
        });

    try
    {
        [textView setRichText:NO];
        [self sendEvent:@"paste" withData:{} files:files];
        [self runDelayedFunctions];
        [self assert:0 equals:insertedItems.length message:@"plain text has no images"];

        [textView setRichText:YES];
        [self sendEvent:@"paste" withData:{} files:files];
        [self runDelayedFunctions];
        [self assert:1 equals:insertedItems.length];
        [self assert:1 equals:insertedItems[0].length];
        [self assertTrue:[insertedItems[0][0] hasItemConformingToTypeIdentifier:@"image/png"]];
        [self assert:@"one TWO three {13, 0}" equals:[self state]];

        [self sendEvent:@"paste" withData:{ "text/plain": @"other" } files:files];
        [self runDelayedFunctions];
        [self assert:1 equals:insertedItems.length];
        [self assert:@"one TWO threeother {18, 0}" equals:[self state]];
    }
    finally
    {
        class_replaceMethod([CPTextView class], @selector(_insertImagesFromItemProviders:), insertImages);
    }
}

@end

/*
    A field that is edited in an element of its own, as a token field is. Its selection is given.
*/
@implementation _CPTextViewClipboardTestField : CPTextField
{
}

+ (BOOL)_editsWithFieldEditor
{
    return NO;
}

- (CPRange)selectedRange
{
    return CPMakeRange(1, 3);
}

@end
