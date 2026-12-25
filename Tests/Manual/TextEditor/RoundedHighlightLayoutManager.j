/*
 * RoundedHighlightLayoutManager.j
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


/*
    The radius of the corners, in points.
*/
var RoundedHighlightRadius = 6.0;


/*!
    Draws highlighted text and selected text with round corners.

    A layout manager places the text of a text view on its lines, and draws
    it. A subclass can change how the text is drawn. This one overrides a
    single method, which fills the areas behind the text: the background
    colours of the text, and the selection.

    To use it, give it to the text container of a text view with
    replaceLayoutManager:. The text view keeps its text and its selection.
*/
@implementation RoundedHighlightLayoutManager : CPLayoutManager

/*!
    Fills an area behind the text. The area has one rectangle for each line.

    The layout manager has already set the colour. The text view is drawn
    again for each change, and only the part that has changed, so this method
    does not have to remember anything.

    A corner is never larger than half of the rectangle, which can be as
    narrow as a single letter.
*/
- (void)fillBackgroundRectArray:(CPArray)rectArray count:(unsigned)rectCount forCharacterRange:(CPRange)charRange color:(CPColor)aColor
{
    for (var i = 0; i < rectCount; i++)
    {
        var rect = rectArray[i],
            radius = Math.min(RoundedHighlightRadius, CGRectGetWidth(rect) / 2.0, CGRectGetHeight(rect) / 2.0);

        [[CPBezierPath bezierPathWithRoundedRect:rect xRadius:radius yRadius:radius] fill];
    }
}

@end
