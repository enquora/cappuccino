/*
 *  CPTextView+Geometry.j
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

@import "CPTextViewCore.j"

@class CPClipView

/* @ignore
    Returns aLength, or the limit that it has passed.
*/
var _CPLengthWithinLimits = function(aLength, aMinimum, aMaximum)
{
    if (aLength < aMinimum)
        return aMinimum;

    return aLength > aMaximum ? aMaximum : aLength;
};

/*
    Where things are: the text container in the text view, the part of the text view that is in view, the size of the
    text view, and the place of the insertion point for a location in the text.

    Places in the text are in the coordinate system of the text container, as in the layout manager. The origin of the
    text container, -textContainerOrigin, is added to them for a place in the text view.
*/
@implementation CPTextView (Geometry)

// MARK: -
// MARK: The text container in the text view

- (void)setTextContainerInset:(CGSize)aSize
{
    _textContainerInset = aSize;
    [self invalidateTextContainerOrigin];

    // A container that tracks the text view's size must shrink or grow with the new inset.
    [_textContainer _fitToTextView];

    // The lines start at another place, also in a container that keeps its size.
    [self _updateRulerIfClient];
}

- (void)invalidateTextContainerOrigin
{
    _textContainerOrigin.x = _bounds.origin.x;
    _textContainerOrigin.x += _textContainerInset.width;

    _textContainerOrigin.y = _bounds.origin.y;
    _textContainerOrigin.y += _textContainerInset.height;

    [[self inputContext] invalidateCharacterCoordinates];
}

/* @ignore
    Updates the ruler, which shows where the lines begin and end. The layout manager sends this message when the size
    or the shape of the text container has changed, and the text is laid out again.

    2026-12-24: Problem: after a change of width, the ruler showed the end of the lines where it had been before.
    Cause: the markers were placed only after a change of the selection, the text or the paragraph style.
*/
- (void)_textContainerGeometryDidChange
{
    [self _updateRulerIfClient];
}

// MARK: -
// MARK: The part in view

- (void)viewWillMoveToSuperview:(CPView)aView
{
    if ([aView isKindOfClass:[CPClipView class]])
        _observedClipView = aView;
    else
        [self _stopObservingClipView];

    [super viewWillMoveToSuperview:aView];
}

- (void)_startObservingClipView
{
    if (!_observedClipView)
        return;

    var defaultCenter = [CPNotificationCenter defaultCenter];

    [_observedClipView setPostsFrameChangedNotifications:YES];
    [_observedClipView setPostsBoundsChangedNotifications:YES];

    [defaultCenter addObserver:self
                      selector:@selector(superviewFrameChanged:)
                          name:CPViewFrameDidChangeNotification
                        object:_observedClipView];

    [defaultCenter addObserver:self
                      selector:@selector(superviewBoundsChanged:)
                          name:CPViewBoundsDidChangeNotification
                        object:_observedClipView];
}

- (void)_stopObservingClipView
{
    if (!_observedClipView)
        return;

    var defaultCenter = [CPNotificationCenter defaultCenter];

    [defaultCenter removeObserver:self
                             name:CPViewFrameDidChangeNotification
                           object:_observedClipView];

    [defaultCenter removeObserver:self
                             name:CPViewBoundsDidChangeNotification
                           object:_observedClipView];

    _observedClipView = nil;
}

/*!
    @ignore
*/
- (void)superviewBoundsChanged:(CPNotification)aNotification
{
    _exposedRect = nil;
    [self setNeedsDisplay:YES];
    [[self inputContext] invalidateCharacterCoordinates];
}

/*!
    @ignore
*/
- (void)superviewFrameChanged:(CPNotification)aNotification
{
    _exposedRect = nil;
    [self sizeToFit];
}

- (void)setBoundsSize:(CGSize)aSize
{
    _exposedRect = nil; // Clear the cached visible rect when bounds change
    [super setBoundsSize:aSize];
}

- (CGRect)exposedRect
{
    if (!_exposedRect)
    {
        var superview = [self superview];

        if ([superview isKindOfClass:[CPClipView class]])
            _exposedRect = [superview bounds];
        else
            _exposedRect = [self bounds];
    }

    return _exposedRect;
}

// MARK: -
// MARK: The size of the text view

- (void)sizeToFit
{
    [self setFrameSize:[self frameSize]];
}

- (void)setConstrainedFrameSize:(CGSize)desiredSize
{
    [self setFrameSize:desiredSize];
}

- (void)setFrameSize:(CGSize)aSize
{
    _exposedRect = nil; // Clear the cached visible rect so it gets recalculated at the new size

    var size = [self _sizeForTextFromSize:aSize];

    /*
        2026-12-25: Problem: zoomed text did not wrap at the edge of the window. Its lines ran past it when
        zoomed in, and a press below the text missed the text view when zoomed out. Cause: the text view was
        made at least as large as the frame of the clip view. The visible part of the text view is the clip
        view's bounds, which are smaller than its frame when zoomed in, and larger when zoomed out.
    */
    if ([[self superview] isKindOfClass:[CPClipView class]])
    {
        var visibleSize = [[self superview] boundsSize];

        size.width = MAX(size.width, visibleSize.width);
        size.height = MAX(size.height, visibleSize.height);
    }

    [super setFrameSize:size];
}

/* @ignore
    Returns a size that fits the text in each direction in which the text view follows it, between -minSize and
    -maxSize. In the other direction it is that of aSize.
*/
- (CGSize)_sizeForTextFromSize:(CGSize)aSize
{
    var size = CGSizeCreateCopy(aSize);

    // Without a layout manager there is no text to fit, and the text view takes the size it is given.
    if (!_layoutManager || !(_isHorizontallyResizable || _isVerticallyResizable))
        return size;

    var minSize = [self minSize],
        maxSize = [self maxSize],
        textRect = [self _usedRectOfText];

    // The width of text is a fraction, and Apple's NSString documentation raises the size of text to whole points for a
    // view.
    if (_isHorizontallyResizable)
        size.width = _CPLengthWithinLimits(CEIL(CGRectGetMaxX(textRect) + 2 * _textContainerInset.width), minSize.width, maxSize.width);

    /*
        2026-12-23: The end of a text that began with a tall image could not be scrolled to. The height was the distance
        from the first character to the last, as if the first character stood at the top of the text. On a line with a
        tall image, a list item's marker stands at the bottom of the line, so the view was too short by the height above
        the marker. The height is now measured from the top of the text container.
    */
    if (_isVerticallyResizable)
        size.height = _CPLengthWithinLimits(CGRectGetMaxY(textRect) + 2 * _textContainerInset.height, minSize.height, maxSize.height);

    return size;
}

/*
    Returns the area the text view must fit: the used rectangles of all lines in
    its own text container, including the extra line fragment.
*/
- (CGRect)_usedRectOfText
{
    // Prevents measuring an outdated layout, since reading the used rectangle does not lay out the text.
    [_layoutManager ensureLayoutForTextContainer:_textContainer];

    var rect = [_layoutManager usedRectForTextContainer:_textContainer];

    if ([_layoutManager extraLineFragmentTextContainer] === _textContainer)
        rect = CGRectUnion(rect, [_layoutManager extraLineFragmentUsedRect]);

    return rect;
}

/* @ignore
    Fits a text container that tracks the size of the text view, before observers learn of the new size.
*/
- (void)_frameSizeDidChange
{
    [_textContainer _fitToTextView];
}

// MARK: -
// MARK: Scrolling

- (void)scrollRangeToVisible:(CPRange)aRange
{
    var rect;

    // Text that is not laid out has no place of its own. The end of the last line is shown for it.
    if (aRange.length && aRange.location < [self _endOfLaidOutText])
        rect = [_layoutManager boundingRectForGlyphRange:aRange inTextContainer:_textContainer];
    else
    {
        rect = [self _insertionPointRectAtLocation:aRange.location];
        rect.size.width = 1.0;
    }

    [self scrollRectToVisible:CGRectOffset(rect, _textContainerOrigin.x, _textContainerOrigin.y)];
}

// MARK: -
// MARK: The place of the insertion point

/*
    Returns the rectangle whose left edge marks the insertion point at
    aLocation: beside that character, past the last laid-out character, or on the
    extra line fragment. When beside a character, its height matches the line
    and its width matches the character.
*/
- (CGRect)_insertionPointRectAtLocation:(int)aLocation
{
    if ([self _isOnEmptyLastLineAtLocation:aLocation])
        return [self _insertionPointRectOnEmptyLastLine];

    // Substitutes an empty rectangle if there is no layout manager.
    var range = CPMakeRange([self _indexOfLaidOutCharacterAtLocation:aLocation], 1),
        rect = [_layoutManager boundingRectForGlyphRange:range inTextContainer:_textContainer] || CGRectMakeZero();

    if (aLocation >= [self _endOfLaidOutText])
        rect.origin.x = CGRectGetMaxX(rect);

    return rect;
}

/*
    Returns the rectangle of the insertion point on the extra line fragment: at
    the place of text typed there, after the line fragment padding.
*/
- (CGRect)_insertionPointRectOnEmptyLastLine
{
    var rect = [_layoutManager extraLineFragmentUsedRect];

    rect.origin.x += [_textContainer lineFragmentPadding];
    rect.size.width = 1.0;

    return rect;
}

/*
    Reports whether aLocation is on the extra line fragment, the empty line in an
    empty document or after a trailing line terminator.
*/
- (BOOL)_isOnEmptyLastLineAtLocation:(int)aLocation
{
    if (aLocation < [_layoutManager numberOfCharacters])
        return NO;

    // Prevents finding an outdated extra line fragment, since reading it does not lay out the text.
    [_layoutManager ensureLayoutForTextContainer:_textContainer];

    return !![_layoutManager extraLineFragmentTextContainer];
}

/* @ignore
    Returns the index of the character whose position on screen stands for aLocation. That is the character
    at aLocation. At the end of the text, and anywhere in text that is not laid out, it is the last character
    that is laid out, and the insertion point stands after it.

    2026-12-24: Problem: in text after the maximum number of lines of the text container, the insertion point
    stood in the upper left corner of the text view, and the last line was not scrolled into view. Down went
    to the end of the whole text, and Up did nothing. Cause: a character that is not laid out has an empty
    rectangle at the origin, which was used as its position.
*/
- (int)_indexOfLaidOutCharacterAtLocation:(int)aLocation
{
    return MAX(0, MIN(aLocation, [self _endOfLaidOutText] - 1));
}

/* @ignore
    Returns the location after the last character that has a line. Text without a line comes after the maximum
    number of lines of the last text container. Text whose layout is invalid is laid out first, which the
    method of the layout manager does not do.
*/
- (int)_endOfLaidOutText
{
    [_layoutManager ensureLayoutForTextContainer:_textContainer];

    return [_layoutManager firstUnlaidCharacterIndex];
}

@end
