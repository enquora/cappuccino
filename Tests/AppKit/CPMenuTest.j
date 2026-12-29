@import <AppKit/CPMenu.j>
@import <AppKit/CPMenuItem.j>
@import <AppKit/CPApplication.j>
@import <AppKit/CPText.j>

@import "BuiltThemes.j"


@implementation CPMenuTest : OJTestCase
{
    CPMenu  menu;
    BOOL    escapeWasCalled;
    BOOL    escapeNoModifierWasCalled;
    BOOL    openDocumentWasCalled;
    BOOL    saveDocumentWasCalled;
    BOOL    saveDocumentAsWasCalled;
    BOOL    undoWasCalled;

    CPMenuItem anInstantiatedMenuItem;
}

- (void)setUp
{
    // This will init the global var CPApp which are used internally in the AppKit
    [[CPApplication alloc] init];

    // Set up a fairly complete menu to have something to work with.
    menu = [[CPMenu alloc] initWithTitle:@"MainMenu"];

    var newMenuItem = [[CPMenuItem alloc] initWithTitle:@"New" action:@selector(newDocument:) keyEquivalent:@"n"];
    [menu addItem:newMenuItem];

    var openMenuItem = [[CPMenuItem alloc] initWithTitle:@"Open" action:@selector(openDocument:) keyEquivalent:@"o"];
    [menu addItem:openMenuItem];

    var saveMenu = [[CPMenu alloc] initWithTitle:@"Save"],
        saveMenuItem = [[CPMenuItem alloc] initWithTitle:@"Save" action:@selector(saveDocument:) keyEquivalent:nil];
    // S
    [saveMenu addItem:[[CPMenuItem alloc] initWithTitle:@"Save" action:@selector(saveDocument:) keyEquivalent:@"s"]];
    // ...vs Shift-S
    [saveMenu addItem:[[CPMenuItem alloc] initWithTitle:@"Save As" action:@selector(saveDocumentAs:) keyEquivalent:@"S"]];


    // Cmd-Escape
    [saveMenu addItem:[[CPMenuItem alloc] initWithTitle:@"Escape the monotonous" action:@selector(escape:) keyEquivalent:CPEscapeFunctionKey]];
    // Escape
    var pureEscape = [[CPMenuItem alloc] initWithTitle:@"Escape the cruel" action:@selector(escapeNoModifier:) keyEquivalent:CPEscapeFunctionKey];
    [pureEscape setKeyEquivalentModifierMask:0];
    [saveMenu addItem:pureEscape];

    [saveMenuItem setSubmenu:saveMenu];
    [menu addItem:saveMenuItem];

    var editMenuItem = [[CPMenuItem alloc] initWithTitle:@"Edit" action:nil keyEquivalent:nil],
        editMenu = [[CPMenu alloc] initWithTitle:@"Edit"],

        undoMenuItem = [[CPMenuItem alloc] initWithTitle:@"Undo" action:@selector(undo:) keyEquivalent:CPUndoKeyEquivalent],
        redoMenuItem = [[CPMenuItem alloc] initWithTitle:@"Redo" action:@selector(redo:) keyEquivalent:CPRedoKeyEquivalent];

    [undoMenuItem setKeyEquivalentModifierMask:CPUndoKeyEquivalentModifierMask];
    [redoMenuItem setKeyEquivalentModifierMask:CPRedoKeyEquivalentModifierMask];

    [editMenu addItem:undoMenuItem];
    [editMenu addItem:redoMenuItem];

    [editMenu addItem:[[CPMenuItem alloc] initWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"]],
    [editMenu addItem:[[CPMenuItem alloc] initWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"]],
    [editMenu addItem:[[CPMenuItem alloc] initWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"]];

    [editMenuItem setSubmenu:editMenu];
    [editMenuItem setHidden:YES];

    [menu addItem:editMenuItem];
    [menu addItem:[CPMenuItem separatorItem]];

    // Test Issue 1899
    anInstantiatedMenuItem = [[CPMenuItem alloc] initWithTitle:@"Highlight" action:nil keyEquivalent:@""];
    [menu addItem:anInstantiatedMenuItem];
}

- (void)_retarget:(CPMenuItem)aMenu
{
    if (!aMenu)
        return;

    for (var i = 0; i < [aMenu numberOfItems]; i++)
    {
        var item = [aMenu itemAtIndex:i];
        [item setTarget:self];
        [self _retarget:[item submenu]];
    }
}

- (void)testRemoveAllItemsHighlighting
{
    // hack it so that this menu item is highlighted
    [menu _highlightItemAtIndex:[menu indexOfItem:anInstantiatedMenuItem]];

    // test both the public isHighlighted method, as well as the underlying view highlighting
    [self assertTrue:[anInstantiatedMenuItem isHighlighted]];
    [self assertTrue:[[[anInstantiatedMenuItem _menuItemView] view] isHighlighted] message:@"Underlying view was not highlighted in removeAll"];

    [menu removeAllItems];

    [self assertFalse:[anInstantiatedMenuItem isHighlighted]];
    [self assertFalse:[[[anInstantiatedMenuItem _menuItemView] view] isHighlighted] message:@"Underlying view was still highlighted after removeAll"];
}

- (void)testRemoveOneItemHighlighting
{
    [menu _highlightItemAtIndex:[menu indexOfItem:anInstantiatedMenuItem]];

    [self assertTrue:[anInstantiatedMenuItem isHighlighted]];
    [self assertTrue:[[[anInstantiatedMenuItem _menuItemView] view] isHighlighted] message:@"Underlying view was not highlighted in removeItem"];

    [menu removeItem:anInstantiatedMenuItem];

    [self assertFalse:[anInstantiatedMenuItem isHighlighted]];
    [self assertFalse:[[[anInstantiatedMenuItem _menuItemView] view] isHighlighted] message:@"Underlying view was still highlighted after removeItem"];
}

- (void)testRemoveOneItemByIndexHighlighting
{
    [menu _highlightItemAtIndex:[menu indexOfItem:anInstantiatedMenuItem]];

    [self assertTrue:[anInstantiatedMenuItem isHighlighted]];
    [self assertTrue:[[[anInstantiatedMenuItem _menuItemView] view] isHighlighted] message:@"Underlying view was not highlighted in removeItemAtIndex"];

    [menu removeItemAtIndex:[menu indexOfItem:anInstantiatedMenuItem]];

    [self assertFalse:[anInstantiatedMenuItem isHighlighted]];
    [self assertFalse:[[[anInstantiatedMenuItem _menuItemView] view] isHighlighted] message:@"Underlying view was still highlighted after removeItemAtIndex"];
}

- (void)testSetEnabledHighlighting
{
    [menu _highlightItemAtIndex:[menu indexOfItem:anInstantiatedMenuItem]];

    [self assertTrue:[anInstantiatedMenuItem isHighlighted]];

    [anInstantiatedMenuItem setEnabled:NO];

    [self assertFalse:[anInstantiatedMenuItem isHighlighted]];
    [self assertFalse:[[[anInstantiatedMenuItem _menuItemView] view] isHighlighted] message:@"Underlying view was still highlighted after setEnabled:NO"];
}

- (void)testKeyEquivalent
{
    [self _retarget:menu];

    // Don't match anything.
    [menu performKeyEquivalent:[CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:CPPlatformActionKeyMask
        timestamp:0 windowNumber:0 context:nil
        characters:"b" charactersIgnoringModifiers:"b" isARepeat:NO keyCode:0 isActionKey:NO]];
    [self assertFalse:escapeWasCalled || escapeNoModifierWasCalled || openDocumentWasCalled || undoWasCalled];

    [menu performKeyEquivalent:[CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:0
        timestamp:0 windowNumber:0 context:nil
        characters:"o" charactersIgnoringModifiers:"o" isARepeat:NO keyCode:0 isActionKey:NO]];
    [self assertFalse:escapeWasCalled || escapeNoModifierWasCalled || openDocumentWasCalled || undoWasCalled];

    [menu performKeyEquivalent:[CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:CPPlatformActionKeyMask
        timestamp:0 windowNumber:0 context:nil
        characters:"o" charactersIgnoringModifiers:"o" isARepeat:NO keyCode:0 isActionKey:NO]];
    [self assertFalse:escapeWasCalled || escapeNoModifierWasCalled || undoWasCalled];
    [self assertTrue:openDocumentWasCalled message:"expect openDocumentWasCalled"];

    openDocumentWasCalled = NO;
    [menu performKeyEquivalent:[CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:CPPlatformActionKeyMask
        timestamp:0 windowNumber:0 context:nil
        characters:CPUndoKeyEquivalent charactersIgnoringModifiers:CPUndoKeyEquivalent isARepeat:NO keyCode:0 isActionKey:NO]];
    [self assertFalse:escapeWasCalled || escapeNoModifierWasCalled || openDocumentWasCalled];
    [self assertTrue:undoWasCalled];
}

- (void)testKeyEquivalentModifierMask
{
    [self _retarget:menu];

    [menu performKeyEquivalent:[CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:0
        timestamp:0 windowNumber:0 context:nil
        characters:CPEscapeFunctionKey charactersIgnoringModifiers:CPEscapeFunctionKey isARepeat:NO keyCode:0 isActionKey:NO]];
    [self assertFalse:escapeWasCalled || openDocumentWasCalled || undoWasCalled];
    [self assertTrue:escapeNoModifierWasCalled];

    escapeNoModifierWasCalled = NO;

    [menu performKeyEquivalent:[CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:CPPlatformActionKeyMask
        timestamp:0 windowNumber:0 context:nil
        characters:CPEscapeFunctionKey charactersIgnoringModifiers:CPEscapeFunctionKey isARepeat:NO keyCode:0 isActionKey:NO]];
    [self assertFalse:escapeNoModifierWasCalled || openDocumentWasCalled || undoWasCalled];
    [self assertTrue:escapeWasCalled];
}

- (void)testKeyEquivalentWithShiftMask
{
    [self _retarget:menu];

    [menu performKeyEquivalent:[CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:CPPlatformActionKeyMask
        timestamp:0 windowNumber:0 context:nil
        characters:@"s" charactersIgnoringModifiers:@"s" isARepeat:NO keyCode:0 isActionKey:NO]];
    [self assertFalse:escapeWasCalled || escapeNoModifierWasCalled || openDocumentWasCalled || saveDocumentAsWasCalled || undoWasCalled];
    [self assertTrue:saveDocumentWasCalled message:"saveDocumentWasCalled"];

    saveDocumentWasCalled = NO;

    [menu performKeyEquivalent:[CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:CPPlatformActionKeyMask | CPShiftKeyMask
        timestamp:0 windowNumber:0 context:nil
        characters:@"s" charactersIgnoringModifiers:@"s" isARepeat:NO keyCode:0 isActionKey:NO]];
    [self assertFalse:escapeWasCalled || escapeNoModifierWasCalled || openDocumentWasCalled || saveDocumentWasCalled || undoWasCalled];
    [self assertTrue:saveDocumentAsWasCalled message:"saveDocumentAsWasCalled"];
}

/*
    Presses the key of a disabled item with anAction while an element named
    aNodeName has the browser's focus. Returns YES if the browser was kept from
    acting on the key.

    For the length of the key press, a function that records the event takes the
    place of the one that stops a browser event.

    2026-12-23: The test deleted the function afterwards instead of putting it
    back, so every later test that stops a browser event failed.
*/
- (BOOL)_browserIsStoppedByTheKeyOfADisabledItemWithAction:(SEL)anAction inElementNamed:(CPString)aNodeName
{
    var commands = [[CPMenu alloc] initWithTitle:@"Commands"],
        item = [commands addItemWithTitle:@"Command" action:anAction keyEquivalent:@"k"],
        press = [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:CPPlatformActionKeyMask
            timestamp:0 windowNumber:0 context:nil
            characters:@"k" charactersIgnoringModifiers:@"k" isARepeat:NO keyCode:0 isActionKey:NO],
        savedDOMAvailable = CPDOMAvailable,
        savedEventStop = global._CPDOMEventStop,
        stoppedEvent = nil,
        isHandled = NO;

    [commands setAutoenablesItems:NO];
    [item setEnabled:NO];

    press._DOMEvent = { target: { nodeName: aNodeName } };

    CPDOMAvailable = YES;
    global._CPDOMEventStop = function(aDOMEvent)
    {
        stoppedEvent = aDOMEvent;
    };

    try
    {
        isHandled = [commands performKeyEquivalent:press];
    }
    finally
    {
        CPDOMAvailable = savedDOMAvailable;
        global._CPDOMEventStop = savedEventStop;
    }

    [self assertTrue:isHandled message:@"the menu handles the key of a disabled item"];

    return stoppedEvent === press._DOMEvent;
}

/*
    A disabled command does nothing, also from the keyboard. The browser must
    not run a command of its own for the key, nor cut, copy or paste.
*/
- (void)testTheKeyOfADisabledItemDoesNotReachTheBrowser
{
    var actions = [@selector(openDocument:), @selector(cut:), @selector(copy:), @selector(paste:)],
        nodeNames = [@"DIV", @"INPUT", @"TEXTAREA"];

    for (var i = 0; i < actions.length; i++)
        for (var j = 0; j < nodeNames.length; j++)
            [self assertTrue:[self _browserIsStoppedByTheKeyOfADisabledItemWithAction:actions[i] inElementNamed:nodeNames[j]]
                     message:CPStringFromSelector(actions[i]) + @" in " + nodeNames[j]];
}

/*
    The browser keeps the undo history of a text field's own element. The
    window's undo manager does not know it, so Undo is disabled while the
    browser has something to undo. Elsewhere the key is stopped as any other.
*/
- (void)testTheKeysOfDisabledUndoAndRedoReachTheBrowserOnlyInAFieldsElement
{
    var actions = [@selector(undo:), @selector(redo:)];

    for (var i = 0; i < actions.length; i++)
    {
        var name = CPStringFromSelector(actions[i]);

        [self assertFalse:[self _browserIsStoppedByTheKeyOfADisabledItemWithAction:actions[i] inElementNamed:@"INPUT"] message:name + @" in INPUT"];
        [self assertFalse:[self _browserIsStoppedByTheKeyOfADisabledItemWithAction:actions[i] inElementNamed:@"TEXTAREA"] message:name + @" in TEXTAREA"];
        [self assertTrue:[self _browserIsStoppedByTheKeyOfADisabledItemWithAction:actions[i] inElementNamed:@"DIV"] message:name + @" in DIV"];
    }
}

/*
    The browser's plain-text paste shortcut acts on the element of a text field.
    Text fields do not implement pasteAsPlainText:, so a menu item with the same
    key equivalent is disabled.
*/
- (void)testTheKeyOfDisabledPasteAndMatchStyleReachesTheBrowserOnlyInAFieldsElement
{
    var action = @selector(pasteAsPlainText:);

    [self assertFalse:[self _browserIsStoppedByTheKeyOfADisabledItemWithAction:action inElementNamed:@"INPUT"]];
    [self assertFalse:[self _browserIsStoppedByTheKeyOfADisabledItemWithAction:action inElementNamed:@"TEXTAREA"]];
    [self assertTrue:[self _browserIsStoppedByTheKeyOfADisabledItemWithAction:action inElementNamed:@"DIV"]];
}

/*
    Performs the key equivalent of an enabled item with aKey and modifierFlags.
    typedCharacters contains the characters that the key produces with these
    modifiers. Returns YES if the browser event was stopped.
*/
- (BOOL)_browserIsStoppedByTheKeyEquivalent:(CPString)aKey modifierFlags:(unsigned)modifierFlags typedCharacters:(CPString)typedCharacters
{
    var commands = [[CPMenu alloc] initWithTitle:@"Commands"],
        item = [commands addItemWithTitle:@"Command" action:@selector(openDocument:) keyEquivalent:aKey],
        press = [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:modifierFlags
            timestamp:0 windowNumber:0 context:nil
            characters:typedCharacters charactersIgnoringModifiers:aKey isARepeat:NO keyCode:0 isActionKey:NO],
        savedDOMAvailable = CPDOMAvailable,
        savedEventStop = global._CPDOMEventStop,
        stoppedEvent = nil;

    [commands setAutoenablesItems:NO];
    [item setKeyEquivalentModifierMask:modifierFlags];
    [item setTarget:self];

    press._DOMEvent = { target: { nodeName: @"DIV" } };
    openDocumentWasCalled = NO;

    CPDOMAvailable = YES;
    global._CPDOMEventStop = function(aDOMEvent)
    {
        stoppedEvent = aDOMEvent;
    };

    try
    {
        [commands performKeyEquivalent:press];
    }
    finally
    {
        CPDOMAvailable = savedDOMAvailable;
        global._CPDOMEventStop = savedEventStop;
    }

    [self assertTrue:openDocumentWasCalled message:@"the item sends its action"];

    return stoppedEvent === press._DOMEvent;
}

/*
    The browser must receive its Cut, Copy, and Paste shortcuts, because only
    clipboard events grant access to the system clipboard. With Option or
    Control, the same letters are application shortcuts (e.g., Copy Style).
*/
- (void)testOnlyTheShortcutsForCutCopyAndPasteReachTheBrowser
{
    var letters = [@"c", @"x", @"v"],
        option = CPCommandKeyMask | CPAlternateKeyMask,
        control = CPCommandKeyMask | CPControlKeyMask;

    for (var i = 0; i < letters.length; i++)
    {
        [self assertFalse:[self _browserIsStoppedByTheKeyEquivalent:letters[i] modifierFlags:CPCommandKeyMask typedCharacters:letters[i]] message:letters[i]];
        [self assertTrue:[self _browserIsStoppedByTheKeyEquivalent:letters[i] modifierFlags:option typedCharacters:@"√"] message:letters[i] + @" with Option"];
        [self assertTrue:[self _browserIsStoppedByTheKeyEquivalent:letters[i] modifierFlags:control typedCharacters:letters[i]] message:letters[i] + @" with Control"];
    }

    [self assertTrue:[self _browserIsStoppedByTheKeyEquivalent:@"o" modifierFlags:CPCommandKeyMask typedCharacters:@"o"]];
}

// MARK: - Type selection in an open menu

/*
    Sends a key press for the main menu to the menu manager. Returns the title of
    the highlighted item.
*/
- (CPString)_highlightedTitleAfterKeyWithCharacters:(CPString)someCharacters ignoringModifiers:(CPString)otherCharacters modifierFlags:(unsigned)someFlags
{
    var press = [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:someFlags
        timestamp:0 windowNumber:0 context:nil
        characters:someCharacters charactersIgnoringModifiers:otherCharacters isARepeat:NO keyCode:0 isActionKey:NO];

    [[_CPMenuManager sharedMenuManager] interpretKeyEvent:press forMenu:menu];

    return [[menu highlightedItem] title];
}

/*
    Sets the search text of the shared menu manager and clears the highlight.
    aString must not be empty: on the first character, the menu manager starts
    periodic events, which require a browser window.
*/
- (void)_beginTypingInMenuWithBuffer:(CPString)aString
{
    var manager = [_CPMenuManager sharedMenuManager];

    manager._keyBuffer = aString;
    manager._startTime = 0;

    [menu setAutoenablesItems:NO];
    [menu _highlightItemAtIndex:CPNotFound];
}

- (void)testAKeyThatTypesNoTextDoesNotChangeTheTextTypedInAMenu
{
    var keys = [
        [@"", @"", 0],
        [CPF6FunctionKey, CPF6FunctionKey, 0],
        [@"", @"e", CPAlternateKeyMask],
        [@"n", @"n", CPCommandKeyMask],
        [@"n", @"n", CPControlKeyMask | CPAlternateKeyMask]
    ];

    for (var i = 0; i < keys.length; i++)
    {
        [self _beginTypingInMenuWithBuffer:@"o"];

        [self assertNull:[self _highlightedTitleAfterKeyWithCharacters:keys[i][0] ignoringModifiers:keys[i][1] modifierFlags:keys[i][2]]
                 message:@"key " + i];
        [self assert:@"o" equals:[_CPMenuManager sharedMenuManager]._keyBuffer message:@"key " + i];
    }

    [_CPMenuManager sharedMenuManager]._keyBuffer = nil;
}

- (void)testTheTextTypedInAMenuContainsTheTypedCharacters
{
    [menu insertItemWithTitle:@"Øvre" action:nil keyEquivalent:@"" atIndex:0];
    [menu insertItemWithTitle:@"Open Øst" action:nil keyEquivalent:@"" atIndex:0];

    [self _beginTypingInMenuWithBuffer:@"open "];

    [self assert:@"Open Øst" equals:[self _highlightedTitleAfterKeyWithCharacters:@"ø" ignoringModifiers:@"o" modifierFlags:CPAlternateKeyMask]];
    [self assert:@"open ø" equals:[_CPMenuManager sharedMenuManager]._keyBuffer];

    [_CPMenuManager sharedMenuManager]._keyBuffer = nil;
}

- (void)escape:(id)sender
{
    escapeWasCalled = YES;
}

- (void)escapeNoModifier:(id)sender
{
    escapeNoModifierWasCalled = YES;
}

- (void)openDocument:(id)sender
{
    openDocumentWasCalled = YES;
}

- (void)saveDocument:(id)sender
{
    saveDocumentWasCalled = YES;
}

- (void)saveDocumentAs:(id)sender
{
    saveDocumentAsWasCalled = YES;
}

- (void)undo:(id)sender
{
    undoWasCalled = YES;
}

/*
    A menu taller than the visible area scrolls down until its last item is reached: scrolling
    moves the menu above the visible area's top, which must not undo each step. The test reads
    the built Aristo3 theme for the menu's metrics, so it needs the themes built first.
*/
- (void)testALongMenuScrollsDownToItsEnd
{
    var aristo3 = BuiltThemeNamed(@"Aristo3"),
        previousTheme = [CPTheme defaultTheme];

    [self assertNotNull:aristo3 message:@"The built blends hold no Aristo3 theme. Build the themes first."];

    [CPTheme setDefaultTheme:aristo3];

    try
    {
        var longMenu = [[CPMenu alloc] initWithTitle:@"Zones"];

        for (var i = 0; i < 60; i++)
            [longMenu addItemWithTitle:@"Item " + i action:nil keyEquivalent:@""];

        /*
            The menu view's height is set outright: it comes from measuring the items' text,
            which the tests, having no DOM, cannot do.
        */
        var menuWindow = [_CPMenuWindow menuWindowWithMenu:longMenu font:[CPFont systemFontOfSize:12.0]];

        [[menuWindow _menuView] setFrameSize:CGSizeMake(150.0, 1200.0)];
        [menuWindow setConstraintRect:CGRectMake(0.0, 0.0, 400.0, 200.0)];
        [menuWindow setFrame:CGRectMake(10.0, 10.0, 160.0, 1220.0)];

        [self assertTrue:[menuWindow canScrollDown] message:@"the menu starts with more below"];

        for (var step = 0; step < 1000 && [menuWindow canScrollDown]; step++)
            [menuWindow scrollDown];

        [self assertFalse:[menuWindow canScrollDown] message:@"scrolling reaches the menu's end"];
        [self assertTrue:[menuWindow canScrollUp] message:@"at the end, the menu has more above"];
    }
    finally
    {
        [CPTheme setDefaultTheme:previousTheme];
    }
}

/*
    A menu window takes the background of the style it is given. Every style took the pop-up
    background. The test reads the built Aristo3 theme, so it needs the themes built first, as
    `npx jake build` does.
*/
- (void)testEachBackgroundStyleTakesItsOwnBackground
{
    var aristo3 = BuiltThemeNamed(@"Aristo3"),
        previousTheme = [CPTheme defaultTheme];

    [self assertNotNull:aristo3 message:@"The built blends hold no Aristo3 theme. Build the themes first."];

    [CPTheme setDefaultTheme:aristo3];

    try
    {
        var menuWindow = [[_CPMenuWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 100.0, 100.0) styleMask:CPBorderlessWindowMask];

        [menuWindow setBackgroundStyle:_CPMenuWindowMenuBarBackgroundStyle];
        [self assert:[aristo3 valueForAttributeWithName:@"menu-window-menu-bar-background-style-color" forClass:_CPMenuView] same:[menuWindow backgroundColor]];

        [menuWindow setBackgroundStyle:_CPMenuWindowPopUpBackgroundStyle];
        [self assert:[aristo3 valueForAttributeWithName:@"menu-window-pop-up-background-style-color" forClass:_CPMenuView] same:[menuWindow backgroundColor]];
    }
    finally
    {
        [CPTheme setDefaultTheme:previousTheme];
    }
}

// MARK: - Menu bar visibility

/*
    ojtest has no browser window for a window to fill and sets no primary platform window or
    main menu. This test sets both, and marks the window as one that fills its platform window
    without going through -setFullPlatformWindow:. The window starts below a visible menu bar;
    hiding the bar must move its top to the top of the platform window, and showing the bar
    must move it below the bar again.
*/
- (void)testAWindowThatFillsThePlatformWindowFollowsTheMenuBar
{
    var aristo3 = BuiltThemeNamed(@"Aristo3"),
        previousTheme = [CPTheme defaultTheme],
        previousPlatformWindow = [CPPlatformWindow primaryPlatformWindow],
        previousMainMenu = [CPApp mainMenu],
        platformWindow = [[CPPlatformWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 800.0, 600.0)];

    [self assertNotNull:aristo3 message:@"The built blends hold no Aristo3 theme. Build the themes first."];

    [CPTheme setDefaultTheme:aristo3];
    [CPPlatformWindow setPrimaryPlatformWindow:platformWindow];
    [CPApp setMainMenu:[[CPMenu alloc] initWithTitle:@"Main"]];

    try
    {
        var window = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 300.0) styleMask:CPBorderlessWindowMask],
            menuBarHeight = [CPMenu menuBarHeight];

        [window setPlatformWindow:platformWindow];
        window._isFullPlatformWindow = YES;
        [window orderFront:nil];

        [CPMenu setMenuBarVisible:YES];
        [window setFrame:[[window platformWindow] visibleFrame]];

        [self assertTrue:menuBarHeight > 0 message:@"the theme gives the menu bar a height"];
        [self assert:menuBarHeight equals:CGRectGetMinY([window frame]) message:@"the window starts below the menu bar"];

        [CPMenu setMenuBarVisible:NO];
        [self assert:0 equals:CGRectGetMinY([window frame]) message:@"hiding the menu bar moves the window to the top"];

        [CPMenu setMenuBarVisible:YES];
        [self assert:menuBarHeight equals:CGRectGetMinY([window frame]) message:@"showing the menu bar moves the window below it"];
    }
    finally
    {
        [CPMenu setMenuBarVisible:NO];

        /*
            -setMainMenu: cannot clear the main menu, so the test puts back an absent main menu
            directly.
        */
        if (previousMainMenu)
            [CPApp setMainMenu:previousMainMenu];
        else
            CPApp._menu = nil;

        [CPPlatformWindow setPrimaryPlatformWindow:previousPlatformWindow];
        [CPTheme setDefaultTheme:previousTheme];
    }
}

@end
