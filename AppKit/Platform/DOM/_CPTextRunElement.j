/*
 *  _CPTextRunElement.j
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

@import <Foundation/CPObject.j>
@import <Foundation/CPRange.j>

@import "CGGeometry.j"
@import "CPAppearance.j"
@import "CPColor.j"
@import "CPCompatibility.j"
@import "CPFont.j"
@import "CPShadow.j"
@import "CPText.j"
@import "CPTheme.j"
@import "_CPControlCharacters.j"
@import "_CPTextDecoration.j"
@import "_CPTextRun.j"

@global document

@class CPTextView

/*
    The CSS styles of the patterns that CSS has.
*/
var _CPUnderlineCSSStyles = {};

_CPUnderlineCSSStyles[CPUnderlineStylePatternSolid] = "solid";
_CPUnderlineCSSStyles[CPUnderlineStylePatternDot]   = "dotted";
_CPUnderlineCSSStyles[CPUnderlineStylePatternDash]  = "dashed";

/*
    The text view answers these events. The browser must not select the letters or open a menu of its own.
*/
var _CPTextRunElementIgnoreEvent = function() { return false; };

/* @ignore
    Shows a run of text in the page. Text has a page element of its own, inside that of the text view. An attachment is
    shown by its view, and a tab shows nothing.

    The line fragment decides when the run is shown and where. How the page shows it is decided here.
*/
@implementation _CPTextRunElement : CPObject
{
    _CPTextRun      _run;
    DOMElement      _DOMElement;    // shows the text, nil until its line comes into view
    BOOL            _isInPage;
    BOOL            _isMoved;       // since it was last placed
    BOOL            _isCutOff;
    CPString        _shownParts;    // describes the decorations and temporary colors in the element

    // What the colors in the element were made for. In AppKit, every object has a variable _theme already.
    CPAppearance    _drawnAppearance;
    CPTheme         _drawnTheme;
}

- (id)initWithRun:(_CPTextRun)aRun
{
    if (self = [super init])
    {
        _run = aRun;
        _isInPage = NO;
        _isMoved = NO;
        _isCutOff = NO;
        _shownParts = "";
    }

    return self;
}

// MARK: -
// MARK: Text

/* @ignore
    Makes the page element for the text, if there is none yet. It is not in the page before it is placed.
*/
- (void)makeText
{
    if (_DOMElement)
        return;

    _DOMElement = [self _newElementForText];

    if (!_DOMElement)
        return;

    var style = _DOMElement.style;

    // This comes first, because it sets the kerning and the ligatures as well.
    style.font = [[_run font] cssString];

    if ([_run wordSpacing])
        style.wordSpacing = [_run wordSpacing] + "px";

    if ([_run spacing])
        Object.assign(style, [_run spacing]);

    [self _writeColors];
}

/*
    Returns a page element showing the run's text, or nil without renderable
    text or a page.
*/
- (DOMElement)_newElementForText
{
    var string = _CPStringWithoutControlCharacters([_run string] || @"");

    if (!string || !CPDOMAvailable)
        return nil;

    var element = document.createElement("span"),
        style = element.style;

    element.oncontextmenu = element.onmousedown = element.onselectstart = _CPTextRunElementIgnoreEvent;

    style.position = "absolute";
    style.visibility = "visible";
    style.padding = "0px";
    style.margin = "0px";
    style.whiteSpace = "pre";
    style.backgroundColor = "transparent";

    if (CPFeatureIsCompatible(CPJavaScriptInnerTextFeature))
        element.innerText = string;
    else if (CPFeatureIsCompatible(CPJavaScriptTextContentFeature))
        element.textContent = string;

    return element;
}

/* @ignore
    Gives the text the colors that it has in the current drawing appearance and theme.

    2026-12-25: Problem: after a change between light and dark, text that was already on the screen kept its old color,
    although a system color such as +[CPColor textColor] has another value now. Cause: the colors were written once,
    when the element was made. A dynamic color depends on the appearance and the theme that the view draws with, so the
    colors are written again when one of them is another one.
*/
- (void)useDrawingAppearance
{
    var appearance = [CPAppearance currentDrawingAppearance],
        theme = _CPThemeCurrentDrawing();

    if (_drawnAppearance === appearance && _drawnTheme === theme)
        return;

    _drawnAppearance = appearance;
    _drawnTheme = theme;

    if (_DOMElement)
        [self _writeColors];
}

/* @ignore
    Writes the color and the shadow of the text. The lines that the browser draws are inside the element, so they have
    the shadow too.
*/
- (void)_writeColors
{
    if ([_run color])
        _DOMElement.style.color = [[_run color] cssString];

    if ([_run shadow])
        _DOMElement.style.textShadow = [[_run shadow] cssString];
}

// MARK: -
// MARK: Place

/* @ignore
    Returns whether the run is in the page and has not moved since it was placed there.
*/
- (BOOL)isPlaced
{
    return _isInPage && !_isMoved;
}

/* @ignore
    Places the run in a text view, and adds it to the page if it is not there yet. A tab shows nothing, and neither does
    text whose line has not been in view.

    A run is cut off where its line ends. The other sides are 1em further out, because parts of a letter can stand
    outside its box, for example in an italic font. A run that ends before the line does is not cut.
    @param aPoint the upper left corner of the run in the text view
    @param aWidth the room from there to the end of a clipped line, or \c nil if the line is not clipped
*/
- (void)placeAtPoint:(CGPoint)aPoint visibleWidth:(float)aWidth inTextView:(CPTextView)aTextView
{
    var view = [_run attachmentView];

    if (!view && !_DOMElement)
        return;

    if (view)
        [view setFrameOrigin:aPoint];
    else
    {
        _DOMElement.style.left = aPoint.x + "px";
        _DOMElement.style.top = aPoint.y + "px";
    }

    if (aWidth !== nil)
    {
        [self _setClipPath:"inset(-1em calc(100% - " + aWidth + "px) -1em -1em)"];
        _isCutOff = YES;
    }

    if (!_isInPage)
    {
        if (view)
            [aTextView addSubview:view];
        else
            aTextView._DOMElement.appendChild(_DOMElement);
    }

    _isInPage = YES;
    _isMoved = NO;
}

/* @ignore
    Moves the run with its line, down or, if the distance is below 0, up. The run is placed again when it is next
    drawn, because a position that is read back from the page can have lost decimals.
*/
- (void)moveDownBy:(float)aDistance
{
    if (!_isInPage)
        return;

    var view = [_run attachmentView];

    if (view)
    {
        // Changing the frame directly would leave the view where it is on the screen. When the run is placed again,
        // -setFrameOrigin: would find the view already at its new origin and do nothing.
        var origin = [view frameOrigin];

        [view setFrameOrigin:CGPointMake(origin.x, origin.y + aDistance)];
    }
    else
        _DOMElement.style.top = (parseFloat(_DOMElement.style.top) + aDistance) + "px";

    _isMoved = YES;
}

- (void)removeFromPage
{
    if (!_isInPage)
        return;

    var view = [_run attachmentView];

    if (view)
    {
        [view removeFromSuperview];

        // The view is shown again on another line, where it may have room.
        if (_isCutOff)
            [self _setClipPath:""];
    }

    /*
        2026-12-24: Problem: after a text container with visible text was given another text view, the next change of
        the text raised an exception. Cause: the old text was removed from the text view that the text container has
        now, but it was still in the one that it had before.
    */
    else
        _DOMElement.parentNode.removeChild(_DOMElement);

    _isInPage = NO;
    _isCutOff = NO;
}

/* @ignore
    Sets the CSS clip path of the text or of the attachment.
*/
- (void)_setClipPath:(CPString)aClipPath
{
    if (CPDOMAvailable)
        (_DOMElement || [_run attachmentView]._DOMElement).style.clipPath = aClipPath;
}

// MARK: -
// MARK: Decorations and temporary colors

/* @ignore
    Writes the decorations and the temporary colors of the run in its element, if they are not the ones that it shows.
    This is also the case if a color has another value in the current drawing appearance.
*/
- (void)updateDecorationsAndColors
{
    if (!_DOMElement)
        return;

    var parts = [self _parts],
        description = parts.length ? JSON.stringify(parts) : "";

    if (description === _shownParts)
        return;

    _shownParts = description;
    [self _writeParts:parts];
}

/* @ignore
    Writes the text again, with these parts in place of those that are there.
*/
- (void)_writeParts:(CPArray)someParts
{
    var string = [_run string];

    _DOMElement.textContent = "";
    [self _appendText:string inRange:CPMakeRange(0, string.length) withParts:someParts toElement:_DOMElement];
}

/* @ignore
    Appends the characters of a string in aRange to an element. Each piece of text that the first of the parts covers
    gets an element of its own. The other parts are drawn inside these elements and between them.
*/
- (void)_appendText:(CPString)aString inRange:(CPRange)aRange withParts:(CPArray)someParts toElement:(DOMElement)anElement
{
    if (!aRange.length)
        return;

    if (!someParts.length)
    {
        anElement.append(_CPStringWithoutControlCharacters(aString.substr(aRange.location, aRange.length)));
        return;
    }

    var ranges = someParts[0].ranges,
        otherParts = someParts.slice(1),
        location = aRange.location;

    for (var i = 0; i < ranges.length; i++)
    {
        var coveredRange = CPIntersectionRange(ranges[i], aRange);

        if (!coveredRange.length)
            continue;

        [self _appendText:aString inRange:CPMakeRange(location, coveredRange.location - location) withParts:otherParts toElement:anElement];

        var coveredElement = document.createElement("span");

        Object.assign(coveredElement.style, someParts[0].properties);
        [self _appendText:aString inRange:coveredRange withParts:otherParts toElement:coveredElement];
        anElement.append(coveredElement);
        location = CPMaxRange(coveredRange);
    }

    [self _appendText:aString inRange:CPMakeRange(location, CPMaxRange(aRange) - location) withParts:otherParts toElement:anElement];
}

/* @ignore
    Returns everything that is drawn inside the element. Each part is an object with the ranges of the text that it
    covers and its CSS properties. The colors come first, so the decorations are inside their elements. A decoration
    without a color of its own takes that of the text around it.
*/
- (CPArray)_parts
{
    return [self _colorParts].concat([self _decorationParts]);
}

/* @ignore
    Returns the parts for the temporary colors and shadows. What the run has itself is left out, because its element
    has it already. All colors are those of the current drawing appearance.
*/
- (CPArray)_colorParts
{
    return [_run temporaryColors].map(function(aTemporaryColor)
    {
        var properties = {};

        if (aTemporaryColor.color !== [_run color])
            properties.color = [aTemporaryColor.color cssString];

        if (aTemporaryColor.shadow !== [_run shadow])
            properties.textShadow = [aTemporaryColor.shadow cssString];

        return {ranges: aTemporaryColor.ranges, properties: properties};
    });
}

/* @ignore
    Returns the parts for the underlines and the strikethrough.
*/
- (CPArray)_decorationParts
{
    return [_run decorations].map(function(aDecoration)
    {
        return {ranges: [aDecoration ranges], properties: [self _CSSPropertiesOfDecoration:aDecoration]};
    });
}

/* @ignore
    Returns the CSS properties that draw a line below or through the text.

    The browser draws the lines that CSS has a style for, and leaves a gap where a letter reaches down through an
    underline. CSS has no dashes with dots, no double line with a pattern, and no place for a strikethrough other than
    the usual one. These lines are drawn as a background, which has no such gaps and is behind the letters.
*/
- (JSObject)_CSSPropertiesOfDecoration:(_CPTextDecoration)aDecoration
{
    var font = [_run font],
        isDouble = [aDecoration isDouble],
        thickness = [aDecoration thicknessForFont:font],
        top = [aDecoration topForFont:font],
        pattern = [aDecoration pattern],
        lineStyle = isDouble ? (pattern ? nil : "double") : _CPUnderlineCSSStyles[pattern],
        color = [aDecoration color] ? [[aDecoration color] cssString] : "currentColor";

    if (lineStyle && [aDecoration isAtUsualPlaceForFont:font])
        return {
            textDecorationLine: [aDecoration isStrikethrough] ? "line-through" : "underline",
            textDecorationStyle: lineStyle,
            textDecorationThickness: [aDecoration isThick] ? thickness + "px" : "auto",
            textDecorationColor: color
        };

    var lengths = [aDecoration patternLengths] || [1.0],
        stops = [],
        x = 0.0;

    // Dashes and gaps take turns.
    for (var i = 0; i < lengths.length; i++)
    {
        var end = x + lengths[i] * thickness;

        stops.push((i % 2 ? "transparent " : color + " ") + x + "px " + end + "px");
        x = end;
    }

    var image = "repeating-linear-gradient(90deg, " + stops.join(", ") + ")";

    // The padding makes room for a line that is lower than the letters. It does not change the height of the text.
    return {
        backgroundImage: isDouble ? image + ", " + image : image,
        backgroundPosition: isDouble ? "0px " + top + "px, 0px " + (top + 2.0 * thickness) + "px" : "0px " + top + "px",
        backgroundSize: "100% " + thickness + "px",
        backgroundRepeat: "no-repeat",
        paddingBottom: 4.0 * thickness + "px"
    };
}

@end
