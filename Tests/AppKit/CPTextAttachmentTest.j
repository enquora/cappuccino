@import <Foundation/CPItemProvider.j>
@import <AppKit/CPApplication.j>
@import <AppKit/CPOpenPanel.j>
@import <AppKit/CPTextAttachment.j>
@import <AppKit/CPTextView.j>

/*
    An open panel without a file dialog. The test ends it with a response and the chosen files.
*/
@implementation _CPTextAttachmentTestOpenPanel : CPOpenPanel
{
    Function    handler;
}

- (void)beginWithCompletionHandler:(Function)aHandler
{
    handler = aHandler;
}

- (void)endWithResponse:(CPInteger)aResponse itemProviders:(CPArray)someItemProviders
{
    var completionHandler = handler;

    _itemProviders = someItemProviders;
    completionHandler(aResponse);
}

@end

@implementation CPTextAttachmentTest : OJTestCase
{
    CPWindow    theWindow;
    CPTextView  textView;
    CPArray     loads;
    int         invalidLayouts;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    loads = [];
    invalidLayouts = 0;

    theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 1024.0, 768.0) styleMask:CPWindowNotSizable];
    textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 300.0)];

    [textView setRichText:YES];
    [[theWindow contentView] addSubview:textView];
    [theWindow makeFirstResponder:textView];
}

/*
    Returns an attachment with a fixed size and no image, so that no image needs to load.
*/
- (CPTextAttachment)attachmentWithSize:(CGSize)aSize
{
    var attachment = [[CPTextAttachment alloc] initWithData:nil ofType:@"image/png"];

    [attachment setBounds:CGRectMake(0.0, 0.0, aSize.width, aSize.height)];

    return attachment;
}

- (void)testAttachmentWithDataURL
{
    var attachment = [CPTextAttachment _attachmentWithDataURL:@"data:image/gif;base64,R0lGODlhAQABAAAAACw="];

    [self assert:@"image/gif" equals:[attachment fileType]];
    [self assert:@"R0lGODlhAQABAAAAACw=" equals:[[attachment contents] base64]];
    [self assertNull:[CPTextAttachment _attachmentWithDataURL:@"not a data URL"]];
}

- (void)testArchiving
{
    var attachment = [[CPTextAttachment alloc] initWithData:[CPData dataWithBase64:@"R0lGODlhAQABAAAAACw="] ofType:@"public.png"];

    [attachment setBounds:CGRectMake(0.0, 0.0, 40.0, 30.0)];

    var decoded = [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:attachment]];

    [self assert:@"R0lGODlhAQABAAAAACw=" equals:[[decoded contents] base64]];
    [self assert:@"public.png" equals:[decoded fileType]];
    [self assert:40.0 equals:[decoded bounds].size.width];
    [self assert:@"image/png" equals:[decoded _MIMEType]];
}

- (CPString)boundsInLineOfAttachment:(CPTextAttachment)anAttachment
{
    return CPStringFromRect([anAttachment attachmentBoundsForTextContainer:nil
                                                      proposedLineFragment:CGRectMake(0.0, 0.0, 100.0, 20.0)
                                                             glyphPosition:CGPointMake(5.0, 15.0)
                                                            characterIndex:0]);
}

- (void)testAnAttachmentWithoutBoundsHasTheSizeOfItsImage
{
    var attachment = [[CPTextAttachment alloc] initWithData:nil ofType:@"image/png"],
        image = [[CPImage alloc] initWithContentsOfFile:@"image.png" size:CGSizeMake(400.0, 200.0)];

    [self assert:CPStringFromRect(CGRectMakeZero()) equals:[self boundsInLineOfAttachment:attachment]];

    [attachment setImage:image];
    [self assert:CPStringFromRect(CGRectMakeZero()) equals:[self boundsInLineOfAttachment:attachment] message:@"before the image has loaded"];

    image._loadStatus = CPImageLoadStatusCompleted;
    [self assert:CPStringFromRect(CGRectMake(0.0, 0.0, 400.0, 200.0)) equals:[self boundsInLineOfAttachment:attachment]];

    [attachment setBounds:CGRectMake(0.0, -5.0, 40.0, 30.0)];
    [self assert:CPStringFromRect(CGRectMake(0.0, -5.0, 40.0, 30.0)) equals:[self boundsInLineOfAttachment:attachment]];
}

- (void)testAttributedStringWithAttachment
{
    var attachment = [self attachmentWithSize:CGSizeMake(20.0, 10.0)],
        string = [CPTextStorage attributedStringWithAttachment:attachment],
        view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 10.0)],
        viewString = [CPTextStorage attributedStringWithAttachment:view];

    [self assert:_CPAttachmentCharacterAsString equals:[string string]];
    [self assert:attachment equals:[string attribute:CPAttachmentAttributeName atIndex:0 effectiveRange:nil]];
    [self assert:[attachment _attachmentView] equals:[string attribute:_CPAttachmentView atIndex:0 effectiveRange:nil]];

    [self assert:view equals:[viewString attribute:_CPAttachmentView atIndex:0 effectiveRange:nil] message:@"a view is still inserted directly"];
    [self assertNull:[viewString attribute:CPAttachmentAttributeName atIndex:0 effectiveRange:nil]];
}

/*
    The method belongs to CPAttributedString. The string that it returns is of the class that receives
    the message.
*/
- (void)testEveryClassOfAttributedStringsCanHoldAnAttachment
{
    var attachment = [self attachmentWithSize:CGSizeMake(20.0, 10.0)],
        classes = [CPAttributedString, CPMutableAttributedString, CPTextStorage];

    for (var i = 0; i < classes.length; i++)
    {
        var string = [classes[i] attributedStringWithAttachment:attachment],
            message = CPStringFromClass(classes[i]);

        [self assert:classes[i] same:[string class] message:message];
        [self assert:_CPAttachmentCharacterAsString equals:[string string] message:message];
        [self assert:attachment same:[string attribute:CPAttachmentAttributeName atIndex:0 effectiveRange:nil] message:message];
        [self assert:[attachment _attachmentView] same:[string attribute:_CPAttachmentView atIndex:0 effectiveRange:nil] message:message];
    }
}

/*
    Images chosen in the open panel are inserted together, in the order chosen. Their characters have the
    font that typed text would have.
*/
- (void)testChosenImagesAreInsertedInTheirOrder
{
    var first = [self attachmentWithSize:CGSizeMake(20.0, 10.0)],
        second = [self attachmentWithSize:CGSizeMake(30.0, 10.0)];

    [textView setString:@""];
    [textView _insertTextAttachments:[first, second]];

    [self assert:_CPAttachmentCharacterAsString + _CPAttachmentCharacterAsString equals:[textView string]];
    [self assert:0 equals:[[textView textStorage] _indexOfTextAttachment:first]];
    [self assert:1 equals:[[textView textStorage] _indexOfTextAttachment:second]];
    [self assert:[textView font] equals:[[textView textStorage] attribute:CPFontAttributeName atIndex:1 effectiveRange:nil]];
}

/*
    Returns an item, such as a chosen file. The test ends the loading of its data, see -finishLoad:withContents:.
*/
- (CPItemProvider)itemOfType:(CPString)aType
{
    var item = [[CPItemProvider alloc] init];

    [item registerDataRepresentationForTypeIdentifier:aType loadHandler:function(aCompletionHandler)
    {
        loads.push(aCompletionHandler);
    }];

    return item;
}

/*
    Ends a load, counted in the order in which the loads have begun. Without contents, it has failed.
*/
- (void)finishLoad:(int)anIndex withContents:(CPString)aString
{
    var completionHandler = loads[anIndex];

    completionHandler(aString ? [CPData dataWithRawString:aString] : nil, nil);
}

/*
    Returns the text and the selection. An image is shown as its type and its contents.
*/
- (CPString)state
{
    var storage = [textView textStorage],
        result = "";

    for (var i = 0; i < [storage length]; i++)
    {
        var attachment = [storage attribute:CPAttachmentAttributeName atIndex:i effectiveRange:nil];

        result += attachment ? "<" + [attachment fileType] + " " + [[attachment contents] rawString] + ">" : [storage string].charAt(i);
    }

    return result + " " + CPStringFromRange([textView selectedRange]);
}

/*
    The image that was chosen last loads first, and the one in the middle cannot be loaded.
*/
- (void)testImagesAreInsertedTogetherOnceAllHaveLoaded
{
    var undoManager = [theWindow undoManager];

    [textView setString:@"abc"];
    [textView setSelectedRange:CPMakeRange(1, 1)];
    [undoManager removeAllActions];

    [textView _insertImagesFromItemProviders:[[self itemOfType:@"image/png"], [self itemOfType:@"text/plain"], [self itemOfType:@"image/gif"], [self itemOfType:@"image/jpeg"]]];
    [self assert:3 equals:loads.length message:@"only images are loaded"];

    [self finishLoad:2 withContents:@"three"];
    [self finishLoad:1 withContents:nil];
    [self assert:@"abc {1, 1}" equals:[self state] message:@"while an image is loading"];

    [self finishLoad:0 withContents:@"one"];
    [self assert:@"a<image/png one><image/jpeg three>c {3, 0}" equals:[self state]];

    [undoManager undo];
    [self assert:@"abc {1, 1}" equals:[self state] message:@"all images are one step"];

    [undoManager redo];
    [self assert:@"a<image/png one><image/jpeg three>c {3, 0}" equals:[self state]];
}

- (void)testTheSelectedTextStaysIfThereIsNoImageToInsert
{
    [textView setString:@"abc"];
    [textView setSelectedRange:CPMakeRange(1, 1)];

    [textView _insertImagesFromItemProviders:[]];
    [textView _insertImagesFromItemProviders:[[self itemOfType:@"text/plain"]]];
    [self assert:0 equals:loads.length];

    [textView _insertImagesFromItemProviders:[[self itemOfType:@"image/png"], [self itemOfType:@"image/png"]]];
    [self finishLoad:0 withContents:nil];
    [self finishLoad:1 withContents:nil];
    [self assert:@"abc {1, 1}" equals:[self state] message:@"no image could be loaded"];

    [textView _insertImagesFromItemProviders:[[self itemOfType:@"image/png"]]];
    [textView setEditable:NO];
    [self finishLoad:2 withContents:@"one"];
    [self assert:@"abc {1, 1}" equals:[self state] message:@"the text cannot be edited any more"];
}

- (void)testInsertImageAsksForImageFiles
{
    var openPanelClass = objj_getMetaClass("CPOpenPanel"),
        panels = [],
        openPanel = class_replaceMethod(openPanelClass, @selector(openPanel), function(aReceiver, aSelector)
        {
            var panel = [[_CPTextAttachmentTestOpenPanel alloc] init];

            panels.push(panel);

            return panel;
        });

    try
    {
        [textView setString:@"abc"];

        [textView setRichText:NO];
        [textView insertImage:nil];
        [textView setRichText:YES];
        [textView setEditable:NO];
        [textView insertImage:nil];
        [self assert:0 equals:panels.length message:@"in plain text, and in text that cannot be edited"];

        [textView setEditable:YES];
        [textView setSelectedRange:CPMakeRange(1, 1)];
        [textView insertImage:nil];
        [self assert:1 equals:panels.length];
        [self assert:[@"image/*"] equals:[panels[0] allowedFileTypes]];
        [self assertTrue:[panels[0] allowsMultipleSelection]];

        [panels[0] endWithResponse:CPCancelButton itemProviders:[]];
        [self assert:@"abc {1, 1}" equals:[self state] message:@"after Cancel"];

        [textView insertImage:nil];
        [panels[1] endWithResponse:CPOKButton itemProviders:[[self itemOfType:@"image/png"]]];
        [self finishLoad:0 withContents:@"one"];
        [self assert:@"a<image/png one>c {2, 0}" equals:[self state]];
    }
    finally
    {
        class_replaceMethod(openPanelClass, @selector(openPanel), openPanel);
    }
}

/*
    A table is a view in the text, and is copied as such. An image is copied without its view.
*/
- (void)testCopiedImagesAndTablesGetViewsOfTheirOwn
{
    var table = [[_CPTableTextAttachment alloc] initWithHeaders:[@"Name", @"Value"] rows:[[@"one", @"1"], [@"two", @"2"]] width:200.0],
        storage = [textView textStorage],
        text = @"<image/png one>" + _CPAttachmentCharacterAsString + @"<image/gif two>",
        views = [];

    [textView setString:@""];
    [textView _insertImagesFromItemProviders:[[self itemOfType:@"image/png"], [self itemOfType:@"image/gif"]]];
    [self finishLoad:0 withContents:@"one"];
    [self finishLoad:1 withContents:@"two"];
    [textView setSelectedRange:CPMakeRange(1, 0)];
    [textView insertText:[CPTextStorage attributedStringWithAttachment:table]];
    [self assert:text + @" {2, 0}" equals:[self state]];

    for (var i = 0; i < 3; i++)
        views[i] = [storage attribute:_CPAttachmentView atIndex:i effectiveRange:nil];

    [textView setSelectedRange:CPMakeRange(0, 3)];
    [textView copy:nil];
    [textView setSelectedRange:CPMakeRange(3, 0)];
    [textView paste:nil];
    [self assert:text + text + @" {6, 0}" equals:[self state]];

    for (var i = 0; i < 3; i++)
    {
        var copiedView = [storage attribute:_CPAttachmentView atIndex:i + 3 effectiveRange:nil],
            message = @"character " + i;

        [self assert:views[i] same:[storage attribute:_CPAttachmentView atIndex:i effectiveRange:nil] message:message];
        [self assertTrue:[copiedView isKindOfClass:[views[i] class]] message:message];
        [self assertFalse:(copiedView === views[i]) message:message];
    }

    [self assert:[[storage attribute:CPAttachmentAttributeName atIndex:3 effectiveRange:nil] _attachmentView]
            same:[storage attribute:_CPAttachmentView atIndex:3 effectiveRange:nil]];
    [self assert:@"Name" equals:[[[[storage attribute:_CPAttachmentView atIndex:4 effectiveRange:nil] headers] objectAtIndex:0] string]];
}

- (float)topOfCharacterAtIndex:(unsigned)anIndex
{
    return CGRectGetMinY([[textView layoutManager] lineFragmentRectForGlyphAtIndex:anIndex effectiveRange:nil]);
}

- (void)layoutManagerDidInvalidateLayout:(CPLayoutManager)aLayoutManager
{
    invalidLayouts++;
}

/*
    Shows an attachment in a line of its own, between two lines of text.
*/
- (void)showAttachment:(CPTextAttachment)anAttachment
{
    [textView setString:@"a\n\nb"];
    [textView setSelectedRange:CPMakeRange(2, 0)];
    [textView insertText:[CPTextStorage attributedStringWithAttachment:anAttachment]];
}

/*
    An image has no size until it has loaded. Then the text looks as if the size had been known from the start.
*/
- (void)testTheTextBelowAnImageMovesWhenTheImageHasLoaded
{
    [self showAttachment:[self attachmentWithSize:CGSizeMake(20.0, 400.0)]];

    var top = [self topOfCharacterAtIndex:4],
        height = CGRectGetHeight([textView frame]),
        attachments = [],
        images = [];

    for (var i = 0; i < 2; i++)
    {
        attachments[i] = [[CPTextAttachment alloc] initWithData:nil ofType:@"image/png"];
        images[i] = [[CPImage alloc] initWithContentsOfFile:@"image" + i + @".png" size:CGSizeMake(20.0, 400.0)];
        [attachments[i] setImage:images[i]];
        [CPTextStorage attributedStringWithAttachment:attachments[i]];
    }

    [self setUp];
    [self showAttachment:attachments[0]];
    [self assertTrue:([self topOfCharacterAtIndex:4] < top) message:@"while the image is loading"];
    [self assertTrue:(CGRectGetHeight([textView frame]) < height) message:@"while the image is loading"];
    [[textView layoutManager] setDelegate:self];

    // The second image is not in this text.
    for (var i = 1; i >= 0; i--)
    {
        [self assert:0 equals:invalidLayouts];
        images[i]._loadStatus = CPImageLoadStatusCompleted;
        [[CPNotificationCenter defaultCenter] postNotificationName:CPImageDidLoadNotification object:images[i]];
    }

    [self assertTrue:(invalidLayouts > 0)];
    [self assert:top equals:[self topOfCharacterAtIndex:4]];
    [self assert:height equals:CGRectGetHeight([textView frame])];
}

/*
    Every text view is told of every image that has loaded, in the order in which the text views were shown.
*/
- (void)testATextViewWithoutATextIgnoresTheImagesOfOthers
{
    var firstView = textView,
        attachment = [[CPTextAttachment alloc] initWithData:nil ofType:@"image/png"],
        image = [[CPImage alloc] initWithContentsOfFile:@"image.png" size:CGSizeMake(20.0, 400.0)];

    [[firstView textContainer] setTextView:nil];

    [self setUp];
    [attachment setImage:image];
    [self showAttachment:attachment];

    var top = [self topOfCharacterAtIndex:4];

    image._loadStatus = CPImageLoadStatusCompleted;
    [[CPNotificationCenter defaultCenter] postNotificationName:CPImageDidLoadNotification object:image];

    [self assertTrue:([self topOfCharacterAtIndex:4] > top)];

    [firstView removeFromSuperview];
}

- (void)testAnInsertedAttachmentKeepsItsSize
{
    var attachment = [self attachmentWithSize:CGSizeMake(1000.0, 500.0)];

    [textView setString:@"ab"];
    [textView setSelectedRange:CPMakeRange(1, 0)];
    [textView insertText:[CPTextStorage attributedStringWithAttachment:attachment]];

    [self assert:@"a" + _CPAttachmentCharacterAsString + @"b" equals:[textView string]];
    [self assert:CPStringFromSize(CGSizeMake(1000.0, 500.0)) equals:CPStringFromSize([[attachment _attachmentView] frameSize])];
    [self assert:1 equals:[[textView textStorage] _indexOfTextAttachment:attachment]];
}

/*
    Text that is typed after an image takes the attributes of the image's character, as it does those of
    any other character, but not the image.
*/
- (void)testTextTypedAfterAnImageDoesNotHoldTheImage
{
    var attachment = [self attachmentWithSize:CGSizeMake(20.0, 10.0)],
        storage = [textView textStorage];

    [textView setString:@""];
    [textView insertText:[CPTextStorage attributedStringWithAttachment:attachment]];

    // The insertion point takes the attributes of the character before it when it moves.
    [textView setSelectedRange:CPMakeRange(0, 0)];
    [textView setSelectedRange:CPMakeRange(1, 0)];
    [textView insertText:@"a"];
    [textView insertText:@"b"];

    [self assert:_CPAttachmentCharacterAsString + @"ab" equals:[textView string]];
    [self assert:attachment same:[storage attribute:CPAttachmentAttributeName atIndex:0 effectiveRange:nil]];
    [self assert:[attachment _attachmentView] same:[storage attribute:_CPAttachmentView atIndex:0 effectiveRange:nil]];

    for (var i = 1; i < 3; i++)
    {
        [self assertNull:[storage attribute:CPAttachmentAttributeName atIndex:i effectiveRange:nil]];
        [self assertNull:[storage attribute:_CPAttachmentView atIndex:i effectiveRange:nil]];
    }
}

- (void)testArchivedTextHasNoAttachmentViews
{
    var attachment = [self attachmentWithSize:CGSizeMake(20.0, 10.0)],
        archived = [[CPTextStorage attributedStringWithAttachment:attachment] _attributedStringForArchiving];

    [self assert:attachment equals:[archived attribute:CPAttachmentAttributeName atIndex:0 effectiveRange:nil]];
    [self assertNull:[archived attribute:_CPAttachmentView atIndex:0 effectiveRange:nil]];

    // Inserting the text gives the attachment its view again.
    [textView setString:@""];
    [textView insertText:archived];

    [self assert:[attachment _attachmentView] equals:[[textView textStorage] attribute:_CPAttachmentView atIndex:0 effectiveRange:nil]];
}

- (void)testTableAttachmentArchiving
{
    var table = [[_CPTableTextAttachment alloc] initWithHeaders:[@"Name", @"Value"] rows:[[@"one", @"1"], [@"two", @"2"]] width:300.0],
        decoded = [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:table]];

    [self assertTrue:[decoded isKindOfClass:[_CPTableTextAttachment class]]];
    [self assert:@"Value" equals:[[[decoded headers] objectAtIndex:1] string]];
    [self assert:@"two" equals:[[[[decoded rows] objectAtIndex:1] objectAtIndex:0] string]];
    [self assert:CGRectGetWidth([table frame]) equals:CGRectGetWidth([decoded frame]) message:@"the table keeps its width"];
}

/*
    A table returns the text that its cells have at that moment. Editing a cell afterwards leaves the
    returned text as it is.
*/
- (void)testTheReturnedTextOfATableDoesNotChangeWithItsCells
{
    var table = [[_CPTableTextAttachment alloc] initWithHeaders:[@"Name", @"Value"] rows:[[@"one", @"1"], [@"two", @"2"]] width:300.0],
        headers = [table headers],
        rows = [table rows],
        headerCell = [table getTextViewFromCell:[[table subviews] objectAtIndex:0]],
        firstCell = [table getTextViewFromCell:[[table subviews] objectAtIndex:2]];

    [[headerCell textStorage] replaceCharactersInRange:CPMakeRange(0, 4) withString:@"Title"];
    [[firstCell textStorage] replaceCharactersInRange:CPMakeRange(0, 3) withString:@"three"];

    [self assert:@"Name" equals:[[headers objectAtIndex:0] string]];
    [self assert:@"one" equals:[[[rows objectAtIndex:0] objectAtIndex:0] string]];

    [self assert:@"Title" equals:[[[table headers] objectAtIndex:0] string]];
    [self assert:@"three" equals:[[[[table rows] objectAtIndex:0] objectAtIndex:0] string]];
}

@end
