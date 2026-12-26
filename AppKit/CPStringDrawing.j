/*
 * CPStringDrawing.j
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

@import <Foundation/CPString.j>

@import "CGGeometry.j"
@import "CPPlatformString.j"
@import "CPFont.j"
@import "CPCompatibility.j"


var CPStringSizeWithFontInWidthCache = [],
    CPStringSizeWithFontHeightCache = [],
    CPStringWidthCache = Object.create(null),   // widths by font, spacing and string, see -_widthWithFont:spacing:
    CPStringSizeMeasuringContext;

CPCanvasStringSizingIsFunctional = NO;

@implementation CPString (CPStringDrawing)

/*!
    Returns a dictionary with the items "ascender", "descender", "lineHeight"
*/
+ (CPDictionary)metricsOfFont:(CPFont)aFont
{
    return [CPPlatformString metricsOfFont:aFont];
}

/*!
    Returns the string
*/
- (CPString)cssString
{
    return self;
}

- (CGSize)sizeWithFont:(CPFont)aFont
{
    return [self sizeWithFont:aFont inWidth:NULL];
}

+ (void) initialize
{
    if ([self class] != [CPString class])
        return;

    if (!CPDOMAvailable) return;

    if (CPFeatureIsCompatible(CPHTMLCanvasFeature))
    {
        if (!CPStringSizeMeasuringContext)
            CPStringSizeMeasuringContext = CGBitmapGraphicsContextCreate();

        // This is to make sure that Canvas based string sizing is functional before we use it.
        // Unfortunately, as of today canvas sizing is not funtional any more. Neither in Chrome nor in FF

        CPCanvasStringSizingIsFunctional = NO;
    }
}

/* @ignore
    Returns the width of the string on one line in the text system, with this kerning and these ligatures.

    2026-12-25: Problem: the insertion point and the highlight moved away from the letters along a line, and the ends
    of justified and right-aligned lines did not stand below each other. Cause: the typesetter used
    -sizeWithFont:inWidth:, which gives whole pixels for the size of a control. The browser draws text with exact
    widths, so each word added a difference of up to half a pixel.

    @param aSpacing the CSS properties, see +[CPPlatformString _spacingForAttributes:]. If it is \c nil, the string
    is spaced as its font says.
*/
- (float)_widthWithFont:(CPFont)aFont spacing:(JSObject)aSpacing
{
    if (!CPDOMAvailable) return 0.0;

    // The string can contain any character, so it comes last.
    var key = [[aFont cssString], aSpacing ? Object.values(aSpacing).join("_") : "", self].join("\n"),
        width = CPStringWidthCache[key];

    if (width === undefined)
        width = CPStringWidthCache[key] = [CPPlatformString _widthOfString:self withFont:aFont spacing:aSpacing];

    return width;
}

/*!
    Returns the size of the string in whole pixels, as the size of a view.
    @param aWidth the width at which the string wraps. Without it, the string is on one line.
*/
- (CGSize)sizeWithFont:(CPFont)aFont inWidth:(float)aWidth
{
    var size;

    if (CPDOMAvailable)
    {
        var sizeCacheForFont = CPStringSizeWithFontInWidthCache[self];

        if (sizeCacheForFont === undefined)
            sizeCacheForFont = CPStringSizeWithFontInWidthCache[self] = [];

        var cssString = [aFont cssString],
            cacheKey = cssString + '_' + (aWidth ? aWidth : '0');

        size = sizeCacheForFont[cacheKey];

        if (size !== undefined && sizeCacheForFont.hasOwnProperty(cacheKey))
            return CGSizeMakeCopy(size);

        if (!CPCanvasStringSizingIsFunctional || aWidth)
            size = [CPPlatformString sizeOfString:self withFont:aFont forWidth:aWidth];
        else
        {
            if (CPPlatformHasBug(CPTextSizingAlwaysNeedsSetFontBug) || CPStringSizeMeasuringContext.font !== cssString)
                CPStringSizeMeasuringContext.font = cssString;

            var fontHeight = CPStringSizeWithFontHeightCache[cssString];

            if (fontHeight === undefined)
                fontHeight = CPStringSizeWithFontHeightCache[cssString] = [aFont defaultLineHeightForFont];

            size = CGSizeMake(CPStringSizeMeasuringContext.measureText(self).width, fontHeight);
        }

        sizeCacheForFont[cacheKey] = size;
    }
    else
        size = CGSizeMake(0, 0);

    return CGSizeMakeCopy(size);
}

@end
