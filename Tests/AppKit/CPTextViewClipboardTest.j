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
    These tests cover Copy, Cut and Paste in a text view. The system clipboard is accessed in two ways. After a key press,
    the browser sends a clipboard event to the hidden element that receives keyboard input for text views. After a click
    on a menu item it sends no such event, and the asynchronous Clipboard API is used.

    The tests do not need a DOM. Plain JavaScript objects replace the hidden element, the browser's events and the
    Clipboard API. A simulated Command-V follows the same path as in a browser: the window receives the key event, the
    hidden element receives the paste event, and the window receives the paste event too unless its propagation is
    stopped.
*/

@import <AppKit/AppKit.j>

@class CPPlatformPasteboard
@class _CPNativeInputManager
@class _CPTextViewClipboardTestField
@class _CPTextViewClipboardTestMenuView

@global CPApp

@implementation CPTextViewClipboardTest : OJTestCase
{
    CPWindow    theWindow;
    CPTextView  textView;

    /* The event listeners of the hidden element, each a pair of an event name and a function. */
    CPArray     listeners;
    JSObject    element;

    /* The object that handles the key events and clipboard events of the window. */
    CPPlatformPasteboard    windowPasteboard;

    /* The pending requests to read the system clipboard, and the strings that were written to it. */
    CPArray     readings;
    CPArray     writtenStrings;

    /* The functions that were passed to setTimeout while a browser event was handled. */
    CPArray     delayedFunctions;
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];

    /* The window has a title bar because a window without one cannot become the key window. */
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

    windowPasteboard = [[CPPlatformPasteboard alloc] init];
    windowPasteboard.supportsNativeCopyAndPaste = YES;

    [self showText:@"one two three"];
    [self makeElement];
}

- (void)tearDown
{
    [textView removeFromSuperview];
    [[CPPasteboard generalPasteboard] declareTypes:[] owner:nil];
}

/*
    Sets the text of the text view to aString, with "two" at 20 points and the rest at 12 points, and places the insertion
    point at the end.
*/
- (void)showText:(CPString)aString
{
    var text = [[CPAttributedString alloc] initWithString:aString attributes:@{CPFontAttributeName: [CPFont systemFontOfSize:12.0]}];

    [text addAttribute:CPFontAttributeName value:[CPFont systemFontOfSize:20.0] range:CPMakeRange(aString.indexOf(@"two"), 3)];
    [textView setString:text];
    [textView setSelectedRange:CPMakeRange(aString.length, 0)];
}

/*
    Returns the characters of aText. Characters at 20 points are returned as capital letters, images as @, and line
    breaks as \n and \r.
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
    Returns RTF that contains aString at 20 points and differs from the RTF that Cappuccino produces.
*/
- (CPString)RTFWithText:(CPString)aString
{
    return @"{\\rtf1\\ansi{\\fonttbl\\f0\\fswiss Helvetica;}\\f0\\fs40 " + aString + @"}";
}

- (CPEvent)keyEventWithCharacters:(CPString)someCharacters modifierFlags:(unsigned)someFlags
{
    return [CPEvent keyEventWithType:CPKeyDown
                            location:CGPointMakeZero()
                       modifierFlags:someFlags
                           timestamp:0
                        windowNumber:[theWindow windowNumber]
                             context:nil
                          characters:someCharacters
         charactersIgnoringModifiers:someCharacters.toLowerCase()
                           isARepeat:NO
                             keyCode:0
                         isActionKey:NO];
}

/*
    Makes a key-down event the current event, so that actions sent afterwards appear to come from a key.
*/
- (void)pressKeyWithModifierFlags:(unsigned)someFlags
{
    CPApp._currentEvent = [self keyEventWithCharacters:@"c" modifierFlags:someFlags];
}

// MARK: - Stand-ins for the browser

/*
    Makes _CPNativeInputManager create its hidden element, with a plain object in place of the document.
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
                nodeName: "DIV",
                style: {},
                innerHTML: "",
                addEventListener: function(aType, aFunction) { listeners.push([aType, aFunction]); },
                contains: function(aNode) { return aNode === element; }
            };

            return element;
        }
    };

    try
    {
        [_CPNativeInputManager initialize];

        /* In a browser, contentEditable is a string even if it was set to a Boolean value. */
        element.contentEditable = "" + !!element.contentEditable;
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
    Sends a clipboard event to the hidden element. someData maps each type on the system clipboard to its string. Returns
    the data that the application wrote to the clipboard, in the same format.
*/
- (JSObject)sendEvent:(CPString)aType withData:(JSObject)someData files:(CPArray)someFiles
{
    return [self sendEvent:aType toNode:element withData:someData files:someFiles];
}

/*
    Sends a clipboard event to aNode, which is the hidden element or another node of the page. A paste event is then sent
    to the window as well, unless its propagation was stopped. The arguments and the result are the same as for
    -sendEvent:withData:files:.
*/
- (JSObject)sendEvent:(CPString)aType toNode:(JSObject)aNode withData:(JSObject)someData files:(CPArray)someFiles
{
    var result = {},
        isPrevented = NO,
        isStopped = NO,
        savedSetTimeout = global.setTimeout,
        event = {
            type: aType,
            target: aNode,
            preventDefault: function() { isPrevented = YES; },
            stopPropagation: function() { isStopped = YES; },
            clipboardData: {
                files: someFiles,
                getData: function(aFormat) { return someData[aFormat] || ""; },
                setData: function(aFormat, aString) { result[aFormat] = aString; }
            }
        };

    global.setTimeout = function(aFunction) { delayedFunctions.push(aFunction); };

    try
    {
        if (aNode === element)
            listeners.forEach(function(aListener)
            {
                if (aListener[0] === aType)
                    aListener[1](event);
            });

        if (aType === "paste" && !isStopped)
            [windowPasteboard nativePasteEvent:event];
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
    Simulates Command-V while aNode has the focus. The window receives the key event first. The paste event is then sent to
    aNode, unless the key event was stopped. someData maps each type on the system clipboard to its string.
*/
- (void)pressPasteKeyInNode:(JSObject)aNode withData:(JSObject)someData
{
    var isStopped = NO,
        keyEvent = [self keyEventWithCharacters:@"v" modifierFlags:CPPlatformActionKeyMask];

    keyEvent._DOMEvent = { target: aNode, preventDefault: function() { isStopped = YES; }, stopPropagation: function() {} };
    [windowPasteboard windowMaySendKeyEvent:keyEvent];

    if (![windowPasteboard windowShouldSuppressKeyEvent])
        [CPApp sendEvent:keyEvent];

    if (!isStopped && ![windowPasteboard windowShouldStopPropagation])
        [self sendEvent:@"paste" toNode:aNode withData:someData files:[]];
}

/*
    Adds a menu to the window that contains a Paste item with the key equivalent Command-V.
*/
- (void)addMenuWithPaste
{
    var menu = [[CPMenu alloc] initWithTitle:@"Edit"],
        view = [[_CPTextViewClipboardTestMenuView alloc] initWithFrame:CGRectMakeZero()];

    [menu addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    [view setMenu:menu];
    [[theWindow contentView] addSubview:view];
}

/*
    Calls aFunction and returns the number of paste: messages that text views received during the call.
*/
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

/*
    Calls aFunction with a simulated Clipboard API. Each request to read the clipboard is added to readings, and the test
    completes it later. CPDOMAvailable is YES during the call, so aFunction must not change the display of a view, which
    would then try to use DOM elements that do not exist.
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
    Copy must also work in a browser that lets the page write to the clipboard but not read it.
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
    Most text fields are edited in the window's field editor, but some, such as a token field, use their own DOM element.
    Both kinds are tested.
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
    Without the Clipboard API, the Cut and Copy items in the menu of a field cannot write to the system clipboard, so they
    must be disabled.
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
    Sends anAction to the text view, asserts that it requests the text on the system clipboard exactly once, and returns
    that request. The test completes the request by calling its answer or refuse function.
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

/*
    The key equivalent of a menu item, such as Shift-Command-V, may also be a paste shortcut of the browser. The browser
    must not paste in addition to the menu item.
*/
- (void)testTheKeyOfAMenuItemPastesInPlaceOfTheBrowser
{
    var actions = [[@selector(paste:), @"one TWO threeTWO {16, 0}"], [@selector(pasteAsPlainText:), @"one TWO threetwo {16, 0}"]];

    [textView setSelectedRange:CPMakeRange(4, 3)];
    [textView copy:nil];

    for (var i = 0; i < actions.length; i++)
    {
        var isStopped = NO,
            keyEvent = [self keyEventWithCharacters:@"V" modifierFlags:CPPlatformActionKeyMask | CPShiftKeyMask];

        keyEvent._DOMEvent = { target: element, preventDefault: function() { isStopped = YES; }, stopPropagation: function() {} };
        CPApp._currentEvent = keyEvent;

        [self showText:@"one two three"];
        [self questionAfterAction:actions[i][0]].answer(@"two");
        [self assert:actions[i][1] equals:[self state]];
        [self assertTrue:isStopped message:actions[i][0]];
    }
}

// MARK: - Command-V

/*
    Command-V in a text view is held back until the browser's paste event, because the simulated browser here has no
    Clipboard API. Other key combinations with V, and Command-V in an input element of the page, are not held back.
*/
- (void)testCommandVInATextViewWaitsForThePasteEvent
{
    var field = { nodeName: "INPUT" },
        presses = [
            [element, @"v", CPPlatformActionKeyMask, YES],
            [element, @"V", CPPlatformActionKeyMask | CPAlphaShiftKeyMask, YES],
            [element, @"V", CPPlatformActionKeyMask | CPShiftKeyMask, NO],
            [element, @"v", CPPlatformActionKeyMask | CPAlternateKeyMask, NO],
            [element, @"v", CPCommandKeyMask | CPControlKeyMask, NO],
            [element, @"v", 0, NO],
            [element, @"b", CPPlatformActionKeyMask, NO],
            [field, @"v", CPPlatformActionKeyMask, NO]
        ];

    for (var i = 0; i < presses.length; i++)
    {
        var keyEvent = [self keyEventWithCharacters:presses[i][1] modifierFlags:presses[i][2]],
            waits = presses[i][3],
            message = @"press " + i;

        keyEvent._DOMEvent = { target: presses[i][0] };
        [windowPasteboard windowMaySendKeyEvent:keyEvent];

        [self assert:waits equals:[windowPasteboard windowShouldSuppressKeyEvent] message:message];
        [self assert:waits equals:[windowPasteboard windowShouldNotStopPropagation] message:message];
    }
}

/*
    Every Command-V must insert the whole word with its attributes, and every Undo must remove one whole word. Pasting must
    not change the general pasteboard. Because the word was selected by word, a space is inserted before it.
*/
- (void)testCommandVPastesAWordInOnePieceAnyNumberOfTimes
{
    var pasteboard = [CPPasteboard generalPasteboard],
        undoManager = [theWindow undoManager],
        kindsOfText = [
            [YES, [@"one TWO three {13, 0}", @"one TWO three TWO {17, 0}", @"one TWO three TWO TWO {21, 0}", @"one TWO three TWO TWO TWO {25, 0}"]],
            [NO,  [@"one TWO three {13, 0}", @"one TWO three two {17, 0}", @"one TWO three two two {21, 0}", @"one TWO three two two two {25, 0}"]]
        ];

    textView._previousSelectionGranularity = CPSelectByWord;

    for (var i = 0; i < kindsOfText.length; i++)
    {
        var isRichText = kindsOfText[i][0],
            states = kindsOfText[i][1],
            kind = isRichText ? @"rich text" : @"plain text";

        [self showText:@"one two three"];
        [textView setRichText:isRichText];

        var data = [self dataAfterCopyingRange:CPMakeRange(4, 3)],
            types = [[pasteboard types] copy],
            changeCount = [pasteboard changeCount];

        [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
        [undoManager removeAllActions];

        for (var paste = 1; paste < states.length; paste++)
        {
            var message = kind + @", paste " + paste;

            [self pressPasteKeyInNode:element withData:data];

            [self assert:states[paste] equals:[self state] message:message];
            [self assert:0 equals:[undoManager groupingLevel] message:message];
            [self assert:changeCount equals:[pasteboard changeCount] message:message];
            [self assert:types equals:[pasteboard types] message:message];
            [self assert:@"two" equals:[pasteboard stringForType:CPStringPboardType] message:message];
        }

        for (var paste = states.length - 1; paste > 0; paste--)
        {
            [undoManager undo];
            [self assert:states[paste - 1] equals:[self state] message:kind + @", Undo of paste " + paste];
        }

        [self assertFalse:[undoManager canUndo] message:kind];
    }

    [self assert:0 equals:delayedFunctions.length message:@"nothing waits for a timer"];
}

/*
    If the application copied the text itself, Command-V reads it through the Clipboard API. The key event is not passed
    on to the browser, so no paste event is sent.
*/
- (void)testCommandVPastesTextThatWasCopiedHereWithoutTheBrowser
{
    var undoManager = [theWindow undoManager],
        states = [@"one TWO three {13, 0}", @"one TWO three TWO {17, 0}", @"one TWO three TWO TWO {21, 0}", @"one TWO three TWO TWO TWO {25, 0}"];

    textView._previousSelectionGranularity = CPSelectByWord;

    var data = [self dataAfterCopyingRange:CPMakeRange(4, 3)],
        press = function() { [self pressPasteKeyInNode:element withData:data]; };

    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
    [undoManager removeAllActions];

    for (var i = 1; i < states.length; i++)
    {
        readings = [];
        [self withClipboardAPIPerform:press];
        [self assert:1 equals:readings.length message:@"paste " + i];
        [self assert:states[i - 1] equals:[self state] message:@"no paste event, paste " + i];

        readings[0].answer(@"two");
        [self assert:states[i] equals:[self state] message:@"paste " + i];
    }

    for (var i = states.length - 1; i > 0; i--)
    {
        [undoManager undo];
        [self assert:states[i - 1] equals:[self state] message:@"Undo of paste " + i];
    }

    [self assertFalse:[undoManager canUndo]];
}

/*
    Returns whether Command-V is held back until the browser's paste event when the Clipboard API is available.
*/
- (BOOL)commandVWaitsForThePasteEvent
{
    var keyEvent = [self keyEventWithCharacters:@"v" modifierFlags:CPPlatformActionKeyMask],
        result = NO;

    keyEvent._DOMEvent = { target: element };

    [self withClipboardAPIPerform:function()
    {
        [windowPasteboard windowMaySendKeyEvent:keyEvent];
        result = [windowPasteboard windowShouldSuppressKeyEvent];
    }];

    /* Any other key event discards the Command-V event that is held back. */
    [windowPasteboard windowMaySendKeyEvent:[self keyEventWithCharacters:@"a" modifierFlags:0]];

    return result;
}

- (void)testCommandVNeedsThePasteEventIfTheClipboardMayHaveChanged
{
    [self assertTrue:[self commandVWaitsForThePasteEvent] message:@"nothing was copied here"];

    var data = [self dataAfterCopyingRange:CPMakeRange(4, 3)];
    [self assertFalse:[self commandVWaitsForThePasteEvent] message:@"a text was copied here"];

    [self questionAfterAction:@selector(paste:)].answer(@"");
    [self assertTrue:[self commandVWaitsForThePasteEvent] message:@"the clipboard holds no text, but perhaps an image"];

    [self sendEvent:@"paste" withData:data files:[]];
    [self assertFalse:[self commandVWaitsForThePasteEvent] message:@"the clipboard still holds the RTF that was copied here"];

    [self questionAfterAction:@selector(paste:)].answer(@"other");
    [self assertTrue:[self commandVWaitsForThePasteEvent] message:@"a text from elsewhere"];
}

- (void)testCommandVPutsTheBrowsersInsertionPointIntoTheElementForThePasteEvent
{
    var nodes = [],
        contents = nil;

    element.innerHTML = "x";
    window.getSelection = function()
    {
        return { collapse: function(aNode, anOffset) { nodes.push(aNode); contents = element.innerHTML; } };
    };

    try
    {
        [self assertTrue:[self commandVWaitsForThePasteEvent]];
    }
    finally
    {
        delete window.getSelection;
    }

    [self assert:1 equals:nodes.length];
    [self assertTrue:nodes[0] === element];
    [self assert:"" equals:contents message:@"nothing is left from the typing"];
}

/*
    The browser's copy event reaches the hidden element first and then the window, which causes copy: to be sent again. The
    change count of the general pasteboard increases a second time, but its text still matches the system clipboard.
*/
- (void)testCommandVNeedsNoPasteEventAfterCommandCWithAMenuItem
{
    var menu = [[CPMenu alloc] initWithTitle:@"Edit"],
        view = [[_CPTextViewClipboardTestMenuView alloc] initWithFrame:CGRectMakeZero()],
        event = {
            type: "copy",
            target: element,
            preventDefault: function() {},
            stopPropagation: function() {},
            clipboardData: { setData: function(aFormat, aString) {} }
        };

    [menu addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [view setMenu:menu];
    [[theWindow contentView] addSubview:view];
    [textView setSelectedRange:CPMakeRange(4, 3)];

    [self sendEvent:@"copy" withData:{} files:[]];

    var changeCount = [[CPPasteboard generalPasteboard] changeCount];

    [windowPasteboard nativeCopyOrCutEvent:event];
    [self assertTrue:([[CPPasteboard generalPasteboard] changeCount] > changeCount) message:@"the menu item copies too"];
    [self assert:@"two" equals:[[CPPasteboard generalPasteboard] stringForType:CPStringPboardType]];
    [self assertFalse:[self commandVWaitsForThePasteEvent]];
}

/*
    Command-V must send paste: exactly once, whether or not a menu item has it as a key equivalent. If that menu item is
    disabled, paste: must not be sent.
*/
- (void)testCommandVSendsPasteOnce
{
    var data = [self dataAfterCopyingRange:CPMakeRange(4, 3)],
        press = function() { [self pressPasteKeyInNode:element withData:data]; };

    [self assert:1 equals:[self numberOfPasteMessagesDuring:press] message:@"without a menu item"];
    [self assert:@"one TWO threeTWO {16, 0}" equals:[self state]];

    [self addMenuWithPaste];
    [self assert:1 equals:[self numberOfPasteMessagesDuring:press] message:@"with a menu item"];
    [self assert:@"one TWO threeTWOTWO {19, 0}" equals:[self state]];

    [textView setEditable:NO];
    [self assert:0 equals:[self numberOfPasteMessagesDuring:press] message:@"the menu item is disabled"];
    [self assert:@"one TWO threeTWOTWO {19, 0}" equals:[self state]];
}

- (void)testCommandVDoesNotChangeReadOnlyText
{
    var data = [self dataAfterCopyingRange:CPMakeRange(4, 3)];

    [textView setEditable:NO];
    [self pressPasteKeyInNode:element withData:data];
    [self assert:@"one TWO three {13, 0}" equals:[self state]];
}

/*
    If the hidden element has lost the browser's focus, the paste event is sent to the body of the page, and only the window
    handles it.
*/
- (void)testCommandVPastesIfTheHiddenElementDoesNotHaveTheFocus
{
    var data = [self dataAfterCopyingRange:CPMakeRange(4, 3)],
        body = { nodeName: "BODY" },
        press = function() { [self pressPasteKeyInNode:body withData:data]; };

    [self addMenuWithPaste];
    [self assert:1 equals:[self numberOfPasteMessagesDuring:press]];
    [self assert:@"one TWO threeTWO {16, 0}" equals:[self state]];
}

// MARK: - The browser's events

/*
    Selects aRange, sends the browser's copy event to the hidden element, and places the insertion point at the end of the
    text. Returns the data that the application wrote to the clipboard.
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
    The RTF that the application writes does not include images, but the archive on the general pasteboard does. Text that
    was copied in the application must therefore be pasted from the general pasteboard.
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
    The first paste event contains the same characters that the application copied, but different RTF, as if another
    application had copied the same word afterwards. The text must then be pasted from the event's RTF.
*/
- (void)testTheBrowsersPasteEventBringsTextFromElsewhere
{
    var pasteboard = [CPPasteboard generalPasteboard];

    [self dataAfterCopyingRange:CPMakeRange(0, 3)];

    [self sendEvent:@"paste" withData:{ "text/plain": @"one", "text/rtf": [self RTFWithText:@"one"] } files:[]];
    [self assert:@"one TWO threeONE {16, 0}" equals:[self state]];

    [self sendEvent:@"paste" withData:{ "text/plain": @"big", "text/rtf": [self RTFWithText:@"big"] } files:[]];
    [self assert:@"one TWO threeONEBIG {19, 0}" equals:[self state]];
    [self assert:[CPStringPboardType, CPRTFPboardType] equals:[pasteboard types]];
    [self assert:@"big" equals:[pasteboard stringForType:CPStringPboardType]];

    [self questionAfterAction:@selector(paste:)].answer(@"big");
    [self assert:@"one TWO threeONEBIGBIG {22, 0}" equals:[self state] message:@"the pasteboard has the attributes for a menu item too"];

    [self dataAfterCopyingRange:CPMakeRange(4, 3)];
    [self sendEvent:@"paste" withData:{ "text/plain": @"other" } files:[]];
    [self assert:@"one TWO threeONEBIGBIGother {27, 0}" equals:[self state]];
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
    [self assert:@"one TWO threetwo {16, 0}" equals:[self state]];

    [self sendEvent:@"paste" withData:{} files:[]];
    [self assert:@"one TWO threetwotwo {19, 0}" equals:[self state] message:@"an event without a text brings what was copied here"];
}

/*
    The system clipboard may convert the line endings of a text. The text must still be recognized as the one that the
    application copied, and it must keep its attributes every time it is pasted.
*/
- (void)testTextCopiedHereKeepsItsAttributesIfAPasteEventHasOtherLineEnds
{
    var data = { "text/plain": @"one\r\ntwo" };

    [self showText:@"one\ntwo"];
    [self dataAfterCopyingRange:CPMakeRange(0, 7)];

    [self pressPasteKeyInNode:element withData:data];
    [self assert:@"one\\nTWOone\\nTWO {14, 0}" equals:[self state]];

    [self pressPasteKeyInNode:element withData:data];
    [self assert:@"one\\nTWOone\\nTWOone\\nTWO {21, 0}" equals:[self state] message:@"for the second time"];
}

- (void)testPlainTextCopiedHereKeepsItsLineEndsIfAPasteEventHasOthers
{
    [self showText:@"two\none"];
    [textView setRichText:NO];
    [self dataAfterCopyingRange:CPMakeRange(0, 7)];

    [self sendEvent:@"paste" withData:{ "text/plain": @"two\r\none" } files:[]];
    [self assert:@"TWO\\nonetwo\\none {14, 0}" equals:[self state]];
}

/*
    A rich text view must insert an image from the clipboard, such as a screenshot. If the clipboard also contains text,
    only the text must be pasted.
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
        [self assert:0 equals:insertedItems.length message:@"plain text has no images"];

        [textView setRichText:YES];
        [self sendEvent:@"paste" withData:{} files:files];
        [self assert:1 equals:insertedItems.length];
        [self assert:1 equals:insertedItems[0].length];
        [self assertTrue:[insertedItems[0][0] hasItemConformingToTypeIdentifier:@"image/png"]];
        [self assert:@"one TWO three {13, 0}" equals:[self state]];

        [self sendEvent:@"paste" withData:{ "text/plain": @"other" } files:files];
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
    A text field that, like a token field, is edited in its own DOM element instead of the field editor. Its selected range
    is fixed, because the tests have no DOM element from which it could be read.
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

/*
    A view that passes the key equivalents it receives to its menu, as the menu bar does.
*/
@implementation _CPTextViewClipboardTestMenuView : CPView
{
}

- (BOOL)performKeyEquivalent:(CPEvent)anEvent
{
    return [[self menu] performKeyEquivalent:anEvent];
}

@end
