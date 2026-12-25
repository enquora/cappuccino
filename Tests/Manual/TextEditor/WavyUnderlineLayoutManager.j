/*
 * WavyUnderlineLayoutManager.j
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
    The measures of a wave, in points: how far it is below the baseline of the
    text, and the approximate length of each of its arcs.
*/
var WavyUnderlineDistance  = 3.5,
    WavyUnderlineArcLength = 3.0;


/*!
    Draws single underlines as waves.

    A layout manager places the text of a text view on its lines, and draws
    it. For underlined text, it first finds out which letters have a line
    below them, and then sends itself a message to draw each line. This class
    overrides only the second step, so white space at the ends of a line and
    underlines by word are taken care of.

    To use it, give it to the text container of a text view with
    replaceLayoutManager:. The text view keeps its text and its selection.
*/
@implementation WavyUnderlineLayoutManager : CPLayoutManager

/*!
    Draws a wave below glyphs of one line that have the same attributes. Every
    style other than the plain single line is left to the superclass.

    The baseline is at the location of the first glyph, which is relative to
    the rectangle of the line. That rectangle is relative to the text
    container, and containerOrigin says where the container is in the text
    view.

    The wave has the colour of the underline. Without one, it has the colour
    of the text.
*/
- (void)drawUnderlineForGlyphRange:(CPRange)glyphRange underlineType:(CPUnderlineStyle)underlineVal baselineOffset:(float)baselineOffset lineFragmentRect:(CGRect)lineRect lineFragmentGlyphRange:(CPRange)lineGlyphRange containerOrigin:(CGPoint)containerOrigin
{
    if (underlineVal !== CPUnderlineStyleSingle)
    {
        [super drawUnderlineForGlyphRange:glyphRange
                            underlineType:underlineVal
                           baselineOffset:baselineOffset
                         lineFragmentRect:lineRect
                   lineFragmentGlyphRange:lineGlyphRange
                          containerOrigin:containerOrigin];
        return;
    }

    var firstGlyph = glyphRange.location,
        textContainer = [self textContainerForGlyphAtIndex:firstGlyph effectiveRange:nil],
        glyphRect = [self boundingRectForGlyphRange:glyphRange inTextContainer:textContainer],
        baseline = CGRectGetMinY(lineRect) + [self locationForGlyphAtIndex:firstGlyph].y,
        x = containerOrigin.x + CGRectGetMinX(glyphRect),
        y = containerOrigin.y + baseline + WavyUnderlineDistance,
        width = CGRectGetWidth(glyphRect),
        numberOfArcs = Math.max(1, Math.round(width / WavyUnderlineArcLength)),
        arcLength = width / numberOfArcs,
        wave = [CPBezierPath bezierPath];

    [wave moveToPoint:CGPointMake(x, y)];

    // The arcs go up and down in turn.
    for (var i = 0; i < numberOfArcs; i++, x += arcLength)
    {
        var controlPoint = CGPointMake(x + arcLength / 2.0, y + (i % 2 ? 2.0 : -2.0));

        [wave curveToPoint:CGPointMake(x + arcLength, y) controlPoint1:controlPoint controlPoint2:controlPoint];
    }

    var textStorage = [self textStorage],
        color = [textStorage attribute:CPUnderlineColorAttributeName atIndex:firstGlyph effectiveRange:nil] ||
                [textStorage attribute:CPForegroundColorAttributeName atIndex:firstGlyph effectiveRange:nil] ||
                [CPColor textColor],
        context = [CPGraphicsContext currentContext];

    [context saveGraphicsState];
    [color set];
    [wave stroke];
    [context restoreGraphicsState];
}

@end
