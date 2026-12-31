/*
 * AppController.j
 * ControlsKitchenSink
 *
 * Copyright (c) 2026 Daniel Böhringer, David Richardson
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 */

/*
    ControlsKitchenSink shows the AppKit controls in the current theme, for manual testing and as
    a demonstration.

    The structure:
    - AppController builds the main menu, keeps the appearance choice (light, dark or automatic)
      in the user defaults, and opens one window controller for each window. File > New Window
      opens more windows, so that windows in different states can be compared.
    - KitchenSinkWindowController owns a window and its tab view. It holds the window's state:
      HUD mode and whether the controls are enabled. The View menu changes the state of the key
      window.
    - KitchenSinkTabViewController is the base class of the tab controllers. Each tab
      (Controls, Segmented, Sizes, Data & Rules, Outline, Browser, Dates) has its own subclass.
*/

@import <Foundation/Foundation.j>
@import <AppKit/AppKit.j>

@import "KitchenSinkWindowController.j"

var KitchenSinkWindowAutosaveName = @"KitchenSinkWindow",
    KitchenSinkAppearanceKey    = @"KitchenSinkAppearance",
    KitchenSinkAppearanceNames  = [CPAppearanceNameAqua, CPAppearanceNameDarkAqua, nil],
    KitchenSinkAppearanceTitles = [@"Light", @"Dark", @"Auto"],
    KitchenSinkAutoAppearance   = 2;

@implementation AppController : CPObject
{
    CPArray _windowControllers;
    int     _windowCounter;
}

- (void)applicationDidFinishLaunching:(CPNotification)aNotification
{
    _windowControllers = [];
    _windowCounter = 0;

    /*
        2026-12-07: A window controller replaces its window when HUD mode changes. An observer
        registered on the first window never saw the replacement close, so the controller stayed
        in _windowControllers. Observing every window and matching the controller's current
        window covers replacement windows.
    */
    [[CPNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(_windowWillClose:)
                                                 name:CPWindowWillCloseNotification
                                               object:nil];

    [self applyAppearanceChoice:[self savedAppearanceChoice]];
    [self _buildMainMenu];
    [self newWindow:self];
}

- (IBAction)newWindow:(id)sender
{
    /*
        One window keeps its frame and state across launches: the first window opened while no
        other window holds the autosave name. It opens with the saved state (HUD mode, enabled
        controls, appearance), and setting the name gives it its saved frame. Further windows
        open at an offset in the default state, so they can be compared with it.
    */
    var isPrimary = [_windowControllers indexOfObjectPassingTest:function(aController) { return [aController windowFrameAutosaveName] === KitchenSinkWindowAutosaveName; }] === CPNotFound,
        state = isPrimary ? [KitchenSinkWindowController savedState] : nil,
        offset = (_windowCounter % 6) * 28.0,
        rect = CGRectMake(50.0 + offset, 50.0 + offset, KitchenSinkDefaultWindowSize.width, KitchenSinkDefaultWindowSize.height),
        wc = [[KitchenSinkWindowController alloc] initWithContentRect:rect
                                                               isHUD:state ? !![state objectForKey:@"isHUD"] : NO
                                                             enabled:state ? !![state objectForKey:@"areControlsEnabled"] : YES];

    _windowCounter++;

    if (isPrimary)
    {
        [wc setWindowFrameAutosaveName:KitchenSinkWindowAutosaveName];

        if (state && [state objectForKey:@"appearanceChoice"] != nil)
            [wc setAppearanceChoice:[state objectForKey:@"appearanceChoice"]];
    }

    [_windowControllers addObject:wc];

    [wc showWindow:self];
}

- (void)_windowWillClose:(CPNotification)aNotification
{
    var closingWindow = [aNotification object],
        count = [_windowControllers count];

    for (var i = count - 1; i >= 0; i--)
    {
        var wc = _windowControllers[i];
        if ([wc window] === closingWindow)
        {
            [_windowControllers removeObjectAtIndex:i];
            break;
        }
    }
}

- (void)orderFrontFontPanel:(id)sender
{
    [[CPFontManager sharedFontManager] orderFrontFontPanel:self];
}

// --------------------------------------------------------------------------------
// Menu Construction
// --------------------------------------------------------------------------------

- (void)_buildMainMenu
{
    var mainMenu = [CPApp mainMenu];

    while ([mainMenu numberOfItems] > 0)
        [mainMenu removeItemAtIndex:0];

    // Application Menu
    var applicationName = [[CPBundle mainBundle] objectForInfoDictionaryKey:@"CPBundleName"] || @"ControlsKitchenSink",
        applicationMenu = [[CPMenu alloc] initWithTitle:applicationName],
        appItem = [mainMenu insertItemWithTitle:applicationName action:nil keyEquivalent:nil atIndex:0];

    [applicationMenu addItemWithTitle:@"About " + applicationName action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
    [mainMenu setSubmenu:applicationMenu forItem:appItem];

    // File Menu
    var fileItem = [mainMenu insertItemWithTitle:@"File" action:nil keyEquivalent:nil atIndex:[mainMenu numberOfItems]],
        fileMenu = [[CPMenu alloc] initWithTitle:@"File"];

    [fileMenu addItemWithTitle:@"New Window" action:@selector(newWindow:) keyEquivalent:@"n"];
    [fileMenu addItem:[CPMenuItem separatorItem]];
    [fileMenu addItemWithTitle:@"Close Window" action:@selector(performClose:) keyEquivalent:@"w"];
    [mainMenu setSubmenu:fileMenu forItem:fileItem];

    /*
        The Edit and Format menus have the items of the TextEditor application's menus, so a
        viewer can try every text command here without loading TextEditor. CPMenu enables an
        item only when some responder implements its action, so an item that stays disabled
        with a text view focused shows a command that AppKit does not implement yet.

        The font items go to the shared font manager, as in AppKit, where the menu items are
        connected to the Font Manager object. The font manager then sends changeFont: to the
        first responder. The other items go to the first responder.

        Use Selection for Find has no key equivalent here, because Command-E is the View menu's
        Controls Enabled.
    */
    var fontManager = [CPFontManager sharedFontManager];

    var addItem = function(aMenu, aTitle, anAction, aKeyEquivalent, aModifierMask, aTag, aTarget)
    {
        var item = [aMenu addItemWithTitle:aTitle action:anAction keyEquivalent:aKeyEquivalent || @""];

        if (aModifierMask)
            [item setKeyEquivalentModifierMask:aModifierMask];

        if (aTag)
            [item setTag:aTag];

        if (aTarget)
            [item setTarget:aTarget];

        return item;
    };

    var addSubmenu = function(aMenu, aTitle)
    {
        var item = [aMenu addItemWithTitle:aTitle action:nil keyEquivalent:@""],
            submenu = [[CPMenu alloc] initWithTitle:aTitle];

        [aMenu setSubmenu:submenu forItem:item];

        return submenu;
    };

    var addSeparator = function(aMenu)
    {
        [aMenu addItem:[CPMenuItem separatorItem]];
    };

    // Edit Menu
    var editItem = [mainMenu insertItemWithTitle:@"Edit" action:nil keyEquivalent:nil atIndex:[mainMenu numberOfItems]],
        editMenu = [[CPMenu alloc] initWithTitle:@"Edit"];

    addItem(editMenu, @"Undo", @selector(undo:), @"z");
    addItem(editMenu, @"Redo", @selector(redo:), @"Z");
    addSeparator(editMenu);
    addItem(editMenu, @"Cut", @selector(cut:), @"x");
    addItem(editMenu, @"Copy", @selector(copy:), @"c");
    addItem(editMenu, @"Paste", @selector(paste:), @"v");
    addItem(editMenu, @"Delete", @selector(delete:));
    addItem(editMenu, @"Select All", @selector(selectAll:), @"a");
    addItem(editMenu, @"Insert Lorem Ipsum", @selector(insertLoremIpsum:));
    addItem(editMenu, @"Insert Table Example", @selector(insertTableExample:));
    addItem(editMenu, @"Insert Image…", @selector(insertImage:));
    addItem(editMenu, @"Reset Text Contents", @selector(resetText:));
    addSeparator(editMenu);

    var findMenu = addSubmenu(editMenu, @"Find");
    addItem(findMenu, @"Find…", @selector(performFindPanelAction:), @"f", 0, 1);
    addItem(findMenu, @"Find Next", @selector(performFindPanelAction:), @"g", 0, 2);
    addItem(findMenu, @"Find Previous", @selector(performFindPanelAction:), @"G", 0, 3);
    addItem(findMenu, @"Use Selection for Find", @selector(performFindPanelAction:), nil, 0, 7);
    addItem(findMenu, @"Jump to Selection", @selector(centerSelectionInVisibleArea:), @"j");

    var spellingMenu = addSubmenu(editMenu, @"Spelling and Grammar");
    addItem(spellingMenu, @"Show Spelling…", @selector(showGuessPanel:), @":");
    addItem(spellingMenu, @"Check Spelling", @selector(checkSpelling:), @";");
    addItem(spellingMenu, @"Check Spelling While Typing", @selector(toggleContinuousSpellChecking:));
    addItem(spellingMenu, @"Check Grammar With Spelling", @selector(toggleGrammarChecking:));

    var substitutionsMenu = addSubmenu(editMenu, @"Substitutions");
    addItem(substitutionsMenu, @"Smart Copy/Paste", @selector(toggleSmartInsertDelete:));
    addItem(substitutionsMenu, @"Smart Quotes", @selector(toggleAutomaticQuoteSubstitution:));
    addItem(substitutionsMenu, @"Smart Links", @selector(toggleAutomaticLinkDetection:));

    var speechMenu = addSubmenu(editMenu, @"Speech");
    addItem(speechMenu, @"Start Speaking", @selector(startSpeaking:));
    addItem(speechMenu, @"Stop Speaking", @selector(stopSpeaking:));

    [mainMenu setSubmenu:editMenu forItem:editItem];

    // Format Menu
    var formatItem = [mainMenu insertItemWithTitle:@"Format" action:nil keyEquivalent:nil atIndex:[mainMenu numberOfItems]],
        formatMenu = [[CPMenu alloc] initWithTitle:@"Format"];

    var fontMenu = addSubmenu(formatMenu, @"Font");
    addItem(fontMenu, @"Show Fonts", @selector(orderFrontFontPanel:), @"t", 0, 0, fontManager);
    addItem(fontMenu, @"Bold", @selector(addFontTrait:), @"b", 0, CPBoldFontMask, fontManager);
    addItem(fontMenu, @"Italic", @selector(addFontTrait:), @"i", 0, CPItalicFontMask, fontManager);
    addItem(fontMenu, @"Underline", @selector(underline:), @"u");
    addSeparator(fontMenu);
    addItem(fontMenu, @"Bigger", @selector(modifyFont:), @"+", 0, CPSizeUpFontAction, fontManager);
    addItem(fontMenu, @"Smaller", @selector(modifyFont:), @"-", 0, CPSizeDownFontAction, fontManager);
    addSeparator(fontMenu);

    var kernMenu = addSubmenu(fontMenu, @"Kern");
    addItem(kernMenu, @"Use Default", @selector(useStandardKerning:));
    addItem(kernMenu, @"Use None", @selector(turnOffKerning:));
    addItem(kernMenu, @"Tighten", @selector(tightenKerning:));
    addItem(kernMenu, @"Loosen", @selector(loosenKerning:));

    var ligaturesMenu = addSubmenu(fontMenu, @"Ligatures");
    addItem(ligaturesMenu, @"Use Default", @selector(useStandardLigatures:));
    addItem(ligaturesMenu, @"Use None", @selector(turnOffLigatures:));
    addItem(ligaturesMenu, @"Use All", @selector(useAllLigatures:));

    var baselineMenu = addSubmenu(fontMenu, @"Baseline");
    addItem(baselineMenu, @"Use Default", @selector(unscript:));
    addItem(baselineMenu, @"Superscript", @selector(superscript:));
    addItem(baselineMenu, @"Subscript", @selector(subscript:));
    addItem(baselineMenu, @"Raise", @selector(raiseBaseline:));
    addItem(baselineMenu, @"Lower", @selector(lowerBaseline:));

    addSeparator(fontMenu);
    addItem(fontMenu, @"Show Colors", @selector(orderFrontColorPanel:), @"C", 0, 0, CPApp);
    addSeparator(fontMenu);
    addItem(fontMenu, @"Copy Style", @selector(copyFont:), @"c", CPCommandKeyMask | CPAlternateKeyMask);
    addItem(fontMenu, @"Paste Style", @selector(pasteFont:), @"v", CPCommandKeyMask | CPAlternateKeyMask);

    var textMenu = addSubmenu(formatMenu, @"Text");
    addItem(textMenu, @"Align Left", @selector(alignLeft:), @"[", CPCommandKeyMask | CPControlKeyMask);
    addItem(textMenu, @"Center", @selector(alignCenter:), @"\\", CPCommandKeyMask | CPControlKeyMask);
    addItem(textMenu, @"Justify", @selector(alignJustified:));
    addItem(textMenu, @"Align Right", @selector(alignRight:), @"]", CPCommandKeyMask | CPControlKeyMask);
    addSeparator(textMenu);

    var directionMenu = addSubmenu(textMenu, @"Writing Direction"),
        directions = [
            [@"Paragraph", @selector(makeBaseWritingDirectionNatural:), @selector(makeBaseWritingDirectionLeftToRight:), @selector(makeBaseWritingDirectionRightToLeft:)],
            [@"Selection", @selector(makeTextWritingDirectionNatural:), @selector(makeTextWritingDirectionLeftToRight:), @selector(makeTextWritingDirectionRightToLeft:)]
        ];

    for (var i = 0; i < directions.length; i++)
    {
        if (i > 0)
            addSeparator(directionMenu);

        // A heading has no action, so the menu disables it.
        addItem(directionMenu, directions[i][0], nil);
        [addItem(directionMenu, @"Default", directions[i][1]) setIndentationLevel:1];
        [addItem(directionMenu, @"Left to Right", directions[i][2]) setIndentationLevel:1];
        [addItem(directionMenu, @"Right to Left", directions[i][3]) setIndentationLevel:1];
    }

    addSeparator(textMenu);
    addItem(textMenu, @"Show Ruler", @selector(toggleRuler:));
    addItem(textMenu, @"Copy Ruler", @selector(copyRuler:), @"c", CPCommandKeyMask | CPControlKeyMask);
    addItem(textMenu, @"Paste Ruler", @selector(pasteRuler:), @"v", CPCommandKeyMask | CPControlKeyMask);

    var listMenu = addSubmenu(formatMenu, @"List"),
        listStyles = [
            [[@"None", 0]],
            [[@"• Bullet", 1], [@"◦ Circle", 2], [@"▪ Square", 3], [@"⁃ Hyphen", 4]],
            [[@"1. 2. 3.", 10], [@"a. b. c.", 11], [@"A. B. C.", 12], [@"i. ii. iii.", 13], [@"I. II. III.", 14]],
            [[@"1. 1.1. 1.1.1.", 20]]
        ];

    for (var i = 0; i < listStyles.length; i++)
    {
        if (i > 0)
            addSeparator(listMenu);

        for (var j = 0; j < listStyles[i].length; j++)
            addItem(listMenu, listStyles[i][j][0], @selector(changeTextList:), nil, 0, listStyles[i][j][1]);
    }

    [mainMenu setSubmenu:formatMenu forItem:formatItem];

    // View Menu
    var viewItem = [mainMenu insertItemWithTitle:@"View" action:nil keyEquivalent:nil atIndex:[mainMenu numberOfItems]],
        viewMenu = [[CPMenu alloc] initWithTitle:@"View"];

    // Window-targeted state toggles (routed via responder chain to key window's controller)
    [viewMenu addItemWithTitle:@"Controls Enabled" action:@selector(toggleControlsEnabled:) keyEquivalent:@"e"];
    [viewMenu addItemWithTitle:@"HUD Mode" action:@selector(toggleHUDMode:) keyEquivalent:@"h"];
    [viewMenu addItem:[CPMenuItem separatorItem]];

    var appearanceItem = [viewMenu addItemWithTitle:@"Appearance" action:nil keyEquivalent:@""],
        appearanceMenu = [[CPMenu alloc] initWithTitle:@"Appearance"],
        savedChoice = [self savedAppearanceChoice];

    for (var i = 0; i < KitchenSinkAppearanceTitles.length; i++)
    {
        var choiceItem = [appearanceMenu addItemWithTitle:KitchenSinkAppearanceTitles[i]
                                                   action:@selector(chooseAppearance:)
                                            keyEquivalent:@""];
        [choiceItem setTarget:self];
        [choiceItem setTag:i];
        [choiceItem setState:(i === savedChoice) ? CPOnState : CPOffState];
    }

    [viewMenu setSubmenu:appearanceMenu forItem:appearanceItem];
    [mainMenu setSubmenu:viewMenu forItem:viewItem];

    // Window Menu
    var windowMenu = [[CPMenu alloc] initWithTitle:@"Window"];

    [windowMenu addItemWithTitle:@"Minimize" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    [windowMenu addItemWithTitle:@"Zoom" action:@selector(performZoom:) keyEquivalent:@""];
    [windowMenu addItem:[CPMenuItem separatorItem]];
    [windowMenu addItemWithTitle:@"Bring All to Front" action:@selector(arrangeInFront:) keyEquivalent:@""];
    [CPApp setWindowsMenu:windowMenu];

    var windowItem = [mainMenu insertItemWithTitle:@"Window" action:nil keyEquivalent:nil atIndex:[mainMenu numberOfItems]];
    [mainMenu setSubmenu:windowMenu forItem:windowItem];

    [CPMenu setMenuBarVisible:YES];
}

// --------------------------------------------------------------------------------
// Appearance Persistence
// --------------------------------------------------------------------------------

- (int)savedAppearanceChoice
{
    var choice = [[CPUserDefaults standardUserDefaults] objectForKey:KitchenSinkAppearanceKey];
    return (choice == nil) ? KitchenSinkAutoAppearance : choice;
}

- (void)applyAppearanceChoice:(int)aChoice
{
    var name = KitchenSinkAppearanceNames[aChoice];
    [CPApp setAppearance:name ? [CPAppearance appearanceNamed:name] : nil];
}

- (void)chooseAppearance:(id)sender
{
    var choice = [sender tag],
        items = [[sender menu] itemArray];

    for (var i = 0; i < items.length; i++)
        [items[i] setState:([items[i] tag] === choice) ? CPOnState : CPOffState];

    [[CPUserDefaults standardUserDefaults] setObject:choice forKey:KitchenSinkAppearanceKey];
    [self applyAppearanceChoice:choice];
}

@end
