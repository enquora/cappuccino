/*
 *  CPTextViewTextInputTest.j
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

@import <AppKit/AppKit.j>

var NotFound = function()
{
    return CPMakeRange(CPNotFound, 0);
};

@implementation CPTextViewTextInputTest : OJTestCase
{
    CPWindow        theWindow;
    CPTextView      textView;
    CPUndoManager   undoManager;
    JSObject        measuringMethod;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    theWindow = [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 400.0, 300.0) styleMask:CPTitledWindowMask];
    [theWindow setPlatformWindow:[[CPPlatformWindow alloc] initWithContentRect:CGRectMake(20.0, 30.0, 800.0, 600.0)]];

    undoManager = [theWindow undoManager];

    [self showTextView:[[CPTextView alloc] initWithFrame:CGRectMake(10.0, 10.0, 300.0, 200.0)]];
}

- (void)tearDown
{
    if (measuringMethod)
        class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), measuringMethod);

    measuringMethod = nil;
}

- (void)showTextView:(CPTextView)aTextView
{
    textView = aTextView;
    [[theWindow contentView] addSubview:textView];
    [self setString:@"one two three" selectedRange:CPMakeRange(4, 3)];
}

- (void)setString:(CPString)aString selectedRange:(CPRange)aRange
{
    [textView setString:aString];
    [textView setSelectedRange:aRange];
    [undoManager removeAllActions];
}

- (void)endRunLoopPass
{
    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
}

- (void)mark:(CPString)aString
{
    [textView setMarkedText:aString selectedRange:CPMakeRange(aString.length, 0) replacementRange:NotFound()];
    [self endRunLoopPass];
}

- (void)insert:(CPString)aString
{
    [textView insertText:aString replacementRange:NotFound()];
    [self endRunLoopPass];
}

- (CPString)state
{
    var string = [textView string],
        markedRange = [textView markedRange];

    if ([textView hasMarkedText])
        string = string.substring(0, markedRange.location) +
                 "[" + string.substr(markedRange.location, markedRange.length) + "]" +
                 string.substring(CPMaxRange(markedRange));

    return string.replace(/\n/g, "/") + " " + CPStringFromRange([textView selectedRange]);
}

- (BOOL)isUnderlinedAtIndex:(unsigned)anIndex
{
    var attributes = [[textView layoutManager] temporaryAttributesAtCharacterIndex:anIndex effectiveRange:nil];

    return [attributes containsKey:CPUnderlineStyleAttributeName];
}

// MARK: - Compositions

- (void)testACompositionReplacesTheSelection
{
    [textView setMarkedText:@"k" selectedRange:CPMakeRange(1, 0) replacementRange:NotFound()];
    [self assert:@"one [k] three {5, 0}" equals:[self state]];

    [textView setMarkedText:@"かな" selectedRange:CPMakeRange(0, 1) replacementRange:NotFound()];
    [self assert:@"one [かな] three {4, 1}" equals:[self state]];

    [textView insertText:@"仮名" replacementRange:NotFound()];
    [self assert:@"one 仮名 three {6, 0}" equals:[self state]];
    [self assert:CPNotFound equals:[textView markedRange].location];
}

- (void)testACompositionReplacesTheSpecifiedRange
{
    [textView setMarkedText:@"x" selectedRange:CPMakeRange(1, 0) replacementRange:CPMakeRange(0, 3)];
    [self assert:@"[x] two three {1, 0}" equals:[self state]];

    [textView unmarkText];
    [self assert:@"x two three {1, 0}" equals:[self state]];
}

- (void)testAnEmptyStringRemovesTheMarkedText
{
    [textView setSelectedRange:CPMakeRange(4, 0)];
    [self mark:@"k"];
    [self mark:@""];

    [self assert:@"one two three {4, 0}" equals:[self state]];
    [self assertFalse:[textView hasMarkedText]];
    [self assertFalse:[undoManager canUndo] message:@"the text is the same as before the composition"];

    [textView setSelectedRange:CPMakeRange(4, 3)];
    [self mark:@"k"];
    [self mark:@""];
    [self insert:@""];
    [self assert:@"one  three {4, 0}" equals:[self state]];

    [undoManager undo];
    [self assert:@"one two three {4, 3}" equals:[self state] message:@"the replaced selection is restored"];
}

- (void)testMarkedTextIsUnderlined
{
    [self mark:@"かな"];

    var underlines = [3, 4, 5, 6].map(function(anIndex) { return [self isUnderlinedAtIndex:anIndex]; }),
        attributes = [[textView textStorage] attributesAtIndex:4 effectiveRange:nil];

    [self assert:[NO, YES, YES, NO] equals:underlines];
    [self assertFalse:[attributes containsKey:CPUnderlineStyleAttributeName]];

    [self insert:@"かな"];
    [self assertFalse:[self isUnderlinedAtIndex:4]];
}

- (void)testTheAttributesOfMarkedTextCanBeChanged
{
    [self mark:@"かな"];
    [textView setMarkedTextAttributes:@{ CPBackgroundColorAttributeName: [CPColor redColor] }];

    var backgroundColor = function()
    {
        return [[textView layoutManager] temporaryAttribute:CPBackgroundColorAttributeName
                                           atCharacterIndex:4
                                             effectiveRange:nil];
    };

    [self assert:[CPColor redColor] equals:backgroundColor()];
    [self assertFalse:[self isUnderlinedAtIndex:4]];

    [textView unmarkText];
    [self assertTrue:backgroundColor() == nil];
}

- (void)testASelectionOutsideTheMarkedTextEndsTheComposition
{
    [self mark:@"かな"];

    [textView setSelectedRange:CPMakeRange(5, 1)];
    [self assert:@"one [かな] three {5, 1}" equals:[self state]];

    [textView setSelectedRange:CPMakeRange(5, 2)];
    [self assert:@"one かな three {5, 2}" equals:[self state]];
}

// MARK: - Undo

- (void)testACompositionIsOneUndoStep
{
    [self mark:@"k"];
    [self mark:@"か"];
    [self mark:@"かな"];
    [self assertFalse:[undoManager canUndo] message:@"marked text registers no undo"];

    [self insert:@"仮名"];
    [undoManager undo];
    [self assert:@"one two three {4, 3}" equals:[self state]];
    [self assertFalse:[undoManager canUndo]];

    [undoManager redo];
    [self assert:@"one 仮名 three {6, 0}" equals:[self state]];
}

- (void)testAnAcceptedCompositionIsOneUndoStep
{
    [self mark:@"か"];
    [self mark:@"かな"];
    [textView unmarkText];
    [self assert:@"one かな three {6, 0}" equals:[self state]];

    [undoManager undo];
    [self assert:@"one two three {4, 3}" equals:[self state]];
}

- (void)testAnotherChangeAcceptsTheMarkedText
{
    [self mark:@"かな"];
    [textView insertText:@"x"];
    [self assert:@"one かなx three {7, 0}" equals:[self state]];

    [undoManager undo];
    [self assert:@"one two three {4, 3}" equals:[self state]];

    [self mark:@"かな"];
    [textView deleteBackward:nil];
    [self assert:@"one か three {5, 0}" equals:[self state]];
}

- (void)testTheUndoCommandReversesTheComposition
{
    [self insert:@"x"];
    [self mark:@"かな"];
    [textView undo:nil];
    [self assert:@"one x three {5, 0}" equals:[self state]];

    [textView undo:nil];
    [self assert:@"one two three {4, 3}" equals:[self state]];
}

- (void)testUndoByTheApplicationRemovesTheMarkedText
{
    [self insert:@"x"];
    [self mark:@"かな"];
    [undoManager undo];
    [self assert:@"one two three {4, 3}" equals:[self state]];
    [self assertFalse:[textView hasMarkedText]];

    [undoManager redo];
    [self assert:@"one x three {5, 0}" equals:[self state]];
}

- (void)testUndoRestoresTheStyleOfAJoinedParagraph
{
    [textView setRichText:YES];
    [self setString:@"one\ntwo" selectedRange:CPMakeRange(5, 0)];
    [textView alignCenter:nil];
    [self setSelectedRangeAndRemoveUndo:CPMakeRange(2, 3)];

    [self mark:@"x"];
    [self mark:@"xy"];
    [self insert:@"xyz"];
    [self assert:@"onxyzwo {5, 0}" equals:[self state]];

    [undoManager undo];
    [self assert:@"one/two {2, 3}" equals:[self state]];

    var alignments = [0, 3, 4, 6].map(function(anIndex)
    {
        var attributes = [[textView textStorage] attributesAtIndex:anIndex effectiveRange:nil];

        return [[attributes objectForKey:CPParagraphStyleAttributeName] alignment] === CPCenterTextAlignment;
    });

    [self assert:[NO, NO, YES, YES] equals:alignments];
}

- (void)setSelectedRangeAndRemoveUndo:(CPRange)aRange
{
    [textView setSelectedRange:aRange];
    [undoManager removeAllActions];
}

- (void)testListsAreNumberedAfterTheComposition
{
    [textView setRichText:YES];
    [self setString:@"one\ntwo\nthree" selectedRange:CPMakeRange(0, 13)];
    [textView setTextList:[[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0]];
    [self assert:@"\t1.\tone\n\t2.\ttwo\n\t3.\tthree" equals:[textView string]];

    var start = [textView string].indexOf("ne\n"),
        end = [textView string].indexOf("wo\n");

    [self setSelectedRangeAndRemoveUndo:CPMakeRange(start, end - start)];
    [self mark:@"k"];
    [self mark:@"か"];
    [self insert:@"か"];
    [self assert:@"\t1.\toかwo\n\t2.\tthree" equals:[textView string]];

    [undoManager undo];
    [self assert:@"\t1.\tone\n\t2.\ttwo\n\t3.\tthree" equals:[textView string]];
}

- (void)testWithoutUndoACompositionRegistersNothing
{
    [textView setAllowsUndo:NO];
    [self mark:@"かな"];
    [self insert:@"仮名"];

    [self assert:@"one 仮名 three {6, 0}" equals:[self state]];
    [self assertFalse:[undoManager canUndo]];
}

// MARK: - Inserted text

- (void)testTextReplacesTheSpecifiedRange
{
    [self setSelectedRangeAndRemoveUndo:CPMakeRange(3, 0)];
    [textView insertText:@"é" replacementRange:CPMakeRange(2, 1)];
    [self assert:@"oné two three {3, 0}" equals:[self state]];

    [undoManager undo];
    [self assert:@"one two three {3, 0}" equals:[self state]];
}

- (void)testReplacementTextTakesTheAttributesOfTheReplacedText
{
    [textView setRichText:YES];
    [textView setTextColor:[CPColor redColor] range:CPMakeRange(0, 3)];
    [textView setSelectedRange:CPMakeRange(8, 0)];
    [textView insertText:@"ONE" replacementRange:CPMakeRange(0, 3)];

    var attributes = [[textView textStorage] attributesAtIndex:1 effectiveRange:nil];

    [self assert:[CPColor redColor] equals:[attributes objectForKey:CPForegroundColorAttributeName]];
}

- (void)testNoTextInPlaceOfNoneIsNoChange
{
    var delegate = [[CPTextViewTextInputTestDelegate alloc] init];

    [textView setSelectedRange:CPMakeRange(4, 0)];
    [textView setDelegate:delegate];
    [self insert:@""];
    [self mark:@""];

    [self assert:[] equals:[delegate log]];
    [self assertFalse:[undoManager canUndo]];
}

/*
    CPTextView sends insertText: for typed text. Subclasses in existing
    applications override this method.
*/
- (void)testTypedTextIsPassedToInsertText
{
    var frame = CGRectMake(0.0, 0.0, 300.0, 200.0);

    [self showTextView:[[CPTextViewTextInputTestUppercaseTextView alloc] initWithFrame:frame]];
    [self insert:@"x"];

    [self assert:@"one X three {5, 0}" equals:[self state]];
}

// MARK: - Delegate

- (void)testTheDelegateIsAskedAndNotifiedOfEachChange
{
    var delegate = [[CPTextViewTextInputTestDelegate alloc] init];

    [textView setDelegate:delegate];
    [self mark:@"k"];
    [self mark:@"かな"];
    [self insert:@"仮名"];

    [self assert:[
                     @"change {4, 3} k", @"did change, marked",
                     @"change {4, 1} かな", @"did change, marked",
                     @"change {4, 2} 仮名", @"did change"
                 ]
          equals:[delegate log]];
}

- (void)testTheDelegateIsNotifiedOnceTheMarkedTextIsAccepted
{
    var delegate = [[CPTextViewTextInputTestDelegate alloc] init];

    [self mark:@"かな"];
    [textView setDelegate:delegate];
    [textView unmarkText];
    [textView unmarkText];

    [self assert:[@"did change"] equals:[delegate log]];
}

- (void)testTheDelegateCanRefuseEachChange
{
    var delegate = [[CPTextViewTextInputTestDelegate alloc] init];

    [textView setDelegate:delegate];
    [delegate setRefusesChanges:YES];
    [self mark:@"k"];
    [self assert:@"one two three {4, 3}" equals:[self state]];
    [self assertFalse:[textView hasMarkedText]];

    [delegate setRefusesChanges:NO];
    [self mark:@"かな"];
    [delegate setRefusesChanges:YES];
    [self insert:@"仮名"];
    [self assert:@"one かな three {6, 0}" equals:[self state]];

    [undoManager undo];
    [self assert:@"one two three {4, 3}" equals:[self state]];
}

// MARK: - Changes by the application

- (void)testTheMarkedRangeFollowsChangesOfTheTextStorage
{
    var changes = [
            [CPMakeRange(0, 3), @"three", @"three [かな] three"],
            [CPMakeRange(0, 4), @"", @"[かな] three"],
            [CPMakeRange(7, 5), @"3", @"one [かな] 3"],
            [CPMakeRange(4, 1), @"", @"one [な] three"],
            [CPMakeRange(3, 2), @"-", @"one-な three"],
            [CPMakeRange(5, 2), @"-", @"one か-three"],
            [CPMakeRange(0, 12), @"new", @"new"]
        ];

    changes.forEach(function(aChange)
    {
        [self setString:@"one two three" selectedRange:CPMakeRange(4, 3)];
        [self mark:@"かな"];
        [[textView textStorage] replaceCharactersInRange:aChange[0] withString:aChange[1]];

        var state = [self state],
            isUnderlined = [textView hasMarkedText];

        [self assert:aChange[2] equals:state.substring(0, state.lastIndexOf(" {"))];

        for (var i = 0; i < [textView string].length; i++)
            [self assert:isUnderlined && CPLocationInRange(i, [textView markedRange])
                  equals:[self isUnderlinedAtIndex:i]
                 message:aChange[2] + ", character " + i];

        [textView unmarkText];
    });
}

- (void)testUndoOfACompositionThatHasMoved
{
    [self mark:@"かな"];
    [[textView textStorage] replaceCharactersInRange:CPMakeRange(0, 3) withString:@"three"];
    [self insert:@"仮名"];
    [self assert:@"three 仮名 three" equals:[textView string]];

    [undoManager undo];
    [self assert:@"three two three" equals:[textView string]];
}

- (void)testANewTextEndsTheComposition
{
    var layoutManager = [textView layoutManager];

    [self mark:@"かな"];
    [textView setString:@"new"];
    [self assertFalse:[textView hasMarkedText]];

    [textView setString:@""];
    [self mark:@"かな"];
    [textView setString:@"new"];
    [self assertFalse:[textView hasMarkedText] message:@"all of the previous text was marked"];

    [self mark:@"か"];
    [[textView textStorage] removeLayoutManager:layoutManager];
    [[[CPTextStorage alloc] initWithString:@"another text"] addLayoutManager:layoutManager];
    [self assertFalse:[textView hasMarkedText]];
    [self assert:@"another text" equals:[textView string]];
}

- (void)testACompositionContinuesInANewTextContainer
{
    [self mark:@"かな"];
    [textView replaceTextContainer:[[CPTextContainer alloc] initWithContainerSize:CGSizeMake(200.0, 1e7)]];
    [self assert:@"one [かな] three {6, 0}" equals:[self state]];
    [self assertTrue:[self isUnderlinedAtIndex:4]];

    [self insert:@"仮名"];
    [self assert:@"one 仮名 three {6, 0}" equals:[self state]];
    [self assertFalse:[self isUnderlinedAtIndex:4]];

    [undoManager undo];
    [self assert:@"one two three {4, 3}" equals:[self state]];
}

// MARK: - Reading the text

- (void)testTheTextInARange
{
    var actualRange = NotFound(),
        textInRange = function(aRange)
        {
            var text = [textView attributedSubstringForProposedRange:aRange actualRange:actualRange];

            return text ? [text string] + " " + CPStringFromRange(actualRange) : null;
        };

    [textView setString:@"one 😀 two"];

    [self assert:@"ne {1, 2}" equals:textInRange(CPMakeRange(1, 2))];
    [self assert:@"😀 {4, 2}" equals:textInRange(CPMakeRange(4, 1)) message:@"a character is returned as a whole"];
    [self assert:@"wo {8, 2}" equals:textInRange(CPMakeRange(8, 100))];
    [self assertNull:textInRange(CPMakeRange(10, 1))];
    [self assertNull:textInRange(CPMakeRange(100, 1))];

    var substring = [textView attributedSubstringForProposedRange:CPMakeRange(0, 3) actualRange:nil];

    [self assert:@"one" equals:[substring string]];
}

- (void)testTheEntireText
{
    [self assert:[textView textStorage] same:[textView attributedString]];
}

// MARK: - Coordinates

- (void)showTextWithSizeInWidth:(float)aWidth
{
    var widthOfString = function(aString, aSelector, aFont, aSpacing)
    {
        return 10.0 * aString.replace(/\n/g, "").length;
    };

    measuringMethod = class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), widthOfString);

    /*
        CPFont returns the same instance for the same name, size, and style. The
        unique name confines the fixed metrics to these tests.
    */
    var font = [CPFont fontWithName:@"CPTextViewTextInputTest" size:10.0];

    font._ascender = 8.0;
    font._descender = -2.0;
    font._lineHeight = 12.0;

    [textView removeFromSuperview];
    [self showTextView:[[CPTextView alloc] initWithFrame:CGRectMake(50.0, 40.0, aWidth, 100.0)]];
    [textView setFont:font];
}

- (CGPoint)screenPointAtColumn:(int)aColumn line:(int)aLine
{
    var origin = [textView textContainerOrigin],
        x = origin.x + [[textView textContainer] lineFragmentPadding] + 10.0 * aColumn,
        y = origin.y + 12.0 * aLine;

    return [theWindow convertBaseToScreen:[textView convertPoint:CGPointMake(x, y) toView:nil]];
}

- (void)assertFirstRectForRange:(CPRange)aRange
                 startsAtColumn:(int)aColumn
                           line:(int)aLine
                          width:(float)aWidth
                    actualRange:(CPRange)anActualRange
{
    var actualRange = NotFound(),
        rect = [textView firstRectForCharacterRange:aRange actualRange:actualRange],
        origin = [self screenPointAtColumn:aColumn line:aLine],
        expectedRect = CGRectMake(origin.x, origin.y, aWidth, 12.0),
        message = CPStringFromRange(aRange);

    [self assert:CPStringFromRect(expectedRect) equals:CPStringFromRect(rect) message:message];
    [self assert:CPStringFromRange(anActualRange) equals:CPStringFromRange(actualRange) message:message];
}

- (void)testTheRectOfARange
{
    [self showTextWithSizeInWidth:110.0];

    [self assertFirstRectForRange:CPMakeRange(4, 3) startsAtColumn:4 line:0 width:30.0 actualRange:CPMakeRange(4, 3)];
    [self assertFirstRectForRange:CPMakeRange(8, 2) startsAtColumn:0 line:1 width:20.0 actualRange:CPMakeRange(8, 2)];
    [self assertFirstRectForRange:CPMakeRange(5, 0) startsAtColumn:5 line:0 width:0.0 actualRange:CPMakeRange(5, 0)];
    [self assertFirstRectForRange:CPMakeRange(13, 0) startsAtColumn:5 line:1 width:0.0 actualRange:CPMakeRange(13, 0)];

    var actualRange = NotFound(),
        rect = [textView firstRectForCharacterRange:CPMakeRange(4, 6) actualRange:actualRange];

    [self assert:[self screenPointAtColumn:4 line:0].x equals:CGRectGetMinX(rect)];
    [self assert:12.0 equals:CGRectGetHeight(rect) message:@"the first line only"];
    [self assert:@"{4, 4}" equals:CPStringFromRange(actualRange)];
}

- (void)testTheRectInAnEmptyTextIsThatOfTheInsertionPoint
{
    [self showTextWithSizeInWidth:110.0];
    [textView setString:@""];

    var rect = [textView firstRectForCharacterRange:CPMakeRange(0, 0) actualRange:nil],
        caretOrigin = [theWindow convertBaseToScreen:[textView convertPoint:[textView _caretRect].origin toView:nil]];

    [self assert:CPStringFromPoint(caretOrigin) equals:CPStringFromPoint(rect.origin)];
    [self assert:0.0 equals:CGRectGetWidth(rect)];
}

- (void)testTheCharacterAtAPoint
{
    [self showTextWithSizeInWidth:110.0];

    var characterAt = function(aColumn, aLine)
    {
        var point = [self screenPointAtColumn:aColumn line:aLine];

        return [textView characterIndexForPoint:CGPointMake(point.x + 8.0, point.y + 6.0)];
    };

    [self assert:0 equals:characterAt(0, 0)];
    [self assert:5 equals:characterAt(5, 0)];
    [self assert:9 equals:characterAt(1, 1)];
}

// MARK: - Input context

- (void)testOnlyAnEditableTextViewHasAnInputContext
{
    var context = [textView inputContext];

    [self assert:textView same:[context client]];
    [self assert:context same:[textView inputContext]];

    [textView setEditable:NO];
    [self assertTrue:[textView inputContext] == nil];

    [textView setEditable:YES];
    [self assert:context same:[textView inputContext]];
}

- (void)testTheInputContextIsNotifiedOfChanges
{
    var context = [[CPTextViewTextInputTestContext alloc] initWithClient:nil],
        scrollView = [[CPScrollView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 100.0)],
        changes = {
            "selection": function() { [textView setSelectedRange:CPMakeRange(2, 0)]; },
            "text": function() { [[textView textStorage] replaceCharactersInRange:CPMakeRange(0, 0) withString:@"x"]; },
            "layout": function() { [textView setTextContainerInset:CGSizeMake(20.0, 20.0)]; },
            "scrolling": function() { [[scrollView contentView] scrollToPoint:CGPointMake(0.0, 50.0)]; },
            "window": function() { [theWindow setFrameOrigin:CGPointMake(70.0, 80.0)]; }
        };

    var frame = CGRectMake(0.0, 0.0, 300.0, 400.0);

    [self showTextView:[[CPTextViewTextInputTestContextTextView alloc] initWithFrame:frame]];
    [textView setTestContext:context];
    [scrollView setDocumentView:textView];
    [[theWindow contentView] addSubview:scrollView];
    [self endRunLoopPass];

    Object.keys(changes).forEach(function(aName)
    {
        [context setChangeCount:0];
        changes[aName]();
        [textView layoutIfNeeded];
        [self assertTrue:[context changeCount] > 0 message:aName];
    });
}

@end

@implementation CPTextViewTextInputTestUppercaseTextView : CPTextView

- (void)insertText:(id)aString
{
    [super insertText:[aString uppercaseString]];
}

@end

@implementation CPTextViewTextInputTestContext : CPTextInputContext
{
    int     changeCount     @accessors;
}

- (void)invalidateCharacterCoordinates
{
    changeCount++;
}

@end

@implementation CPTextViewTextInputTestContextTextView : CPTextView
{
    CPTextInputContext  testContext     @accessors;
}

- (CPTextInputContext)inputContext
{
    return testContext;
}

@end

@implementation CPTextViewTextInputTestDelegate : CPObject
{
    CPArray     log             @accessors(readonly);
    BOOL        refusesChanges  @accessors;
}

- (id)init
{
    if (self = [super init])
        log = [];

    return self;
}

- (BOOL)textView:(CPTextView)aTextView shouldChangeTextInRange:(CPRange)aRange replacementString:(CPString)aString
{
    log.push(@"change " + CPStringFromRange(aRange) + " " + aString);

    return !refusesChanges;
}

- (void)textDidChange:(CPNotification)aNotification
{
    log.push([[aNotification object] hasMarkedText] ? @"did change, marked" : @"did change");
}

@end
