/*
 * PreviewView.j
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


/*!
    Draws the part of a text that is visible in a text view.

    A layout manager can draw its text into any view, not only into a text
    view. It draws into the current graphics context, which a view has while
    it is in its drawRect:. This view uses the layout manager of the text
    view, so both show the same lines, but the text here cannot be selected or
    edited.

    An application can draw a text without any text view in the same way. It
    needs a text storage with the text, a layout manager, and a text container
    with the size of the area for the text.
*/
@implementation PreviewView : CPView
{
    CPTextView  _textView;
}

- (id)initWithTextView:(CPTextView)aTextView
{
    if (self = [super initWithFrame:[aTextView visibleRect]])
        _textView = aTextView;

    return self;
}

/*!
    Draws the background of the text view, and then the text.

    The layout manager places the text in the coordinates of the text
    container. The two drawing messages take the point at which the container
    begins in this view. In the text view, that is the origin of the text
    container. Here, the part of the text view that is scrolled out of view is
    left out.
*/
- (void)drawRect:(CGRect)aRect
{
    var layoutManager = [_textView layoutManager],
        visibleOrigin = [_textView visibleRect].origin,
        containerOrigin = [_textView textContainerOrigin],
        x = containerOrigin.x - visibleOrigin.x,
        y = containerOrigin.y - visibleOrigin.y,
        glyphRange = [layoutManager glyphRangeForBoundingRect:CGRectOffset([self bounds], -x, -y) inTextContainer:[_textView textContainer]];

    [[_textView backgroundColor] set];
    [CPBezierPath fillRect:[self bounds]];

    [layoutManager drawBackgroundForGlyphRange:glyphRange atPoint:CGPointMake(x, y)];
    [layoutManager drawGlyphsForGlyphRange:glyphRange atPoint:CGPointMake(x, y)];
}

@end
