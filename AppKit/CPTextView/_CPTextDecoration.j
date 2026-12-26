/*
 *  _CPTextDecoration.j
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

@import <Foundation/CPObject.j>
@import <Foundation/CPRange.j>

@import "CGGeometry.j"
@import "CPColor.j"
@import "CPFont.j"
@import "CPText.j"

/*
    The bits of an underline style that hold the line and the pattern.
*/
var _CPUnderlineLineMask    = 0x000F,
    _CPUnderlinePatternMask = 0x0F00;

/*
    The lengths of the dashes, the dots and the gaps after them, as multiples of the thickness of the line.
*/
var _CPUnderlinePatternLengths = {};

_CPUnderlinePatternLengths[CPUnderlineStylePatternDot]        = [1.0, 1.0];
_CPUnderlinePatternLengths[CPUnderlineStylePatternDash]       = [3.0, 3.0];
_CPUnderlinePatternLengths[CPUnderlineStylePatternDashDot]    = [4.0, 2.0, 1.0, 2.0];
_CPUnderlinePatternLengths[CPUnderlineStylePatternDashDotDot] = [4.0, 2.0, 1.0, 2.0, 1.0, 2.0];

/* @ignore
    An underline or a strikethrough: its style, its color, and the text that it covers.

    How thick the line is and where it stands depends on the font of the text. A decoration can cover text with several
    fonts, so its measures are those for one font each.
*/
@implementation _CPTextDecoration : CPObject
{
    BOOL                _isStrikethrough    @accessors(readonly, getter=isStrikethrough);
    CPUnderlineStyle    _style;
    float               _offset;                                                            // from the baseline up to the middle of a strikethrough
    CPColor             _color              @accessors(property=color);                     // nil for the color of the text
    CPArray             _ranges             @accessors(readonly, property=ranges);          // in the string of a run, see -[_CPTextRun addDecoration:inGlyphRange:]
}

// MARK: -
// MARK: Making decorations

+ (_CPTextDecoration)underlineWithStyle:(CPUnderlineStyle)aStyle
{
    return [[self alloc] _initWithStyle:aStyle isStrikethrough:NO offset:0.0];
}

/* @ignore
    @param anOffset the distance from the baseline up to the middle of the line
*/
+ (_CPTextDecoration)strikethroughWithStyle:(CPUnderlineStyle)aStyle offset:(float)anOffset
{
    return [[self alloc] _initWithStyle:aStyle isStrikethrough:YES offset:anOffset];
}

- (id)_initWithStyle:(CPUnderlineStyle)aStyle isStrikethrough:(BOOL)isStrikethrough offset:(float)anOffset
{
    if (self = [super init])
    {
        _isStrikethrough = isStrikethrough;
        _style = aStyle;
        _offset = anOffset;
        _ranges = [];
    }

    return self;
}

/* @ignore
    Returns a decoration that looks the same and covers aRange.
*/
- (_CPTextDecoration)decorationWithRange:(CPRange)aRange
{
    var decoration = [[[self class] alloc] _initWithStyle:_style isStrikethrough:_isStrikethrough offset:_offset];

    decoration._color = _color;
    decoration._ranges = [aRange];

    return decoration;
}

// MARK: -
// MARK: Style and color

/* @ignore
    Returns the name of the attribute that has the color of the line. Without it, the line has the color of the text.
*/
- (CPString)colorAttributeName
{
    return _isStrikethrough ? CPStrikethroughColorAttributeName : CPUnderlineColorAttributeName;
}

/* @ignore
    Returns whether the style has a line. A pattern alone is not a line, nor is a style of a subclass.
*/
- (BOOL)hasLine
{
    return !!(_style & _CPUnderlineLineMask);
}

- (BOOL)isDouble
{
    return (_style & CPUnderlineStyleDouble) === CPUnderlineStyleDouble;
}

- (BOOL)isThick
{
    return !!(_style & CPUnderlineStyleThick);
}

/* @ignore
    Returns the pattern of the line, for example \c CPUnderlineStylePatternDash.
*/
- (CPUnderlineStyle)pattern
{
    return _style & _CPUnderlinePatternMask;
}

/* @ignore
    Returns the lengths of the dashes and the gaps, which take turns, as multiples of the thickness. A solid line has
    none, so the result is \c nil.
*/
- (CPArray)patternLengths
{
    return _CPUnderlinePatternLengths[[self pattern]] || nil;
}

/* @ignore
    Returns whether another decoration has the same line, style, color and offset. It can cover other text.
*/
- (BOOL)isVisuallyIdenticalToDecoration:(_CPTextDecoration)aDecoration
{
    return _isStrikethrough === aDecoration._isStrikethrough &&
           _style === aDecoration._style &&
           _color === aDecoration._color &&
           _offset === aDecoration._offset;
}

// MARK: -
// MARK: Measures

/* @ignore
    Returns the distance from the baseline of text with this font up to the usual place of a strikethrough.
*/
+ (float)strikethroughOffsetForFont:(CPFont)aFont
{
    return [aFont ascender] / 3.0;
}

/* @ignore
    Returns whether the line is where it usually is in text with this font. An underline always is.
*/
- (BOOL)isAtUsualPlaceForFont:(CPFont)aFont
{
    return !_isStrikethrough || _offset === [[self class] strikethroughOffsetForFont:aFont];
}

/* @ignore
    Returns the thickness of the line. Each line of a double one is as thick as a single line, and so is the space
    between them.
*/
- (float)thicknessForFont:(CPFont)aFont
{
    return MAX(1.0, ROUND([aFont size] / 16.0)) * ([self isThick] ? 2.0 : 1.0);
}

/* @ignore
    Returns the distance from the top of the letters down to the top of the line. The second line of a double one is
    twice the thickness further down.
*/
- (float)topForFont:(CPFont)aFont
{
    var thickness = [self thicknessForFont:aFont],
        height = [self isDouble] ? 3.0 * thickness : thickness;

    // An underline begins just below the baseline. The offset of a strikethrough is that of its middle.
    if (_isStrikethrough)
        return ROUND([aFont ascender] - _offset - height / 2.0);

    return ROUND([aFont ascender]) + CEIL(thickness / 2.0);
}

/* @ignore
    Returns the rectangles that draw the line for a piece of text with this font.
    @param aStart the horizontal position where the text begins
    @param anEnd the horizontal position where it ends
    @param aTop the vertical position of the top of the letters
*/
- (CPArray)rectsFrom:(float)aStart to:(float)anEnd top:(float)aTop font:(CPFont)aFont
{
    var rects = [],
        thickness = [self thicknessForFont:aFont],
        isDouble = [self isDouble],
        // A solid line is one dash without an end.
        lengths = [self patternLengths] || [Infinity],
        // Between two points, a line would be blurred.
        y = ROUND(aTop + [self topForFont:aFont]);

    // Dashes and gaps take turns.
    for (var i = 0, x = aStart; x < anEnd; x += lengths[i] * thickness, i = (i + 1) % lengths.length)
    {
        if (i % 2)
            continue;

        var width = MIN(lengths[i] * thickness, anEnd - x);

        rects.push(CGRectMake(x, y, width, thickness));

        if (isDouble)
            rects.push(CGRectMake(x, y + 2.0 * thickness, width, thickness));
    }

    return rects;
}

@end
