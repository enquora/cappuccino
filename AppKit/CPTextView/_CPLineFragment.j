/*
 *  _CPLineFragment.j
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

@import <Foundation/CPArray.j>
@import <Foundation/CPObject.j>
@import <Foundation/CPRange.j>

@import "CGContext.j"
@import "CGGeometry.j"
@import "CPColor.j"
@import "CPImage.j"
@import "CPShadow.j"
@import "CPText.j"
@import "CPTextAttachment.j"
@import "CPTextStorage.j"
@import "_CPTextDecoration.j"
@import "_CPTextRun.j"
@import "_CPTextRunElement.j"

@class CPTextContainer
@class CPTextView

/* @ignore
    Finds lines and runs by their glyphs. The array holds objects with a glyph range, in the order of the text. No two
    ranges overlap.
*/
@implementation CPArray (_CPGlyphRangeSearching)

/* @ignore
    Returns the index of the object that has the glyph at anIndex, or \c CPNotFound if there is none.
*/
- (int)_indexOfObjectWithGlyphAtIndex:(unsigned)anIndex
{
    var first = 0,
        last = self.length - 1;

    while (first <= last)
    {
        var middle = FLOOR((first + last) / 2),
            range = [self[middle] range];

        if (CPLocationInRange(anIndex, range))
            return middle;

        if (CPMaxRange(range) <= anIndex)
            first = middle + 1;
        else
            last = middle - 1;
    }

    return CPNotFound;
}

/* @ignore
    Returns the object that has the glyph at anIndex, or \c nil if there is none.
*/
- (id)_objectWithGlyphAtIndex:(unsigned)anIndex
{
    var index = [self _indexOfObjectWithGlyphAtIndex:anIndex];

    return index === CPNotFound ? nil : self[index];
}

/* @ignore
    Returns the objects from the one with the first glyph in aRange to the one with the glyph after aRange. If no
    object has the first of these glyphs, they are taken from the beginning of the array, and if none has the second
    one, to its end. The sender leaves out what it does not need.
*/
- (CPArray)_objectsAroundGlyphRange:(CPRange)aRange
{
    var firstIndex = [self _indexOfObjectWithGlyphAtIndex:aRange.location],
        lastIndex = [self _indexOfObjectWithGlyphAtIndex:CPMaxRange(aRange)];

    return self.slice(firstIndex === CPNotFound ? 0 : firstIndex, lastIndex === CPNotFound ? self.length : lastIndex + 1);
}

@end

/*
    Returns whether two rectangles have the same size and the same horizontal position.
*/
var _CPRectsMatchHorizontally = function(aRect, otherRect)
{
    return CGRectGetMinX(aRect) === CGRectGetMinX(otherRect) && CGSizeEqualToSize(aRect.size, otherRect.size);
};

/*
    Sets the shadow of a text in a graphics port. A transformation does not change a shadow, neither in AppKit nor on a
    canvas. On a high-resolution screen the canvas has a base scale, which makes everything else larger, so the shadow
    has to be made larger here.
*/
var _CPSetShadowOfText = function(aGraphicsPort, aShadow)
{
    var color = [aShadow shadowColor];

    if (!color)
        return;

    var offset = [aShadow shadowOffset],
        scale = aGraphicsPort._baseScale || 1.0;

    CGContextSetShadowWithColor(aGraphicsPort, CGSizeMake(offset.width * scale, offset.height * scale), [aShadow shadowBlurRadius] * scale, color);
};

/* @ignore
    A line of laid out text: its place in a text container, the places of its glyphs, and the runs that show them.

    The typesetter makes a line and places its glyphs. The layout manager keeps the lines, and moves those below a
    change. All rectangles are in the coordinate system of the text container.
*/
@implementation _CPLineFragment : CPObject
{
    CPRange         _range              @accessors(readonly, property=range);
    CPTextContainer _textContainer      @accessors(property=textContainer);
    CGRect          _fragmentRect       @accessors(readonly, property=fragmentRect);    // as wide as the text container
    CGRect          _usedRect           @accessors(readonly, property=usedRect);        // the part of it that holds the text
    CGPoint         _location;          // where the text begins on the baseline, relative to the line fragment rectangle
    CPRange         _truncatedRange     @accessors(readonly, property=truncatedRange);  // the text that is missing from the line, nil if none is
    BOOL            _isInvalid          @accessors(readonly, property=isInvalid);
    BOOL            _isClipped          @accessors(getter=isClipped, setter=setClipped:);   // at the margin
    CPMutableArray  _runs;

    // The direction in which the paragraph of the line was written when the line was laid out. It is natural until the
    // typesetter sets it to one of the other two.
    CPWritingDirection  _writingDirection   @accessors(property=writingDirection);

    // These have an entry for each glyph, once the typesetter has placed the glyphs.
    CPArray         _glyphsFrames       @accessors(readonly, property=glyphFrames);
    CPArray         _glyphsOffsets;     // from the top of the used rectangle down to the top of the glyph
    CPArray         _glyphsDescents;    // from the baseline of the line to the bottom of the glyph, below 0 if that is lower
}

// MARK: -
// MARK: Init methods

- (id)initWithRange:(CPRange)aRange textContainer:(CPTextContainer)aContainer textStorage:(CPTextStorage)aTextStorage
{
    if (self = [super init])
    {
        _fragmentRect = CGRectMakeZero();
        _usedRect = CGRectMakeZero();
        _location = CGPointMakeZero();
        _range = CPMakeRangeCopy(aRange);
        _textContainer = aContainer;
        _isInvalid = NO;
        _isClipped = NO;
        _writingDirection = CPWritingDirectionNatural;
        _runs = [_CPTextRun runsForGlyphRange:_range textStorage:aTextStorage];
        _glyphsFrames = [];
        _glyphsOffsets = [];
        _glyphsDescents = [];
    }

    return self;
}

- (CPString)description
{
    return [super description] +
        "\n\t_fragmentRect=" + CPStringFromRect(_fragmentRect) +
        "\n\t_usedRect=" + CPStringFromRect(_usedRect) +
        "\n\t_location=" + CPStringFromPoint(_location) +
        "\n\t_range=" + CPStringFromRange(_range);
}

// MARK: -
// MARK: Placing the line and its glyphs

- (void)setFragmentRect:(CGRect)aFragmentRect usedRect:(CGRect)aUsedRect
{
    _fragmentRect = CGRectMakeCopy(aFragmentRect);
    _usedRect = CGRectMakeCopy(aUsedRect);
}

- (void)setLocation:(CGPoint)aLocation
{
    _location = CGPointMakeCopy(aLocation);
}

/* @ignore
    Returns the distance from the top of the used rectangle down to the baseline. The space before a paragraph is above
    the used rectangle.
*/
- (float)_baselineInUsedRect
{
    return _location.y - (CGRectGetMinY(_usedRect) - CGRectGetMinY(_fragmentRect));
}

/* @ignore
    Places the glyphs one after the other. The line has its rectangles and its location already. The frames of the
    glyphs are as high as the used rectangle.
    @param someAdvancements an object for each glyph, with its width, its height above the baseline of the line, and its
    descent
*/
- (void)setAdvancements:(CPArray)someAdvancements
{
    var top = CGRectGetMinY(_usedRect),
        height = CGRectGetHeight(_usedRect),
        baseline = [self _baselineInUsedRect];

    _glyphsFrames = someAdvancements.map(function(anAdvancement) { return CGRectMake(0.0, top, anAdvancement.width, height); });
    _glyphsOffsets = someAdvancements.map(function(anAdvancement) { return baseline - anAdvancement.height; });
    _glyphsDescents = someAdvancements.map(function(anAdvancement) { return anAdvancement.descent; });

    [self placeGlyphs];
}

/* @ignore
    Places the glyphs one after the other again, after their widths or the location of the text have changed.
*/
- (void)placeGlyphs
{
    var x = CGRectGetMinX(_fragmentRect) + _location.x;

    _glyphsFrames.forEach(function(aFrame)
    {
        aFrame.origin.x = x;
        x += CGRectGetWidth(aFrame);
    });
}

/* @ignore
    Widens the spaces in the text from anIndex on, as a justified line does. The typesetter has added the same
    width to the advancements of these spaces.
    @param aWidth the width that each space gains
    @param anIndex the beginning of the text that is justified: the character after the last tab, or the first
    one of the line
*/
- (void)setWordSpacing:(float)aWidth fromIndex:(unsigned)anIndex
{
    _runs.forEach(function(aRun)
    {
        if ([aRun range].location >= anIndex)
            [aRun setWordSpacing:aWidth];
    });
}

/* @ignore
    Shows an ellipsis in place of the text in aRange. The first character of that text gets the width of the
    ellipsis, and the others take no room.
    @param aRange the range of the missing text
    @param anEllipsis a run with the ellipsis and its attributes
    @param aWidth the room that the ellipsis takes
*/
- (void)replaceGlyphsInRange:(CPRange)aRange withEllipsis:(_CPTextRun)anEllipsis width:(float)aWidth
{
    var index = aRange.location - _range.location,
        font = [anEllipsis font],
        baselineOffset = [anEllipsis baselineOffset],
        runs = [];

    _truncatedRange = CPMakeRangeCopy(aRange);

    for (var i = 0; i < aRange.length; i++)
        _glyphsFrames[index + i].size.width = 0.0;

    _glyphsFrames[index].size.width = aWidth;
    _glyphsOffsets[index] = [self _baselineInUsedRect] - ([font ascender] || 0.0) - baselineOffset;
    _glyphsDescents[index] = ([font descender] || 0.0) + baselineOffset;

    _runs.forEach(function(aRun)
    {
        var range = [aRun range],
            missingPart = CPIntersectionRange(aRange, range);

        if (!missingPart.length)
        {
            runs.push(aRun);
            return;
        }

        if (range.location < missingPart.location)
            runs.push([aRun partForGlyphRange:CPMakeRange(range.location, missingPart.location - range.location)]);

        // The ellipsis takes the place of the first missing part.
        if (missingPart.location === aRange.location)
            runs.push([anEllipsis runForGlyphRange:missingPart]);
        else
            runs.push([aRun missingPartForGlyphRange:missingPart]);

        if (CPMaxRange(missingPart) < CPMaxRange(range))
            runs.push([aRun partForGlyphRange:CPMakeRange(CPMaxRange(missingPart), CPMaxRange(range) - CPMaxRange(missingPart))]);
    });

    _runs = runs;
}

// MARK: -
// MARK: Using a line again

- (void)invalidate
{
    _isInvalid = YES;
}

- (void)validate
{
    _isInvalid = NO;
}

/* @ignore
    Returns whether the line looks like another one, wherever in the text the two stand. Both also have to be written in
    the same direction. A line that fills its room looks the same in both directions, but the lines below it do not.
*/
- (BOOL)isVisuallyIdenticalToFragment:(_CPLineFragment)aLineFragment
{
    return _writingDirection === [aLineFragment writingDirection] &&
           _runs.length === aLineFragment._runs.length &&
           _CPRectsMatchHorizontally(_fragmentRect, aLineFragment._fragmentRect) &&
           _CPRectsMatchHorizontally(_usedRect, aLineFragment._usedRect) &&
           _runs.every(function(aRun, anIndex) { return [aRun isVisuallyIdenticalToRun:aLineFragment._runs[anIndex]]; });
}

/* @ignore
    Moves the line along the text and in the text container, after a change of the text above it.
    @param anOffset the number of characters that were added, below 0 if some were removed
    @param aDistance the distance down or, if it is below 0, up
*/
- (void)moveByGlyphs:(int)anOffset downBy:(float)aDistance
{
    _range.location += anOffset;

    if (_truncatedRange)
        _truncatedRange.location += anOffset;

    _runs.forEach(function(aRun) { [aRun moveByGlyphs:anOffset]; });

    if (!aDistance)
        return;

    _fragmentRect.origin.y += aDistance;
    _usedRect.origin.y += aDistance;
    _glyphsFrames.forEach(function(aFrame) { aFrame.origin.y += aDistance; });
    _runs.forEach(function(aRun) { [[aRun element] moveDownBy:aDistance]; });
}

// MARK: -
// MARK: Places of glyphs

/* @ignore
    Returns the smallest rectangle around the glyphs of the line that are in aRange, or \c nil if none is.
*/
- (CGRect)rectOfGlyphsInRange:(CPRange)aRange
{
    var rect = nil;

    for (var i = 0; i < _glyphsFrames.length; i++)
    {
        if (CPLocationInRange(_range.location + i, aRange))
            rect = rect ? CGRectUnion(rect, _glyphsFrames[i]) : CGRectMakeCopy(_glyphsFrames[i]);
    }

    return rect;
}

/* @ignore
    Returns the range from the first to the last glyph of the line that is at least partly in aRect. If none is, the
    location of the range is \c CPNotFound and its length is 0.

    2026-12-24: Problem: the last character of a line that is partly in view was left out. Cause: the length was
    counted from the second character on. It is now the distance to the last character in view, because missing text
    between two characters has no room to count.
*/
- (CPRange)rangeOfGlyphsInRect:(CGRect)aRect
{
    var range = CPMakeRange(CPNotFound, 0);

    for (var i = 0; i < _glyphsFrames.length; i++)
    {
        if (!CGRectIntersectsRect(aRect, _glyphsFrames[i]))
            continue;

        if (range.location === CPNotFound)
            range.location = _range.location + i;

        range.length = _range.location + i + 1 - range.location;
    }

    return range;
}

/* @ignore
    Returns the index of the glyph that is nearest to a horizontal position. To the right of the line this is its last
    glyph, also if that has no width, as a line end has none. If the glyphs have no places, it is the first one.
    @param x the position, in the coordinate system of the text container
*/
- (unsigned)indexOfGlyphNearestToX:(float)x
{
    var nearestIndex = 0,
        nearestDistance = Infinity;

    for (var i = 0; i < _glyphsFrames.length; i++)
    {
        var left = CGRectGetMinX(_glyphsFrames[i]),
            right = CGRectGetMaxX(_glyphsFrames[i]),
            isInside = x >= left && x < right,
            distance = MAX(left - x, x - right, 0.0);

        if (isInside || distance < nearestDistance || (distance === nearestDistance && x > right))
        {
            nearestDistance = distance;
            nearestIndex = i;
        }
    }

    return _range.location + nearestIndex;
}

/* @ignore
    Returns how much of a glyph lies before a horizontal position, from 0 to 1.
    @param x the position, in the coordinate system of the text container
*/
- (float)fractionOfGlyphAtIndex:(unsigned)anIndex beforeX:(float)x
{
    var frame = _glyphsFrames[anIndex - _range.location];

    if (!frame || x <= CGRectGetMinX(frame))
        return 0.0;

    if (x >= CGRectGetMaxX(frame))
        return 1.0;

    return (x - CGRectGetMinX(frame)) / CGRectGetWidth(frame);
}

/* @ignore
    Returns the index of the first glyph from anIndex on that the line shows. An ellipsis stands in the place of the
    first missing glyph, and the other missing ones are not shown.
*/
- (unsigned)indexOfShownGlyphFromIndex:(unsigned)anIndex
{
    return _truncatedRange && CPLocationInRange(anIndex - 1, _truncatedRange) ? CPMaxRange(_truncatedRange) : anIndex;
}

/* @ignore
    Returns where a glyph begins on its baseline, relative to the line fragment rectangle. Raised or lowered text has a
    baseline of its own.
*/
- (CGPoint)locationOfGlyphAtIndex:(unsigned)anIndex
{
    var frame = _glyphsFrames[anIndex - _range.location],
        run = [_runs _objectWithGlyphAtIndex:anIndex];

    // A typesetter that sets no advancements leaves the glyphs without frames.
    return CGPointMake(frame ? CGRectGetMinX(frame) - CGRectGetMinX(_fragmentRect) : _location.x,
                       _location.y - (run ? [run baselineOffset] : 0.0));
}

/* @ignore
    Returns the distance from the top of the used rectangle down to the top of a glyph.
*/
- (float)offsetOfGlyphAtIndex:(unsigned)anIndex
{
    return _glyphsOffsets[anIndex - _range.location] || 0.0;
}

/* @ignore
    Returns the distance from the baseline of the first glyph in aRange down to the bottom of the lowest one.
*/
- (float)depthOfGlyphsInRange:(CPRange)aRange
{
    var firstRun = [_runs _objectWithGlyphAtIndex:aRange.location],
        bottom = [self _descentOfGlyphAtIndex:aRange.location];

    // The glyphs of one run have the same font and the same baseline.
    [_runs _objectsAroundGlyphRange:aRange].forEach(function(aRun)
    {
        var range = CPIntersectionRange([aRun range], aRange);

        if (range.length)
            bottom = MIN(bottom, [self _descentOfGlyphAtIndex:range.location]);
    });

    return (firstRun ? [firstRun baselineOffset] : 0.0) - bottom;
}

/* @ignore
    Returns the distance from the baseline of the line to the bottom of a glyph. It is below 0 if the bottom is lower.
*/
- (float)_descentOfGlyphAtIndex:(unsigned)anIndex
{
    return _glyphsDescents[anIndex - _range.location] || 0.0;
}

/* @ignore
    Returns the distance from the baseline up to a strikethrough of the glyphs in aRange. Tabs and attachments have
    no font, so the first text decides.
*/
- (float)strikethroughOffsetOfGlyphsInRange:(CPRange)aRange
{
    var run = [_runs _objectsAroundGlyphRange:aRange].find(function(aRun) { return [aRun font]; });

    return run ? [_CPTextDecoration strikethroughOffsetForFont:[run font]] : 0.0;
}

// MARK: -
// MARK: Showing the line in a text view

/* @ignore
    Shows the glyphs in aRange in a text view. Text is made when its line comes into view, and stays until it is laid
    out again. An attachment is shown at once.
    @param aTextView the text view of the text container, or \c nil if it has none
    @param aPoint the origin of the text container in the text view
*/
- (void)showGlyphsInRange:(CPRange)aRange inTextView:(CPTextView)aTextView atPoint:(CGPoint)aPoint
{
    var isInView = aTextView && CGRectIntersectsRect([aTextView exposedRect], _fragmentRect),
        margin = CGRectGetMaxX(_usedRect) - [_textContainer lineFragmentPadding];

    [_runs _objectsAroundGlyphRange:aRange].forEach(function(aRun)
    {
        // Without a text view there is nothing that could show the run.
        if (aTextView && ![aRun element])
            [aRun setElement:[[_CPTextRunElement alloc] initWithRun:aRun]];

        var element = [aRun element],
            index = [aRun range].location - _range.location,
            frame = _glyphsFrames[index];

        [element useDrawingAppearance];

        if (isInView)
            [element makeText];

        // The glyphs have no frames before the typesetter has placed them.
        if (!frame || [element isPlaced])
            return;

        // The room from the start of the run to the margin. Text past the margin of a clipped line has none.
        var visibleWidth = margin - CGRectGetMinX(frame);

        if (_isClipped && visibleWidth <= 0.0)
            return;

        [element placeAtPoint:CGPointMake(aPoint.x + CGRectGetMinX(frame), aPoint.y + CGRectGetMinY(frame) + _glyphsOffsets[index])
                 visibleWidth:_isClipped ? visibleWidth : nil
                   inTextView:aTextView];
    });
}

/* @ignore
    Takes the line out of the text view that shows it.
*/
- (void)removeFromTextView
{
    _runs.forEach(function(aRun)
    {
        [[aRun element] removeFromPage];
        [aRun setElement:nil];
    });
}

/* @ignore
    Forgets the underlines, the strikethrough and the temporary colors of the line, before it is drawn again.
*/
- (void)removeDecorationsAndColors
{
    _runs.forEach(function(aRun) { [aRun removeDecorationsAndColors]; });
}

/* @ignore
    Adds an underline or a strikethrough to the glyphs in aRange, see \c -[_CPTextRun addDecoration:inGlyphRange:].
*/
- (void)addDecoration:(_CPTextDecoration)aDecoration inGlyphRange:(CPRange)aRange
{
    [_runs _objectsAroundGlyphRange:aRange].forEach(function(aRun) { [aRun addDecoration:aDecoration inGlyphRange:aRange]; });
}

/* @ignore
    Gives the glyphs in aRange a color and a shadow, see \c -[_CPTextRun addTemporaryColor:shadow:inGlyphRange:].
*/
- (void)addTemporaryColor:(CPColor)aColor shadow:(CPShadow)aShadow inGlyphRange:(CPRange)aRange
{
    [_runs _objectsAroundGlyphRange:aRange].forEach(function(aRun) { [aRun addTemporaryColor:aColor shadow:aShadow inGlyphRange:aRange]; });
}

/* @ignore
    Shows the decorations and the temporary colors that were added since the last \c -removeDecorationsAndColors.
*/
- (void)updateDecorationsAndColors
{
    _runs.forEach(function(aRun) { [[aRun element] updateDecorationsAndColors]; });
}

// MARK: -
// MARK: Drawing into a graphics port

/* @ignore
    Cuts off at the margin what is drawn into a graphics port, if this line is clipped there. At the other sides, parts
    of a letter can stand outside of the line.
    @param aPoint the origin of the text container in the graphics port
*/
- (void)_clipToMarginAtPoint:(CGPoint)aPoint inGraphicsPort:(CGContext)aGraphicsPort
{
    if (!_isClipped)
        return;

    var left = aPoint.x + CGRectGetMinX(_usedRect),
        margin = aPoint.x + CGRectGetMaxX(_usedRect) - [_textContainer lineFragmentPadding],
        height = CGRectGetHeight(_fragmentRect),
        top = aPoint.y + CGRectGetMinY(_fragmentRect);

    CGContextClipToRect(aGraphicsPort, CGRectMake(left - height, top - height, margin - left + height, 3.0 * height));
}

/* @ignore
    Draws the glyphs in aRange into a graphics port. All of them have the same attributes. An attachment is drawn if it
    has an image that has loaded. A canvas cannot show any other view.
    @param aPoint the origin of the text container in the graphics port
*/
- (void)drawGlyphsInRange:(CPRange)aRange withAttributes:(CPDictionary)someAttributes atPoint:(CGPoint)aPoint inGraphicsPort:(CGContext)aGraphicsPort
{
    var baseline = aPoint.y + CGRectGetMinY(_fragmentRect) + _location.y,
        attachment = [someAttributes objectForKey:CPAttachmentAttributeName],
        image = [attachment isKindOfClass:[CPTextAttachment class]] ? [attachment image] : nil;

    CGContextSaveGState(aGraphicsPort);
    [self _clipToMarginAtPoint:aPoint inGraphicsPort:aGraphicsPort];
    CGContextSetFillColor(aGraphicsPort, [someAttributes objectForKey:CPForegroundColorAttributeName] || [CPColor blackColor]);

    // In a text view, an attachment has no shadow either.
    if (!attachment)
        _CPSetShadowOfText(aGraphicsPort, [someAttributes objectForKey:CPShadowAttributeName]);

    [_runs _objectsAroundGlyphRange:aRange].forEach(function(aRun)
    {
        var range = [aRun range],
            firstIndex = range.location - _range.location,
            stringRange = [aRun rangeInStringForGlyphRange:aRange],
            view = [aRun attachmentView];

        if (stringRange)
        {
            var positions = _glyphsFrames.slice(firstIndex, firstIndex + range.length).map(function(aFrame) { return aPoint.x + CGRectGetMinX(aFrame); });

            [aRun drawStringInRange:stringRange
                        atPositions:positions
                           baseline:baseline - [aRun baselineOffset]
                     inGraphicsPort:aGraphicsPort];
        }
        else if (view && CPLocationInRange(range.location, aRange) && [image loadStatus] === CPImageLoadStatusCompleted)
        {
            var frame = _glyphsFrames[firstIndex],
                size = [view frameSize],
                left = aPoint.x + CGRectGetMinX(frame),
                top = aPoint.y + CGRectGetMinY(frame) + _glyphsOffsets[firstIndex];

            CGContextDrawImage(aGraphicsPort, CGRectMake(left, top, size.width, size.height), image);
        }
    });

    CGContextRestoreGState(aGraphicsPort);
}

/* @ignore
    Draws an underline or a strikethrough of the glyphs in aRange into a graphics port, as far as they are text. All of
    the glyphs have the same attributes.
    @param aPoint the origin of the text container in the graphics port
*/
- (void)drawDecoration:(_CPTextDecoration)aDecoration inGlyphRange:(CPRange)aRange withAttributes:(CPDictionary)someAttributes atPoint:(CGPoint)aPoint inGraphicsPort:(CGContext)aGraphicsPort
{
    var rects = [];

    [_runs _objectsAroundGlyphRange:aRange].forEach(function(aRun)
    {
        if (![aRun rangeInStringForGlyphRange:aRange])
            return;

        var range = CPIntersectionRange([aRun range], aRange),
            firstIndex = range.location - _range.location;

        rects = rects.concat([aDecoration rectsFrom:aPoint.x + CGRectGetMinX(_glyphsFrames[firstIndex])
                                                 to:aPoint.x + CGRectGetMaxX(_glyphsFrames[firstIndex + range.length - 1])
                                                top:aPoint.y + CGRectGetMinY(_glyphsFrames[firstIndex]) + _glyphsOffsets[firstIndex]
                                               font:[aRun font]]);
    });

    CGContextSaveGState(aGraphicsPort);
    [self _clipToMarginAtPoint:aPoint inGraphicsPort:aGraphicsPort];
    CGContextSetFillColor(aGraphicsPort, [aDecoration color] || [someAttributes objectForKey:CPForegroundColorAttributeName] || [CPColor blackColor]);
    _CPSetShadowOfText(aGraphicsPort, [someAttributes objectForKey:CPShadowAttributeName]);
    CGContextFillRects(aGraphicsPort, rects, rects.length);
    CGContextRestoreGState(aGraphicsPort);
}

@end
