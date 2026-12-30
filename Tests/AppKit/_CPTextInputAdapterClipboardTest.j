/*
 *  _CPTextInputAdapterClipboardTest.j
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

@import "_CPTextInputAdapterTestCase.j"

@implementation _CPTextInputAdapterClipboardTest : _CPTextInputAdapterTestCase

- (JSObject)dispatchClipboardEvent:(CPString)aType strings:(JSObject)strings files:(CPArray)files
{
    return [self dispatch:aType to:page with:{
        clipboardData: new _CPTextInputAdapterTestClipboardData(strings, files)
    }];
}

- (void)writeStrings:(JSObject)strings
{
    [self perform:@"WriteClipboard" with:{ contents: { strings: strings, files: [] } }];
}

// MARK: - Browser events

- (void)testAPasteCarriesTheContentsOfTheClipboard
{
    [self dispatchClipboardEvent:@"paste"
                         strings:{ "text/plain": @"a", "text/html": @"<b>a</b>", "text/uri-list": @"x" }
                           files:[@"image"]];

    [self assertEvents:[
        { name: @"Paste", contents: { strings: { "text/plain": @"a", "text/html": @"<b>a</b>" }, files: [@"image"] } }
    ]];
}

- (void)testAPasteFromAnEmptyClipboardHasNoStrings
{
    [self dispatchClipboardEvent:@"paste" strings:{} files:[]];

    [self assertEvents:[{ name: @"Paste", contents: { strings: {}, files: [] } }]];
}

- (void)testCopyAndCutAreReported
{
    [self dispatchClipboardEvent:@"copy" strings:{} files:[]];
    [self dispatchClipboardEvent:@"cut" strings:{} files:[]];

    [self assertEvents:[{ name: @"Copy" }, { name: @"Cut" }]];
}

- (void)testTheBrowserEnablesItsClipboardCommands
{
    var types = [@"beforecopy", @"beforecut", @"beforepaste"];

    for (var i = 0; i < types.length; i++)
        [self assertTrue:[self dispatch:types[i] to:page with:{}].isDefaultPrevented message:types[i]];

    [self assertEvents:[]];
}

// MARK: - Writing

- (void)testContentsAreWrittenIntoACopyInProgress
{
    var strings = { "text/plain": @"a", "text/rtf": @"{\\rtf1 a}" };

    eventHandler = function() { [self writeStrings:strings]; };

    var types = [@"copy", @"cut"];

    for (var i = 0; i < types.length; i++)
    {
        var browserEvent = [self dispatchClipboardEvent:types[i] strings:{} files:[]];

        [self assertValue:strings equals:browserEvent.clipboardData.strings];
        [self assertTrue:browserEvent.isDefaultPrevented];
        [self assertNull:page.copyEvent];
    }
}

- (void)testContentsAreOtherwiseWrittenByACopyCommand
{
    [self writeStrings:{ "text/plain": @"a" }];

    [self assertValue:{ "text/plain": @"a" } equals:page.copyEvent.clipboardData.strings];
    [self assertTrue:page.copyEvent.isDefaultPrevented];
    [self assertEvents:[]];
}

- (void)testAPasteboardWithoutTextReplacesTheTextOfTheClipboard
{
    [self writeStrings:{}];

    [self assertValue:{ "text/plain": @"" } equals:page.copyEvent.clipboardData.strings];
}

- (void)testARefusedCopyFails
{
    page.refusesCopy = true;

    [self assertThrows:function() { [self writeStrings:{ "text/plain": @"a" }]; }];

    page.refusesCopy = false;
    [self dispatchClipboardEvent:@"copy" strings:{} files:[]];

    [self assertEvents:[{ name: @"Copy" }]];
}

- (void)testTheWindowWithKeyboardFocusWritesTheClipboard
{
    var otherBrowserWindow = new _CPTextInputAdapterTestBrowserWindow();

    adapter.attachWindow(@"B", otherBrowserWindow);
    page.isFocused = false;

    [self writeStrings:{ "text/plain": @"a" }];

    [self assertNull:page.copyEvent];
    [self assertValue:{ "text/plain": @"a" } equals:otherBrowserWindow.document.copyEvent.clipboardData.strings];

    otherBrowserWindow.document.isFocused = false;

    [self assertThrows:function() { [self writeStrings:{ "text/plain": @"a" }]; }];
}

// MARK: - Reading

- (void)testTheAnswerOfTheBrowserIsReported
{
    var contents = { strings: { "text/plain": @"a" }, files: [] };

    browserWindow.navigator.clipboard = new _CPTextInputAdapterTestClipboard(contents);
    [self perform:@"ReadClipboard" with:{}];

    [self assertEvents:[{ name: @"ClipboardRead", contents: contents }]];
}

- (void)testARefusalOfTheBrowserIsReported
{
    browserWindow.navigator.clipboard = new _CPTextInputAdapterTestClipboard(nil);
    [self perform:@"ReadClipboard" with:{}];

    [self assertEvents:[{ name: @"ClipboardRefused" }]];
}

- (void)testReadingFailsWithoutAccessToTheClipboard
{
    [self assertThrows:function() { [self perform:@"ReadClipboard" with:{}]; }];
}

/*
    Values read from the items of the clipboard, in order: [type, string or
    file].
*/
- (void)testTheFirstTextOfEachTypeAndAllImagesAreRead
{
    var contents = _CPTextInputAdapterEvents.contentsOfClipboardValues([
            [@"text/plain", @"a"],
            [@"text/html", @""],
            [@"image/png", @"first image"],
            [@"text/plain", @"b"],
            [@"image/png", @"second image"]
        ]);

    [self assertValue:{ strings: { "text/plain": @"a" }, files: [@"first image", @"second image"] } equals:contents];
}

@end
