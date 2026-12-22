/*
 * OutlineTabViewController.j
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
@import "KitchenSinkSampleTree.j"

/*
    Shows a small file system, as a file manager does: an outline view of all its items, and
    below it a table with the contents of the selected folder. Folders are opened in the outline
    only. Both views edit in place, and in the same way:

    - A double-click edits a cell, also an empty one, so an item without a rating can get one. A
      click on the text of a cell in the selected row edits it as well, and so does Tab.
    - Return stores a name, Escape discards it, and Tab goes on to the next cell that can be
      edited: from the name to the comments, past the kind, and on to the rating.
    - The delegate refuses a name that is empty, contains a slash or is used in the folder
      already, and the line below the table says why. It lets no text of a locked item be
      edited.
    - The cells of the rating have a number formatter. It refuses any character that is not a
      digit as it is typed, and a number that is not from 1 to 5 at the end. The delegate hears
      of both. A rating can be cleared.

    The outline has a data source and stores a name through it. The columns of the table are
    bound to an array controller, which stores their values in the items without any code here.
*/

var OutlineFolderKind = @"Folder",
    OutlineHint = @"Double-click a name, comment or rating to edit it, or click its text in a selected row.",
    OutlineRatingProblem = @"A rating is a whole number from 1 to 5.",
    OutlineKindsForExtensions = {
        "txt": @"Plain text",
        "pdf": @"PDF document",
        "jpg": @"JPEG image",
        "ttf": @"TrueType font",
        "framework": @"Framework"
    },
    OutlineComments = {
        "Library": @"Used by the system",
        "Users": @"Home folders",
        "Report.pdf": @"Final version"
    },
    OutlineRatings = {
        "Mail": 4,
        "TextEdit": 3,
        "Holiday.jpg": 5
    },
    OutlineLockedNames = [@"Library", @"Report.pdf"];

@implementation OutlineTabViewController : KitchenSinkTabViewController
{
    CPArray             _outlineData;
    CPArrayController   _contentsController;
    CPOutlineView       _outlineView;
    CPTableView         _contentsTableView;
    CPTextField         _contentsField;
    CPTextField         _messageField;
    CPDictionary        _shownItem;
    CPDictionary        _shownFolder;
}

- (id)init
{
    self = [super init];

    if (self)
    {
        _outlineData = KitchenSinkSampleTree();
        [self _describeItems:_outlineData inFolderNamed:nil];

        _contentsController = [[CPArrayController alloc] init];
        [_contentsController setAvoidsEmptySelection:NO];
    }

    return self;
}

/*
    Adds what the table shows about each item: its kind, a comment, a rating if it has one, and
    whether it is locked.
*/
- (void)_describeItems:(CPArray)someItems inFolderNamed:(CPString)aFolderName
{
    for (var i = 0; i < someItems.length; i++)
    {
        var item = someItems[i],
            name = [item objectForKey:@"name"],
            kind = OutlineKindsForExtensions[[name pathExtension]] || (aFolderName === @"Applications" ? @"Application" : OutlineFolderKind);

        [item setObject:kind forKey:@"kind"];
        [item setObject:OutlineComments[name] || @"" forKey:@"comments"];
        [item setObject:[OutlineLockedNames containsObject:name] forKey:@"locked"];

        if (OutlineRatings[name])
            [item setObject:OutlineRatings[name] forKey:@"rating"];

        [self _describeItems:[item objectForKey:@"children"] inFolderNamed:name];
    }
}

- (CPString)tabIdentifier
{
    return @"Outline";
}

- (CPString)tabLabel
{
    return @"Outline";
}

- (void)loadView
{
    var containerView = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 560.0, 460.0)],
        margin = 15.0,
        width = CGRectGetWidth([containerView bounds]) - 2.0 * margin,
        scrollView = [[CPScrollView alloc] initWithFrame:CGRectMake(margin, margin, width, 190.0)];

    [scrollView setAutoresizingMask:CPViewWidthSizable | CPViewHeightSizable | CPViewMaxYMargin];
    [scrollView setAutohidesScrollers:YES];
    [scrollView setBorderType:CPBezelBorder];

    _outlineView = [[CPOutlineView alloc] initWithFrame:[scrollView bounds]];
    [_outlineView setSelectionHighlightStyle:CPTableViewSelectionHighlightStyleRegular];
    [_outlineView setUsesAlternatingRowBackgroundColors:YES];
    [_outlineView setCornerView:nil];

    var col = [[CPTableColumn alloc] initWithIdentifier:@"name"];
    [[col headerView] setStringValue:@"File Structure"];
    [col setWidth:width - 20.0];
    [col setEditable:YES];
    [_outlineView addTableColumn:col];
    [_outlineView setOutlineTableColumn:col];

    [_outlineView setDataSource:self];
    [_outlineView setDelegate:self];

    [scrollView setDocumentView:_outlineView];
    [containerView addSubview:scrollView];
    [containerView addSubview:[self _contentsViewWithFrame:CGRectMake(0.0, 205.0, 560.0, 255.0) margin:margin]];

    [self setView:containerView];

    // The new selection fills the table; see outlineViewSelectionDidChange:.
    [_outlineView expandItem:[_outlineData objectAtIndex:0]];
    [_outlineView selectRowIndexes:[CPIndexSet indexSetWithIndex:0] byExtendingSelection:NO];
}

/*
    Returns the lower part of the tab: the name of the folder, the table with its contents, and
    a line for messages.
*/
- (CPView)_contentsViewWithFrame:(CGRect)aFrame margin:(float)aMargin
{
    var view = [[CPView alloc] initWithFrame:aFrame],
        width = CGRectGetWidth(aFrame) - 2.0 * aMargin,
        scrollView = [[CPScrollView alloc] initWithFrame:CGRectMake(aMargin, 32.0, width, 183.0)];

    [view setAutoresizingMask:CPViewWidthSizable | CPViewHeightSizable | CPViewMinYMargin];

    _contentsField = [CPTextField labelWithTitle:@""];
    [_contentsField setFrame:CGRectMake(aMargin, 8.0, width, 20.0)];
    [_contentsField setFont:[CPFont boldSystemFontOfSize:12.0]];
    [_contentsField setLineBreakMode:CPLineBreakByTruncatingTail];
    [_contentsField setAutoresizingMask:CPViewWidthSizable];
    [view addSubview:_contentsField];

    [scrollView setAutoresizingMask:CPViewWidthSizable | CPViewHeightSizable];
    [scrollView setAutohidesScrollers:YES];
    [scrollView setBorderType:CPBezelBorder];

    _contentsTableView = [[CPTableView alloc] initWithFrame:[scrollView bounds]];
    [_contentsTableView setUsesAlternatingRowBackgroundColors:YES];

    var ratingFormatter = [[CPNumberFormatter alloc] init];
    [ratingFormatter setNumberStyle:CPNumberFormatterDecimalStyle];
    [ratingFormatter setMaximumFractionDigits:0];
    [ratingFormatter setMinimum:1];
    [ratingFormatter setMaximum:5];
    [ratingFormatter setGroupingSeparator:@""];
    [ratingFormatter setPartialStringValidationEnabled:YES];

    var ratingField = [CPTextField new];
    [ratingField setFormatter:ratingFormatter];

    var lockedCheckBox = [CPCheckBox checkBoxWithTitle:@""];
    [lockedCheckBox setImagePosition:CPImageOnly];

    // The widths fit the table in the smallest window. In a narrower table only the last column
    // would give way, and its checkboxes would be cut off.
    [self _addContentsColumnWithKey:@"name" title:@"Name" width:125.0 isEditable:YES dataView:nil];
    [self _addContentsColumnWithKey:@"kind" title:@"Kind" width:95.0 isEditable:NO dataView:nil];
    [self _addContentsColumnWithKey:@"comments" title:@"Comments" width:135.0 isEditable:YES dataView:nil];
    [self _addContentsColumnWithKey:@"rating" title:@"Rating" width:50.0 isEditable:YES dataView:ratingField];
    [self _addContentsColumnWithKey:@"locked" title:@"Locked" width:50.0 isEditable:YES dataView:lockedCheckBox];

    [_contentsTableView setDelegate:self];

    [scrollView setDocumentView:_contentsTableView];
    [view addSubview:scrollView];

    _messageField = [CPTextField labelWithTitle:@""];
    [_messageField setFrame:CGRectMake(aMargin, 223.0, width, 18.0)];
    [_messageField setFont:[CPFont systemFontOfSize:11.0]];
    [_messageField setLineBreakMode:CPLineBreakByTruncatingTail];
    [_messageField setAutoresizingMask:CPViewWidthSizable | CPViewMinYMargin];
    [view addSubview:_messageField];

    return view;
}

/*
    Adds a column that shows aKey of each item. The column is bound first and added to the table
    then. The binding gives the table its rows, its selection and its sort order as well.
*/
- (void)_addContentsColumnWithKey:(CPString)aKey title:(CPString)aTitle width:(float)aWidth isEditable:(BOOL)isEditable dataView:(CPView)aDataView
{
    var column = [[CPTableColumn alloc] initWithIdentifier:aKey];

    [[column headerView] setStringValue:aTitle];
    [column setWidth:aWidth];
    [column setEditable:isEditable];

    // An item can be without a rating, and nothing compares with a missing number.
    if (aKey !== @"rating")
        [column setSortDescriptorPrototype:[CPSortDescriptor sortDescriptorWithKey:aKey ascending:YES]];

    if (aDataView)
        [column setDataView:aDataView];

    [column bind:CPValueBinding toObject:_contentsController withKeyPath:@"arrangedObjects." + aKey options:nil];
    [_contentsTableView addTableColumn:column];
}

// --------------------------------------------------------------------------------
// The contents of a folder
// --------------------------------------------------------------------------------

/*
    Shows the contents of a folder that is selected in the outline. For any other item it shows
    the folder that holds the item, with the item selected.
*/
- (void)_showContentsOfItem:(CPDictionary)anItem
{
    _shownItem = anItem;
    _shownFolder = [anItem objectForKey:@"kind"] === OutlineFolderKind ? anItem : [_outlineView parentForItem:anItem];

    [_contentsController setContent:[_shownFolder objectForKey:@"children"]];

    var index = [[_contentsController arrangedObjects] indexOfObjectIdenticalTo:anItem];

    [_contentsController setSelectionIndexes:index === CPNotFound ? [CPIndexSet indexSet] : [CPIndexSet indexSetWithIndex:index]];
    [self _updateContentsTitle];
}

- (void)_updateContentsTitle
{
    [_contentsField setStringValue:[CPString stringWithFormat:@"Contents of “%@”", [_shownFolder objectForKey:@"name"]]];
}

/*
    Returns the folder that holds anItem, which is aFolder or a folder inside it, or nil.
*/
- (CPDictionary)_folderOfItem:(CPDictionary)anItem inFolder:(CPDictionary)aFolder
{
    var children = [aFolder objectForKey:@"children"];

    if ([children containsObjectIdenticalTo:anItem])
        return aFolder;

    for (var i = 0; i < children.length; i++)
    {
        var folder = [self _folderOfItem:anItem inFolder:children[i]];

        if (folder)
            return folder;
    }

    return nil;
}

// --------------------------------------------------------------------------------
// Renaming
// --------------------------------------------------------------------------------

/*
    Returns the item that is being edited in the outline or in the table.
*/
- (CPDictionary)_itemEditedInTableView:(CPTableView)aTableView
{
    if (aTableView === _outlineView)
        return [_outlineView itemAtRow:[_outlineView editedRow]];

    return [[_contentsController arrangedObjects] objectAtIndex:[aTableView editedRow]];
}

/*
    Returns what is wrong with aName as a new name for anItem, or nil.
*/
- (CPString)_problemWithName:(CPString)aName ofItem:(CPDictionary)anItem
{
    if ([[aName stringByTrimmingWhitespace] length] === 0)
        return @"A name cannot be empty.";

    if (aName.indexOf("/") !== CPNotFound)
        return @"A name cannot contain a slash.";

    var folder = [self _folderOfItem:anItem inFolder:_outlineData[0]],
        siblings = folder ? [folder objectForKey:@"children"] : [];

    for (var i = 0; i < siblings.length; i++)
        if (siblings[i] !== anItem && [siblings[i] objectForKey:@"name"] === aName)
            return [CPString stringWithFormat:@"The name “%@” is already used in this folder.", aName];

    return nil;
}

/*
    Shows why a name or a rating was refused, or, if aProblem is nil, how to edit a cell.
*/
- (void)_showProblem:(CPString)aProblem
{
    [_messageField setStringValue:aProblem || OutlineHint];
    [_messageField setTextColor:aProblem ? [CPColor systemRedColor] : [CPColor secondaryLabelColor]];
}

/*
    An edit ends only with a name that the item can have.
*/
- (BOOL)control:(CPControl)aControl textShouldEndEditing:(CPText)aFieldEditor
{
    var column = [[aControl tableColumns] objectAtIndex:[aControl editedColumn]],
        problem = nil;

    if ([column identifier] === @"name")
        problem = [self _problemWithName:[aFieldEditor string] ofItem:[self _itemEditedInTableView:aControl]];

    [self _showProblem:problem];

    return !problem;
}

/*
    The formatter of a rating refused a character. The text stays as it was.
*/
- (void)control:(CPControl)aControl didFailToValidatePartialString:(CPString)aString errorDescription:(CPString)anError
{
    [self _showProblem:OutlineRatingProblem];
}

/*
    The formatter of a rating refused the number. The answer NO keeps the cell editing.
*/
- (BOOL)control:(CPControl)aControl didFailToFormatString:(CPString)aString errorDescription:(CPString)anError
{
    [self _showProblem:OutlineRatingProblem];

    return NO;
}

/*
    Escape discards the text, and what was wrong with it no longer matters.
*/
- (BOOL)control:(CPControl)aControl textView:(CPText)aFieldEditor doCommandBySelector:(SEL)aSelector
{
    if (aSelector === @selector(cancelOperation:))
        [self _showProblem:nil];

    return NO;
}

- (void)controlTextDidChange:(CPNotification)aNotification
{
    [self _showProblem:nil];
}

/*
    The table's columns are bound to the items, so they show a name that was changed in the
    outline by themselves. The outline reads its names from its data source.
*/
- (void)controlTextDidEndEditing:(CPNotification)aNotification
{
    if ([aNotification object] === _contentsTableView)
        [_outlineView reloadData];

    [self _updateContentsTitle];
}

- (BOOL)tableView:(CPTableView)aTableView shouldEditTableColumn:(CPTableColumn)aTableColumn row:(CPInteger)aRow
{
    return ![[[_contentsController arrangedObjects] objectAtIndex:aRow] objectForKey:@"locked"];
}

// --------------------------------------------------------------------------------
// CPOutlineViewDelegate
// --------------------------------------------------------------------------------

- (BOOL)outlineView:(CPOutlineView)outlineView shouldEditTableColumn:(CPTableColumn)tableColumn item:(id)item
{
    return ![item objectForKey:@"locked"];
}

/*
    Another folder would replace the rows of the table. While a name in the table is refused and
    still being edited, the selection stays.
*/
- (BOOL)selectionShouldChangeInOutlineView:(CPOutlineView)outlineView
{
    return ![_contentsTableView currentEditor];
}

/*
    The outline also sends this when the selected item only moves to another row, because an item
    above it was expanded or collapsed. The table then stays as it is, and so does an edit in it.
*/
- (void)outlineViewSelectionDidChange:(CPNotification)aNotification
{
    var item = [_outlineView itemAtRow:[_outlineView selectedRow]];

    if (item === _shownItem)
        return;

    [self _showProblem:nil];

    if (item)
        [self _showContentsOfItem:item];
}

// --------------------------------------------------------------------------------
// CPOutlineViewDataSource
// --------------------------------------------------------------------------------

- (int)outlineView:(CPOutlineView)outlineView numberOfChildrenOfItem:(id)item
{
    if (item === nil)
        return [_outlineData count];

    return [[item objectForKey:@"children"] count];
}

- (id)outlineView:(CPOutlineView)outlineView child:(int)index ofItem:(id)item
{
    if (item === nil)
        return [_outlineData objectAtIndex:index];

    return [[item objectForKey:@"children"] objectAtIndex:index];
}

- (BOOL)outlineView:(CPOutlineView)outlineView isItemExpandable:(id)item
{
    if (item === nil)
        return YES;

    return [[item objectForKey:@"children"] count] > 0;
}

- (id)outlineView:(CPOutlineView)outlineView objectValueForTableColumn:(CPTableColumn)tableColumn byItem:(id)item
{
    return [item objectForKey:@"name"];
}

- (void)outlineView:(CPOutlineView)outlineView setObjectValue:(id)aValue forTableColumn:(CPTableColumn)tableColumn byItem:(id)item
{
    [item setValue:aValue forKey:@"name"];
}

@end
