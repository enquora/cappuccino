/*
 *  _CPTextRunElementTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-26.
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

@import <AppKit/CPApplication.j>
@import <AppKit/CPClipView.j>
@import <AppKit/CPTextContainer.j>
@import <AppKit/CPLayoutManager.j>
@import <AppKit/CPTextStorage.j>
@import <AppKit/CPTextView.j>
@import <AppKit/CPTypesetter.j>

/*
    What a text view shows in the page: an element for each run of text, and the views of its attachments.

    Without a browser there is no page. While a text view is drawn here, plain objects stand in for the document and
    its elements. Each letter is 10 points wide and each line 12 points high. The text container is 300 points wide and
    its line fragment padding is 5 points, so a line begins at 5 and its margin is at 295.
*/
@implementation _CPTextRunElementTest : OJTestCase
{
    CPFont        font;
    CPTextStorage textStorage;
    CPTextView    textView;
    JSObject      measuringMethod;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    // Fonts are shared, so this one has a name of its own. Its line height contains 2 points of leading.
    font = [CPFont fontWithName:@"_CPTextRunElementTest" size:10.0];

    font._ascender = 8.0;
    font._descender = -2.0;
    font._lineHeight = 12.0;

    measuringMethod = class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), function(aReceiver, aSelector, aFont, aSpacing)
    {
        return 10.0 * aReceiver.replace(/\n/g, "").length;
    });

    // Another test can have left its graphics context.
    [CPGraphicsContext setCurrentContext:nil];
}

- (void)tearDown
{
    class_replaceMethod([CPString class], @selector(_widthWithFont:spacing:), measuringMethod);

    // The text view stops observing the clip view and the windows.
    [textView removeFromSuperview];
}

// MARK: Helpers

- (CPParagraphStyle)styleWithLineBreakMode:(CPLineBreakMode)aMode
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setLineBreakMode:aMode];

    return style;
}

- (CPAttributedString)textWithString:(CPString)aString lineBreakMode:(CPLineBreakMode)aMode
{
    return [[CPAttributedString alloc] initWithString:aString
                                           attributes:@{
                                               CPFontAttributeName: font,
                                               CPParagraphStyleAttributeName: [self styleWithLineBreakMode:aMode]
                                           }];
}

/*
    Returns a view for a text, with an element that stands in for its own.
*/
- (CPView)viewWithSize:(CGSize)aSize
{
    var view = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, aSize.width, aSize.height)];

    view._DOMElement = [self pageElement];

    return view;
}

/*
    Adds a view at the end of a text.
*/
- (void)appendView:(CPView)aView toText:(CPAttributedString)someText
{
    [someText appendAttributedString:[CPTextStorage attributedStringWithAttachment:aView]];
    [someText addAttributes:[someText attributesAtIndex:0 effectiveRange:nil] range:CPMakeRange([someText length] - 1, 1)];
}

/*
    Lays out a text in a text view that is at least this high. Nothing is in the page yet.
*/
- (void)showText:(CPAttributedString)someText height:(float)aHeight
{
    var layoutManager = [[CPLayoutManager alloc] init],
        container = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(300.0, 1e7)];

    textStorage = [[CPTextStorage alloc] initWithAttributedString:someText];

    [container setLineFragmentPadding:5.0];
    [textStorage addLayoutManager:layoutManager];
    [layoutManager addTextContainer:container];

    textView = [[CPTextView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, aHeight) textContainer:container];
    [textView setTextContainerInset:CGSizeMakeZero()];

    textView._DOMElement = [self pageElement];
}

/*
    Returns an object that stands in for an element. It knows which elements it contains, and which ones were taken
    out of it.
*/
- (JSObject)pageElement
{
    var element = {style: {}, children: [], removedChildren: []};

    element.appendChild = function(aChild)
    {
        element.children.push(aChild);
        aChild.parentNode = element;
    };

    element.removeChild = function(aChild)
    {
        element.children.splice(element.children.indexOf(aChild), 1);
        element.removedChildren.push(aChild);
        aChild.parentNode = nil;
    };

    return element;
}

/*
    Calls aFunction as if there were a page.
*/
- (void)inPage:(Function)aFunction
{
    var savedDOMAvailable = CPDOMAvailable,
        savedInnerTextFeature = CPFeatureIsCompatible(CPJavaScriptInnerTextFeature),
        savedTextContentFeature = CPFeatureIsCompatible(CPJavaScriptTextContentFeature),
        hadDocument = global.hasOwnProperty("document"),
        savedDocument = global.document;

    global.document = {createElement: function(aName) { return [self pageElement]; }};
    CPDOMAvailable = YES;
    CPSetPlatformFeature(CPJavaScriptInnerTextFeature, NO);
    CPSetPlatformFeature(CPJavaScriptTextContentFeature, YES);

    try
    {
        aFunction();
    }
    finally
    {
        CPDOMAvailable = savedDOMAvailable;
        CPSetPlatformFeature(CPJavaScriptInnerTextFeature, savedInnerTextFeature);
        CPSetPlatformFeature(CPJavaScriptTextContentFeature, savedTextContentFeature);

        if (hadDocument)
            global.document = savedDocument;
        else
            delete global.document;
    }
}

- (void)drawInPage
{
    [self inPage:function() { [textView _drawTextInRect:[textView bounds]]; }];
}

/*
    Returns the elements in the page that show text, in the order in which they were added.
*/
- (CPArray)elementsInPage
{
    return textView._DOMElement.children.filter(function(anElement) { return anElement.textContent !== undefined; });
}

- (CPString)textInPage
{
    return [self elementsInPage].map(function(anElement) { return anElement.textContent; }).join("");
}

// MARK: - Text

- (void)testARunIsShownAtItsPlaceWithItsFontAndColor
{
    var text = [self textWithString:@"abcd" lineBreakMode:CPLineBreakByWordWrapping];

    // The baseline of the line is 11 points down. The first two letters reach 8 points above it, the others 11.
    [text addAttribute:CPForegroundColorAttributeName value:[CPColor redColor] range:CPMakeRange(2, 2)];
    [text addAttribute:CPBaselineOffsetAttributeName value:3.0 range:CPMakeRange(2, 2)];

    [self showText:text height:20.0];
    [self drawInPage];

    var descriptions = [self elementsInPage].map(function(anElement)
    {
        var style = anElement.style;

        return [anElement.textContent, style.left, style.top, style.font, style.color || "no color"].join(", ");
    });

    [self assert:[@"ab, 5px, 3px, " + [font cssString] + @", no color",
                  @"cd, 25px, 0px, " + [font cssString] + @", " + [[CPColor redColor] cssString]]
          equals:descriptions];
}

/*
    The part in view is 20 points high. It first shows the first two lines, and then the last two. What was in view
    stays in the page. Text is drawn often, for example each time the insertion point blinks.
*/
- (void)testALineIsAddedToThePageWhenItComesIntoView
{
    [self showText:[self textWithString:@"one\ntwo\nthree\nfour" lineBreakMode:CPLineBreakByWordWrapping] height:20.0];

    var clipView = [[CPClipView alloc] initWithFrame:CGRectMake(0.0, 0.0, 300.0, 20.0)];

    [clipView setDocumentView:textView];

    [self drawInPage];
    [self assert:@"onetwo" equals:[self textInPage]];

    var firstElement = [self elementsInPage][0];

    [clipView setBoundsOrigin:CGPointMake(0.0, 26.0)];

    for (var i = 0; i < 2; i++)
    {
        [self drawInPage];
        [self assert:@"onetwothreefour" equals:[self textInPage] message:@"drawing " + i];
        [self assertTrue:[self elementsInPage][0] === firstElement message:@"drawing " + i];
    }
}

/*
    The second line holds only its line terminator.
*/
- (void)testControlCharactersAreNotShown
{
    [self showText:[self textWithString:@"a\u0001b\n\nc\u2028" lineBreakMode:CPLineBreakByWordWrapping] height:100.0];
    [self drawInPage];

    [self assert:[@"ab", @"c"] equals:[self elementsInPage].map(function(anElement) { return anElement.textContent; })];
}

// MARK: - Clipped lines

/*
    The line has room for 29 letters. It is cut off at the margin, which is inside the second run. The third one
    begins past the margin.
*/
- (void)testAClippedLineIsCutOffAtTheMargin
{
    var letters = [@"a".repeat(20), @"b".repeat(15), @"c".repeat(5)],
        text = [self textWithString:letters.join("") lineBreakMode:CPLineBreakByClipping];

    [text addAttribute:CPForegroundColorAttributeName value:[CPColor redColor] range:CPMakeRange(20, 15)];
    [self showText:text height:20.0];
    [self drawInPage];

    [self assert:letters.slice(0, 2) equals:[self elementsInPage].map(function(anElement) { return anElement.textContent; })];
    [self assert:[@"inset(-1em calc(100% - 290px) -1em -1em)", @"inset(-1em calc(100% - 90px) -1em -1em)"]
          equals:[self elementsInPage].map(function(anElement) { return anElement.style.clipPath; })];
}

/*
    The view is 60 points wide and has 40 points of room. If the line wraps, the view has room on the next one.
*/
- (void)testAViewThatLeavesAClippedLineIsShownInFull
{
    var text = [self textWithString:@"a".repeat(25) lineBreakMode:CPLineBreakByClipping],
        view = [self viewWithSize:CGSizeMake(60.0, 10.0)];

    [self appendView:view toText:text];
    [self showText:text height:100.0];
    [self drawInPage];

    [self assert:textView same:[view superview]];
    [self assert:255.0 equals:[view frameOrigin].x];
    [self assert:@"inset(-1em calc(100% - 40px) -1em -1em)" equals:view._DOMElement.style.clipPath];

    [self inPage:function()
    {
        [textStorage addAttribute:CPParagraphStyleAttributeName
                            value:[self styleWithLineBreakMode:CPLineBreakByWordWrapping]
                            range:CPMakeRange(0, [textStorage length])];
    }];
    [self drawInPage];

    [self assert:textView same:[view superview]];
    [self assert:5.0 equals:[view frameOrigin].x];
    [self assert:@"" equals:view._DOMElement.style.clipPath];
}

// MARK: - Lines that move

/*
    An empty line is added after the first one, and then removed again. The text and the view further down stay in the
    page. They move at once, and are in the same place after they are drawn again.
*/
- (void)testWhatIsBelowAnAddedOrRemovedLineMovesWithItsLine
{
    var text = [self textWithString:@"one\ntwo\n" lineBreakMode:CPLineBreakByWordWrapping],
        view = [self viewWithSize:CGSizeMake(10.0, 10.0)],
        changes = [[CPMakeRange(4, 0), @"\n", 12.0], [CPMakeRange(4, 1), @"", 0.0]];

    [self appendView:view toText:text];
    [text appendAttributedString:[self textWithString:@"\nfour" lineBreakMode:CPLineBreakByWordWrapping]];
    [self showText:text height:100.0];
    [self drawInPage];

    var lastElement = [[self elementsInPage] lastObject],
        places = function() { return [parseFloat(lastElement.style.top), [view frameOrigin].y]; },
        firstPlaces = places();

    [self assert:@"four" equals:lastElement.textContent];

    changes.forEach(function(aChange, anIndex)
    {
        var expectedPlaces = firstPlaces.map(function(aTop) { return aTop + aChange[2]; });

        [self inPage:function() { [textStorage replaceCharactersInRange:aChange[0] withString:aChange[1]]; }];
        [self assert:expectedPlaces equals:places() message:@"change " + anIndex];

        [self drawInPage];
        [self assert:expectedPlaces equals:places() message:@"drawn after change " + anIndex];
    });

    // Each was added to the page once and never taken out of it.
    [lastElement, view._DOMElement].forEach(function(anElement)
    {
        [self assert:1 equals:textView._DOMElement.children.filter(function(aChild) { return aChild === anElement; }).length];
        [self assert:CPNotFound equals:textView._DOMElement.removedChildren.indexOf(anElement)];
    });
}

@end
