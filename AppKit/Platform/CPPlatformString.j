/*
 * CPPlatformString.j
 * AppKit
 *
 * Created by Francisco Tolmasky.
 * Copyright 2010, 280 North, Inc.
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


@implementation CPBasePlatformString : CPObject
{
}

+ (void)bootstrap
{
}

+ (CGSize)sizeOfString:(CPString)aString withFont:(CPFont)aFont forWidth:(float)aWidth
{
    return CGSizeMakeZero();
}

@end

// --- begin AppKit/Platform/DOM/CPPlatformString.j (inlined; file removed to resolve capp-build basename clash) ---
@global document
@global CPKernAttributeName
@global CPLigatureAttributeName

var DOMFixedWidthSpanElement    = nil,
    DOMFlexibleWidthSpanElement = nil,
    DOMMetricsDivElement        = nil,
    DOMMetricsImgElement        = nil,
    DefaultFont                 = nil;

/*
    The CSS values for the values of CPLigatureAttributeName other than 1, the default.
*/
var _CPLigatureCSSValues = {
        0: "no-common-ligatures",
        2: "common-ligatures discretionary-ligatures historical-ligatures"
    };

@implementation CPPlatformString : CPBasePlatformString
{
}

+ (void)initialize
{
    if (self !== [CPPlatformString class])
        return;

    DefaultFont = [CPFont systemFontOfSize:CPFontCurrentSystemSize];
}

+ (void)bootstrap
{
    [self createDOMElements];
}

+ (void)createDOMElements
{
    if (!CPDOMAvailable) return;

    var style,
        bodyElement = [CPPlatform mainBodyElement];

    DOMFlexibleWidthSpanElement = document.createElement("span");
    DOMFlexibleWidthSpanElement.className = "cpdontremove";
    style = DOMFlexibleWidthSpanElement.style;
    style.position = "absolute";
    style.left = "-100000px";
    style.zIndex = -10000;
    style.visibility = "visible";
    style.padding = "0px";
    style.margin = "0px";
    style.whiteSpace = "pre";

    DOMFixedWidthSpanElement = document.createElement("span");
    DOMFixedWidthSpanElement.className = "cpdontremove";
    style = DOMFixedWidthSpanElement.style;
    style.display = "block";
    style.position = "absolute";
    style.left = "-100000px";
    style.zIndex = -10000;
    style.visibility = "visible";
    style.padding = "0px";
    style.margin = "0px";
    style.width = "1px";
    style.wordWrap = "break-word";

    try
    {
        style.whiteSpace = "pre";
        style.whiteSpace = "-o-pre-wrap";
        style.whiteSpace = "-pre-wrap";
        style.whiteSpace = "-moz-pre-wrap";
        style.whiteSpace = "pre-wrap";
    }
    catch(e)
    {
        //some versions of IE throw exceptions for unsupported properties.
        style.whiteSpace = "pre";
    }

    bodyElement.appendChild(DOMFlexibleWidthSpanElement);
    bodyElement.appendChild(DOMFixedWidthSpanElement);
}

+ (void)createDOMMetricsElements
{
    if (!CPDOMAvailable) return;

    var style,
        bodyElement = [CPPlatform mainBodyElement];

    DOMMetricsDivElement = document.createElement("div");
    DOMMetricsDivElement.className = "cpdontremove";
    style = DOMMetricsDivElement.style;
    style.position = "absolute";
    style.left = "-100000px";
    style.zIndex = -10000;
    style.width = "100000px";
    style.whiteSpace = "nowrap";
    style.lineHeight = "1em";
    style.padding = "0px";
    style.margin = "0px";
    DOMMetricsDivElement.innerHTML = "x";

    bodyElement.appendChild(DOMMetricsDivElement);

    var imgPath = [[CPBundle bundleForClass:[CPView class]] pathForResource:@"empty.png"];

    DOMMetricsImgElement = document.createElement("img");
    DOMMetricsImgElement.className = "cpdontremove";
    DOMMetricsImgElement.setAttribute("src", imgPath);
    DOMMetricsImgElement.setAttribute("width", "1");
    DOMMetricsImgElement.setAttribute("height", "1");
    DOMMetricsImgElement.setAttribute("alt", "");
    style = DOMMetricsImgElement.style;
    style.zIndex = -10000;
    style.visibility = "visible";
    style.padding = "0px";
    style.margin = "0px";
    style.border = "none";
    style.verticalAlign = "baseline";

    DOMMetricsDivElement.appendChild(DOMMetricsImgElement);
}

+ (int)charPositionOfString:(CPString)aString withFont:(CPFont)aFont forPoint:(CGPoint)aPoint
{
    if (!CPDOMAvailable) return 0;

    if (!aString)
        return 0;

    var position = 0,
        stringLength = aString.length,
        currentString = "";

    for (var i = 0; i < stringLength; i++)
    {
        var lastChar = aString[i];

        currentString += lastChar;

        var sizeOfString = [self sizeOfString:currentString withFont:aFont forWidth:nil].width,
            sizeLastChar = [self sizeOfString:lastChar withFont:aFont forWidth:nil].width;

        if (sizeOfString - sizeLastChar / 2 < aPoint.x)
            position++;
        else
            break;
    }

    return position;
}

/*!
    Returns the size of a string in whole pixels, as the size of a view.
    @param aWidth the width at which the string wraps. Without it, the string is on one line.
*/
+ (CGSize)sizeOfString:(CPString)aString withFont:(CPFont)aFont forWidth:(float)aWidth
{
    if (!CPDOMAvailable) return CGSizeMakeZero();

    var span = [self _measuringElementWithString:aString font:aFont width:aWidth];

    return CGSizeMake(span.clientWidth, span.clientHeight);
}

/* @ignore
    Returns the CSS properties for the kerning and the ligatures of text with these attributes, or \c nil if both
    are those of the font. The text is measured and drawn with the same properties.

    The value of CPKernAttributeName is added to the kerning of the font, in points. 0 turns that kerning off, which
    is why text without the attribute is not the same. The value of CPLigatureAttributeName is 0 for no ligatures, 1
    for the usual ones, which is the default, and 2 for all of them.

    With another letter spacing than 0, browsers show the usual ligatures as separate letters.

    2026-12-25
    Problem: Safari 27.3.1 measured text with a kerning of 0 correctly, but drew it with the kerning of the font, if
    the same text with kerning was drawn before.
    Cause: WebKit keeps the widths and the shapes of texts for each font. Until its change of 2026-10-18 it did not
    take font-kerning into account there, so both texts shared them (https://bugs.webkit.org/show_bug.cgi?id=327981).
    It does take the font features into account, so the kerning is turned off there as well.
*/
+ (JSObject)_spacingForAttributes:(CPDictionary)someAttributes
{
    var kerning = [someAttributes objectForKey:CPKernAttributeName],
        ligatureStyle = [someAttributes objectForKey:CPLigatureAttributeName],
        hasKerning = typeof kerning === "number",
        ligatures = _CPLigatureCSSValues[ligatureStyle];

    if (!hasKerning && !ligatures)
        return nil;

    return {
        letterSpacing: hasKerning ? kerning + "px" : "normal",
        fontKerning: kerning === 0 ? "none" : "auto",
        fontFeatureSettings: kerning === 0 ? "\"kern\" 0" : "normal",
        fontVariantLigatures: ligatures || "normal"
    };
}

/* @ignore
    Returns the exact width of a string on one line, with this kerning and these ligatures.
    @param aSpacing the CSS properties, see \c +_spacingForAttributes:. If it is \c nil, the string is spaced as its
    font says.
*/
+ (float)_widthOfString:(CPString)aString withFont:(CPFont)aFont spacing:(JSObject)aSpacing
{
    if (!CPDOMAvailable) return 0.0;

    var span = [self _measuringElementWithString:aString font:aFont width:nil];

    if (aSpacing)
        Object.assign(span.style, aSpacing);

    /*
        2026-12-25: clientWidth is rounded to a whole pixel, see
        https://developer.mozilla.org/en-US/docs/Web/API/Element/clientWidth.

        WebKit lays out in units of 1/64 of a pixel (LayoutUnit.h), but in a zoomed page the width that it returns is
        divided by the zoom. A multiple of 1/64 is an exact binary number, so sums of widths are exact too. Text then
        fits in a line that is as wide as the text.
    */
    var width = ROUND(span.getBoundingClientRect().width * 64.0) / 64.0;

    // The element measures every string, so the next one has to find it without the spacing.
    if (aSpacing)
        for (var property in aSpacing)
            span.style[property] = "";

    return width;
}

/* @ignore
    Returns the element that measures text, with this string in it.
    @param aWidth the width at which the string wraps. Without it, the string is on one line.
*/
+ (DOMElement)_measuringElementWithString:(CPString)aString font:(CPFont)aFont width:(float)aWidth
{
    if (!DOMFixedWidthSpanElement)
        [self createDOMElements];

    var span;

    if (!aWidth)
        span = DOMFlexibleWidthSpanElement;
    else
    {
        span = DOMFixedWidthSpanElement;
        span.style.width = ROUND(aWidth) + "px";
    }

    var effectiveFontCSSString = [(aFont || DefaultFont) cssString];
    if (span.style.font !== effectiveFontCSSString)
        span.style.font = effectiveFontCSSString;

    if (CPFeatureIsCompatible(CPJavaScriptInnerTextFeature))
        span.innerText = aString;
    else if (CPFeatureIsCompatible(CPJavaScriptTextContentFeature))
        span.textContent = aString;

    return span;
}

+ (CPDictionary)metricsOfFont:(CPFont)aFont
{
    if (!CPDOMAvailable)
        return @{
            @"ascender": 0,
            @"descender": 0,
            @"lineHeight": 0,
        };

    if (!DOMMetricsDivElement)
        [self createDOMMetricsElements];

    DOMMetricsDivElement.style.font = [(aFont || DefaultFont) cssString];

    var lineHeight = DOMMetricsDivElement.offsetHeight,
        baseline = DOMMetricsImgElement.offsetTop + DOMMetricsImgElement.offsetHeight,
        descender = baseline - lineHeight;

    return @{
            @"ascender": baseline,
            @"descender": descender,
            @"lineHeight": lineHeight,
        };
}

@end
