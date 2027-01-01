/*
 *  CPTextContainer.j
 *  AppKit
 *
 *  Created by Emmanuel Maillard on 27/02/2010.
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

@import <Foundation/CPGeometry.j>
@import "CPLayoutManager.j"

@class CPTextView
@class CPLayoutManager

/*
    @global
    @group CPLineSweepDirection
*/
CPLineSweepLeft = 0;
/*
    @global
    @group CPLineSweepDirection
*/
CPLineSweepRight = 1;
/*
    @global
    @group CPLineSweepDirection
*/
CPLineSweepDown = 2;
/*
    @global
    @group CPLineSweepDirection
*/
CPLineSweepUp = 3;

/*
    @global
    @group CPLineMovementDirection
*/
CPLineDoesntMove = 0;
/*
    @global
    @group CPLineMovementDirection
*/
CPLineMovesLeft = 1;
/*
    @global
    @group CPLineMovementDirection
*/
CPLineMovesRight = 2;
/*
    @global
    @group CPLineMovementDirection
*/
CPLineMovesDown = 3;
/*
    @global
    @group CPLineMovementDirection
*/
CPLineMovesUp = 4;

/*
    The width and the height of a text container that is made without a size, as in Cocoa. A side without a
    limit is laid out with the same length.
*/
var CPTextContainerDefaultLength = 1e7;

/*!
    @ingroup appkit
    @class CPTextContainer
*/
@implementation CPTextContainer : CPObject
{
    float           _lineFragmentPadding    @accessors(property=lineFragmentPadding);
    unsigned        _maximumNumberOfLines   @accessors(property=maximumNumberOfLines);
    CPLineBreakMode _lineBreakMode          @accessors(property=lineBreakMode);
    CGSize          _size;
    CGSize          _sizeBeforeChange;      // only while the layout manager is told of a new size
    CPLayoutManager _layoutManager          @accessors(property=layoutManager);
    CPTextView      _textView               @accessors(property=textView);
    BOOL            _widthTracksTextView;
    BOOL            _heightTracksTextView;
}


// MARK: -
// MARK: Init methods

/*!
    Initializes a text container with the size of the area for text.
    @param aSize the size. See \c -setSize:.
*/
- (id)initWithSize:(CGSize)aSize
{
    self = [super init];

    if (self)
    {
        _size = CGSizeMakeCopy(aSize);
        [self _init];
    }

    return self;
}

/*!
    The older name of \c -initWithSize:.
*/
- (id)initWithContainerSize:(CGSize)aSize
{
    return [self initWithSize:aSize];
}

/*!
    Initializes a text container that is 1e7 points wide and high.
*/
- (id)init
{
    return [self initWithSize:CGSizeMake(CPTextContainerDefaultLength, CPTextContainerDefaultLength)];
}

- (void)_init
{
    // Cocoa's default: room at each end of a line fragment, so that text does not touch the container's edges.
    _lineFragmentPadding = 5.0;
    _maximumNumberOfLines = 0;
    _lineBreakMode = CPLineBreakByWordWrapping;
}

// MARK: -
// MARK: Setter methods

/*!
    Sets the layout manager of the text container. A layout manager sends this message when the text
    container is added to it or removed from it. To give a text container a layout manager, use
    \c -[CPLayoutManager addTextContainer:]. To exchange its layout manager, use \c -replaceLayoutManager:.

    A new text container has no layout manager, and shows no text until it is added to one.
    @param aLayoutManager the layout manager, or \c nil
*/
- (void)setLayoutManager:(CPLayoutManager)aLayoutManager
{
    if (_layoutManager === aLayoutManager)
        return;

    _layoutManager = aLayoutManager;

    /*
        2026-12-24: Problem: a text view showed the wrong text, or none, if its text container was added
        to a layout manager after the text view was made. Cause: each text container made a layout
        manager of its own, and the text view did not notice when it was given another one.
    */
    [_textView _textObjectsDidChange];
}

/*!
    Replaces the layout manager of this text container, and of all other text containers that share it. The
    new layout manager also takes the place of the old one in the text storage, so the text containers and
    their text views keep their text.

    The old layout manager has no text storage and no text containers afterwards.
    @param newLayoutManager the layout manager that takes the place of the present one
*/
- (void)replaceLayoutManager:(CPLayoutManager)newLayoutManager
{
    if (!newLayoutManager || newLayoutManager === _layoutManager)
        return;

    [_layoutManager _transferTextObjectsToLayoutManager:newLayoutManager];

    // A text container that had no layout manager was not among those transferred.
    if (_layoutManager !== newLayoutManager)
        [newLayoutManager addTextContainer:self];
}

/*!
    Returns the size of the area for text. See \c -setSize:.
*/
- (CGSize)size
{
    return CGSizeMakeCopy(_size);
}

/*!
    Sets the size of the area for text, and lays the text out again. Lines wrap at the width. Text that does
    not fit into the height continues in the next text container of the layout manager.

    A width or a height of 0 or less means that there is no limit.
    @param aSize the size
*/
- (void)setSize:(CGSize)aSize
{
    if (CGSizeEqualToSize(_size, aSize))
        return;

    _sizeBeforeChange = _size;
    _size = CGSizeMakeCopy(aSize);

    try
    {
        [_layoutManager textContainerChangedGeometry:self];
    }
    finally
    {
        _sizeBeforeChange = nil;
    }
}

/* @ignore
    Returns the size that the text container had before the change that the layout manager is being told of. If
    something else has changed, such as the line fragment padding, this is the present size.
*/
- (CGSize)_sizeBeforeChange
{
    return CGSizeMakeCopy(_sizeBeforeChange || _size);
}

/*!
    The older name of \c -size.
*/
- (CGSize)containerSize
{
    return [self size];
}

/*!
    The older name of \c -setSize:.
*/
- (void)setContainerSize:(CGSize)aSize
{
    [self setSize:aSize];
}

/* @ignore
    Returns the size that the layout uses. A width or a height without a limit is as large as that of a new
    text container.
*/
- (CGSize)_layoutSize
{
    return CGSizeMake(_size.width > 0.0 ? _size.width : CPTextContainerDefaultLength,
                      _size.height > 0.0 ? _size.height : CPTextContainerDefaultLength);
}

/*!
    Sets the space between the text and each end of a line, and lays the text out again. The default is 5.

    To give a text a margin, use the text container inset of the text view or the indents of the paragraphs.
    @param aPadding the space in points
*/
- (void)setLineFragmentPadding:(float)aPadding
{
    if (_lineFragmentPadding === aPadding)
        return;

    _lineFragmentPadding = aPadding;
    [_layoutManager textContainerChangedGeometry:self];
}

/*!
    Sets how many lines the text container holds, and lays the text out again. Text after the last of these
    lines continues in the next text container of the layout manager. If there is none, it is not laid out
    and does not show. \c -[CPLayoutManager firstUnlaidCharacterIndex] returns where it begins.

    The default is 0, which means that there is no limit.
    @param aNumber the maximum number of lines
*/
- (void)setMaximumNumberOfLines:(unsigned)aNumber
{
    if (_maximumNumberOfLines === aNumber)
        return;

    _maximumNumberOfLines = aNumber;
    [_layoutManager textContainerChangedGeometry:self];
}

/*!
    Sets what happens to the last line in the text container if it is too long, and lays the text out again:

    - \c CPLineBreakByWordWrapping, the default: the line breaks as its paragraph says.
    - \c CPLineBreakByCharWrapping: the line breaks before the first character that does not fit.
    - \c CPLineBreakByClipping: the line holds the rest of its paragraph, and ends at the margin.
    - \c CPLineBreakByTruncatingHead, \c CPLineBreakByTruncatingTail, \c CPLineBreakByTruncatingMiddle: the
      line holds the rest of its paragraph. An ellipsis stands in place of the text that has no room, at the
      beginning, at the end or in the middle of the line.

    The last line is known only if the text container has a maximum number of lines, see
    \c -setMaximumNumberOfLines:. For the lines above it, and for text without a maximum, set the line break
    mode of the paragraph style.
    @param aMode the line break mode
*/
- (void)setLineBreakMode:(CPLineBreakMode)aMode
{
    if (_lineBreakMode === aMode)
        return;

    _lineBreakMode = aMode;
    [_layoutManager textContainerChangedGeometry:self];
}

/*!
    Returns whether the width of the text container follows the width of its text view. The default is \c NO.
*/
- (BOOL)widthTracksTextView
{
    return _widthTracksTextView;
}

/*!
    Sets whether the width of the text container follows the width of its text view. The text container is
    narrower than the text view by twice the width of the text container inset.

    Do not use this in a text view that is horizontally resizable: the text view takes its width from the
    text, and the text would take its width from the text view.
    @param flag \c YES if the text container follows the text view. This takes effect at the next change
           of the text view's size.
*/
- (void)setWidthTracksTextView:(BOOL)flag
{
    _widthTracksTextView = flag;
}

/*!
    Returns whether the height of the text container follows the height of its text view. The default is \c NO.
*/
- (BOOL)heightTracksTextView
{
    return _heightTracksTextView;
}

/*!
    Sets whether the height of the text container follows the height of its text view. The text container is
    lower than the text view by twice the height of the text container inset.

    Do not use this in a text view that is vertically resizable: the text view takes its height from the
    text, and the room for the text would depend on the height of the text view.
    @param flag \c YES if the text container follows the text view. This takes effect at the next change
           of the text view's size.
*/
- (void)setHeightTracksTextView:(BOOL)flag
{
    _heightTracksTextView = flag;
}

/* @ignore
    Fits the text container inside the text container inset of its text view, in each direction that it
    tracks. The text view sends this message when its size or its inset changes.

    2026-12-24: Problem: an application that observed the frame of a text view received no more
    notifications once its text container stopped tracking its size. If the application turned the
    notifications off, the text no longer followed the text view. Cause: the text container observed the
    same notifications, and turned them on and off for its own use. The text view now sends this message.
*/
- (void)_fitToTextView
{
    if (!_textView)
        return;

    // As in Cocoa, a tracking container fills the text view inside its text container inset on both sides.
    var newSize = CGSizeMake(_size.width, _size.height),
        frameSize = [_textView frame].size,
        inset = [_textView textContainerInset];

    if (_widthTracksTextView)
        newSize.width = MAX(0.0, frameSize.width - 2.0 * inset.width);

    if (_heightTracksTextView)
        newSize.height = MAX(0.0, frameSize.height - 2.0 * inset.height);

    [self setSize:newSize];
}

/*!
    Sets the text view that shows the text of the text container. The text leaves the old text view, which
    has no text container afterwards. The new text view leaves the text container that it had before.

    A text container needs no text view to lay text out, only to show it.
    @param aTextView the text view, or \c nil
*/
- (void)setTextView:(CPTextView)aTextView
{
    if (_textView === aTextView)
        return;

    var oldTextView = _textView;

    [self _leaveTextView];
    [[aTextView textContainer] _leaveTextView];
    [oldTextView setTextContainer:nil];

    if (!aTextView)
        return;

    _textView = aTextView;
    [_textView setTextContainer:self];
    [self _fitToTextView];
    [_layoutManager textContainerChangedTextView:self];
}

/* @ignore
    Leaves the text view and takes the text along. The text view still refers to this text container, and has
    to be given another one, or none.
*/
- (void)_leaveTextView
{
    if (!_textView)
        return;

    _textView = nil;
    [_layoutManager textContainerChangedTextView:self];
}

- (BOOL)containsPoint:(CGPoint)aPoint
{
    var size = [self _layoutSize];

    return CGRectContainsPoint(CGRectMake(0, 0, size.width, size.height), aPoint);
}

/*!
    Returns whether the text can fill the whole rectangle of the text container. It cannot if there is a
    maximum number of lines.
*/
- (BOOL)isSimpleRectangularTextContainer
{
    return _maximumNumberOfLines === 0;
}

/*!
    Keeps a line within the width of the text container, by returning the part of its proposed line fragment rectangle
    that lies within this width. The typesetter sends this message for each line. Lines wrap at the width of the text
    container, also if a subclass returns a narrower rectangle.
    @param proposedRect the proposed rectangle, in the coordinate system of the text container
    @param characterIndex the index of the line's first character
    @param baseWritingDirection the writing direction of the line's paragraph
    @param remainingRect returns the rectangle to the right of the returned one. May be \c nil.
*/
- (CGRect)lineFragmentRectForProposedRect:(CGRect)proposedRect
                                  atIndex:(unsigned)characterIndex
                         writingDirection:(CPWritingDirection)baseWritingDirection
                            remainingRect:(CGRectPointer)remainingRect
{
    return [self lineFragmentRectForProposedRect:proposedRect
                                  sweepDirection:CPLineSweepRight
                               movementDirection:CPLineMovesDown
                                   remainingRect:remainingRect];
}

- (CGRect)lineFragmentRectForProposedRect:(CGRect)proposedRect
                           sweepDirection:(CPLineSweepDirection)sweep
                        movementDirection:(CPLineMovementDirection)movement
                            remainingRect:(CGRectPointer)remainingRect
{
    var resultRect = CGRectCreateCopy(proposedRect),
        width = [self _layoutSize].width;

    if (sweep != CPLineSweepRight || movement != CPLineMovesDown)
    {
        CPLog.trace(@"FIXME: unsupported sweep (" + sweep + ") or movement (" + movement + ")");
        return CGRectMakeZero();
    }

    if (resultRect.origin.x + resultRect.size.width > width)
        resultRect.size.width = width - resultRect.origin.x;

    if (resultRect.size.width < 0)
        resultRect = CGRectMakeZero();

    if (remainingRect)
    {
        remainingRect.origin.x = resultRect.origin.x + resultRect.size.width;
        remainingRect.origin.y = resultRect.origin.y;
        remainingRect.size.height =  resultRect.size.height;
        remainingRect.size.width = width - (resultRect.origin.x + resultRect.size.width);
    }

    return resultRect;
}

@end


var CPTextContainerSizeKey  = @"CPTextContainerSizeKey",
    CPTextContainerLayoutManagerKey  = @"CPTextContainerLayoutManagerKey",
    CPTextContainerWidthTracksTextViewKey  = @"CPTextContainerWidthTracksTextViewKey",
    CPTextContainerHeightTracksTextViewKey  = @"CPTextContainerHeightTracksTextViewKey",
    CPTextContainerLineFragmentPaddingKey   = @"CPTextContainerLineFragmentPaddingKey",
    CPTextContainerMaximumNumberOfLinesKey  = @"CPTextContainerMaximumNumberOfLinesKey",
    CPTextContainerLineBreakModeKey  = @"CPTextContainerLineBreakModeKey";

@implementation CPTextContainer (CPCoding)

- (id)initWithCoder:(CPCoder)aCoder
{
    self = [super init];

    if (self)
    {
        [self _init];

        _size = [aCoder decodeSizeForKey:CPTextContainerSizeKey];
        _widthTracksTextView = [aCoder decodeBoolForKey:CPTextContainerWidthTracksTextViewKey];
        _heightTracksTextView = [aCoder decodeBoolForKey:CPTextContainerHeightTracksTextViewKey];

        // Archives made before the padding was archived keep the default from _init.
        if ([aCoder containsValueForKey:CPTextContainerLineFragmentPaddingKey])
            _lineFragmentPadding = [aCoder decodeFloatForKey:CPTextContainerLineFragmentPaddingKey];

        _maximumNumberOfLines = [aCoder decodeIntForKey:CPTextContainerMaximumNumberOfLinesKey];
        _lineBreakMode = [aCoder decodeIntForKey:CPTextContainerLineBreakModeKey];

        // The text is laid out now, so this follows the other settings.
        [[aCoder decodeObjectForKey:CPTextContainerLayoutManagerKey] addTextContainer:self];
    }

    return self;
}

- (void)encodeWithCoder:(CPCoder)aCoder
{
    [aCoder encodeSize:_size forKey:CPTextContainerSizeKey];
    [aCoder encodeObject:_layoutManager forKey:CPTextContainerLayoutManagerKey];
    [aCoder encodeBool:_widthTracksTextView forKey:CPTextContainerWidthTracksTextViewKey];
    [aCoder encodeBool:_heightTracksTextView forKey:CPTextContainerHeightTracksTextViewKey];
    [aCoder encodeFloat:_lineFragmentPadding forKey:CPTextContainerLineFragmentPaddingKey];
    [aCoder encodeInt:_maximumNumberOfLines forKey:CPTextContainerMaximumNumberOfLinesKey];
    [aCoder encodeInt:_lineBreakMode forKey:CPTextContainerLineBreakModeKey];
}

@end
