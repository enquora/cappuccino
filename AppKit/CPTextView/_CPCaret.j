/*
 *  _CPCaret.j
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
@import <Foundation/CPTimer.j>

@import "CGGeometry.j"
@import "CPColor.j"
@import "CPCompatibility.j"

@class CPTextView

@global document

/* @ignore
    The insertion point on screen: a bar in a text view that can blink. It knows nothing about the text. The text view
    decides where it stands and whether it is drawn, see CPTextView+Drawing.j.
*/
@implementation _CPCaret : CPObject
{
    CPTextView  _textView;
    DOMElement  _caretDOM;
    CGRect      _rect                   @accessors(readonly, getter=rect);

    CPTimer     _caretTimer;

    /* Each blink turns the insertion point on or off. */
    BOOL        _isTurnedOn             @accessors(readonly, getter=isTurnedOn);

    /* While this is YES, a blink does not turn the insertion point off. */
    BOOL        _permanentlyVisible     @accessors(property=permanentlyVisible);
}

- (id)initWithTextView:(CPTextView)aTextView
{
    if (self = [super init])
    {
        _textView = aTextView;

        if (CPDOMAvailable)
        {
            _caretDOM = document.createElement("span");
            _caretDOM.style.position = "absolute";
            _caretDOM.style.visibility = "visible";
            _caretDOM.style.padding = "0px";
            _caretDOM.style.margin = "0px";
            _caretDOM.style.whiteSpace = "pre";
            _caretDOM.style.backgroundColor = "black";
            _caretDOM.style.width = "1px";
            _caretDOM.style.zIndex = 10001;

            _textView._DOMElement.appendChild(_caretDOM);
        }
    }

    return self;
}

// MARK: -
// MARK: Appearance

- (void)setRect:(CGRect)aRect
{
    _rect = CGRectCreateCopy(aRect);

    if (CPDOMAvailable)
    {
        _caretDOM.style.left = aRect.origin.x + "px";
        _caretDOM.style.top = aRect.origin.y + "px";
        _caretDOM.style.height = aRect.size.height + "px";
    }
}

- (void)setColor:(CPColor)aColor
{
    if (CPDOMAvailable)
        _caretDOM.style.backgroundColor = [aColor cssString] || "black";
}

/* @ignore
    Shows or hides the insertion point. If it blinks, it goes on blinking.
*/
- (void)setVisible:(BOOL)shouldBeVisible
{
    if (CPDOMAvailable)
        _caretDOM.style.visibility = shouldBeVisible ? "visible" : "hidden";
}

/* @ignore
    Hides the insertion point, and ends its blinking.
*/
- (void)hide
{
    [self setVisible:NO];
    [self stopBlinking];
}

// MARK: -
// MARK: Blinking

/* @ignore
    Turns the insertion point on, and lets it blink from then on.
*/
- (void)startBlinking
{
    _isTurnedOn = YES;

    if ([self isBlinking])
        return;

    _caretTimer = [CPTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(_blinkCaret:) userInfo:nil repeats:YES];
}

- (BOOL)isBlinking
{
    return [_caretTimer isValid];
}

- (void)stopBlinking
{
    _isTurnedOn = NO;

    if (_caretTimer)
    {
        [_caretTimer invalidate];
        _caretTimer = nil;
    }
}

- (void)_blinkCaret:(CPTimer)aTimer
{
    _isTurnedOn = !_isTurnedOn || _permanentlyVisible;
    [_textView setNeedsDisplayInRect:_rect];
}

@end
