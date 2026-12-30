/*
 *  _CPTextInputAdapterInputManagerTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-29.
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

@import <AppKit/AppKit.j>
@import <AppKit/_CPTextInputAdapter.j>

@import "_CPInputManagerTestCase.j"
@import "_CPTextInputAdapterTestObjects.j"

/*
    Tests the adapter together with the input manager: browser events change the
    text of textView, with which the hidden element is then synchronized.
*/
@implementation _CPTextInputAdapterInputManagerTest : _CPInputManagerTestCase
{
    JSObject    browserWindow;
    JSObject    page;
}

- (void)setUp
{
    [super setUp];

    var keyboard = _CPKeyboardForOperatingSystem(CPMacOperatingSystem),
        adapter = _CPTextInputAdapterMake(keyboard, {
            handleEvents: function(events)
            {
                [inputManager handleEvents:events];
                [self endRunLoopPass];
            },
            applicationEvent: function(aBrowserEvent, aWindow)
            {
                return [_CPPlatformKeyTranslation keyEventFromDOMEvent:aBrowserEvent
                                                              keyboard:keyboard
                                                              location:CGPointMakeZero()
                                                             timestamp:0
                                                          windowNumber:0
                                                             isARepeat:NO];
            },
            reportRefusal: function(aType) { [self fail:@"refused: " + aType]; }
        });

    inputManager = [[_CPInputManager alloc] initWithApplication:application adapter:adapter];
    [_CPInputManager setSharedInputManager:inputManager];

    browserWindow = new _CPTextInputAdapterTestBrowserWindow();
    page = browserWindow.document;
    adapter.attachWindow(platformWindow, browserWindow);

    [application setEventHandler:function(anEvent)
    {
        if ([anEvent type] === CPKeyDown)
            [[textView inputContext] handleEvent:anEvent];
    }];

    [self makeFirstResponder:textView];
}

// MARK: - Browser

- (JSObject)element
{
    return page.body.firstChild.firstChild;
}

- (JSObject)dispatch:(CPString)aType to:(JSObject)aTarget with:(JSObject)someProperties
{
    return aTarget.dispatchEvent(new _CPTextInputAdapterTestEvent(aType, someProperties));
}

- (JSObject)pressKey:(CPString)aKey with:(JSObject)someProperties
{
    return [self dispatch:@"keydown" to:page with:Object.assign({ key: aKey, code: aKey, keyCode: 0 }, someProperties)];
}

- (JSObject)enterText:(CPString)aString type:(CPString)anInputType replacing:(CPRange)aRange
{
    var node = [self element].firstChild,
        range = _CPTextInputAdapterTestRange(node, aRange.location, node, CPMaxRange(aRange));

    return [self dispatch:@"beforeinput" to:[self element] with:{
        inputType: anInputType,
        data: aString,
        getTargetRanges: function() { return [range]; }
    }];
}

- (void)typeCharacter:(CPString)aCharacter
{
    var insertionPoint = CPMakeRange(page.selection.anchorOffset, 0);

    [self assertFalse:[self pressKey:aCharacter with:{}].isDefaultPrevented];
    [self assertTrue:[self enterText:aCharacter type:@"insertText" replacing:insertionPoint].isDefaultPrevented];
    [self dispatch:@"keyup" to:page with:{ key: aCharacter, code: aCharacter, keyCode: 0 }];
}

- (void)selectRange:(CPRange)aRange
{
    var node = [self element].firstChild;

    page.selection.setBaseAndExtent(node, aRange.location, node, CPMaxRange(aRange));
}

/*
    aString                     Text being composed.
    anElementText               Entire text of the hidden element, including
                                aString.
*/
- (void)composeText:(CPString)aString elementText:(CPString)anElementText
{
    [self element].firstChild.data = anElementText;
    [self selectRange:CPMakeRange(anElementText.length, 0)];
    [self dispatch:@"input" to:[self element] with:{ inputType: @"insertCompositionText", data: aString }];
}

- (void)assertText:(CPString)aString
{
    [self assert:aString equals:[textView string]];
    [self assertFalse:[textView hasMarkedText]];
    [self assert:aString equals:[self element].firstChild.data];
    [self assert:aString.length equals:page.selection.anchorOffset];
    [self assert:aString.length equals:page.selection.focusOffset];
}

// MARK: - Text

- (void)testATypedCharacterIsInsertedOnce
{
    [self typeCharacter:@"a"];
    [self assertText:@"a"];

    [textView setReadCount:0];
    [self typeCharacter:@"b"];

    [self assertText:@"ab"];
    [self assert:2 equals:[textView messages].length];
    [self assert:1 equals:[textView readCount]];
}

- (void)testAnAccentFromAPopupReplacesTheLetter
{
    [self typeCharacter:@"e"];
    [self enterText:@"é" type:@"insertReplacementText" replacing:CPMakeRange(0, 1)];

    [self assertText:@"é"];
}

- (void)testAComposedAccentFromAPopupReplacesTheLetter
{
    [self typeCharacter:@"e"];

    [self selectRange:CPMakeRange(0, 1)];
    [self dispatch:@"compositionstart" to:[self element] with:{}];
    [self composeText:@"é" elementText:@"é"];
    [self dispatch:@"compositionend" to:[self element] with:{ data: @"é" }];

    [self assertText:@"é"];
}

- (void)testAnAccentTypedWithTwoKeysIsComposed
{
    [self typeCharacter:@"a"];

    [self assertFalse:[self pressKey:@"Dead" with:{ keyCode: 229, altKey: true }].isDefaultPrevented];
    [self dispatch:@"compositionstart" to:[self element] with:{}];
    [self composeText:@"´" elementText:@"a´"];

    [self assert:@"a´" equals:[textView string]];
    [self assertTrue:[textView hasMarkedText]];

    [self assertFalse:[self pressKey:@"e" with:{ keyCode: 229 }].isDefaultPrevented];
    [self composeText:@"é" elementText:@"aé"];
    [self dispatch:@"compositionend" to:[self element] with:{ data: @"é" }];

    [self assertText:@"aé"];
}

// MARK: - Clipboard

- (void)testACopiedStringReachesTheClipboard
{
    [application setEventHandler:function()
    {
        var pasteboard = [CPPasteboard generalPasteboard];

        [pasteboard declareTypes:[CPStringPboardType] owner:nil];
        [pasteboard setString:@"copied" forType:CPStringPboardType];
    }];

    [self pressKey:@"c" with:{ metaKey: true }];

    [self assertValue:{ "text/plain": @"copied" } equals:page.copyEvent.clipboardData.strings];
}

- (void)testAPasteSendsItsKeyWithTheContentsOfTheClipboard
{
    [application setEventHandler:function()
    {
        var string = [[CPPasteboard generalPasteboard] stringForType:CPStringPboardType];

        [textView insertText:string replacementRange:CPMakeRange(CPNotFound, 0)];
        [[textView inputContext] invalidateCharacterCoordinates];
    }];

    [self assertFalse:[self pressKey:@"v" with:{ metaKey: true }].isDefaultPrevented];
    [self assert:@"" equals:[textView string]];

    var browserEvent = [self dispatch:@"paste" to:page with:{
        clipboardData: new _CPTextInputAdapterTestClipboardData({ "text/plain": @"pasted" }, [])
    }];

    [self assertTrue:browserEvent.isDefaultPrevented];
    [self assertText:@"pasted"];
}

@end
