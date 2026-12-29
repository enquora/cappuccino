/*
 *  _CPInputManager+Clipboard.j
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

@import <Foundation/CPItemProvider.j>
@import <Foundation/CPObjJRuntime.j>

@import "_CPInputManagerCore.j"
@import "CPPasteboard.j"

/*
    Replaces CPFilenamesPboardType for pasted files, because browsers withhold
    file paths. The data is an array of CPItemProviders, because browsers read
    the contents of a file asynchronously.
*/
_CPItemProvidersPboardType = @"_CPItemProvidersPboardType";

/*
    Text formats exchanged with the clipboard:

    mimeType                    Key in the strings of the clipboard contents.
    pasteboardTypes             Equivalent pasteboard types; the first is the one
                                written.
*/
var TextFormats = [
        { mimeType: "text/plain", pasteboardTypes: [CPStringPboardType, UTF8PboardType] },
        { mimeType: "text/rtf", pasteboardTypes: [CPRTFPboardType] },
        { mimeType: "text/html", pasteboardTypes: [CPHTMLPboardType] }
    ],

    PasteActions = ["paste:", "pasteAsPlainText:", "pasteAsRichText:"];

var RequestedAction = function(aSelector, aTarget, aSender)
{
    this.selector = aSelector;
    this.target = aTarget;
    this.sender = aSender;
};

var StringWithNormalizedLineEndings = function(aString)
{
    return aString.replace(/\r\n|[\r\u2028\u2029]/g, "\n");
};

/*
    AppKit has five standard pasteboards: general, for copy and paste, and those
    for fonts, rulers, find, and dragging. On macOS, the general pasteboard is
    the system clipboard, shared by all applications. In a browser, each
    application has a general pasteboard of its own, and the clipboard is
    accessible only through the browser. This category keeps the two consistent.
*/
@implementation _CPInputManager (Clipboard)

// MARK: - Actions

/*
    Postpones a paste until the clipboard contents have arrived, because the
    browser supplies them asynchronously.

    Returns YES if the action is postponed, and NO if it can proceed. A postponed
    paste passes through this method a second time, and then proceeds.
*/
- (BOOL)requestsPasteForAction:(SEL)aSelector to:(id)aTarget from:(id)aSender
{
    if (PasteActions.indexOf(CPStringFromSelector(aSelector)) === -1)
        return NO;

    if (_delivery && _delivery.unsentAction === aSelector)
    {
        _delivery.unsentAction = nil;

        return NO;
    }

    [self handleEvent:{
        name: "PasteRequested",
        action: new RequestedAction(aSelector, aTarget || nil, aSender || nil),
        session: [self _currentSession]
    }];

    return YES;
}

- (BOOL)_sendAction:(JSObject)aMessage
{
    var delivery = _delivery,
        action = aMessage.action;

    if (!(action instanceof RequestedAction))
        action = new RequestedAction(CPSelectorFromString(action), nil, nil);

    if (aMessage.cause.contents)
        [self _writeToGeneralPasteboard:aMessage.cause.contents];

    delivery.unsentAction = action.selector;

    return [_application sendAction:action.selector to:action.target from:action.sender] && !delivery.isLeftToBrowser;
}

// MARK: - Contents

- (JSObject)_contentsOfGeneralPasteboard
{
    var pasteboard = [CPPasteboard generalPasteboard],
        strings = {};

    TextFormats.forEach(function(aFormat)
    {
        var type = [pasteboard availableTypeFromArray:aFormat.pasteboardTypes],
            string = type ? [pasteboard stringForType:type] : nil;

        if (string)
            strings[aFormat.mimeType] = string;
    });

    return { strings: strings, files: [] };
}

/*
    Leaves the application's general pasteboard unchanged if the clipboard is
    empty or holds the same text. Otherwise, text copied and pasted within the
    application would lose the types that exist only on that pasteboard, such as
    the archive of an attributed string.
*/
- (void)_writeToGeneralPasteboard:(JSObject)contents
{
    var pasteboard = [CPPasteboard generalPasteboard],
        formats = TextFormats.filter(function(aFormat) { return !!contents.strings[aFormat.mimeType]; }),
        types = formats.map(function(aFormat) { return aFormat.pasteboardTypes[0]; }),
        hasFiles = contents.files.length > 0;

    if (!hasFiles && (!formats.length || [self _generalPasteboardHoldsStrings:contents.strings]))
        return;

    if (hasFiles)
        types.push(_CPItemProvidersPboardType);

    [pasteboard declareTypes:types owner:nil];

    formats.forEach(function(aFormat)
    {
        [pasteboard setString:contents.strings[aFormat.mimeType] forType:aFormat.pasteboardTypes[0]];
    });

    if (hasFiles)
        [pasteboard setData:[CPItemProvider _itemProvidersWithFiles:contents.files] forType:_CPItemProvidersPboardType];

    _synchronizedChangeCount = [pasteboard changeCount];
}

- (BOOL)_generalPasteboardHoldsStrings:(JSObject)strings
{
    var ownStrings = [self _contentsOfGeneralPasteboard].strings,
        text = strings["text/plain"],
        ownText = ownStrings["text/plain"],
        rtf = strings["text/rtf"];

    if (!text || !ownText || (rtf && rtf !== ownStrings["text/rtf"]))
        return NO;

    return StringWithNormalizedLineEndings(text) === StringWithNormalizedLineEndings(ownText);
}

@end
