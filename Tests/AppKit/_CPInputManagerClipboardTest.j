/*
 *  _CPInputManagerClipboardTest.j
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

@import "_CPInputManagerTestCase.j"

/*
    Application-defined pasteboard type, excluded from the exchange with the
    browser's clipboard.
*/
var ApplicationType = @"_CPInputManagerClipboardTestType";

@implementation _CPInputManagerClipboardTest : _CPInputManagerTestCase
{
    CPPasteboard    pasteboard;
}

- (void)setUp
{
    [super setUp];

    pasteboard = [CPPasteboard generalPasteboard];

    [self startWithFirstResponder:textView];
}

- (JSObject)contentsWithStrings:(JSObject)strings
{
    return { strings: strings, files: [] };
}

/*
    Delivers the paste event that the browser's Edit menu causes.
*/
- (void)pasteStrings:(JSObject)strings
{
    [self deliver:@"Paste" with:{ contents: [self contentsWithStrings:strings] }];
}

- (void)copyStrings:(CPArray)pairs
{
    [pasteboard declareTypes:pairs.map(function(aPair) { return aPair[0]; }) owner:nil];
    pairs.forEach(function(aPair) { [pasteboard setString:aPair[1] forType:aPair[0]]; });
}

// MARK: - Contents of a paste

- (void)testTheContentsAreWrittenBeforeThePasteIsSent
{
    var pastedStrings = [];

    [application setActionHandler:function()
    {
        pastedStrings = [CPStringPboardType, CPRTFPboardType, CPHTMLPboardType].map(function(aType)
        {
            return [pasteboard stringForType:aType];
        });

        return YES;
    }];

    [self pasteStrings:{ "text/plain": @"a", "text/rtf": @"{\\rtf1 a}", "text/html": @"<b>a</b>" }];

    [self assertValue:[{ action: @"paste:", target: nil, sender: nil }] equals:[application sentActions]];
    [self assert:[@"a", @"{\\rtf1 a}", @"<b>a</b>"] equals:pastedStrings];
}

- (void)testTheContentsAreWrittenBeforeTheKeyOfThePasteIsSent
{
    var key = [self keyEventWithCharacters:@"v" modifierFlags:CPCommandKeyMask],
        pastedString = nil;

    [application setEventHandler:function() { pastedString = [pasteboard stringForType:CPStringPboardType]; }];

    [self deliver:@"PasteKey" forEvent:key with:{}];
    [self pasteStrings:{ "text/plain": @"a" }];

    [self assert:[key] equals:[application sentEvents]];
    [self assert:@"a" equals:pastedString];
}

- (void)testOnlyTheFormatsOfTheClipboardAreDeclared
{
    [self copyStrings:[[ApplicationType, @"value"]]];
    [self pasteStrings:{ "text/plain": @"a", "text/rtf": @"" }];

    [self assert:[CPStringPboardType] equals:[pasteboard types]];
}

/*
    Replacing the contents would discard the application-defined types.
*/
- (void)testTheTextOfTheGeneralPasteboardLeavesItUnchanged
{
    [self copyStrings:[[CPStringPboardType, @"a\nb"], [CPRTFPboardType, @"rtf"], [ApplicationType, @"value"]]];

    var changeCount = [pasteboard changeCount];

    [self pasteStrings:{ "text/plain": @"a\r\nb" }];
    [self pasteStrings:{ "text/plain": @"a\nb", "text/rtf": @"rtf" }];
    [self assert:changeCount equals:[pasteboard changeCount]];

    [self pasteStrings:{ "text/plain": @"a\nb", "text/rtf": @"other rtf" }];
    [self assert:[CPStringPboardType, CPRTFPboardType] equals:[pasteboard types]];
    [self assert:@"other rtf" equals:[pasteboard stringForType:CPRTFPboardType]];
}

- (void)testEmptyContentsLeaveTheGeneralPasteboardUnchanged
{
    [self copyStrings:[[ApplicationType, @"value"]]];
    [self pasteStrings:{ "text/plain": @"" }];

    [self assert:[ApplicationType] equals:[pasteboard types]];
    [self assert:1 equals:[application sentActions].length];
}

- (void)testFilesBecomeItemProviders
{
    var file = { name: @"image.png", type: @"image/png", size: 1 };

    [self deliver:@"Paste" with:{ contents: { strings: {}, files: [file] } }];

    var itemProviders = [pasteboard dataForType:_CPItemProvidersPboardType];

    [self assert:[_CPItemProvidersPboardType] equals:[pasteboard types]];
    [self assert:1 equals:[itemProviders count]];
    [self assert:@"image.png" equals:[itemProviders[0] suggestedName]];
}

// MARK: - Writing the clipboard

- (void)testAChangeOfTheGeneralPasteboardIsWrittenOnceAtTheEndOfThePass
{
    [self copyStrings:[[CPStringPboardType, @"a"]]];
    [self copyStrings:[
                          [ApplicationType, @"value"],
                          [CPHTMLPboardType, @"html"],
                          [CPRTFPboardType, @"rtf"],
                          [CPStringPboardType, @"b"]
                      ]];
    [self assert:[] equals:effects];

    [self endRunLoopPass];
    [self assertValue:[
                          {
                              name: @"WriteClipboard",
                              contents: [self contentsWithStrings:{
                                  "text/plain": @"b", "text/rtf": @"rtf", "text/html": @"html"
                              }]
                          }
                      ]
               equals:effects];

    [self endRunLoopPass];
    [self assert:1 equals:effects.length];
}

- (void)testPastedContentsAreNotWrittenBack
{
    [self pasteStrings:{ "text/plain": @"a" }];
    [self endRunLoopPass];
    [self assert:0 equals:[self effectsNamed:@"WriteClipboard"].length];

    [self copyStrings:[[CPStringPboardType, @"b"]]];
    [self endRunLoopPass];
    [self assert:1 equals:[self effectsNamed:@"WriteClipboard"].length];
}

- (void)testACopyIsWrittenAfterItsMessage
{
    [application setActionHandler:function()
    {
        [self copyStrings:[[CPStringPboardType, @"a"]]];
        [self endRunLoopPass];
        [self assert:[] equals:effects];

        return YES;
    }];

    [self deliver:@"Copy" with:{}];
    [self endRunLoopPass];

    [self assertValue:[{ action: @"copy:", target: nil, sender: nil }] equals:[application sentActions]];
    [self assert:[@"PreventDefault", @"WriteClipboard"] equals:[self effectNames]];
}

// MARK: - Paste requested by the application

- (void)testARequestedPasteIsSentToItsTargetAfterTheAnswer
{
    var target = [[CPObject alloc] init],
        sender = [[CPObject alloc] init];

    [self assertTrue:[application sendAction:@selector(pasteAsPlainText:) to:target from:sender]];
    [self assert:[@"ReadClipboard"] equals:[self effectNames]];
    [self assert:[] equals:[application sentActions]];

    [inputManager handleEvent:{ name: @"ClipboardRead", contents: [self contentsWithStrings:{ "text/plain": @"a" }] }];

    var action = [application sentActions][0];

    [self assert:1 equals:[application sentActions].length];
    [self assert:@"pasteAsPlainText:" equals:action.action];
    [self assert:target same:action.target];
    [self assert:sender same:action.sender];
    [self assert:@"a" equals:[pasteboard stringForType:CPStringPboardType]];
}

- (void)testARequestedPasteIsRefusedIfItsContextHasEnded
{
    [application sendAction:@selector(paste:) to:nil from:nil];
    [self makeFirstResponder:[[_CPInputManagerTestTextView alloc] init]];

    [inputManager handleEvent:{ name: @"ClipboardRead", contents: [self contentsWithStrings:{ "text/plain": @"a" }] }];

    [self assert:[] equals:[application sentActions]];
    [self assertNull:[pasteboard stringForType:CPStringPboardType]];
}

/*
    Command-V is the key equivalent of a menu item. The paste event has already
    supplied the clipboard contents; reading the clipboard again could make the
    browser ask the user for permission.
*/
- (void)testAPasteRequestedDuringAPasteIsSentImmediately
{
    [application setEventHandler:function() { [application sendAction:@selector(paste:) to:nil from:nil]; }];

    [self deliver:@"PasteKey" forEvent:[self keyEventWithCharacters:@"v" modifierFlags:CPCommandKeyMask] with:{}];
    [self pasteStrings:{ "text/plain": @"a" }];

    [self assertValue:[{ action: @"paste:", target: nil, sender: nil }] equals:[application sentActions]];
    [self assert:0 equals:[self effectsNamed:@"ReadClipboard"].length];
}

- (void)testAnActionCanRequestAnotherPaste
{
    [application setActionHandler:function(anAction)
    {
        if (anAction === @selector(paste:))
            [application sendAction:@selector(pasteAsRichText:) to:nil from:nil];

        return YES;
    }];

    [self pasteStrings:{ "text/plain": @"a" }];

    [self assert:[@"paste:", @"pasteAsRichText:"]
          equals:[application sentActions].map(function(anAction) { return anAction.action; })];
}

- (void)testAllOtherActionsAreSentByTheApplication
{
    [application sendAction:@selector(copy:) to:nil from:nil];

    [self assert:1 equals:[application sentActions].length];
    [self assert:[] equals:effects];
}

// MARK: - Decisions

- (void)testAnActionWithoutATargetIsNotHandled
{
    [application setActionHandler:function() { return NO; }];
    [self startWithFirstResponder:nil];

    [self deliver:@"Copy" with:{}];
    [self assert:[@"AllowDefault"] equals:[self effectNames]];
}

- (void)testANativeFieldLeavesAnActionToTheBrowser
{
    [application setActionHandler:function()
    {
        [inputManager setLeavesCurrentEventToBrowser:YES];

        return YES;
    }];
    [self startWithFirstResponder:[[_CPInputManagerTestNativeField alloc] init]];

    [self deliver:@"Cut" with:{}];
    [self assert:[@"AllowDefault"] equals:[self effectNames]];
}

/*
    Command-V is the key equivalent of a menu item whose action the responder
    leaves to the browser. The browser must therefore receive the paste event as
    well, in order to perform the paste.
*/
- (void)testAnActionLeftToTheBrowserLeavesItsKeyToTheBrowser
{
    [application setEventHandler:function() { [application sendAction:@selector(paste:) to:nil from:nil]; }];
    [application setActionHandler:function()
    {
        [inputManager setLeavesCurrentEventToBrowser:YES];

        return YES;
    }];
    [self startWithFirstResponder:[[_CPInputManagerTestNativeField alloc] init]];

    [self deliver:@"PasteKey" forEvent:[self keyEventWithCharacters:@"v" modifierFlags:CPCommandKeyMask] with:{}];
    effects = [];
    [self pasteStrings:{ "text/plain": @"a" }];

    [self assert:[@"AllowDefault"] equals:[self effectNames]];
}

@end
