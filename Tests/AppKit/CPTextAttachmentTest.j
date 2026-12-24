@import <AppKit/CPApplication.j>
@import <AppKit/CPTextAttachment.j>
@import <AppKit/CPTextView.j>

@implementation CPTextAttachmentTest : OJTestCase
{
    CPWindow    theWindow;
    CPTextView  textView;
}

- (void)setUp
{
    [[CPApplication alloc] init];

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

- (void)testDisplaySizeFitsTheMaximumWidth
{
    var attachment = [self attachmentWithSize:CGSizeMake(400.0, 200.0)],
        view = [attachment _attachmentView];

    [self assert:400.0 equals:[view frameSize].width];

    [self assertTrue:[attachment _setMaximumWidth:100.0]];
    [self assert:100.0 equals:[view frameSize].width];
    [self assert:50.0 equals:[view frameSize].height message:@"the image keeps its proportions"];

    [self assertTrue:[attachment _setMaximumWidth:1000.0]];
    [self assert:400.0 equals:[view frameSize].width message:@"an image is not enlarged beyond its size"];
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
    Images chosen in the open panel are inserted together, in the order chosen. One that could not be
    loaded is left out. Their characters have the font that typed text would have.
*/
- (void)testChosenImagesAreInsertedInTheirOrder
{
    var first = [self attachmentWithSize:CGSizeMake(20.0, 10.0)],
        second = [self attachmentWithSize:CGSizeMake(30.0, 10.0)];

    [textView setString:@""];
    [textView _insertAttachmentsIfComplete:[first, [CPNull null], second]];

    [self assert:_CPAttachmentCharacterAsString + _CPAttachmentCharacterAsString equals:[textView string]];
    [self assert:0 equals:[textView _indexOfTextAttachment:first]];
    [self assert:1 equals:[textView _indexOfTextAttachment:second]];
    [self assert:[textView font] equals:[[textView textStorage] attribute:CPFontAttributeName atIndex:1 effectiveRange:nil]];
}

- (void)testInsertedAttachmentFitsTheText
{
    var attachment = [self attachmentWithSize:CGSizeMake(1000.0, 500.0)];

    [textView setString:@"ab"];
    [textView setSelectedRange:CPMakeRange(1, 0)];
    [textView insertText:[CPTextStorage attributedStringWithAttachment:attachment]];

    var container = [textView textContainer],
        maximumWidth = [container containerSize].width - 2.0 * [container lineFragmentPadding];

    [self assert:@"a" + _CPAttachmentCharacterAsString + @"b" equals:[textView string]];
    [self assert:maximumWidth equals:[[attachment _attachmentView] frameSize].width];
    [self assert:1 equals:[textView _indexOfTextAttachment:attachment]];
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
        archived = [textView _attributedStringForArchiving:[CPTextStorage attributedStringWithAttachment:attachment]];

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
