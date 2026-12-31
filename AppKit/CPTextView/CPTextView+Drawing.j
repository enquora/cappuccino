/*
 *  CPTextView+Drawing.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-26.
 *  Copyright David Richardson 2026.
 *  Based on original work by
 *  Daniel Boehringer on 27/12/2013.
 *  Copyright Daniel Boehringer 2013.
 *  Extensive code formatting and review by Andrew Hankinson
 *  Emmanuel Maillard on 27/02/2010.
 *  Copyright Emmanuel Maillard 2010.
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

@import "CGContext.j"
@import "CPGraphicsContext.j"
@import "CPTextViewCore.j"
@import "_CPTextBackgroundBox.j"

/*
    What a text view draws: the text with its background and the selection, which it leaves to the layout manager, and
    the insertion point.
*/
@implementation CPTextView (Drawing)

// MARK: -
// MARK: Drawing the text

/* @ignore
    Completes the layout of invalidated text before any view is drawn. Layout can
    change the height of the text view, and marks the entire view for display.

    Notifies the input context that the coordinates of characters may have
    changed. Every change of the text or its layout causes this message.
*/
- (void)layoutSubviews
{
    [super layoutSubviews];

    [_layoutManager ensureLayoutForTextContainer:_textContainer];
    [[self inputContext] invalidateCharacterCoordinates];
}

- (void)displayRectIgnoringOpacity:(CGRect)aRect inContext:(CPGraphicsContext)aGraphicsContext
{
    /*
        A text view draws with elements, and needs no canvas. A canvas has a maximum size, and a text view can be
        taller. Only a layout manager that draws something itself needs one. The canvas stays, so it is also used if
        the text view gets another layout manager.

        The rectangle is cleared and drawn again. Its edges lie on whole points, because a pixel that is only partly
        in it would become paler each time the insertion point blinks.
    */
    if (_graphicsContext || [_layoutManager _hasCustomDrawing])
        [super displayRectIgnoringOpacity:CGRectIntegral(aRect) inContext:aGraphicsContext];
    else if (![self isHidden])
        [self drawRect:aRect];
}

/* @ignore
    Returns whether the current graphics context is that of the text view. A text view that needs no canvas has none, and
    there is no current one while it draws. If the context belongs to another view, that view draws the text for itself.
*/
- (BOOL)_ownsCurrentGraphicsContext
{
    return [CPGraphicsContext currentContext] === _graphicsContext;
}

- (void)drawRect:(CGRect)aRect
{
    if (!CPDOMAvailable)
        return;

    [self _drawTextInRect:aRect];

    if ([self shouldDrawInsertionPoint])
    {
        [self updateInsertionPointStateAndRestartTimer:NO];
        [self drawInsertionPointInRect:[_caret rect] color:_insertionPointColor turnedOn:[_caret isTurnedOn]];
    }
    else
        [_caret hide];
}

/* @ignore
    Has the layout manager draw the text in a rectangle: first the background and the selection, then the glyphs. It
    always draws whole lines, because a subclass can draw where a line has no glyph, for example at its end.
*/
- (void)_drawTextInRect:(CGRect)aRect
{
    _usedBackgroundBoxCount = 0;

    if (_layoutManager)
    {
        var context = [CPGraphicsContext currentContext],
            exposedRect = [self exposedRect],
            offsetX = -_textContainerOrigin.x,
            offsetY = -_textContainerOrigin.y,

            // Every pass draws all boxes in view. In a graphics context, what is outside of the rectangle stays.
            backgroundRect = context ? CGRectIntersection(aRect, exposedRect) : exposedRect,
            backgroundRange = [_layoutManager _rangeOfLinesInRect:CGRectOffset(backgroundRect, offsetX, offsetY) inTextContainer:_textContainer],
            glyphRange = [_layoutManager _rangeOfLinesInRect:CGRectOffset(aRect, offsetX, offsetY) inTextContainer:_textContainer];

        // A line can be higher than the rectangle. A translucent color would be drawn there a second time.
        if (context)
            CGContextClipToRect([context graphicsPort], aRect);

        if (backgroundRange.length)
            [_layoutManager drawBackgroundForGlyphRange:backgroundRange atPoint:_textContainerOrigin];

        if (glyphRange.length)
        {
            [_layoutManager _beginDrawingLinesInGlyphRange:glyphRange];
            [_layoutManager drawGlyphsForGlyphRange:glyphRange atPoint:_textContainerOrigin];
            [_layoutManager _endDrawingLinesInGlyphRange:glyphRange];
        }
    }

    // The boxes that are left over from the last pass.
    for (var i = _usedBackgroundBoxCount; i < _backgroundBoxes.length; i++)
        [_backgroundBoxes[i] removeFromTextView];

    _backgroundBoxes.length = _usedBackgroundBoxCount;
}

/* @ignore
    Fills rectangles behind the text without a graphics context. The boxes of the last pass are used again.
*/
- (void)_fillBackgroundRectArray:(CPArray)rectArray count:(unsigned)rectCount color:(CPColor)aColor
{
    for (var i = 0; i < rectCount; i++, _usedBackgroundBoxCount++)
    {
        if (_usedBackgroundBoxCount === _backgroundBoxes.length)
            _backgroundBoxes.push([[_CPTextBackgroundBox alloc] initWithTextView:self]);

        [_backgroundBoxes[_usedBackgroundBoxCount] setRect:rectArray[i] color:aColor];
    }
}

/* @ignore
    Returns the color behind the selected text. It is another one while the text view does not have the focus.
*/
- (CPColor)_selectionHighlightColor
{
    return [self _isFocused] ? [_selectedTextAttributes objectForKey:CPBackgroundColorAttributeName] : [CPColor _selectedTextBackgroundColorUnfocussed];
}

// MARK: -
// MARK: Drawing the insertion point

- (BOOL)shouldDrawInsertionPoint
{
    if (![self isEditable])
        return NO;

    return (_selectionRange.length === 0 && [self _isFocused] && !_placeholderString);
}

- (void)updateInsertionPointStateAndRestartTimer:(BOOL)flag
{
    if (_selectionRange.length)
        [_caret hide];

    [_caret setRect:[self _caretRect]];

    if (flag)
        [_caret startBlinking];
}

- (void)drawInsertionPointInRect:(CGRect)aRect color:(CPColor)aColor turnedOn:(BOOL)flag
{
    [_caret setRect:aRect];
    [_caret setColor:_insertionPointColor];
    [_caret setVisible:flag];
}

/* @ignore
    Returns the rectangle in which the insertion point is drawn. Beside a character it begins at the top of the
    character, and is 2 points higher than the size of its font.

    FIXME: The text container inset is missing on the empty last line, and in an empty text its width.
*/
- (CGRect)_caretRect
{
    if (![_layoutManager numberOfCharacters])
    {
        var typingFont = [_typingAttributes objectForKey:CPFontAttributeName] || [self font];

        // Like the empty line after text, the insertion point starts inside the line fragment padding.
        return CGRectMake(MAX(1.0, [_textContainer lineFragmentPadding]), ([typingFont ascender] - [typingFont descender]) * 0.5 + _textContainerOrigin.y, 1, [typingFont size]);
    }

    var location = _selectionRange.location,
        rect = [self _insertionPointRectAtLocation:location];

    if ([self _isOnEmptyLastLineAtLocation:location])
    {
        // At least 1 point in, so that the insertion point can be seen without padding.
        rect.origin.x = MAX(1.0, rect.origin.x);

        return rect;
    }

    var index = [self _indexOfLaidOutCharacterAtLocation:location],
        font = [_textStorage attribute:CPFontAttributeName atIndex:index effectiveRange:nil] || [self font];

    // On a line with a larger font or an image, the character begins below the top of the line. A character that is
    // higher than the maximum line height begins above the line.
    rect.origin.y += [_layoutManager _characterOffsetAtLocation:index];
    rect.size.width = MAX(1.0, rect.size.width);
    rect.size.height = MAX(1.0, [font size]) + 2;

    return CGRectOffset(rect, _textContainerOrigin.x, _textContainerOrigin.y);
}

@end
