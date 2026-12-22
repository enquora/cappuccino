/*
 * TextFieldsTabViewController.j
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

@import <Foundation/Foundation.j>
@import <AppKit/AppKit.j>

@import "KitchenSinkTabViewController.j"
@import "KitchenSinkColumnsView.j"
@import "KitchenSinkFlowView.j"
@import "LoremIpsum.j"
@import "TableExample.j"

/*
    The Text Fields tab shows the text field family: editable text fields with and without a
    placeholder, a secure text field, a notes field of several lines whose text wraps, a search
    field, a token field and a combo box (CPSecureTextField, CPSearchField, CPTokenField and
    CPComboBox are text fields). These fields are editable, so the tab checks typing, selection,
    tokenizing and completion.

    The search field finds text in the rich text editor below. While the user types, the editor
    selects the first match and scrolls to it, and the note below the field shows it with the
    words around it. The selection is grey, because the field keeps the keyboard; it turns blue
    when Tab reaches the editor, where the match can be copied or replaced. Return goes on to the
    next match. Clearing the field puts the editor's selection and scroll position back to where
    they were before the search. The search button opens a menu: Match Case and Search While
    Typing change how the field searches, and the five newest searches can be chosen again. They
    are kept in the user defaults, so they are still there after a reload and in every window.

    The Time Zone combo box gets its items, the time zones that the browser knows, from a data
    source, which is this controller. It completes a typed text with the first zone that starts
    with it. The browser's own zone is selected in code before the list ever opens, so the list
    opens there. The controller is also the delegate and refuses a text that is not a time zone:
    the note below then says why, in red. Otherwise the note compares the time in the zone with
    the local time.

    The Paper Size combo box is not editable: a size is chosen from its list, with the pointer
    or with the arrow keys and Return. The list shows every size, so it has no scroller. The
    note below it describes the size. It is a label whose text wraps, and which can be selected
    and copied. The text of the combo box can be selected and copied too.

    HUD Mode, in the View menu, gives the lists of both combo boxes the look of a HUD window.

    Below the fields, a rich text editor fills the rest of the tab. It is a CPTextView in a
    scroll view that shows a horizontal ruler. Its sample text has one paragraph for each
    feature, so each feature is visible without setup: font styles, sizes and colours; centred
    and right alignment; first-line and hanging indents; and a table with left, centre, right
    and decimal tab stops. Click in a paragraph to show its indents and tab stops on the ruler.

    By default the text wraps to a page 720 points (10 inches) wide, as TextEdit's Wrap to Page
    does. The page keeps its width when the window is narrower, so the scroll view shows a
    horizontal scroller, and the right indent marker sits at the page's right edge.

    The controls above the editor set the text view's options. Each check box shows the current
    value of its option and changes it:
    -   Show Ruler: setRulerVisible:. The ruler belongs to the scroll view; the text view keeps
        it in step with the paragraph at the selection.
    -   Rich Text: setRichText:. The font, ruler and style commands need rich text.
    -   Editable: setEditable:. A text view that becomes editable also becomes selectable.
    -   Selectable: setSelectable:. A text view that stops being selectable also stops being
        editable.
    -   Wrap to Window: the text container tracks the width of the text view, which tracks the
        width of the scroll view, so the text wraps to the window and never scrolls sideways.
    The Units pop-up sets the ruler's measurement units. The ruler shows numbers only, as in
    AppKit, so the pop-up is where a viewer sees the unit. It starts at the default, which
    follows the browser language's region.

    The buttons insert sample content at the selection: Lorem Ipsum text, a table from
    Markdown, and images chosen with an open panel. Reset Text restores the sample text. The
    Fonts and Colors buttons open the shared panels, which change the selected text.
*/

/*
    The width of the page when the text does not wrap to the window, in points. 720 points is
    10 inches, so the ruler shows a whole number of inches.
*/
var TextFieldsPageWidth = 720.0;

/*
    The items of the Paper Size combo box, each with the note that describes it.
*/
var TextFieldsPaperNotes = {
        "A3": @"A3 is 297 × 420 mm (11.69 × 16.54 in), twice the size of A4. It is used for drawings, posters and large tables.",
        "A4": @"A4 is 210 × 297 mm (8.27 × 11.69 in). It is the usual size for letters and documents outside North America.",
        "A5": @"A5 is 148 × 210 mm (5.83 × 8.27 in), half the size of A4. It is used for notebooks, leaflets and small booklets.",
        "US Letter": @"US Letter is 8.5 × 11 in (216 × 279 mm). It is the usual size for letters and documents in North America.",
        "US Legal": @"US Legal is 8.5 × 14 in (216 × 356 mm), as wide as US Letter but longer. It is used for contracts in the United States."
    };

/*
    The texts of the note below the Time Zone combo box: how to use it, why a text was refused,
    and the time in the chosen zone.
*/
var TextFieldsTimeZoneHint = @"Type a time zone, or open the list: it starts at your own.",
    TextFieldsTimeZoneProblem = @"This is not a time zone. Choose one from the list, or clear the field.",
    TextFieldsTimeZoneFormat = @"When it is %@ here, it is %@ there (GMT%@).";

/*
    The texts of the note below the search field: what it searches, and the match that the editor
    shows, with some of the text before and after it.
*/
var TextFieldsSearchHint = @"Finds text in the editor below.",
    TextFieldsSearchProblem = @"Not found.",
    TextFieldsSearchFormat = @"%d of %d: “%@”",
    TextFieldsSearchTextBefore = 12,
    TextFieldsSearchTextAfter = 60;

/*
    The user default that keeps the recent searches, and how many it keeps.
*/
var TextFieldsRecentSearchesKey = @"KitchenSinkRecentSearches",
    TextFieldsMaximumRecentSearches = 5;

/*
    The width of the notes at the window's smallest width, where they have the most lines. The
    box is high enough for them.
*/
var TextFieldsNarrowestNoteWidth = 190.0;

@implementation TextFieldsTabViewController : KitchenSinkTabViewController
{
    CPSearchField   _searchField;
    CPTextField     _searchNote;
    CPMenuItem      _matchCaseItem;
    CPMenuItem      _searchWhileTypingItem;
    CPString        _foundString;           // The text of the last search that found a match
    CPRange         _foundRange;            // Where the editor's text has that match
    CPRange         _selectionBeforeSearch;
    CGPoint         _scrollPointBeforeSearch;
    CPArray         _timeZoneNames;
    CPComboBox      _timeZoneComboBox;
    CPTextField     _timeZoneNote;
    CPTextField     _paperNote;
    CPTextView      _textView;
    CPScrollView    _editorScrollView;
    CPCheckBox      _rulerCheckBox;
    CPCheckBox      _richTextCheckBox;
    CPCheckBox      _editableCheckBox;
    CPCheckBox      _selectableCheckBox;
    CPCheckBox      _wrapToWindowCheckBox;
    CPPopUpButton   _unitsPopUp;
}

- (CPString)tabIdentifier
{
    return @"TextFields";
}

- (CPString)tabLabel
{
    return @"Text Fields";
}

- (void)loadView
{
    var containerView = [[KitchenSinkColumnsView alloc] initWithFrame:CGRectMake(0.0, 0.0, 560.0, 460.0)],
        margin = 15.0,
        availableWidth = CGRectGetWidth([containerView bounds]),
        boxWidth = (availableWidth - (margin * 3.0)) / 2.0,
        innerX = 15.0,
        startY = 15.0,
        gapY = 32.0,
        controlWidth = boxWidth - (innerX * 2.0),
        fieldHeight = 25.0,
        boxTopY = 20.0;

    // --- Text fields ---
    var textBox = [[CPBox alloc] initWithFrame:CGRectMake(margin, boxTopY, boxWidth, 100.0)];
    [textBox setTitle:@"Text Fields"];

    var textContent = [textBox contentView],
        currentY = startY;

    var placeholderField = [[CPTextField alloc] initWithFrame:CGRectMake(innerX, currentY, controlWidth, fieldHeight)];
    [placeholderField setEditable:YES];
    [placeholderField setBezeled:YES];
    [placeholderField setPlaceholderString:@"Placeholder"];
    [placeholderField setToolTip:@"Type something here. It has a placeholder."];
    [placeholderField setAutoresizingMask:CPViewWidthSizable];
    [textContent addSubview:placeholderField];
    currentY += gapY;

    var textField = [[CPTextField alloc] initWithFrame:CGRectMake(innerX, currentY, controlWidth, fieldHeight)];
    [textField setEditable:YES];
    [textField setBezeled:YES];
    [textField setStringValue:@"Text Field"];
    [textField setToolTip:@"A standard editable text field."];
    [textField setAutoresizingMask:CPViewWidthSizable];
    [textContent addSubview:textField];
    currentY += gapY;

    var secureField = [[CPSecureTextField alloc] initWithFrame:CGRectMake(innerX, currentY, controlWidth, fieldHeight)];
    [secureField setEditable:YES];
    [secureField setBezeled:YES];
    [secureField setPlaceholderString:@"Password"];
    [secureField setToolTip:@"A secure text field: it shows a bullet for each character."];
    [secureField setAutoresizingMask:CPViewWidthSizable];
    [textContent addSubview:secureField];
    currentY += gapY;

    var notesHeight = 3.0 * fieldHeight,
        notesField = [[CPTextField alloc] initWithFrame:CGRectMake(innerX, currentY, controlWidth, notesHeight)];
    [notesField setEditable:YES];
    [notesField setBezeled:YES];
    [notesField setLineBreakMode:CPLineBreakByWordWrapping];
    [[notesField cell] setUsesSingleLineMode:NO];
    [[notesField cell] setWraps:YES];
    [notesField setPlaceholderString:@"Notes"];
    [notesField setToolTip:@"A text field of several lines: its text wraps at the right edge."];
    [notesField setAutoresizingMask:CPViewWidthSizable];
    [textContent addSubview:notesField];
    currentY += notesHeight + (gapY - fieldHeight);

    var textBoxHeight = currentY + 15.0;

    // --- Search, token and combo box fields ---
    var specialBox = [[CPBox alloc] initWithFrame:CGRectMake(margin + boxWidth + margin, boxTopY, boxWidth, 100.0)];
    [specialBox setTitle:@"Search, Token and Combo Box"];

    var specialContent = [specialBox contentView];
    currentY = startY;

    _searchField = [[CPSearchField alloc] initWithFrame:CGRectMake(innerX, currentY, controlWidth, fieldHeight)];
    [_searchField setPlaceholderString:@"Find in Text"];
    [_searchField setSearchMenuTemplate:[self _searchMenuTemplate]];
    [_searchField setMaximumRecents:TextFieldsMaximumRecentSearches];
    [_searchField setRecentsAutosaveName:TextFieldsRecentSearchesKey];
    [_searchField setDelegate:self];
    [_searchField setTarget:self];
    [_searchField setAction:@selector(findText:)];
    [_searchField setToolTip:@"Type a text to find it below. Press Return for the next match."];
    [_searchField setAutoresizingMask:CPViewWidthSizable];
    [specialContent addSubview:_searchField];
    currentY += gapY;

    _searchNote = [CPTextField labelWithTitle:TextFieldsSearchHint];
    [_searchNote setFont:[CPFont systemFontOfSize:11.0]];
    [_searchNote setTextColor:[CPColor secondaryLabelColor]];
    [_searchNote setLineBreakMode:CPLineBreakByTruncatingTail];
    [_searchNote sizeToFit];
    [_searchNote setFrame:CGRectMake(innerX, currentY, controlWidth, CGRectGetHeight([_searchNote frame]))];
    [_searchNote setAutoresizingMask:CPViewWidthSizable];
    [specialContent addSubview:_searchNote];
    currentY += CGRectGetHeight([_searchNote frame]) + (gapY - fieldHeight);

    var tokenField = [[CPTokenField alloc] initWithFrame:CGRectMake(innerX, currentY, controlWidth, fieldHeight)];
    [tokenField setObjectValue:["Token", "Field"]];
    [tokenField setEditable:YES];
    [tokenField setToolTip:@"CPTokenField tokenizes inputs separated by commas."];
    [tokenField setAutoresizingMask:CPViewWidthSizable];
    [specialContent addSubview:tokenField];
    currentY += gapY;

    var timeZoneLabel = [CPTextField labelWithTitle:@"Time Zone:"],
        timeZoneLabelSize = [timeZoneLabel frameSize],
        paperLabel = [CPTextField labelWithTitle:@"Paper Size:"],
        paperLabelSize = [paperLabel frameSize],
        comboX = innerX + MAX(timeZoneLabelSize.width, paperLabelSize.width) + 8.0,
        comboWidth = innerX + controlWidth - comboX;

    [timeZoneLabel setFrameOrigin:CGPointMake(innerX, currentY + FLOOR((fieldHeight - timeZoneLabelSize.height) / 2.0))];
    [specialContent addSubview:timeZoneLabel];

    _timeZoneNames = [CPTimeZone knownTimeZoneNames];

    _timeZoneComboBox = [[CPComboBox alloc] initWithFrame:CGRectMake(comboX, currentY, comboWidth, fieldHeight)];
    [_timeZoneComboBox setPlaceholderString:@"Region/City"];
    [_timeZoneComboBox setUsesDataSource:YES];
    [_timeZoneComboBox setDataSource:self];
    [_timeZoneComboBox setCompletes:YES];
    [_timeZoneComboBox setNumberOfVisibleItems:8];
    [_timeZoneComboBox selectItemAtIndex:[_timeZoneNames indexOfObject:[[CPTimeZone localTimeZone] name]]];
    [_timeZoneComboBox setDelegate:self];
    [_timeZoneComboBox setTarget:self];
    [_timeZoneComboBox setAction:@selector(timeZoneChanged:)];
    [_timeZoneComboBox setToolTip:@"Type the start of a time zone, such as Europe, or choose one from the list."];
    [_timeZoneComboBox setAutoresizingMask:CPViewWidthSizable];
    [specialContent addSubview:_timeZoneComboBox];
    currentY += gapY;

    var timeZoneTexts = [TextFieldsTimeZoneHint, TextFieldsTimeZoneProblem, [CPString stringWithFormat:TextFieldsTimeZoneFormat, @"00:00", @"00:00", @"+00:00"]];

    _timeZoneNote = [self _wrappingNote];
    [_timeZoneNote setFrame:CGRectMake(innerX, currentY, controlWidth, [self _heightOfNotes:timeZoneTexts forWidth:TextFieldsNarrowestNoteWidth])];
    [_timeZoneNote setAutoresizingMask:CPViewWidthSizable];
    [specialContent addSubview:_timeZoneNote];
    [self _showTimeZoneText:TextFieldsTimeZoneHint isProblem:NO];
    currentY += CGRectGetHeight([_timeZoneNote frame]) + (gapY - fieldHeight);

    [paperLabel setFrameOrigin:CGPointMake(innerX, currentY + FLOOR((fieldHeight - paperLabelSize.height) / 2.0))];
    [specialContent addSubview:paperLabel];

    var paperSizes = Object.keys(TextFieldsPaperNotes),
        paperComboBox = [[CPComboBox alloc] initWithFrame:CGRectMake(comboX, currentY, comboWidth, fieldHeight)];
    [paperComboBox setEditable:NO];
    [paperComboBox setSelectable:YES];
    [paperComboBox addItemsWithObjectValues:paperSizes];
    [paperComboBox setNumberOfVisibleItems:paperSizes.length];
    [paperComboBox setHasVerticalScroller:NO];
    [paperComboBox setStringValue:@"A4"];
    [paperComboBox setToolTip:@"Choose a paper size from the list."];
    [paperComboBox setTarget:self];
    [paperComboBox setAction:@selector(paperSizeChanged:)];
    [paperComboBox setAutoresizingMask:CPViewWidthSizable];
    [specialContent addSubview:paperComboBox];
    currentY += gapY;

    var paperTexts = paperSizes.map(function(aSize)
    {
        return TextFieldsPaperNotes[aSize];
    });

    _paperNote = [self _wrappingNote];
    [_paperNote setFrame:CGRectMake(innerX, currentY, controlWidth, [self _heightOfNotes:paperTexts forWidth:TextFieldsNarrowestNoteWidth])];
    [_paperNote setSelectable:YES];
    [_paperNote setToolTip:@"This text can be selected and copied."];
    [_paperNote setAutoresizingMask:CPViewWidthSizable];
    [specialContent addSubview:_paperNote];
    [self paperSizeChanged:paperComboBox];
    currentY += CGRectGetHeight([_paperNote frame]);

    var boxHeight = MAX(textBoxHeight, currentY + 15.0);
    [textBox setFrameSize:CGSizeMake(boxWidth, boxHeight)];
    [specialBox setFrameSize:CGSizeMake(boxWidth, boxHeight)];

    [containerView setLeftColumn:textBox rightColumn:specialBox margin:margin];

    // --- Rich text editor ---
    var editorY = boxTopY + boxHeight + margin,
        editorBox = [[CPBox alloc] initWithFrame:CGRectMake(margin, editorY, availableWidth - 2.0 * margin, CGRectGetHeight([containerView bounds]) - editorY - margin)];
    [editorBox setTitle:@"Rich Text with Ruler"];

    var editorContent = [[KitchenSinkFlowView alloc] initWithFrame:[[editorBox contentView] frame]];
    [editorBox setContentView:editorContent];

    _rulerCheckBox = [self _optionCheckBoxWithTitle:@"Show Ruler" action:@selector(rulerOptionChanged:)];
    _richTextCheckBox = [self _optionCheckBoxWithTitle:@"Rich Text" action:@selector(richTextOptionChanged:)];
    _editableCheckBox = [self _optionCheckBoxWithTitle:@"Editable" action:@selector(editableOptionChanged:)];
    _selectableCheckBox = [self _optionCheckBoxWithTitle:@"Selectable" action:@selector(selectableOptionChanged:)];
    _wrapToWindowCheckBox = [self _optionCheckBoxWithTitle:@"Wrap to Window" action:@selector(wrapToWindowOptionChanged:)];

    [editorContent addFlowView:_rulerCheckBox];
    [editorContent addFlowView:_richTextCheckBox];
    [editorContent addFlowView:_editableCheckBox];
    [editorContent addFlowView:_selectableCheckBox];
    [editorContent addFlowView:_wrapToWindowCheckBox];

    var unitsLabel = [CPTextField labelWithTitle:@"Ruler Units:"];
    [editorContent addFlowView:unitsLabel];

    _unitsPopUp = [[CPPopUpButton alloc] initWithFrame:CGRectMake(0.0, 0.0, 120.0, fieldHeight) pullsDown:NO];

    var units = [[@"Inches", CPRulerViewUnitInches], [@"Centimetres", CPRulerViewUnitCentimeters], [@"Points", CPRulerViewUnitPoints], [@"Picas", CPRulerViewUnitPicas]];

    for (var i = 0; i < units.length; i++)
    {
        [_unitsPopUp addItemWithTitle:units[i][0]];
        [[_unitsPopUp lastItem] setRepresentedObject:units[i][1]];
    }

    [_unitsPopUp setToolTip:@"Sets the measurement units of the ruler."];
    [_unitsPopUp setTarget:self];
    [_unitsPopUp setAction:@selector(unitsChanged:)];
    [editorContent addFlowView:_unitsPopUp];

    [editorContent addFlowBreak];

    [editorContent addFlowView:[self _editorButtonWithTitle:@"Insert Lorem Ipsum" toolTip:@"Inserts Lorem Ipsum paragraphs at the selection." target:self action:@selector(insertLoremIpsum:)]];
    [editorContent addFlowView:[self _editorButtonWithTitle:@"Insert Table" toolTip:@"Inserts a table, made from Markdown, at the selection. Needs rich text." target:self action:@selector(insertTableExample:)]];
    [editorContent addFlowView:[self _editorButtonWithTitle:@"Insert Image…" toolTip:@"Inserts images chosen in an open panel. Needs rich text." target:self action:@selector(insertImage:)]];
    [editorContent addFlowView:[self _editorButtonWithTitle:@"Reset Text" toolTip:@"Restores the sample text. Undo cannot bring back the text it replaces." target:self action:@selector(resetText:)]];
    [editorContent addFlowView:[self _editorButtonWithTitle:@"Fonts…" toolTip:@"Opens the font panel, which changes the font of the selected text." target:[CPFontManager sharedFontManager] action:@selector(orderFrontFontPanel:)]];
    [editorContent addFlowView:[self _editorButtonWithTitle:@"Colors…" toolTip:@"Opens the colour panel, which colours the selected text." target:CPApp action:@selector(orderFrontColorPanel:)]];

    _editorScrollView = [[CPScrollView alloc] initWithFrame:CGRectMake(0.0, 0.0, 400.0, 200.0)];
    [_editorScrollView setBorderType:CPBezelBorder];
    [_editorScrollView setAutohidesScrollers:YES];
    [_editorScrollView setHasVerticalScroller:YES];
    [_editorScrollView setHasHorizontalScroller:YES];
    [editorContent setFillView:_editorScrollView];

    _textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, [_editorScrollView contentSize].width, [_editorScrollView contentSize].height)];
    [_textView setRichText:YES];
    [_textView setEditable:YES];
    [_textView setAllowsUndo:YES];
    [_textView setUsesFontPanel:YES];
    [[_textView textStorage] replaceCharactersInRange:CPMakeRange(0, 0) withAttributedString:[self _sampleText]];

    [_editorScrollView setDocumentView:_textView];
    [self _setWrapsToWindow:NO];

    [_editorScrollView setPostsFrameChangedNotifications:YES];
    [[CPNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(editorScrollViewFrameDidChange:)
                                                 name:CPViewFrameDidChangeNotification
                                               object:_editorScrollView];

    // The text view needs its enclosing scroll view before it can show the ruler.
    [_textView setRulerVisible:YES];
    [_textView setSelectedRange:CPMakeRange(0, 0)];

    [containerView setBottomView:editorBox];
    [self setView:containerView];

    [self synchronizeDependentControlStates];
}

/*
    Returns a label in small text that wraps.
*/
- (CPTextField)_wrappingNote
{
    var note = [CPTextField labelWithTitle:@""];

    [note setFont:[CPFont systemFontOfSize:11.0]];
    [note setTextColor:[CPColor secondaryLabelColor]];
    [note setLineBreakMode:CPLineBreakByWordWrapping];

    return note;
}

/*
    Returns the height that the tallest of someTexts needs in aWidth. A label measures them, so
    that the height is the one a label wraps them to.
*/
- (float)_heightOfNotes:(CPArray)someTexts forWidth:(float)aWidth
{
    var note = [self _wrappingNote],
        height = 0.0;

    for (var i = 0; i < someTexts.length; i++)
    {
        [note setStringValue:someTexts[i]];
        [note setFrameSize:CGSizeMake(aWidth, 0.0)];
        [note sizeToFit];

        height = MAX(height, CGRectGetHeight([note frame]));
    }

    return height;
}

// MARK: The search field

/*
    Returns the template of the search menu. The first two items are the application's own. The
    search field makes the others work by their tags: it puts the recent searches in the place of
    one item, and shows the items around them only while there are any.
*/
- (CPMenu)_searchMenuTemplate
{
    var template = [[CPMenu alloc] initWithTitle:@"Search"];

    _matchCaseItem = [template addItemWithTitle:@"Match Case" action:@selector(toggleMatchCase:) keyEquivalent:@""];
    [_matchCaseItem setTarget:self];

    _searchWhileTypingItem = [template addItemWithTitle:@"Search While Typing" action:@selector(toggleSearchWhileTyping:) keyEquivalent:@""];
    [_searchWhileTypingItem setTarget:self];
    [_searchWhileTypingItem setState:CPOnState];

    [template addItem:[CPMenuItem separatorItem]];

    [[template addItemWithTitle:@"Recent Searches" action:nil keyEquivalent:@""] setTag:CPSearchFieldRecentsTitleMenuItemTag];

    var recentItem = [template addItemWithTitle:@"Recent search" action:nil keyEquivalent:@""];
    [recentItem setTag:CPSearchFieldRecentsMenuItemTag];
    [recentItem setIndentationLevel:1];

    var separator = [CPMenuItem separatorItem];
    [separator setTag:CPSearchFieldRecentsTitleMenuItemTag];
    [template addItem:separator];

    [[template addItemWithTitle:@"Clear Recent Searches" action:nil keyEquivalent:@""] setTag:CPSearchFieldClearRecentsMenuItemTag];
    [[template addItemWithTitle:@"No Recent Searches" action:nil keyEquivalent:@""] setTag:CPSearchFieldNoRecentsMenuItemTag];

    return template;
}

/*
    The menu that is open is a copy of the template, so these actions change the template's item,
    not their sender.
*/
- (void)toggleMatchCase:(id)sender
{
    [_matchCaseItem setState:[_matchCaseItem state] === CPOnState ? CPOffState : CPOnState];

    _foundString = nil;
    [self findText:_searchField];
}

- (void)toggleSearchWhileTyping:(id)sender
{
    var searchesWhileTyping = [_searchWhileTypingItem state] !== CPOnState;

    [_searchWhileTypingItem setState:searchesWhileTyping ? CPOnState : CPOffState];
    [_searchField setSendsWholeSearchString:!searchesWhileTyping];
}

/*
    Selects the first match of the search field's text in the editor or, if the text is the one
    found last, the next match. After the last match comes the first again.
*/
- (void)findText:(id)sender
{
    var string = [_searchField stringValue],
        locations = [self _locationsOfString:string];

    if (!locations.length)
    {
        [self _forgetMatch];
        [_searchNote setStringValue:string ? TextFieldsSearchProblem : TextFieldsSearchHint];
        return;
    }

    var index = 0;

    if (string === _foundString)
        while (index < locations.length && locations[index] <= _foundRange.location)
            index++;

    if (index === locations.length)
        index = 0;

    _foundString = string;
    _foundRange = CPMakeRange(locations[index], string.length);

    [_textView setSelectedRange:_foundRange];
    [_textView scrollRangeToVisible:_foundRange];
    [_searchNote setStringValue:[CPString stringWithFormat:TextFieldsSearchFormat, index + 1, locations.length, [self _textAroundRange:_foundRange]]];
}

/*
    Puts the editor's selection back to where it was before the search, unless the user has
    selected something else since the last match.
*/
- (void)_forgetMatch
{
    if (_foundRange && CPEqualRanges(_foundRange, [_textView selectedRange]))
        [_textView setSelectedRange:_selectionBeforeSearch];

    _foundString = nil;
    _foundRange = nil;
}

/*
    Returns where the editor's text has aString.
*/
- (CPArray)_locationsOfString:(CPString)aString
{
    var text = [_textView string],
        options = [_matchCaseItem state] === CPOnState ? 0 : CPCaseInsensitiveSearch,
        range = [text rangeOfString:aString options:options],
        locations = [];

    while (range.location !== CPNotFound)
    {
        locations.push(range.location);

        var end = CPMaxRange(range);

        range = [text rangeOfString:aString options:options range:CPMakeRange(end, text.length - end)];
    }

    return locations;
}

/*
    Returns the characters in aRange of the editor's text with some of the text before and after
    them, on one line.
*/
- (CPString)_textAroundRange:(CPRange)aRange
{
    var text = [_textView string],
        start = MAX(aRange.location - TextFieldsSearchTextBefore, 0),
        end = MIN(CPMaxRange(aRange) + TextFieldsSearchTextAfter, text.length),
        excerpt = text.substring(start, end).replace(/\s+/g, " ");

    return (start > 0 ? @"…" : @"") + excerpt + (end < text.length ? @"…" : @"");
}

- (void)searchFieldDidStartSearching:(CPSearchField)sender
{
    _selectionBeforeSearch = CPMakeRangeCopy([_textView selectedRange]);
    _scrollPointBeforeSearch = CGPointMakeCopy([[_editorScrollView contentView] bounds].origin);
}

- (void)searchFieldDidEndSearching:(CPSearchField)sender
{
    [self _forgetMatch];
    [_searchNote setStringValue:TextFieldsSearchHint];
    [[_editorScrollView contentView] scrollToPoint:_scrollPointBeforeSearch];
}

// MARK: The Time Zone combo box

- (int)numberOfItemsInComboBox:(CPComboBox)aComboBox
{
    return [_timeZoneNames count];
}

- (id)comboBox:(CPComboBox)aComboBox objectValueForItemAtIndex:(int)anIndex
{
    return [_timeZoneNames objectAtIndex:anIndex];
}

- (int)comboBox:(CPComboBox)aComboBox indexOfItemWithStringValue:(CPString)aString
{
    return [_timeZoneNames indexOfObject:aString];
}

/*
    Compares the time in the chosen zone with the local time, or, if no zone is chosen, shows
    how to choose one.
*/
- (void)timeZoneChanged:(id)sender
{
    var name = [sender stringValue];

    if (![_timeZoneNames containsObject:name])
    {
        [self _showTimeZoneText:TextFieldsTimeZoneHint isProblem:NO];
        return;
    }

    var now = [CPDate date],
        localOffset = [[CPTimeZone localTimeZone] secondsFromGMTForDate:now],
        offset = [[CPTimeZone timeZoneWithName:name] secondsFromGMTForDate:now],
        sign = offset < 0 ? @"-" : @"+",
        text = [CPString stringWithFormat:TextFieldsTimeZoneFormat,
                                          [self _clockTimeOfDate:now offset:localOffset],
                                          [self _clockTimeOfDate:now offset:offset],
                                          sign + [self _clockTimeOfSeconds:ABS(offset)]];

    [self _showTimeZoneText:text isProblem:NO];
}

/*
    Returns the hours and minutes of aDate where the clocks are anOffset seconds ahead of GMT.
*/
- (CPString)_clockTimeOfDate:(CPDate)aDate offset:(int)anOffset
{
    var secondsPerDay = 86400,
        seconds = (FLOOR([aDate timeIntervalSince1970]) + anOffset) % secondsPerDay;

    return [self _clockTimeOfSeconds:seconds];
}

- (CPString)_clockTimeOfSeconds:(int)seconds
{
    var hours = FLOOR(seconds / 3600),
        minutes = FLOOR(seconds / 60) % 60;

    return (hours < 10 ? @"0" : @"") + hours + @":" + (minutes < 10 ? @"0" : @"") + minutes;
}

- (void)_showTimeZoneText:(CPString)aText isProblem:(BOOL)isProblem
{
    [_timeZoneNote setStringValue:aText];
    [_timeZoneNote setTextColor:isProblem ? [CPColor systemRedColor] : [CPColor secondaryLabelColor]];
}

/*
    An edit of the time zone ends only with a zone from the list, or with no text. The controller
    is the delegate of the search field too, whose text can be anything.
*/
- (BOOL)control:(CPControl)aControl textShouldEndEditing:(CPText)aFieldEditor
{
    if (aControl !== _timeZoneComboBox)
        return YES;

    var string = [aFieldEditor string],
        isAccepted = !string || [_timeZoneNames containsObject:string];

    if (!isAccepted)
        [self _showTimeZoneText:TextFieldsTimeZoneProblem isProblem:YES];

    return isAccepted;
}

- (void)controlTextDidChange:(CPNotification)aNotification
{
    if ([aNotification object] === _timeZoneComboBox)
        [self _showTimeZoneText:TextFieldsTimeZoneHint isProblem:NO];
}

- (void)controlTextDidEndEditing:(CPNotification)aNotification
{
    if ([aNotification object] === _timeZoneComboBox)
        [self timeZoneChanged:_timeZoneComboBox];
}

// MARK: The Paper Size combo box

- (void)paperSizeChanged:(id)sender
{
    [_paperNote setStringValue:TextFieldsPaperNotes[[sender stringValue]]];
}

- (CPCheckBox)_optionCheckBoxWithTitle:(CPString)aTitle action:(SEL)anAction
{
    var checkBox = [CPCheckBox checkBoxWithTitle:aTitle];

    [checkBox setTarget:self];
    [checkBox setAction:anAction];

    return checkBox;
}

- (CPButton)_editorButtonWithTitle:(CPString)aTitle toolTip:(CPString)aToolTip target:(id)aTarget action:(SEL)anAction
{
    var button = [CPButton buttonWithTitle:aTitle];

    [button setToolTip:aToolTip];
    [button setTarget:aTarget];
    [button setAction:anAction];

    return button;
}

/*
    Switches between wrapping to the window and wrapping to a page of fixed width.

    To wrap to the window, the text container tracks the width of the text view, and the text
    view resizes with the scroll view.

    To wrap to the page, the text container has the page width and does not track the text
    view. The text view is as wide as the page with its insets, and a narrower window scrolls.
    CPTextView never makes itself narrower than its clip view, so a window wider than the page
    leaves space to the right of the page. An NSTextView can be narrower than its clip view.

    Autoresizing cannot keep the text view at the page width or the clip view's width,
    whichever is wider: it would make the text view narrower than the page in a narrow window,
    or keep a width that a wider window gave it. So the text view does not resize its width
    with the scroll view. Instead, each change to the scroll view's frame sets its width again.
    See editorScrollViewFrameDidChange:.
*/
- (void)_setWrapsToWindow:(BOOL)shouldWrap
{
    var textContainer = [_textView textContainer],
        contentSize = [_editorScrollView contentSize];

    if (shouldWrap)
    {
        [textContainer setWidthTracksTextView:YES];
        [_textView setAutoresizingMask:CPViewWidthSizable | CPViewHeightSizable];
        [_textView setFrameSize:CGSizeMake(contentSize.width, [_textView frameSize].height)];
    }
    else
    {
        [textContainer setWidthTracksTextView:NO];
        [textContainer setContainerSize:CGSizeMake(TextFieldsPageWidth + 2.0 * [textContainer lineFragmentPadding], [textContainer containerSize].height)];
        [_textView setAutoresizingMask:CPViewHeightSizable];
        [self _fitTextViewToPage];
    }

    [_textView updateRuler];
}

/*
    Sets the text view to the width of the page with its insets. CPTextView widens it to the
    clip view's width if that is wider.
*/
- (void)_fitTextViewToPage
{
    var containerWidth = [[_textView textContainer] containerSize].width;

    [_textView setFrameSize:CGSizeMake(containerWidth + 2.0 * [_textView textContainerInset].width, [_textView frameSize].height)];
}

- (void)editorScrollViewFrameDidChange:(CPNotification)aNotification
{
    if (![[_textView textContainer] widthTracksTextView])
        [self _fitTextViewToPage];
}

/*
    The sample text gives each feature a paragraph of its own, and names the feature in it.
*/
- (CPAttributedString)_sampleText
{
    var bodyFont = [CPFont systemFontOfSize:13.0],
        boldFont = [CPFont boldSystemFontOfSize:13.0],
        italicFont = [[CPFontManager sharedFontManager] convertFont:bodyFont toHaveTrait:CPItalicFontMask],
        text = [[CPMutableAttributedString alloc] initWithString:@""];

    var plainStyle = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    var centredStyle = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];
    [centredStyle setAlignment:CPCenterTextAlignment];

    var rightStyle = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];
    [rightStyle setAlignment:CPRightTextAlignment];

    var firstLineStyle = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];
    [firstLineStyle setFirstLineHeadIndent:36.0];

    var hangingStyle = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];
    [hangingStyle setFirstLineHeadIndent:0.0];
    [hangingStyle setHeadIndent:36.0];

    var tableStyle = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];
    [tableStyle setTabStops:[
        [[CPTextTab alloc] initWithType:CPLeftTabStopType location:20.0],
        [[CPTextTab alloc] initWithType:CPCenterTabStopType location:170.0],
        [[CPTextTab alloc] initWithType:CPRightTabStopType location:290.0],
        [[CPTextTab alloc] initWithType:CPDecimalTabStopType location:380.0]
    ]];

    var append = function(aString, aFont, aStyle, otherAttributes)
    {
        var attributes = [CPMutableDictionary dictionaryWithObjectsAndKeys:aFont, CPFontAttributeName, aStyle, CPParagraphStyleAttributeName];

        if (otherAttributes)
            [attributes addEntriesFromDictionary:otherAttributes];

        [text appendAttributedString:[[CPAttributedString alloc] initWithString:aString attributes:attributes]];
    };

    append(@"A Centred Heading\n", [CPFont boldSystemFontOfSize:16.0], centredStyle);

    append(@"This paragraph shows ", bodyFont, plainStyle);
    append(@"bold", boldFont, plainStyle);
    append(@", ", bodyFont, plainStyle);
    append(@"italic", italicFont, plainStyle);
    append(@", ", bodyFont, plainStyle);
    append(@"underlined", bodyFont, plainStyle, @{ CPUnderlineStyleAttributeName: CPUnderlineStyleSingle });
    append(@", ", bodyFont, plainStyle);
    append(@"larger", [CPFont systemFontOfSize:18.0], plainStyle);
    append(@" and ", bodyFont, plainStyle);
    append(@"coloured", bodyFont, plainStyle, @{ CPForegroundColorAttributeName: [CPColor colorWithRed:0.80 green:0.20 blue:0.25 alpha:1.0] });
    append(@" text.\n", bodyFont, plainStyle);

    append(@"This paragraph has a first-line indent. Its first line starts 36 points in, and the lines after it wrap back to the left margin. On the ruler, the first-line indent marker stands apart from the left indent marker.\n", bodyFont, firstLineStyle);

    append(@"This paragraph has a hanging indent. Its first line starts at the left margin, and the lines after it wrap to 36 points in. On the ruler, the left indent marker stands to the right of the first-line indent marker.\n", bodyFont, hangingStyle);

    append(@"This line is aligned to the right.\n", bodyFont, rightStyle);

    append(@"\tLeft\tCentre\tRight\tDecimal\n", boldFont, tableStyle);
    append(@"\tApples\tred\t12\t3.5\n", bodyFont, tableStyle);
    append(@"\tBananas\tyellow\t120\t12.25\n", bodyFont, tableStyle);
    append(@"\tCherries\tdark red\t1,440\t0.125\n", bodyFont, tableStyle);

    append(@"Click in a paragraph to show its indents and tab stops on the ruler. Drag a marker to change them. Control-click a tab stop to change its type.", bodyFont, plainStyle);

    return text;
}

// --------------------------------------------------------------------------------
// Editor options
// --------------------------------------------------------------------------------

- (void)rulerOptionChanged:(id)sender
{
    [_textView setRulerVisible:[sender state] === CPOnState];
    [self synchronizeDependentControlStates];
}

- (void)richTextOptionChanged:(id)sender
{
    [_textView setRichText:[sender state] === CPOnState];
    [self synchronizeDependentControlStates];
}

- (void)editableOptionChanged:(id)sender
{
    [_textView setEditable:[sender state] === CPOnState];
    [self synchronizeDependentControlStates];
}

- (void)selectableOptionChanged:(id)sender
{
    [_textView setSelectable:[sender state] === CPOnState];
    [self synchronizeDependentControlStates];
}

- (void)wrapToWindowOptionChanged:(id)sender
{
    [self _setWrapsToWindow:[sender state] === CPOnState];
    [self synchronizeDependentControlStates];
}

- (void)unitsChanged:(id)sender
{
    [[_editorScrollView horizontalRulerView] setMeasurementUnits:[[sender selectedItem] representedObject]];
}

// --------------------------------------------------------------------------------
// Editor content
// --------------------------------------------------------------------------------

/*
    The insert actions act at the text view's selection, as Edit menu items would, so they
    first make the text view the first responder. The text view inserts only while it is
    editable, and inserts a table or an image only in rich text.
*/
- (void)insertLoremIpsum:(id)sender
{
    [[_textView window] makeFirstResponder:_textView];
    [_textView insertText:[LoremIpsum text]];
}

- (void)insertTableExample:(id)sender
{
    [[_textView window] makeFirstResponder:_textView];
    [_textView insertText:[TableExample attributedString]];
}

- (void)insertImage:(id)sender
{
    [[_textView window] makeFirstResponder:_textView];
    [_textView insertImage:sender];
}

/*
    Reset Text replaces the text storage directly, so it works in a text view that is not
    editable. It is not an edit the user can undo, so it also removes the text view's undo
    actions, which refer to text that no longer exists.
*/
- (void)resetText:(id)sender
{
    var textStorage = [_textView textStorage];

    [textStorage replaceCharactersInRange:CPMakeRange(0, [textStorage length]) withAttributedString:[self _sampleText]];
    [[_textView undoManager] removeAllActionsWithTarget:_textView];
    [_textView setSelectedRange:CPMakeRange(0, 0)];
    [_textView scrollRangeToVisible:CPMakeRange(0, 0)];
}

/*
    Each control shows the text view's current value, because one option can change another:
    an editable text view is selectable, and a text view that is not selectable is not editable.
    While the window's controls are disabled, the text view is not editable, so Editable shows
    off until they are enabled again.
*/
- (void)synchronizeDependentControlStates
{
    if (!_textView)
        return;

    [_rulerCheckBox setState:[_textView isRulerVisible] ? CPOnState : CPOffState];
    [_richTextCheckBox setState:[_textView isRichText] ? CPOnState : CPOffState];
    [_editableCheckBox setState:[_textView isEditable] ? CPOnState : CPOffState];
    [_selectableCheckBox setState:[_textView isSelectable] ? CPOnState : CPOffState];
    [_wrapToWindowCheckBox setState:[[_textView textContainer] widthTracksTextView] ? CPOnState : CPOffState];

    var ruler = [_editorScrollView horizontalRulerView];

    if (ruler)
        [_unitsPopUp selectItemAtIndex:[_unitsPopUp indexOfItemWithRepresentedObject:[ruler measurementUnits]]];
}

@end
