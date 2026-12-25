/*
 * CPShadow.j
 * AppKit
 *
 * Created by Francisco Tolmasky.
 * Copyright 2008, 280 North, Inc.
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

@import "CGGeometry.j"
@import "CPColor.j"
@import "CPGraphicsContext.j"

/*!
    @class CPShadow

    Instances of this class contain the attributes of a drop shadow, as NSShadow does: an
    offset, a blur radius and a colour. A view draws one under its content with
    -[CPView setShadow:].

    2026-12-03: the class was marked deprecated, although NSShadow is current AppKit API and
    CPView now takes a shadow. The mark is removed.
*/
@implementation CPShadow : CPObject
{
    CGSize      _offset     @accessors(property=shadowOffset);
    float       _blurRadius @accessors(property=shadowBlurRadius);
    CPColor     _color      @accessors(property=shadowColor);
}

/*!
    Creates a shadow with the specified attributes.
    @param anOffset the shadow's offset
    @param aBlurRadius the shadow's blur radius
    @param aColor the shadow's color
    @return the new shadow
*/
+ (id)shadowWithOffset:(CGSize)anOffset blurRadius:(float)aBlurRadius color:(CPColor)aColor
{
    return [[CPShadow alloc] _initWithOffset:anOffset blurRadius:aBlurRadius color:aColor];
}

/* @ignore */
/*!
    Initializes a shadow with no offset or blur, and a black color at one third opacity.
*/
- (id)init
{
    return [self _initWithOffset:CGSizeMakeZero() blurRadius:0.0 color:[CPColor colorWithWhite:0.0 alpha:1.0 / 3.0]];
}

- (id)_initWithOffset:(CGSize)anOffset blurRadius:(float)aBlurRadius color:(CPColor)aColor
{
    self = [super init];

    if (self)
    {
        _offset = anOffset;
        _blurRadius = aBlurRadius;
        _color = aColor;
    }

    return self;
}

- (void)set
{
   var context = [[CPGraphicsContext currentContext] graphicsPort];

   CGContextSetShadowWithColor(context, _offset, _blurRadius, _color);
}

/*!
    Returns the shadow as a value of the CSS properties text-shadow and box-shadow. As in CSS, a positive offset
    moves the shadow to the right and down.

    2026-12-25: Problem: a shadow with an offset of half a point was drawn a whole point away, and one without a
    color gave a text that CSS does not accept. Cause: the offset and the blur radius were rounded, and the color
    was taken to be there. Without a color, no shadow is drawn.
*/
- (CPString)cssString
{
    if (!_color)
        return @"none";

    return [_color cssString] + " " + _offset.width + @"px " + _offset.height + @"px " + _blurRadius + @"px";
}

@end

var CPShadowOffsetKey     = @"CPShadowOffsetKey",
    CPShadowBlurRadiusKey = @"CPShadowBlurRadiusKey",
    CPShadowColorKey      = @"CPShadowColorKey";

@implementation CPShadow (CPCoding)

- (id)initWithCoder:(CPCoder)aCoder
{
    return [self _initWithOffset:[aCoder decodeSizeForKey:CPShadowOffsetKey]
                      blurRadius:[aCoder decodeFloatForKey:CPShadowBlurRadiusKey]
                           color:[aCoder decodeObjectForKey:CPShadowColorKey]];
}

- (void)encodeWithCoder:(CPCoder)aCoder
{
    [aCoder encodeSize:_offset forKey:CPShadowOffsetKey];
    [aCoder encodeFloat:_blurRadius forKey:CPShadowBlurRadiusKey];
    [aCoder encodeObject:_color forKey:CPShadowColorKey];
}

@end
