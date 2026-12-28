/*
 *  CPLayoutManager+Drawing.j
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
@import "CPLayoutManagerCore.j"
@import "_CPTextDecoration.j"

@class CPTextContainer

/*
    How the text is drawn: first its background and the selection, then the glyphs with their underlines and
    strikethroughs. The layout manager decides what is drawn in which attributes, and the lines draw it.

    There are two ways to draw the glyphs. A text view shows its own text with elements of the page. Any other view
    draws the text into its graphics context.
*/
@implementation CPLayoutManager (Drawing)

/* @ignore
    Returns whether a subclass overrides one of the methods that draw. Its text view then draws with a graphics
    context, see \c -[CPTextView displayRectIgnoringOpacity:inContext:].
*/
- (BOOL)_hasCustomDrawing
{
    var theClass = [self class];

    return [@selector(drawBackgroundForGlyphRange:atPoint:),
            @selector(drawGlyphsForGlyphRange:atPoint:),
            @selector(fillBackgroundRectArray:count:forCharacterRange:color:),
            @selector(underlineGlyphRange:underlineType:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:),
            @selector(drawUnderlineForGlyphRange:underlineType:baselineOffset:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:),
            @selector(strikethroughGlyphRange:strikethroughType:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:),
            @selector(drawStrikethroughForGlyphRange:strikethroughType:baselineOffset:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:)].some(function(aSelector)
            {
                return [theClass instanceMethodForSelector:aSelector] !== [CPLayoutManager instanceMethodForSelector:aSelector];
            });
}

/* @ignore
    Returns the graphics port into which the glyphs of a text container are drawn, or \c nil if they are shown with
    elements. The latter is so if its text view draws itself, with or without a graphics context of its own, and if
    nothing draws at the moment.
*/
- (CGContext)_graphicsPortForTextContainer:(CPTextContainer)aTextContainer
{
    return [[aTextContainer textView] _ownsCurrentGraphicsContext] ? nil : [[CPGraphicsContext currentContext] graphicsPort];
}

// MARK: -
// MARK: The attributes that are drawn

/* @ignore
    Returns the attributes that a character is drawn with: those of the text storage, and in their place or in addition
    the temporary ones.
    @param aRange returns a range of characters with the same attributes. May be \c nil.
*/
- (CPDictionary)_drawingAttributesAtIndex:(unsigned)anIndex effectiveRange:(CPRange)aRange
{
    var storedRange = CPMakeRange(anIndex, 1),
        attributes = [_textStorage attributesAtIndex:anIndex effectiveRange:storedRange],
        temporaryRange = CPMakeRangeCopy(storedRange),
        temporaryAttributes = [self temporaryAttributesAtCharacterIndex:anIndex effectiveRange:temporaryRange];

    temporaryAttributes = [self _sendDelegateShouldUseTemporaryAttributes:temporaryAttributes
                                                         atCharacterIndex:anIndex
                                                           effectiveRange:temporaryRange];

    if (aRange)
    {
        var range = CPIntersectionRange(storedRange, temporaryRange);

        // A delegate or a subclass can return a range without the character. The drawing would not get past it.
        if (!CPLocationInRange(anIndex, range))
            range = CPMakeRange(anIndex, 1);

        _CPReturnRangeByReference(range, aRange);
    }

    if ([temporaryAttributes count])
    {
        attributes = [attributes copy];
        [attributes addEntriesFromDictionary:temporaryAttributes];
    }

    return attributes;
}

/* @ignore
    Returns the background color that the character at the beginning of a range is drawn with, or \c nil.
    @param aRange returns the characters from there on that have the same one
*/
- (CPColor)_backgroundColorAtStartOfRange:(CPRange)rangeLimit effectiveRange:(CPRange)aRange
{
    var range = CPMakeRange(0, 0),
        color = [[self _drawingAttributesAtIndex:rangeLimit.location effectiveRange:range] objectForKey:CPBackgroundColorAttributeName],
        end = CPMaxRange(range);

    while (end < CPMaxRange(rangeLimit))
    {
        var nextColor = [[self _drawingAttributesAtIndex:end effectiveRange:range] objectForKey:CPBackgroundColorAttributeName];

        if (nextColor !== color && ![nextColor isEqual:color])
            break;

        end = CPMaxRange(range);
    }

    _CPReturnRangeByReference(CPMakeRange(rangeLimit.location, MIN(end, CPMaxRange(rangeLimit)) - rangeLimit.location), aRange);

    return color;
}

// MARK: -
// MARK: Background and selection

/*!
    Draws what is behind the glyphs: first the background color of the text, then the highlight of the selection.
    A text view sends this message before \c -drawGlyphsForGlyphRange:atPoint:.

    A subclass can override this method to draw something more or something else, but not to change the layout. It
    draws into the current graphics context, which has the coordinate system of the view that draws. To change only the
    shape or the color of the backgrounds, override \c -fillBackgroundRectArray:count:forCharacterRange:color:.
    @param aRange the range of the glyphs, all of them in one text container
    @param aPoint the origin of the text container in the coordinate system of the view

    2026-12-25: Problem: a subclass could not change the background or the selection. Cause: this method was empty and
    nothing sent it. The element of the text had the background color, and the text view drew the selection itself.
*/
- (void)drawBackgroundForGlyphRange:(CPRange)aRange atPoint:(CGPoint)aPoint
{
    [self _ensureLayout];

    var container = [self textContainerForGlyphAtIndex:aRange.location effectiveRange:nil],
        charRange = CPIntersectionRange([self characterRangeForGlyphRange:aRange actualGlyphRange:nil], CPMakeRange(0, [_textStorage length]));

    [self _drawBackgroundColorsInCharacterRange:charRange inTextContainer:container atPoint:aPoint];
    [self _drawSelectionInCharacterRange:charRange inTextContainer:container atPoint:aPoint];
}

/* @ignore
    Draws the background colors of the characters in a range.
*/
- (void)_drawBackgroundColorsInCharacterRange:(CPRange)charRange inTextContainer:(CPTextContainer)aTextContainer atPoint:(CGPoint)aPoint
{
    var location = charRange.location;

    while (location < CPMaxRange(charRange))
    {
        var coloredRange = CPMakeRange(0, 0),
            color = [self _backgroundColorAtStartOfRange:CPMakeRange(location, CPMaxRange(charRange) - location) effectiveRange:coloredRange];

        if (color)
            [self _fillBackgroundOfCharacterRange:coloredRange
                     withinSelectedCharacterRange:CPMakeRange(CPNotFound, 0)
                                  inTextContainer:aTextContainer
                                          atPoint:aPoint
                                            color:color];

        location = CPMaxRange(coloredRange);
    }
}

/* @ignore
    Draws the highlight of the characters in a range that are selected. Only a text view has a selection.
*/
- (void)_drawSelectionInCharacterRange:(CPRange)charRange inTextContainer:(CPTextContainer)aTextContainer atPoint:(CGPoint)aPoint
{
    var textView = [aTextContainer textView];

    if (!textView)
        return;

    var selectedRange = [textView selectedRange],
        drawnRange = CPIntersectionRange(selectedRange, charRange);

    if (drawnRange.length)
        [self _fillBackgroundOfCharacterRange:drawnRange
                 withinSelectedCharacterRange:selectedRange
                              inTextContainer:aTextContainer
                                      atPoint:aPoint
                                        color:[textView _selectionHighlightColor]];
}

/* @ignore
    Fills the rectangles of characters, see
    \c -rectArrayForCharacterRange:withinSelectedCharacterRange:inTextContainer:rectCount:.
*/
- (void)_fillBackgroundOfCharacterRange:(CPRange)charRange
           withinSelectedCharacterRange:(CPRange)selectedCharRange
                        inTextContainer:(CPTextContainer)aTextContainer
                                atPoint:(CGPoint)aPoint
                                  color:(CPColor)aColor
{
    var context = [CPGraphicsContext currentContext],
        rects = [self rectArrayForCharacterRange:charRange
                    withinSelectedCharacterRange:selectedCharRange
                                 inTextContainer:aTextContainer
                                       rectCount:nil];

    // A line end has no width. On an empty line there is nothing to fill then.
    rects = rects.filter(function(aRect) { return CGRectGetWidth(aRect) > 0.0; })
                 .map(function(aRect) { return CGRectOffset(aRect, aPoint.x, aPoint.y); });

    if (!rects.length || !aColor)
        return;

    [context saveGraphicsState];

    if (context)
        [aColor set];

    [self fillBackgroundRectArray:rects count:rects.length forCharacterRange:charRange color:aColor];
    [context restoreGraphicsState];
}

/*!
    Fills rectangles behind the text with a color. \c -drawBackgroundForGlyphRange:atPoint: sends this message for
    each background color of the text, and for the selection.

    Do not send this message yourself, but override this method to fill another shape, or with another color. The color
    is already set in the current graphics context. If you set another one there, restore the first before you return.
    @param rectArray the rectangles, in the coordinate system of the view
    @param rectCount the number of rectangles
    @param charRange the characters that the rectangles belong to
    @param aColor the color
*/
- (void)fillBackgroundRectArray:(CPArray)rectArray count:(unsigned)rectCount forCharacterRange:(CPRange)charRange color:(CPColor)aColor
{
    var context = [CPGraphicsContext currentContext];

    if (context)
        CGContextFillRects([context graphicsPort], rectArray, rectCount);

    // A text view has a graphics context only for a subclass that draws something itself.
    else
        [[[self textContainerForGlyphAtIndex:charRange.location effectiveRange:nil] textView] _fillBackgroundRectArray:rectArray count:rectCount color:aColor];
}

// MARK: -
// MARK: Glyphs

/*!
    Draws glyphs, with their underlines and strikethroughs, and attachments into the current graphics context. No text
    view is necessary: any view can draw a text in its \c -drawRect: with a text storage, a layout manager and a text
    container. A text view sends this message after \c -drawBackgroundForGlyphRange:atPoint:.

    A subclass can override this method to draw something more or something else, but not to change the layout. A text
    view shows its own letters with elements of the page, not in the graphics context. There, what a subclass draws
    into the context is behind the letters, also after it has sent this message to super.

    The canvas of a graphics context has limits that the elements do not have. It shows an attachment only if that is
    an image, and only after the image has loaded. Text whose \c CPLigatureAttributeName is 2, for all ligatures, has
    the usual ones, and an underline has no gaps where letters reach down through it.
    @param aRange the range of the glyphs, all of them in one text container
    @param aPoint the origin of the text container in the coordinate system of the view

    2026-12-25: Problem: without a text view, this method raised an exception. If another view drew the text of a text
    view, that view stayed empty. Cause: the letters were always elements of the text view, and the graphics context
    was not used.
*/
- (void)drawGlyphsForGlyphRange:(CPRange)aRange atPoint:(CGPoint)aPoint
{
    [self _ensureLayout];

    var lineFragments = [_lineFragments _objectsAroundGlyphRange:aRange];

    if (!lineFragments.length)
        return;

    if (![self _graphicsPortForTextContainer:[lineFragments[0] textContainer]])
    {
        lineFragments.forEach(function(aFragment)
        {
            [aFragment showGlyphsInRange:aRange inTextView:[[aFragment textContainer] textView] atPoint:aPoint];
        });

        lineFragments = [self _lineFragmentsInViewWithGlyphRange:aRange];
    }

    lineFragments.forEach(function(aFragment)
    {
        [self _drawGlyphsOfLineFragment:aFragment inGlyphRange:aRange atPoint:aPoint];
    });
}

/* @ignore
    Draws the glyphs of a line fragment that are in aRange. Glyphs with the same attributes are drawn together. An
    ellipsis has the attributes of the first glyph that it stands for.
*/
- (void)_drawGlyphsOfLineFragment:(_CPLineFragment)aFragment inGlyphRange:(CPRange)aRange atPoint:(CGPoint)aPoint
{
    var drawnRange = CPIntersectionRange(CPIntersectionRange(aRange, [aFragment range]), CPMakeRange(0, [_textStorage length])),
        end = CPMaxRange(drawnRange),
        location = [aFragment indexOfShownGlyphFromIndex:drawnRange.location];

    while (location < end)
    {
        var effectiveRange = CPMakeRange(0, 0),
            attributes = [self _drawingAttributesAtIndex:location effectiveRange:effectiveRange],
            glyphRange = CPMakeRange(location, MIN(CPMaxRange(effectiveRange), end) - location);

        [self _drawGlyphsInRange:glyphRange withAttributes:attributes ofLineFragment:aFragment atPoint:aPoint];

        location = [aFragment indexOfShownGlyphFromIndex:CPMaxRange(glyphRange)];
    }
}

/* @ignore
    Draws glyphs of a line fragment that all have the same attributes: the letters, and then their underline and their
    strikethrough. In a text view the letters are there already, and only get their temporary color and shadow.
*/
- (void)_drawGlyphsInRange:(CPRange)aRange withAttributes:(CPDictionary)someAttributes ofLineFragment:(_CPLineFragment)aFragment atPoint:(CGPoint)aPoint
{
    var graphicsPort = [self _graphicsPortForTextContainer:[aFragment textContainer]],
        underlineStyle = [someAttributes objectForKey:CPUnderlineStyleAttributeName],
        strikethroughStyle = [someAttributes objectForKey:CPStrikethroughStyleAttributeName];

    if (graphicsPort)
        [aFragment drawGlyphsInRange:aRange withAttributes:someAttributes atPoint:aPoint inGraphicsPort:graphicsPort];
    else
        [aFragment addTemporaryColor:[someAttributes objectForKey:CPForegroundColorAttributeName]
                              shadow:[someAttributes objectForKey:CPShadowAttributeName]
                        inGlyphRange:aRange];

    if (underlineStyle)
        [self underlineGlyphRange:aRange
                    underlineType:underlineStyle
                 lineFragmentRect:CGRectMakeCopy([aFragment fragmentRect])
           lineFragmentGlyphRange:CPMakeRangeCopy([aFragment range])
                  containerOrigin:aPoint];

    if (strikethroughStyle)
        [self strikethroughGlyphRange:aRange
                    strikethroughType:strikethroughStyle
                     lineFragmentRect:CGRectMakeCopy([aFragment fragmentRect])
               lineFragmentGlyphRange:CPMakeRangeCopy([aFragment range])
                      containerOrigin:aPoint];
}

// MARK: -
// MARK: Underlines and strikethroughs

/*!
    Underlines glyphs. \c -drawGlyphsForGlyphRange:atPoint: sends this message for each range of glyphs with the same
    attributes, if they have the attribute \c CPUnderlineStyleAttributeName.

    This method finds out which of the glyphs have a line below them, and sends
    \c -drawUnderlineForGlyphRange:underlineType:baselineOffset:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:
    for each range of them. White space at the start and at the end of a line has no underline. If the style is by
    word, no white space has.

    A subclass can override this method to underline other glyphs. To change how the line looks, override the method
    that draws it.
    @param glyphRange the range of the glyphs, all of them on one line
    @param underlineVal the style. A subclass can define styles of its own.
    @param lineRect the line fragment rectangle, see \c -lineFragmentRectForGlyphAtIndex:effectiveRange:
    @param lineGlyphRange the range of all glyphs on the line
    @param containerOrigin the origin of the text container in the coordinate system of the view

    2026-12-25: Problem: a subclass could not change the underlines or the strikethrough, nor define a style of its
    own. Cause: the four methods that draw them were missing. The lines were part of the element of the text.
*/
- (void)underlineGlyphRange:(CPRange)glyphRange underlineType:(CPUnderlineStyle)underlineVal lineFragmentRect:(CGRect)lineRect lineFragmentGlyphRange:(CPRange)lineGlyphRange containerOrigin:(CGPoint)containerOrigin
{
    var ranges = [self _rangesInGlyphRange:glyphRange withLineStyle:underlineVal lineFragmentGlyphRange:lineGlyphRange];

    for (var i = 0; i < ranges.length; i++)
        [self drawUnderlineForGlyphRange:ranges[i]
                           underlineType:underlineVal & ~CPUnderlineStyleByWord
                          baselineOffset:[[_lineFragments _objectWithGlyphAtIndex:ranges[i].location] depthOfGlyphsInRange:ranges[i]] || 0.0
                        lineFragmentRect:lineRect
                  lineFragmentGlyphRange:lineGlyphRange
                         containerOrigin:containerOrigin];
}

/*!
    Draws the line below glyphs. The line has the color of the attribute \c CPUnderlineColorAttributeName, or that of
    the text if there is none.

    \c -underlineGlyphRange:underlineType:lineFragmentRect:lineFragmentGlyphRange:containerOrigin: sends this message.
    You rarely send it yourself. A subclass can override it to draw another line into the current graphics context,
    which has the coordinate system of the view that draws. In a text view, what it draws there is behind the letters.
    The baseline is at the location of the first glyph, see \c -locationForGlyphAtIndex:.
    @param glyphRange the range of the glyphs, all of them on one line
    @param underlineVal the style, without \c CPUnderlineStyleByWord. For a style that is not one of the text system,
    this method draws nothing.
    @param baselineOffset the distance from the bottom of the bounding box of the glyphs to their baseline
    @param lineRect the line fragment rectangle, see \c -lineFragmentRectForGlyphAtIndex:effectiveRange:
    @param lineGlyphRange the range of all glyphs on the line
    @param containerOrigin the origin of the text container in the coordinate system of the view
*/
- (void)drawUnderlineForGlyphRange:(CPRange)glyphRange underlineType:(CPUnderlineStyle)underlineVal baselineOffset:(float)baselineOffset lineFragmentRect:(CGRect)lineRect lineFragmentGlyphRange:(CPRange)lineGlyphRange containerOrigin:(CGPoint)containerOrigin
{
    // The line begins just below the baseline, however deep the glyphs are.
    [self _drawDecoration:[_CPTextDecoration underlineWithStyle:underlineVal] inGlyphRange:glyphRange atPoint:containerOrigin];
}

/*!
    Strikes glyphs through, if they have the attribute \c CPStrikethroughStyleAttributeName. This method works like
    \c -underlineGlyphRange:underlineType:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:, and sends
    \c -drawStrikethroughForGlyphRange:strikethroughType:baselineOffset:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:.
    @param glyphRange the range of the glyphs, all of them on one line
    @param strikethroughVal the style. A subclass can define styles of its own.
    @param lineRect the line fragment rectangle, see \c -lineFragmentRectForGlyphAtIndex:effectiveRange:
    @param lineGlyphRange the range of all glyphs on the line
    @param containerOrigin the origin of the text container in the coordinate system of the view
*/
- (void)strikethroughGlyphRange:(CPRange)glyphRange strikethroughType:(CPUnderlineStyle)strikethroughVal lineFragmentRect:(CGRect)lineRect lineFragmentGlyphRange:(CPRange)lineGlyphRange containerOrigin:(CGPoint)containerOrigin
{
    var ranges = [self _rangesInGlyphRange:glyphRange withLineStyle:strikethroughVal lineFragmentGlyphRange:lineGlyphRange];

    for (var i = 0; i < ranges.length; i++)
        [self drawStrikethroughForGlyphRange:ranges[i]
                           strikethroughType:strikethroughVal & ~CPUnderlineStyleByWord
                              baselineOffset:[[_lineFragments _objectWithGlyphAtIndex:ranges[i].location] strikethroughOffsetOfGlyphsInRange:ranges[i]] || 0.0
                            lineFragmentRect:lineRect
                      lineFragmentGlyphRange:lineGlyphRange
                             containerOrigin:containerOrigin];
}

/*!
    Draws the line through glyphs. The line has the color of the attribute \c CPStrikethroughColorAttributeName, or
    that of the text if there is none.

    A subclass can override this method like
    \c -drawUnderlineForGlyphRange:underlineType:baselineOffset:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:.
    @param glyphRange the range of the glyphs, all of them on one line
    @param strikethroughVal the style, without \c CPUnderlineStyleByWord. For a style that is not one of the text
    system, this method draws nothing.
    @param baselineOffset the distance from the baseline up to the line
    @param lineRect the line fragment rectangle, see \c -lineFragmentRectForGlyphAtIndex:effectiveRange:
    @param lineGlyphRange the range of all glyphs on the line
    @param containerOrigin the origin of the text container in the coordinate system of the view
*/
- (void)drawStrikethroughForGlyphRange:(CPRange)glyphRange strikethroughType:(CPUnderlineStyle)strikethroughVal baselineOffset:(float)baselineOffset lineFragmentRect:(CGRect)lineRect lineFragmentGlyphRange:(CPRange)lineGlyphRange containerOrigin:(CGPoint)containerOrigin
{
    [self _drawDecoration:[_CPTextDecoration strikethroughWithStyle:strikethroughVal offset:baselineOffset] inGlyphRange:glyphRange atPoint:containerOrigin];
}

/* @ignore
    Returns the ranges in aRange that an underline or a strikethrough with this style covers.
*/
- (CPArray)_rangesInGlyphRange:(CPRange)aRange withLineStyle:(CPUnderlineStyle)aStyle lineFragmentGlyphRange:(CPRange)lineRange
{
    var string = [_textStorage string],
        text = [string substringWithRange:aRange],
        ranges = [];

    if (aStyle & CPUnderlineStyleByWord)
    {
        var words = /\S+/g,
            word;

        while ((word = words.exec(text)))
            ranges.push(CPMakeRange(aRange.location + word.index, word[0].length));

        return ranges;
    }

    // The white space at an end of the range is at the end of the line if there is nothing else between the two.
    var startsLine = !/\S/.test(string.substring(lineRange.location, aRange.location)),
        endsLine = !/\S/.test(string.substring(CPMaxRange(aRange), CPMaxRange(lineRange))),
        start = startsLine ? text.length - text.trimStart().length : 0,
        end = endsLine ? text.trimEnd().length : text.length;

    if (start < end)
        ranges.push(CPMakeRange(aRange.location + start, end - start));

    return ranges;
}

/* @ignore
    Draws an underline or a strikethrough of the glyphs in aRange, which are on one line. It has the color that the
    first glyph has for this line. In a text view, the line becomes a part of the elements that show the glyphs.
*/
- (void)_drawDecoration:(_CPTextDecoration)aDecoration inGlyphRange:(CPRange)aRange atPoint:(CGPoint)aPoint
{
    if (![aDecoration hasLine])
        return;

    var lineFragment = [_lineFragments _objectWithGlyphAtIndex:aRange.location];

    if (!lineFragment)
        return;

    var attributes = [self _drawingAttributesAtIndex:aRange.location effectiveRange:nil],
        graphicsPort = [self _graphicsPortForTextContainer:[lineFragment textContainer]];

    [aDecoration setColor:[attributes objectForKey:[aDecoration colorAttributeName]]];

    if (graphicsPort)
        [lineFragment drawDecoration:aDecoration inGlyphRange:aRange withAttributes:attributes atPoint:aPoint inGraphicsPort:graphicsPort];
    else
        [lineFragment addDecoration:aDecoration inGlyphRange:aRange];
}

// MARK: -
// MARK: Drawing in a text view

/* @ignore
    The text view sends this message before it has whole lines of text drawn, and
    \c -_endDrawingLinesInGlyphRange: afterwards. Every time, the messages for the underlines and the strikethrough
    say anew which lines there are. A line that is not drawn again disappears. The same goes for the temporary colors
    and shadows.
*/
- (void)_beginDrawingLinesInGlyphRange:(CPRange)aRange
{
    [[self _lineFragmentsInViewWithGlyphRange:aRange] makeObjectsPerformSelector:@selector(removeDecorationsAndColors)];
}

/* @ignore
    Shows the lines and the temporary colors that were drawn since \c -_beginDrawingLinesInGlyphRange:.
*/
- (void)_endDrawingLinesInGlyphRange:(CPRange)aRange
{
    [[self _lineFragmentsInViewWithGlyphRange:aRange] makeObjectsPerformSelector:@selector(updateDecorationsAndColors)];
}

/* @ignore
    Returns the line fragments with glyphs in aRange that are in view. The text of the others may not be in the page yet,
    see \c -[_CPLineFragment showGlyphsInRange:inTextView:atPoint:]. When a text view is scrolled, it is drawn again.
*/
- (CPArray)_lineFragmentsInViewWithGlyphRange:(CPRange)aRange
{
    return [_lineFragments _objectsAroundGlyphRange:aRange].filter(function(aFragment)
    {
        var textView = [[aFragment textContainer] textView];

        return CPIntersectionRange([aFragment range], aRange).length > 0 &&
               (!textView || CGRectIntersectsRect([textView exposedRect], [aFragment fragmentRect]));
    });
}

@end
