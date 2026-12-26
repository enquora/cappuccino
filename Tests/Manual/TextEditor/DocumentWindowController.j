/*
 * DocumentWindowController.j
 * TextEditor
 *
 * Copyright (c) 2026 David Richardson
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

@import <Foundation/Foundation.j>
@import <AppKit/AppKit.j>

@import "HelpViewController.j"
@import "KerningExample.j"
@import "ListExample.j"
@import "LoremIpsum.j"
@import "PreviewView.j"
@import "RoundedHighlightLayoutManager.j"
@import "TableExample.j"
@import "ToolbarSwitch.j"
@import "UnderlineExample.j"
@import "WavyUnderlineLayoutManager.j"


/*
    The smallest size, in points, to which the user can resize a document
    window. The size includes the title bar, the toolbar and the ruler, so
    the values leave room for a few lines of text below them.

    These values are provisional. Adjust them as the window gains more
    content, such as an inspector pane.
*/
var DocumentWindowMinimumWidth  = 360.0,
    DocumentWindowMinimumHeight = 240.0;

/*
    The identifier of the toolbar item that holds the Editing switch.
*/
var DocumentWindowEditingItemIdentifier = @"EditingItem";

/*
    The parts of a CPUnderlineStyle that hold the line, such as
    CPUnderlineStyleDouble, and the pattern, such as
    CPUnderlineStylePatternDash.
*/
var DocumentWindowLineMask    = 0x000F,
    DocumentWindowPatternMask = 0x0F00;


/*
    Orders two zoom levels, smallest first, for sorting.
*/
function compareZoomLevels(aLevel, anotherLevel)
{
    return aLevel - anotherLevel;
}


/*!
    Owns DocumentWindow.cib. The window's delegate outlet is connected to
    File's Owner in DocumentWindow.xib, so this controller is the window's
    delegate. windowDidLoad assigns it again, so the delegate is set even if
    the connection is missing from the xib.

    The controller is also the delegate of the text view (CPTextViewDelegate),
    of the toolbar (CPToolbarDelegate), of the layout manager
    (CPLayoutManagerDelegate) and, while tags are highlighted, of the text
    storage (CPTextStorageDelegate), but the protocol list names only
    CPWindowDelegate. The parser rejects a comma in the protocol list of an
    implementation. A protocol list is a declaration, so leaving one out
    changes no behaviour.
*/
@implementation DocumentWindowController : CPWindowController <CPWindowDelegate>
{
    /*
        The text view inside the window's scroll view. The outlet is connected
        to the text view in DocumentWindow.xib.
    */
    @outlet CPTextView  textView;

    /*
        The help popover of this window. It is made on first use and kept.
    */
    CPPopover           _helpPopover;

    /*
        The panel with the preview of the text. It is made on first use and
        kept. See showPreview: below.
    */
    CPPanel             _previewPanel;

    /*
        Whether the user may change the document's text. The text view and the
        Editing switch in the toolbar are both bound to this property, so a
        change to it reaches both.
    */
    BOOL                _allowsEditing @accessors(property=allowsEditing);

    /*
        Whether tags are highlighted in the document. See
        toggleHighlightsTags: below.
    */
    BOOL                _highlightsTags;

    /*
        Whether the marks of Format > Mark Selection are hidden. See
        toggleMarksShown: below.
    */
    BOOL                _hidesMarks;
}

- (id)init
{
    self = [self initWithWindowCibName:@"DocumentWindow"];

    if (self)
    {
        _allowsEditing = YES;
        _highlightsTags = NO;
        _hidesMarks = NO;
    }

    return self;
}

- (void)windowDidLoad
{
    [super windowDidLoad];

    [[self window] setDelegate:self];
    [self useSystemColors];

    /*
        Show a horizontal ruler above the text.

        A ruler is not a separate control. It belongs to the scroll view that
        encloses the text view, and the text view keeps its markers in step
        with the tab stops and indents of the paragraph at the selection.
        setRulerVisible: asks the text view to show the ruler, and the
        Format menu's Show Ruler item sends toggleRuler: to hide or show it
        again.

        In Interface Builder the text view's "Uses Ruler" setting decides
        whether the text view may show a ruler at all, but nib2cib does not
        yet carry the ruler settings into the cib, so the ruler is shown here
        in code.
    */
    [textView setRulerVisible:YES];

    /*
        Make this controller the text view's delegate, so that it can add a
        Help item to the text view's context menu. See
        textView:menu:forEvent:atIndex: below.
    */
    [textView setDelegate:self];

    /*
        Make this controller the layout manager's delegate, so that it can
        hide the marks of Format > Mark Selection. See toggleMarksShown:
        below.
    */
    [[textView layoutManager] setDelegate:self];

    /*
        Let the allowsEditing property decide whether the text can be edited.
        A binding observes the property and sends setEditable: to the text
        view each time it changes.
    */
    [textView bind:CPEditableBinding toObject:self withKeyPath:@"allowsEditing" options:nil];

    /*
        Make this controller the toolbar's delegate, so that it can add the
        Editing switch. See toolbar:itemForItemIdentifier:... below.
    */
    [[[self window] toolbar] setDelegate:self];
}

/*!
    Gives the document colours that follow the appearance: black text on
    white in a light window, and white text on dark grey in a dark one.

    A system colour such as [CPColor textColor] has a name, not a fixed
    value. Its value is looked up when the text is drawn, so the document
    needs no code of its own for a change between light and dark.

    Interface Builder can set these colours too, but nib2cib stores a fixed
    value in place of the name, so they are set here in code.

    setTextColor: registers its change for Undo. A new document has nothing
    to undo, so registration is turned off while the colours are set.
*/
- (void)useSystemColors
{
    var undoManager = [[self window] undoManager];

    [undoManager disableUndoRegistration];

    [textView setTextColor:[CPColor textColor]];
    [textView setBackgroundColor:[CPColor textBackgroundColor]];
    [textView setInsertionPointColor:[CPColor textInsertionPointColor]];
    [textView setSelectedTextAttributes:@{CPBackgroundColorAttributeName: [CPColor selectedTextBackgroundColor]}];

    [undoManager enableUndoRegistration];
}

/*!
    Returns the items that this controller adds to the toolbar by default.

    The toolbar has two sources of items. Colors, Fonts and Print come from
    DocumentWindow.xib. The Editing switch comes from this delegate, because
    nib2cib cannot convert a switch yet. The toolbar shows the delegate's
    items first.

    A space sets the switch apart from Colors and Fonts, because it is a
    setting of the document, not a tool. Cocoa also has a separator item,
    but macOS has ignored it since version 10.7. A space replaces it.
*/
- (CPArray)toolbarDefaultItemIdentifiers:(CPToolbar)aToolbar
{
    return [DocumentWindowEditingItemIdentifier, CPToolbarSpaceItemIdentifier];
}

/*!
    Returns the items that this controller adds to those the user may choose
    from when customizing the toolbar.
*/
- (CPArray)toolbarAllowedItemIdentifiers:(CPToolbar)aToolbar
{
    return [DocumentWindowEditingItemIdentifier];
}

/*!
    Returns the toolbar item with the Editing switch. The switch is on while
    the document can be edited, and off while it is read-only.

    The switch needs no action. Its value is bound to the allowsEditing
    property, and a binding works in both directions: a press on the switch
    sets the property, and a change of the property from Format > Prevent
    Editing moves the switch.

    The toolbar can ask for the item more than once, for example for the
    customization palette. Every call makes a new item with a switch of its
    own. All of them show the same property.
*/
- (CPToolbarItem)toolbar:(CPToolbar)aToolbar itemForItemIdentifier:(CPString)anItemIdentifier willBeInsertedIntoToolbar:(BOOL)willBeInserted
{
    if (anItemIdentifier !== DocumentWindowEditingItemIdentifier)
        return nil;

    var item = [[CPToolbarItem alloc] initWithItemIdentifier:anItemIdentifier],
        editingSwitch = [[ToolbarSwitch alloc] initWithFrame:CGRectMakeZero()];

    [editingSwitch sizeToFit];
    [editingSwitch bind:CPValueBinding toObject:self withKeyPath:@"allowsEditing" options:nil];

    var size = [editingSwitch frameSize];

    [item setLabel:@"Editing"];
    [item setPaletteLabel:@"Editing"];
    [item setToolTip:@"On allows changes to this document. Off makes it read-only."];
    [item setView:editingSwitch];
    [item setMinSize:size];
    [item setMaxSize:size];

    return item;
}

/*!
    Inserts the placeholder text from LoremIpsum at the text view's selection,
    replacing any selected text.

    Edit > Insert > Lorem Ipsum in MainMenu.xib sends this action to First
    Responder. The menu does not know about any document. AppKit passes the
    action along the responder chain of the key window, then of the main
    window: the text view, its superviews, the window, and then this
    controller, which is the window's next responder. So the text goes into
    the active document's window, and AppKit disables the menu item when no
    document window is active.

    insertText: changes the text the same way typing does. It registers the
    change with the document's undo manager, so Edit > Undo removes the
    inserted text.
*/
- (@action)insertLoremIpsum:(id)aSender
{
    [textView insertText:[LoremIpsum text]];
}

/*!
    Inserts a sample list from ListExample at the text view's selection,
    replacing any selected text.

    Bulleted List, Numbered List and Nested List in Edit > Insert all send
    this action. The tag of the menu item selects the list, as the tags in
    Format > List select a style.

    The list takes the font and the colour that typing at the selection would
    use. Until the document has typing attributes of its own, these are the
    text view's font and colour.

    A list item is a whole paragraph. If the selection does not start at the
    start of a paragraph, a newline goes in first, so that the first item
    does not join the text before it. The text and the newline go in with one
    insertText:, so one Edit > Undo removes both.
*/
- (@action)insertListExample:(id)aSender
{
    var typingAttributes = [textView typingAttributes],
        font = [typingAttributes objectForKey:CPFontAttributeName] || [textView font],
        color = [typingAttributes objectForKey:CPForegroundColorAttributeName] || [textView textColor],
        list = [ListExample attributedStringForStyle:[aSender tag] font:font color:color],
        start = [textView selectedRange].location;

    if (start > 0 && [[textView string] characterAtIndex:start - 1] !== "\n")
    {
        var attributes = [CPDictionary dictionaryWithObjectsAndKeys:font, CPFontAttributeName, color, CPForegroundColorAttributeName],
            text = [[CPMutableAttributedString alloc] initWithString:@"\n" attributes:attributes];

        [text appendAttributedString:list];
        list = text;
    }

    [textView insertText:list];
}

/*!
    Inserts lines of text with underlines and strikethrough, from
    UnderlineExample, at the text view's selection, replacing any selected
    text. Edit > Insert > Underlines and Strikethrough sends this action.

    Format > Font > Underline knows only the single line. An application can
    use every style, because the style is an attribute of the text. Underline
    Style and Strikethrough Style in the same menu set it for selected text,
    see changeUnderlineStyle: below.

    As in insertListExample:, the text takes the font and the colour that
    typing at the selection would use.
*/
- (@action)insertUnderlineExample:(id)aSender
{
    var typingAttributes = [textView typingAttributes],
        font = [typingAttributes objectForKey:CPFontAttributeName] || [textView font],
        color = [typingAttributes objectForKey:CPForegroundColorAttributeName] || [textView textColor];

    [textView insertText:[UnderlineExample attributedStringWithFont:font color:color]];
}

/*!
    Inserts lines of text with different kerning and ligatures, from
    KerningExample, at the text view's selection, replacing any selected
    text. Edit > Insert > Kerning and Ligatures sends this action.

    As in insertListExample:, the text takes the font and the colour that
    typing at the selection would use. Only the samples have a font of their
    own.
*/
- (@action)insertKerningExample:(id)aSender
{
    var typingAttributes = [textView typingAttributes],
        font = [typingAttributes objectForKey:CPFontAttributeName] || [textView font],
        color = [typingAttributes objectForKey:CPForegroundColorAttributeName] || [textView textColor];

    [textView insertText:[KerningExample attributedStringWithFont:font color:color]];
}

/*!
    Inserts the sample document from TableExample at the text view's
    selection, replacing any selected text. The sample contains a table.

    Edit > Insert > Table sends this action to First Responder, and the
    responder chain delivers it to the controller of the active document's
    window, as it does insertLoremIpsum:.

    The sample is an attributed string, so insertText: keeps its fonts and
    its table, but only in a rich text view. A plain text view would keep
    only the characters, so the table needs rich text. Edit > Undo removes
    the inserted text, with the table.
*/
- (@action)insertTableExample:(id)aSender
{
    [textView insertText:[TableExample attributedString]];
}

/*!
    Adds a line with the date and the time at the end of the document. Edit >
    Insert > Log Entry sends this action.

    This is how an application adds to a log or a transcript. The other
    commands in Edit > Insert send insertText: to the text view, which does
    what typing does: it replaces the selection and registers the change for
    Undo. This one changes the text storage, the object that holds the text.
    The text storage reports the change to its layout manager, and the text
    view shows it. The selection stays where it is, so the user can go on
    typing, and Edit > Undo does not remove the entry.

    An entry is a paragraph of its own. If the text does not end with a
    newline, the entry begins with one.
*/
- (@action)appendLogEntry:(id)aSender
{
    var textStorage = [textView textStorage],
        typingAttributes = [textView typingAttributes],
        font = [typingAttributes objectForKey:CPFontAttributeName] || [textView font],
        color = [typingAttributes objectForKey:CPForegroundColorAttributeName] || [textView textColor],
        attributes = [CPDictionary dictionaryWithObjectsAndKeys:font, CPFontAttributeName, color, CPForegroundColorAttributeName],
        entry = [[CPDate date] description] + " Log entry\n",
        length = [textStorage length];

    if (length > 0 && [[textStorage string] characterAtIndex:length - 1] !== "\n")
        entry = "\n" + entry;

    [textStorage appendAttributedString:[[CPAttributedString alloc] initWithString:entry attributes:attributes]];
}

/*!
    Sets what happens to the lines of the selected paragraphs that are too
    long for the window. The items of Format > Line Break send this action.
    The tag of the item is the line break mode, for example 2 for
    CPLineBreakByClipping.

    This is how an application sets an attribute of a paragraph for which the
    text view has no command. A paragraph style belongs to a whole paragraph,
    so the change covers every paragraph that the selection touches. The style
    in the text is never changed itself, because other paragraphs can share
    it. Each paragraph takes a changed copy.

    shouldChangeTextInRange:replacementString: asks whether the text may be
    changed, and didChangeText reports the change. The typing attributes take
    the mode as well, for the text that is typed next. The change is not
    registered for Undo.
*/
- (@action)changeLineBreakMode:(id)aSender
{
    var range = [self rangeOfSelectedParagraphs];

    if (![textView shouldChangeTextInRange:range replacementString:nil])
        return;

    var textStorage = [textView textStorage],
        typingAttributes = [[textView typingAttributes] copy],
        typingStyle = [typingAttributes objectForKey:CPParagraphStyleAttributeName],
        mode = [aSender tag],
        styleRange = CPMakeRange(0, 0);

    [textStorage beginEditing];

    for (var location = range.location; location < CPMaxRange(range); location = CPMaxRange(styleRange))
    {
        var style = [textStorage attribute:CPParagraphStyleAttributeName atIndex:location effectiveRange:styleRange];

        styleRange = CPIntersectionRange(styleRange, range);
        [textStorage addAttribute:CPParagraphStyleAttributeName value:[self paragraphStyle:style withLineBreakMode:mode] range:styleRange];
    }

    [textStorage endEditing];
    [textView didChangeText];

    [typingAttributes setObject:[self paragraphStyle:typingStyle withLineBreakMode:mode] forKey:CPParagraphStyleAttributeName];
    [textView setTypingAttributes:typingAttributes];
}

/*!
    Returns a copy of aStyle, or of the default paragraph style if aStyle is
    nil, with another line break mode.
*/
- (CPParagraphStyle)paragraphStyle:(CPParagraphStyle)aStyle withLineBreakMode:(CPLineBreakMode)aMode
{
    var style = [(aStyle || [CPParagraphStyle defaultParagraphStyle]) mutableCopy];

    [style setLineBreakMode:aMode];

    return style;
}

/*!
    Returns the range of the paragraphs that the selection touches, with the
    newline at the end of the last one.
*/
- (CPRange)rangeOfSelectedParagraphs
{
    var string = [textView string],
        selectedRange = [textView selectedRange],
        start = string.substring(0, selectedRange.location).lastIndexOf("\n") + 1,
        end = string.indexOf("\n", MAX(selectedRange.location, CPMaxRange(selectedRange) - 1));

    return CPMakeRange(start, (end === -1 ? string.length : end + 1) - start);
}

/*!
    Draws a line through the selected text, or removes the line if the first
    selected character has one. Format > Font > Strikethrough sends this
    action.

    The text view itself carries out Underline, the command above this one in
    the menu. This is how an application adds such a command for another
    attribute of the characters, see setCharacterAttribute:value: below.
*/
- (@action)toggleStrikethrough:(id)aSender
{
    var hasLine = !![self characterAttribute:CPStrikethroughStyleAttributeName];

    [self setCharacterAttribute:CPStrikethroughStyleAttributeName value:hasLine ? nil : CPUnderlineStyleSingle];
}

/*!
    Gives the selected text a shadow, or removes the shadow if the first
    selected character has one. Format > Font > Shadow sends this action.

    The shadow has a system colour, so it can be seen in the light and in the
    dark appearance.
*/
- (@action)toggleShadow:(id)aSender
{
    var hasShadow = !![self characterAttribute:CPShadowAttributeName],
        shadow = [CPShadow shadowWithOffset:CGSizeMake(2.0, 2.0) blurRadius:2.0 color:[CPColor secondaryLabelColor]];

    [self setCharacterAttribute:CPShadowAttributeName value:hasShadow ? nil : shadow];
}

/*!
    Changes the line below the selected text. The items of Format > Font >
    Underline Style send this action. The tag of the item is the line, the
    pattern or CPUnderlineStyleByWord, for example 512 for
    CPUnderlineStylePatternDash.
*/
- (@action)changeUnderlineStyle:(id)aSender
{
    var style = [self characterAttribute:CPUnderlineStyleAttributeName] || CPUnderlineStyleNone;

    [self setCharacterAttribute:CPUnderlineStyleAttributeName value:[self lineStyle:style withPart:[aSender tag]]];
}

/*!
    Changes the line through the selected text, as changeUnderlineStyle: does
    for the line below it. The items of Format > Font > Strikethrough Style
    send this action, with the same tags.
*/
- (@action)changeStrikethroughStyle:(id)aSender
{
    var style = [self characterAttribute:CPStrikethroughStyleAttributeName] || CPUnderlineStyleNone;

    [self setCharacterAttribute:CPStrikethroughStyleAttributeName value:[self lineStyle:style withPart:[aSender tag]]];
}

/*!
    Returns aStyle with another line or pattern, or with
    CPUnderlineStyleByWord added or removed.

    A style is one number that combines the three parts, so a new line keeps
    the pattern, and the other way round. A pattern without a line draws
    nothing, so a style without a line gets a single one.
*/
- (CPUnderlineStyle)lineStyle:(CPUnderlineStyle)aStyle withPart:(int)aPart
{
    var style;

    if (aPart === CPUnderlineStyleByWord)
        style = aStyle ^ CPUnderlineStyleByWord;
    else if (aPart & DocumentWindowLineMask)
        style = (aStyle & ~DocumentWindowLineMask) | aPart;
    else
        style = (aStyle & ~DocumentWindowPatternMask) | aPart;

    return (style & DocumentWindowLineMask) ? style : (style | CPUnderlineStyleSingle);
}

/*!
    Returns whether aStyle has the line, the pattern or
    CPUnderlineStyleByWord that aPart stands for. A style without a line has
    none of them.
*/
- (BOOL)lineStyle:(CPUnderlineStyle)aStyle hasPart:(int)aPart
{
    if (!(aStyle & DocumentWindowLineMask))
        return NO;

    if (aPart === CPUnderlineStyleByWord)
        return !!(aStyle & CPUnderlineStyleByWord);

    if (aPart & DocumentWindowLineMask)
        return (aStyle & DocumentWindowLineMask) === aPart;

    return (aStyle & DocumentWindowPatternMask) === aPart;
}

/*!
    Returns an attribute of the first selected character, or of the text that
    is typed next if nothing is selected. The commands above and their check
    marks both go by this value. It is nil if the text does not have the
    attribute.
*/
- (id)characterAttribute:(CPString)aName
{
    var range = [textView selectedRange];

    if (range.length)
        return [[textView textStorage] attribute:aName atIndex:range.location effectiveRange:nil];

    return [[textView typingAttributes] objectForKey:aName];
}

/*!
    Gives the selected characters an attribute, or removes it if aValue is
    nil.

    shouldChangeTextInRange:replacementString: asks whether the text may be
    changed, and didChangeText reports the change. The typing attributes take
    the value as well: they belong to the text that is typed next, at the
    insertion point or in place of the selected text. The change is not
    registered for Undo.
*/
- (void)setCharacterAttribute:(CPString)aName value:(id)aValue
{
    var range = [textView selectedRange];

    if (![textView shouldChangeTextInRange:range replacementString:nil])
        return;

    var textStorage = [textView textStorage],
        typingAttributes = [[textView typingAttributes] copy];

    if (aValue)
        [typingAttributes setObject:aValue forKey:aName];
    else
        [typingAttributes removeObjectForKey:aName];

    if (range.length)
    {
        if (aValue)
            [textStorage addAttribute:aName value:aValue range:range];
        else
            [textStorage removeAttribute:aName range:range];

        [textView didChangeText];
    }

    [textView setTypingAttributes:typingAttributes];
}

/*!
    Shows the help popover.

    Help > TextEdit by Cappuccino Help in MainMenu.xib sends showHelp: to
    First Responder, with the key equivalent Command-?. The Help item of the
    text view's context menu sends the same action. The responder chain
    delivers it to the controller of the active document's window, as it
    does insertLoremIpsum:.

    In Cocoa, NSApplication also implements showHelp:, and opens the
    application's help book. CPApplication does not yet implement it. So
    when no document window is open, no responder handles the action, and
    AppKit disables the menu item.

    The popover points at the place the help is about. From the context
    menu, that is the point that was clicked, which the menu item carries in
    its represented object. From the Help menu or the keyboard, it is the
    selection. See helpAnchorRect.

    The popover sets no appearance of its own. It takes the default, so it
    follows the appearance of the text view: under a theme with a dark set,
    it is dark when the text view is dark. A transient popover closes when
    the user clicks outside it or presses Escape.
*/
- (@action)showHelp:(id)aSender
{
    if (!_helpPopover)
    {
        _helpPopover = [[CPPopover alloc] init];

        [_helpPopover setContentViewController:[[HelpViewController alloc] init]];
        [_helpPopover setBehavior:CPPopoverBehaviorTransient];
    }

    var clickedPoint = [aSender isKindOfClass:[CPMenuItem class]] ? [aSender representedObject] : nil,
        anchorRect = clickedPoint ? CGRectMake(clickedPoint.x, clickedPoint.y, 1.0, 1.0) : [self helpAnchorRect];

    [_helpPopover showRelativeToRect:anchorRect ofView:textView preferredEdge:CPMaxYEdge];
}

/*!
    Returns the rectangle, in the text view's coordinates, at which the help
    popover points when it is shown from the Help menu or the keyboard.

    This is the rectangle of the first character of the selection, or of the
    character after the insertion point. At the end of the text there is no
    such character, so the last one is used instead. In an empty document,
    the layout manager gives a small rectangle at the start of the text. It
    gives the rectangle in the coordinates of the text container, so it is
    moved by the container's origin in the text view. When the selection is
    scrolled out of view, the popover points at the top centre of the
    visible part of the text.
*/
- (CGRect)helpAnchorRect
{
    var visibleRect = [textView visibleRect],
        layoutManager = [textView layoutManager],
        lastIndex = Math.max(0, [layoutManager numberOfGlyphs] - 1),
        index = Math.min([textView selectedRange].location, lastIndex),
        rect = [layoutManager boundingRectForGlyphRange:CPMakeRange(index, 1) inTextContainer:[textView textContainer]],
        origin = [textView textContainerOrigin];

    rect = CGRectOffset(rect, origin.x, origin.y);

    if (CGRectIsEmpty(rect) || !CGRectIntersectsRect(rect, visibleRect))
        rect = CGRectMake(CGRectGetMidX(visibleRect), CGRectGetMinY(visibleRect), 1.0, 1.0);

    return rect;
}

/*!
    Adds a Help item to the text view's context menu.

    This is a CPTextViewDelegate method. The text view calls it each time it
    shows its context menu, with the menu it is about to show, and shows the
    menu that this method returns. The text view makes a new menu each time,
    so the item is added to a fresh menu and does not accumulate.

    The item sends showHelp: to First Responder, like the Help menu item.
    Its represented object is the point that was clicked, in the text view's
    coordinates, so that showHelp: can point the popover at it.
*/
- (CPMenu)textView:(CPTextView)aTextView menu:(CPMenu)aMenu forEvent:(CPEvent)anEvent atIndex:(unsigned)anIndex
{
    var helpItem = [[CPMenuItem alloc] initWithTitle:@"Help" action:@selector(showHelp:) keyEquivalent:@""];

    [helpItem setRepresentedObject:[aTextView convertPoint:[anEvent locationInWindow] fromView:nil]];

    [aMenu addItem:[CPMenuItem separatorItem]];
    [aMenu addItem:helpItem];

    return aMenu;
}

/*!
    Returns the scroll view that encloses the text view.

    The zoom commands do not change the text view itself. They change the
    magnification of its scroll view, as TextEdit does: the scroll view
    scales its clip view, which draws the text view, with everything inside
    it, larger or smaller. The text wraps to the window at every
    magnification, because the text view takes the width of the clip view.
*/
- (CPScrollView)documentScrollView
{
    return [textView enclosingScrollView];
}

/*!
    Sets the magnification to the zoom level in the sender's tag, a
    percentage. Each item of View > Zoom Level sends this action, with its
    level as its tag, for example 75 for 75%.
*/
- (@action)zoomToLevel:(id)aSender
{
    [[self documentScrollView] setMagnification:[aSender tag] / 100.0];
}

/*!
    Returns the text to actual size, a magnification of 1.0.
*/
- (@action)zoomToActualSize:(id)aSender
{
    [[self documentScrollView] setMagnification:1.0];
}

/*!
    Moves to the next zoom level above the current magnification.
*/
- (@action)zoomIn:(id)aSender
{
    var level = [self zoomLevelFrom:[[self documentScrollView] magnification] direction:1];

    if (level)
        [[self documentScrollView] setMagnification:level];
}

/*!
    Moves to the next zoom level below the current magnification.
*/
- (@action)zoomOut:(id)aSender
{
    var level = [self zoomLevelFrom:[[self documentScrollView] magnification] direction:-1];

    if (level)
        [[self documentScrollView] setMagnification:level];
}

/*!
    Returns the zoom levels, as magnifications in ascending order.

    The menu items of View > Zoom Level are the only definition of the
    levels: each item that sends zoomToLevel: carries its level as a
    percentage in its tag. Zoom In and Zoom Out step through the same items,
    so adding, removing or changing an item in MainMenu.xib changes all
    three commands together.
*/
- (CPArray)zoomLevels
{
    var levels = [];

    [self collectZoomLevelsFromMenu:[CPApp mainMenu] into:levels];

    return levels.sort(compareZoomLevels);
}

/*!
    Adds to someLevels the level of every item in aMenu, and in its
    submenus, that sends zoomToLevel:.
*/
- (void)collectZoomLevelsFromMenu:(CPMenu)aMenu into:(CPArray)someLevels
{
    var items = [aMenu itemArray],
        count = [items count];

    for (var i = 0; i < count; i++)
    {
        var item = items[i];

        if ([item action] === @selector(zoomToLevel:))
            someLevels.push([item tag] / 100.0);

        if ([item hasSubmenu])
            [self collectZoomLevelsFromMenu:[item submenu] into:someLevels];
    }
}

/*!
    Returns the next zoom level above aMagnification, with a direction of 1,
    or below it, with a direction of -1. Returns nil when there is none. The
    comparison allows for rounding in the magnification.
*/
- (float)zoomLevelFrom:(float)aMagnification direction:(int)aDirection
{
    var levels = [self zoomLevels],
        count = levels.length;

    for (var i = 0; i < count; i++)
    {
        var level = levels[aDirection > 0 ? i : count - 1 - i];

        if (aDirection > 0 ? level > aMagnification + 0.001 : level < aMagnification - 0.001)
            return level;
    }

    return nil;
}

/*!
    Keeps the window at or above its minimum size while the user resizes it.

    This is a CPWindowDelegate method. The window calls it with the size it
    is about to take, and uses the size that this method returns. Returning
    a larger size than the one proposed stops the window from shrinking past
    the minimum, while it still follows the pointer in every other direction.

    A fixed minimum could also be set on the window in Interface Builder.
    The delegate method is used here because it can compute the minimum, for
    example from the content of the window.
*/
- (CGSize)windowWillResize:(CPWindow)aWindow toSize:(CGSize)aSize
{
    return CGSizeMake(Math.max(aSize.width, DocumentWindowMinimumWidth),
                      Math.max(aSize.height, DocumentWindowMinimumHeight));
}

/*!
    Turns undo on or off for this document's text view.

    This is test scaffolding, not a Cocoa convention: Cocoa apps set
    allowsUndo once, in Interface Builder or in code. The Edit > Allow Undo
    menu item exists so that both settings can be tried while the app runs.
    It will move to a Settings window.

    As with insertLoremIpsum:, the menu item sends its action to First
    Responder, and the responder chain delivers it to the controller of the
    active document's window. Neither the text view nor the window responds
    to toggleAllowsUndo:, so the action passes them by.
*/
- (@action)toggleAllowsUndo:(id)aSender
{
    var allowsUndo = ![textView allowsUndo];

    [textView setAllowsUndo:allowsUndo];

    /*
        A text view that does not allow undo registers no changes, and does
        not respond to undo: or redo:, so those actions go on to the window
        and its undo manager. Remove the changes the text view registered
        before undo was turned off, so that Edit > Undo cannot still undo
        them through the window.
    */
    if (!allowsUndo)
        [[[self window] undoManager] removeAllActionsWithTarget:textView];
}

/*!
    Makes this document read-only, or lets the user edit it again.

    Format > Prevent Editing sends this action to First Responder. As in
    TextEdit, the item reads Allow Editing while the document is read-only.
    See validateMenuItem: below.

    The method only changes the property. The bindings set up in windowDidLoad
    and in the toolbar item pass the change on to the text view and to the
    Editing switch.
*/
- (@action)toggleAllowsEditing:(id)aSender
{
    [self setAllowsEditing:![self allowsEditing]];
}

/*!
    Highlights the tags in this document, or stops highlighting them. A tag
    is a word that begins with a number sign, such as #reference. Format >
    Highlight Tags sends this action.

    This is how an application marks parts of a text while the user types, as
    a source code editor does. The controller becomes the delegate of the text
    storage, the object that holds the text. The text storage tells its
    delegate of every change, whether it comes from typing, Paste, Undo or
    code. See textStorage:didProcessEditing:range:changeInLength: below.

    The delegate is told only of later changes, so this method goes through
    the text that is already there.
*/
- (@action)toggleHighlightsTags:(id)aSender
{
    var textStorage = [textView textStorage];

    _highlightsTags = !_highlightsTags;
    [textStorage setDelegate:_highlightsTags ? self : nil];
    [self updateTagsInRange:CPMakeRange(0, [textStorage length])];
}

/*!
    Updates the highlighting after a change of the text.

    The text storage sends this message to its delegate after each change,
    before the text is laid out. The delegate may change attributes here, but
    not characters. To change characters, an application implements
    textStorage:willProcessEditing:range:changeInLength: instead.

    A change can begin a tag, end one or split one in two, so the paragraphs
    around the change are searched again, not only the changed characters. A
    change of attributes alone leaves every tag as it is.
*/
- (void)textStorage:(CPTextStorage)aTextStorage didProcessEditing:(CPTextStorageEditActions)editedMask range:(CPRange)editedRange changeInLength:(CPInteger)lengthChange
{
    if (!(editedMask & CPTextStorageEditedCharacters))
        return;

    var string = [aTextStorage string],
        start = string.substring(0, editedRange.location).lastIndexOf("\n") + 1,
        end = string.indexOf("\n", CPMaxRange(editedRange));

    if (end === -1)
        end = string.length;

    [self updateTagsInRange:CPMakeRange(start, end - start)];
}

/*!
    Removes the highlighting from aRange and, while tags are highlighted,
    gives each tag in the range a background colour. No other command of this
    application sets a background colour.

    The changes are made between beginEditing and endEditing, so that the text
    is laid out once, not once for each tag. The colour is translucent, so
    that the text can be read in the light and in the dark appearance.
*/
- (void)updateTagsInRange:(CPRange)aRange
{
    if (!aRange.length)
        return;

    var textStorage = [textView textStorage],
        color = [[CPColor systemYellowColor] colorWithAlphaComponent:0.4],
        tagExpression = /#[^\s#.,;:!?()]+/g,
        text = [[textStorage string] substringWithRange:aRange],
        match;

    [textStorage beginEditing];
    [textStorage removeAttribute:CPBackgroundColorAttributeName range:aRange];

    while (_highlightsTags && (match = tagExpression.exec(text)) !== null)
        [textStorage addAttribute:CPBackgroundColorAttributeName value:color range:CPMakeRange(aRange.location + match.index, match[0].length)];

    [textStorage endEditing];
}

/*!
    Marks the selected text in red with a dotted line, or removes the marks
    if the first selected character has one. Format > Mark Selection sends
    this action.

    This is how an application shows something about a text that does not
    belong to it, such as a misspelled word or the result of a search. The
    colour and the line are temporary attributes. The layout manager holds
    them and uses them only to draw the text. The text storage does not have
    them, so the document stays as it is: there is nothing to undo, and a
    copy of the text has no mark. Highlight Tags above works in another way.
    Its colour is an attribute of the text and is copied with it.

    A mark stays with its characters when the text around them changes. What
    is typed between them is not marked.

    Round Highlights and Wavy Underlines give the text view another layout
    manager. The marks are lost with the one that held them.
*/
- (@action)toggleMarkOfSelection:(id)aSender
{
    var layoutManager = [textView layoutManager],
        range = [textView selectedRange];

    if ([self selectionIsMarked])
    {
        [layoutManager removeTemporaryAttribute:CPForegroundColorAttributeName forCharacterRange:range];
        [layoutManager removeTemporaryAttribute:CPUnderlineStyleAttributeName forCharacterRange:range];
    }
    else
        [layoutManager addTemporaryAttributes:@{
            CPForegroundColorAttributeName: [CPColor systemRedColor],
            CPUnderlineStyleAttributeName: CPUnderlineStyleThick | CPUnderlineStylePatternDot
        } forCharacterRange:range];
}

/*!
    Returns whether text is selected and its first character is marked.
*/
- (BOOL)selectionIsMarked
{
    var range = [textView selectedRange];

    return range.length > 0 &&
           !![[textView layoutManager] temporaryAttribute:CPForegroundColorAttributeName atCharacterIndex:range.location effectiveRange:nil];
}

/*!
    Hides the marks of Format > Mark Selection, or shows them again. The menu
    item View > Hide Marks sends this action, and its title changes to Show
    Marks.

    The marks stay in the layout manager while they are hidden. When it draws
    text, it asks its delegate which temporary attributes to use, see below.
    It does not know when the answer changes, so the text has to be drawn
    again here.
*/
- (@action)toggleMarksShown:(id)aSender
{
    var layoutManager = [textView layoutManager];

    _hidesMarks = !_hidesMarks;
    [layoutManager invalidateDisplayForGlyphRange:CPMakeRange(0, [layoutManager numberOfGlyphs])];
}

/*!
    Returns the temporary attributes that the layout manager draws a part of
    the text with. This controller is the layout manager's delegate, and
    returns nil while the marks are hidden, which means none.

    effectiveRange is the range of the characters that have these attributes.
    A delegate that returns other attributes for a part of them changes it.
*/
- (CPDictionary)layoutManager:(CPLayoutManager)aLayoutManager shouldUseTemporaryAttributes:(CPDictionary)someAttributes forDrawingToScreen:(BOOL)isDrawingToScreen atCharacterIndex:(unsigned)anIndex effectiveRange:(CPRangePointer)effectiveRange
{
    return _hidesMarks ? nil : someAttributes;
}

/*!
    Shows a preview of the text that is visible in the window, in a panel of
    its own. View > Show Preview sends this action.

    PreviewView draws the text. It draws when the command is chosen, not while
    the user types or scrolls, so choose the command again to see a change.

    The preview shows the same lines as the window, but always at actual size.
    So if the text is zoomed in, the panel is smaller than the window. The
    panel floats above the document, and becomes the key window only if
    something in it needs the keyboard. So the document stays active.
*/
- (@action)showPreview:(id)aSender
{
    var visibleSize = [textView visibleRect].size,
        contentRect = CGRectMake(0.0, 0.0, visibleSize.width, visibleSize.height);

    if (!_previewPanel)
    {
        _previewPanel = [[CPPanel alloc] initWithContentRect:contentRect styleMask:CPTitledWindowMask | CPClosableWindowMask];

        [_previewPanel setTitle:@"Preview"];
        [_previewPanel setFloatingPanel:YES];
        [_previewPanel setBecomesKeyOnlyIfNeeded:YES];
        [_previewPanel setContentView:[[PreviewView alloc] initWithTextView:textView]];
        [_previewPanel center];
    }

    [_previewPanel setFrameSize:[_previewPanel frameRectForContentRect:contentRect].size];
    [[_previewPanel contentView] setNeedsDisplay:YES];
    [_previewPanel orderFront:self];
}

/*!
    Closes the preview together with the document. This controller is the
    delegate of the document's window, which sends this message.
*/
- (void)windowWillClose:(CPWindow)aWindow
{
    [_previewPanel close];
}

/*!
    Draws highlighted and selected text with round corners, or with square
    ones again. Format > Round Highlights sends this action.

    A layout manager of the application does the drawing, see
    RoundedHighlightLayoutManager.
*/
- (@action)toggleRoundsHighlights:(id)aSender
{
    [self toggleLayoutManagerOfClass:[RoundedHighlightLayoutManager class]];
}

/*!
    Draws single underlines as waves, or as straight lines again. Format >
    Wavy Underlines sends this action.

    See WavyUnderlineLayoutManager. A text view has one layout manager, so
    this command turns Round Highlights off, and the other way round.
*/
- (@action)toggleWavyUnderlines:(id)aSender
{
    [self toggleLayoutManagerOfClass:[WavyUnderlineLayoutManager class]];
}

/*!
    Gives the text view a layout manager of aClass, or the standard one if it
    has one of aClass already.

    The text container exchanges the layout manager, and the text view goes
    on with the same text and selection. The delegate belongs to the layout
    manager, so the new one needs it too.
*/
- (void)toggleLayoutManagerOfClass:(Class)aClass
{
    var layoutManagerClass = [self hasLayoutManagerOfClass:aClass] ? [CPLayoutManager class] : aClass,
        layoutManager = [[layoutManagerClass alloc] init];

    [layoutManager setDelegate:self];
    [[textView textContainer] replaceLayoutManager:layoutManager];
}

/*!
    Returns whether a layout manager of aClass draws the text of this
    document.
*/
- (BOOL)hasLayoutManagerOfClass:(Class)aClass
{
    return [[textView layoutManager] isKindOfClass:aClass];
}

/*!
    Validates the menu items whose actions this controller handles.

    AppKit calls this method before it shows a menu, for each item whose
    action reaches this controller through the responder chain. For Allow
    Undo, it sets the item's check mark from the active document's text
    view, so the mark follows the document whose window is in front. The check
    marks of Highlight Tags, Round Highlights and Wavy Underlines and the
    titles of Prevent Editing and Hide Marks follow that document in the same
    way. Mark Selection is enabled while text is selected and marks are shown,
    also in a read-only document, and is checked if that text is marked. In
    Format > Line Break, the mode of the paragraph at the selection is checked.
    In Format > Font, Strikethrough, Shadow and the line styles are checked if
    the first selected character has them, or the text that is typed next. The
    Line Break and Font commands, and those that insert sample content, are
    disabled while the document is read-only. The text view itself validates
    Edit > Insert > Image…. For the zoom commands, this method checks the
    current zoom level and disables commands that would not change the
    magnification. Every other item is enabled.
*/
- (BOOL)validateMenuItem:(CPMenuItem)aMenuItem
{
    var action = [aMenuItem action],
        magnification = [[self documentScrollView] magnification];

    if (action === @selector(toggleAllowsUndo:))
        [aMenuItem setState:[textView allowsUndo] ? CPOnState : CPOffState];

    if (action === @selector(toggleAllowsEditing:))
        [aMenuItem setTitle:[self allowsEditing] ? @"Prevent Editing" : @"Allow Editing"];

    if (action === @selector(toggleHighlightsTags:))
        [aMenuItem setState:_highlightsTags ? CPOnState : CPOffState];

    if (action === @selector(toggleMarkOfSelection:))
    {
        [aMenuItem setState:[self selectionIsMarked] ? CPOnState : CPOffState];

        return !_hidesMarks && [textView selectedRange].length > 0;
    }

    if (action === @selector(toggleMarksShown:))
        [aMenuItem setTitle:_hidesMarks ? @"Show Marks" : @"Hide Marks"];

    if (action === @selector(toggleRoundsHighlights:))
        [aMenuItem setState:[self hasLayoutManagerOfClass:[RoundedHighlightLayoutManager class]] ? CPOnState : CPOffState];

    if (action === @selector(toggleWavyUnderlines:))
        [aMenuItem setState:[self hasLayoutManagerOfClass:[WavyUnderlineLayoutManager class]] ? CPOnState : CPOffState];

    if (action === @selector(changeLineBreakMode:))
    {
        var style = [[textView typingAttributes] objectForKey:CPParagraphStyleAttributeName] || [CPParagraphStyle defaultParagraphStyle];

        [aMenuItem setState:[style lineBreakMode] === [aMenuItem tag] ? CPOnState : CPOffState];

        return [textView isEditable];
    }

    if (action === @selector(toggleStrikethrough:))
    {
        [aMenuItem setState:[self characterAttribute:CPStrikethroughStyleAttributeName] ? CPOnState : CPOffState];

        return [textView isEditable];
    }

    if (action === @selector(toggleShadow:))
    {
        [aMenuItem setState:[self characterAttribute:CPShadowAttributeName] ? CPOnState : CPOffState];

        return [textView isEditable];
    }

    if (action === @selector(changeUnderlineStyle:))
    {
        [aMenuItem setState:[self lineStyle:[self characterAttribute:CPUnderlineStyleAttributeName] hasPart:[aMenuItem tag]] ? CPOnState : CPOffState];

        return [textView isEditable];
    }

    if (action === @selector(changeStrikethroughStyle:))
    {
        [aMenuItem setState:[self lineStyle:[self characterAttribute:CPStrikethroughStyleAttributeName] hasPart:[aMenuItem tag]] ? CPOnState : CPOffState];

        return [textView isEditable];
    }

    if (action === @selector(insertLoremIpsum:) || action === @selector(insertListExample:) ||
        action === @selector(insertUnderlineExample:) || action === @selector(insertKerningExample:) ||
        action === @selector(insertTableExample:) || action === @selector(appendLogEntry:))
        return [textView isEditable];

    /*
        The zoom level that matches the current magnification is checked.
        Zoom In and Zoom Out are disabled at the highest and lowest levels,
        and Actual Size at actual size.
    */
    if (action === @selector(zoomToLevel:))
        [aMenuItem setState:ABS(magnification - [aMenuItem tag] / 100.0) < 0.001 ? CPOnState : CPOffState];

    if (action === @selector(zoomIn:))
        return !![self zoomLevelFrom:magnification direction:1];

    if (action === @selector(zoomOut:))
        return !![self zoomLevelFrom:magnification direction:-1];

    if (action === @selector(zoomToActualSize:))
        return ABS(magnification - 1.0) >= 0.001;

    return YES;
}

@end
