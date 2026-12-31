/*
 *  _CPInputManagerApplicationTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-30.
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

@class _CPInputManagerApplicationTestView

@implementation _CPInputManagerApplicationTest : _CPInputManagerTestCase
{
    _CPInputManagerApplicationTestView  view;
}

- (void)setUp
{
    [super setUp];
    [self setUpWindow];

    view = [[_CPInputManagerApplicationTestView alloc] initWithFrame:CGRectMake(0.0, 0.0, 100.0, 100.0)];
    [[keyWindow contentView] addSubview:view];

    [self startWithFirstResponder:view];
}

- (CPArray)pressCommandR
{
    return [self pressKey:@"r" modifierFlags:CPCommandKeyMask kind:@"shortcut"];
}

// MARK: - Unhandled key presses

- (void)testAnUnhandledShortcutIsLeftToTheBrowser
{
    [self assert:[@"AllowDefault"] equals:[self pressCommandR]];
    [self assert:[@"AllowDefault"] equals:[self pressKey:CPF5FunctionKey modifierFlags:0 kind:@"shortcut"]];
    [self assert:[@"PreventDefault"] equals:[self pressKey:CPDeleteCharacter modifierFlags:0 kind:@"other"]];
}

- (void)testAnUnhandledReservedKeyIsNotLeftToTheBrowser
{
    [CPPlatformWindow preventCharacterKeyFromPropagating:@"r"];

    try
    {
        [self assert:[@"PreventDefault"] equals:[self pressCommandR]];

        [view setLeavesKeysToBrowser:YES];
        [self assert:[@"AllowDefault"] equals:[self pressCommandR] message:@"left by the first responder"];
    }
    finally
    {
        [CPPlatformWindow clearCharacterKeysToPreventFromPropagating];
    }
}

- (void)testAKeyEquivalentIsNotLeftToTheBrowser
{
    [view setHandlesKeyEquivalents:YES];

    [self assert:[@"PreventDefault"] equals:[self pressCommandR]];
}

- (void)testAnUnhandledShortcutIsLeftToTheBrowserWithoutAKeyWindow
{
    [keyWindow resignKeyWindow];

    [self assertTrue:[CPApp keyWindow] == nil];
    [self assert:[@"AllowDefault"] equals:[self pressCommandR]];
}

- (void)testAResponderLeavesAShortcutToTheBrowser
{
    [view setLeavesKeysToBrowser:YES];

    [self assert:[@"AllowDefault"] equals:[self pressCommandR]];
}

- (void)testControlsPassUnhandledShortcutsOn
{
    var frame = CGRectMake(0.0, 0.0, 200.0, 200.0),
        browser = [[CPBrowser alloc] initWithFrame:frame],
        browserWithSelection = [[CPBrowser alloc] initWithFrame:frame],
        browserDelegate = [[_CPInputManagerApplicationTestBrowserDelegate alloc] init];

    [browser setDelegate:browserDelegate];
    [browserWithSelection setDelegate:browserDelegate];
    [browserWithSelection selectRow:0 inColumn:0];

    var controls = {
        "browser": browser,
        "browser with a selection": browserWithSelection,
        "collection view": [[CPCollectionView alloc] initWithFrame:frame],
        "date picker": [[CPDatePicker alloc] initWithFrame:frame],
        "rule editor": [[CPRuleEditor alloc] initWithFrame:frame],
        "switch": [[CPSwitch alloc] initWithFrame:frame],
        "table view": [[CPTableView alloc] initWithFrame:frame]
    };

    Object.keys(controls).forEach(function(aName)
    {
        var control = controls[aName];

        [[keyWindow contentView] addSubview:control];
        [self makeFirstResponder:control];

        [self assert:control same:[keyWindow firstResponder] message:aName];
        [self assert:[@"AllowDefault"] equals:[self pressCommandR] message:aName];
    });
}

// MARK: - Paste

- (void)testAPasteWaitsForTheContentsOfTheClipboard
{
    [self assertTrue:[CPApp sendAction:@selector(paste:) to:nil from:self]];
    [self assert:[@"ReadClipboard"] equals:[self effectNames]];
    [self assert:[] equals:[view pasteSenders]];

    [inputManager handleEvent:{ name: @"ClipboardRead", contents: { strings: { "text/plain": @"a" }, files: [] } }];

    [self assert:1 equals:[view pasteSenders].length];
    [self assert:self same:[view pasteSenders][0]];
    [self assert:@"a" equals:[[CPPasteboard generalPasteboard] stringForType:CPStringPboardType]];
}

- (void)testAPasteWithoutATargetIsNotRequested
{
    [self assertFalse:[CPApp sendAction:@selector(pasteAsRichText:) to:nil from:self]];
    [self assert:[] equals:[self effectNames]];
}

- (void)testAPasteIsSentImmediatelyWithoutABrowser
{
    [_CPInputManager setSharedInputManager:[[_CPInputManager alloc] initWithApplication:CPApp adapter:nil]];

    [self assertTrue:[CPApp sendAction:@selector(paste:) to:view from:self]];
    [self assert:1 equals:[view pasteSenders].length];
}

- (void)testAnApplicationCreatesItsInputManager
{
    [_CPInputManager setSharedInputManager:nil];
    [[CPApplication alloc] init];

    [self assertTrue:[_CPInputManager sharedInputManager] != nil];
}

@end

@implementation _CPInputManagerApplicationTestView : CPView
{
    BOOL        handlesKeyEquivalents   @accessors;
    BOOL        leavesKeysToBrowser     @accessors;
    CPArray     pasteSenders            @accessors(readonly);
}

- (id)initWithFrame:(CGRect)aFrame
{
    if (self = [super initWithFrame:aFrame])
        pasteSenders = [];

    return self;
}

- (BOOL)acceptsFirstResponder
{
    return YES;
}

- (BOOL)performKeyEquivalent:(CPEvent)anEvent
{
    return handlesKeyEquivalents;
}

- (void)keyDown:(CPEvent)anEvent
{
    if (leavesKeysToBrowser)
        [[[self window] platformWindow] _propagateCurrentDOMEvent:YES];
    else
        [super keyDown:anEvent];
}

- (void)paste:(id)aSender
{
    pasteSenders.push(aSender);
}

@end

@implementation _CPInputManagerApplicationTestBrowserDelegate : CPObject

- (int)browser:(CPBrowser)aBrowser numberOfChildrenOfItem:(id)anItem
{
    return anItem ? 0 : 2;
}

- (id)browser:(CPBrowser)aBrowser child:(int)anIndex ofItem:(id)anItem
{
    return @"item " + anIndex;
}

- (id)browser:(CPBrowser)aBrowser objectValueForItem:(id)anItem
{
    return anItem;
}

- (BOOL)browser:(CPBrowser)aBrowser isLeafItem:(id)anItem
{
    return !!anItem;
}

@end
