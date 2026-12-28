/*
 *  _CPTextBackgroundBox.j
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
@import <Foundation/CPString.j>

@import "CGGeometry.j"
@import "CPColor.j"
@import "CPCompatibility.j"

@class CPTextView

@global document

/* @ignore
    A filled rectangle behind the text of a text view: a part of a background color or of the selection. A box that
    was added later is in front of the earlier ones.
*/
@implementation _CPTextBackgroundBox : CPObject
{
    DOMElement  _boxDOM;
    CGRect      _rect;
    CPString    _colorString;
}

- (id)initWithTextView:(CPTextView)aTextView
{
    if ((self = [super init]) && CPDOMAvailable)
    {
        _boxDOM = document.createElement("span");
        _boxDOM.style.position = "absolute";
        _boxDOM.style.visibility = "visible";
        _boxDOM.style.padding = "0px";
        _boxDOM.style.margin = "0px";
        _boxDOM.style.whiteSpace = "pre";
        _boxDOM.style.zIndex = -1000;
        _boxDOM.oncontextmenu = _boxDOM.onmousedown = _boxDOM.onselectstart = function () { return false; };

        aTextView._DOMElement.appendChild(_boxDOM);
    }

    return self;
}

- (void)removeFromTextView
{
    if (CPDOMAvailable)
        _boxDOM.parentNode.removeChild(_boxDOM);
}

- (void)setRect:(CGRect)aRect color:(CPColor)aColor
{
    var colorString = [aColor cssString];

    // A text view is drawn each time the insertion point blinks. The boxes are the same then.
    if (_rect && CGRectEqualToRect(_rect, aRect) && _colorString === colorString)
        return;

    _rect = CGRectMakeCopy(aRect);
    _colorString = colorString;

    if (!CPDOMAvailable)
        return;

    _boxDOM.style.backgroundColor = colorString;
    _boxDOM.style.left = _rect.origin.x + "px";
    _boxDOM.style.top = _rect.origin.y + "px";
    _boxDOM.style.width = _rect.size.width + "px";
    _boxDOM.style.height = _rect.size.height + "px";
}

@end
