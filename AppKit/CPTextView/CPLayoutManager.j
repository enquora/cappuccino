/*
 *  CPLayoutManager.j
 *  AppKit
 *
 *  Created by Daniel Boehringer on 27/12/2013.
 *  All modifications copyright Daniel Boehringer 2013.
 *  Extensive code formatting and review by Andrew Hankinson
 *  Based on original work by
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

@import "CPText.j"
@import "CGContext.j"
@import "CPGraphicsContext.j"
@import "CPTypesetter.j"
@import "CPFont.j"
@import "CPCompatibility.j"

@global _MakeRangeFromAbs
@global document
@global CPBaselineOffsetAttributeName
@global CPSuperscriptAttributeName
@global CPTextStorageEditedCharacters

@class CPTextContainer
@class CPTextView

function _isNewlineCharacter(chr)
{
    return (chr === '\n' || chr === '\r');
}

function _RectEqualToRectHorizontally(lhsRect, rhsRect)
{
    return (lhsRect.origin.x == rhsRect.origin.x &&
            lhsRect.size.width == rhsRect.size.width &&
            lhsRect.size.height == rhsRect.size.height);
}

_oncontextmenuhandler = function () { return false; };

/*
    The bits of an underline style that hold the line and the pattern.
*/
var _CPUnderlineLineMask    = 0x000F,
    _CPUnderlinePatternMask = 0x0F00;

/*
    The CSS styles of the patterns that CSS has.
*/
var _CPUnderlineCSSStyles = {};

_CPUnderlineCSSStyles[CPUnderlineStylePatternSolid] = "solid";
_CPUnderlineCSSStyles[CPUnderlineStylePatternDot]   = "dotted";
_CPUnderlineCSSStyles[CPUnderlineStylePatternDash]  = "dashed";

/*
    The lengths of the dashes, the dots and the gaps after them, as multiples of the thickness of the line.
*/
var _CPUnderlinePatternLengths = {};

_CPUnderlinePatternLengths[CPUnderlineStylePatternDot]        = [1.0, 1.0];
_CPUnderlinePatternLengths[CPUnderlineStylePatternDash]       = [3.0, 3.0];
_CPUnderlinePatternLengths[CPUnderlineStylePatternDashDot]    = [4.0, 2.0, 1.0, 2.0];
_CPUnderlinePatternLengths[CPUnderlineStylePatternDashDotDot] = [4.0, 2.0, 1.0, 2.0, 1.0, 2.0];

/*
    The CSS values for the values of CPLigatureAttributeName other than 1, the default.
*/
var _CPLigatureCSSValues = {
        0: "no-common-ligatures",
        2: "common-ligatures discretionary-ligatures historical-ligatures"
    };

/*
    Returns the distance from the baseline up to the middle of a strikethrough.
*/
var _CPStrikethroughOffsetForFont = function(aFont)
{
    return [aFont ascender] / 3.0;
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


/*
    The delegate of a layout manager is told when the layout changes, and decides which temporary attributes are drawn.
    All methods are optional.

    -layoutManagerDidInvalidateLayout: is sent when a layout that was complete has become invalid. More changes before
    the next layout do not send it again.

    -layoutManager:didCompleteLayoutForTextContainer:atEnd: is sent after a layout, for each text container that has
    been laid out. The flag is YES for the text container in which the text ends. If the text containers have no room
    for all of the text, the last message has no text container. The delegate may add and remove text containers here,
    for example to make pages. The text is then laid out again, and the delegate is told of the new layout.

    -layoutManager:textContainer:didChangeGeometryFromSize: is sent before the text is laid out again, because the size
    of a text container or something else about its shape has changed.

    -layoutManager:shouldUseTemporaryAttributes:forDrawingToScreen:atCharacterIndex:effectiveRange: is sent when text
    is drawn, also if it has no temporary attributes. The delegate returns the ones to draw, or nil for none, and can
    change the range for which its answer is valid.
*/
@protocol CPLayoutManagerDelegate <CPObject>

@optional
- (void)layoutManagerDidInvalidateLayout:(CPLayoutManager)sender;
- (void)layoutManager:(CPLayoutManager)aLayoutManager didCompleteLayoutForTextContainer:(CPTextContainer)textContainer atEnd:(BOOL)layoutFinishedFlag;
- (void)layoutManager:(CPLayoutManager)aLayoutManager textContainer:(CPTextContainer)textContainer didChangeGeometryFromSize:(CGSize)oldSize;

- (CPDictionary)layoutManager:(CPLayoutManager)aLayoutManager shouldUseTemporaryAttributes:(CPDictionary)attrs forDrawingToScreen:(BOOL)toScreen atCharacterIndex:(unsigned)charIndex effectiveRange:(CPRangePointer)effectiveCharRange;

@end

var CPLayoutManagerDelegate_layoutManagerDidInvalidateLayout_                               = 1 << 0,
    CPLayoutManagerDelegate_layoutManager_didCompleteLayoutForTextContainer_atEnd_          = 1 << 1,
    CPLayoutManagerDelegate_layoutManager_textContainer_didChangeGeometryFromSize_          = 1 << 2,
    CPLayoutManagerDelegate_layoutManager_shouldUseTemporaryAttributes_forDrawingToScreen_  = 1 << 3;

/*!
    @ingroup appkit
    @class CPLayoutManager
*/
@implementation CPLayoutManager : CPObject
{
    id <CPLayoutManagerDelegate> _delegate  @accessors(property=delegate);
    unsigned        _implementedDelegateMethods;

    Class           _lineFragmentFactory    @accessors(setter=setLineFragmentFactory:);
    CPMutableArray  _textContainers         @accessors(getter=textContainers);
    CPTextStorage   _textStorage            @accessors(property=textStorage);
    CPTypesetter    _typesetter             @accessors(property=typesetter);

    CPMutableArray  _lineFragments;
    CPMutableArray  _lineFragmentsForRescue;
    id              _extraLineFragment;

    CPAttributedString _temporaryAttributes;    // the characters of the text storage, with the temporary attributes

    BOOL            _isValidatingLayoutAndGlyphs;
    BOOL            _hasInvalidLayout;      // since the layout was invalidated, until the text is laid out again
    BOOL            _hasCompleteLayout;     // all of the text is laid out, and the layout has not changed since then
    unsigned        _numberOfLayouts;       // so far, to notice that the delegate has caused another one
    CPRange         _removeInvalidLineFragmentsRange;
    CPRange         _lastEditedRange;
}


// MARK: -
// MARK: Init methods

- (id)init
{
    if (self = [super init])
    {
        [self _init];
    }

    return self;
}

- (void)_init
{
    _isValidatingLayoutAndGlyphs    = NO;
    _hasInvalidLayout               = NO;
    _hasCompleteLayout              = NO;
    _numberOfLayouts                = 0;
    _implementedDelegateMethods     = 0;
    _lineFragmentFactory            = [_CPLineFragment class];
    _lineFragments                  = [[CPMutableArray alloc] init];
    _textContainers                 = [[CPMutableArray alloc] init];
    _typesetter                     = [CPTypesetter sharedSystemTypesetter];
    _lastEditedRange                = nil;

    [self _removeAllTemporaryAttributes];
}


// MARK: -
// MARK: Delegate methods

/*!
    Sets the delegate. It can implement any of the methods of CPLayoutManagerDelegate, and is told of changes from now
    on. Another layout manager that takes the place of this one does not get the delegate.
    @param aDelegate the delegate, or \c nil

    2026-12-25: Problem: an application could not find out when the text was laid out, or when it no longer had room.
    Cause: the layout manager had no delegate.
*/
- (void)setDelegate:(id <CPLayoutManagerDelegate>)aDelegate
{
    if (_delegate === aDelegate)
        return;

    _delegate = aDelegate;
    _implementedDelegateMethods = 0;

    if ([_delegate respondsToSelector:@selector(layoutManagerDidInvalidateLayout:)])
        _implementedDelegateMethods |= CPLayoutManagerDelegate_layoutManagerDidInvalidateLayout_;

    if ([_delegate respondsToSelector:@selector(layoutManager:didCompleteLayoutForTextContainer:atEnd:)])
        _implementedDelegateMethods |= CPLayoutManagerDelegate_layoutManager_didCompleteLayoutForTextContainer_atEnd_;

    if ([_delegate respondsToSelector:@selector(layoutManager:textContainer:didChangeGeometryFromSize:)])
        _implementedDelegateMethods |= CPLayoutManagerDelegate_layoutManager_textContainer_didChangeGeometryFromSize_;

    if ([_delegate respondsToSelector:@selector(layoutManager:shouldUseTemporaryAttributes:forDrawingToScreen:atCharacterIndex:effectiveRange:)])
        _implementedDelegateMethods |= CPLayoutManagerDelegate_layoutManager_shouldUseTemporaryAttributes_forDrawingToScreen_;
}

/* @ignore
    Tells the delegate that the layout has become invalid, if it was complete until now.
*/
- (void)_sendDelegateDidInvalidateLayout
{
    if (!_hasCompleteLayout)
        return;

    _hasCompleteLayout = NO;

    if (_implementedDelegateMethods & CPLayoutManagerDelegate_layoutManagerDidInvalidateLayout_)
        [_delegate layoutManagerDidInvalidateLayout:self];
}

/* @ignore
    Tells the delegate which text containers have been laid out.

    The delegate can change the text containers, which lays the text out again. It has then been told of the new layout
    already, and the rest of these messages is out of date.
    @param anIndex the index of the character at which the layout began
*/
- (void)_sendDelegateDidCompleteLayoutFromCharacterAtIndex:(unsigned)anIndex
{
    if (!_textStorage || !(_implementedDelegateMethods & CPLayoutManagerDelegate_layoutManager_didCompleteLayoutForTextContainer_atEnd_))
        return;

    var delegate = _delegate,
        layoutNumber = _numberOfLayouts,
        isComplete = _hasCompleteLayout,
        lastLine = _extraLineFragment || [_lineFragments lastObject],
        firstContainer = [self textContainerForGlyphAtIndex:anIndex effectiveRange:nil withoutAdditionalLayout:YES],

        // An empty text has no line. It begins and ends in the first text container.
        lastIndex = lastLine ? [_textContainers indexOfObjectIdenticalTo:lastLine._textContainer] : 0,
        firstIndex = firstContainer ? [_textContainers indexOfObjectIdenticalTo:firstContainer] : lastIndex;

    for (var i = firstIndex; i <= lastIndex; i++)
    {
        [delegate layoutManager:self didCompleteLayoutForTextContainer:_textContainers[i] atEnd:isComplete && i === lastIndex];

        if (_numberOfLayouts !== layoutNumber || _hasInvalidLayout)
            return;
    }

    if (!isComplete)
        [delegate layoutManager:self didCompleteLayoutForTextContainer:nil atEnd:YES];
}


// MARK: -
// MARK: Text storage methods

/*!
    Sets the text storage whose text the layout manager lays out. A text storage sends this message when
    the layout manager is added to it or removed from it. To give a layout manager a text storage, use
    \c -[CPTextStorage addLayoutManager:]. To exchange its text storage, use \c -replaceTextStorage:.

    A new layout manager has no text storage. The text of another text storage is laid out at once, and
    replaces the old text in the text views.
    @param aTextStorage the text storage, or \c nil
*/
- (void)setTextStorage:(CPTextStorage)aTextStorage
{
    if (_textStorage === aTextStorage)
        return;

    [self _removeAllLineFragments];
    _textStorage = aTextStorage;
    [self _removeAllTemporaryAttributes];

    for (var i = 0, count = [_textContainers count]; i < count; i++)
        [[_textContainers[i] textView] _textObjectsDidChange];

    [self _layOutAllText];
}

/*!
    Replaces the text storage of this layout manager, and of all other layout managers that share it. Their
    text containers and text views stay as they are and show the text of the new text storage.

    The old text storage has no layout managers afterwards.
    @param newTextStorage the text storage that takes the place of the present one
*/
- (void)replaceTextStorage:(CPTextStorage)newTextStorage
{
    if (!newTextStorage || newTextStorage === _textStorage)
        return;

    [_textStorage _transferLayoutManagersToTextStorage:newTextStorage];

    // A layout manager that had no text storage was not among them.
    [newTextStorage addLayoutManager:self];
}


// MARK: -
// MARK: Text containers methods

/*!
    Inserts a text container among those that the text is laid out in, and lays the text out again. The
    text fills the text containers in their order.
    @param aContainer the text container
    @param index its place in the order
*/
- (void)insertTextContainer:(CPTextContainer)aContainer atIndex:(int)index
{
    [_textContainers insertObject:aContainer atIndex:index];

    /*
        2026-12-24: Problem: a text container that was added or removed had no effect on the text until
        the text was changed. Cause: the text was not laid out again.
    */
    [self _removeAllLineFragments];
    [aContainer setLayoutManager:self];
    [self _layOutAllText];
}

/*!
    Adds a text container after the others, and lays the text out again.
    @param aContainer the text container
*/
- (void)addTextContainer:(CPTextContainer)aContainer
{
    [self insertTextContainer:aContainer atIndex:[_textContainers count]];
}

/*!
    Removes a text container and lays the text out again in the others. The text view of the text
    container shows no text until the text container is added to a layout manager again.
    @param index the place of the text container in the order
*/
- (void)removeTextContainerAtIndex:(int)index
{
    var container = [_textContainers objectAtIndex:index];

    [self _removeAllLineFragments];
    [_textContainers removeObjectAtIndex:index];
    [container setLayoutManager:nil];
    [self _layOutAllText];
}

/* @ignore
    Puts newContainer in the place of oldContainer, and gives it the text view of oldContainer. The text
    view goes to newContainer before oldContainer leaves, so it always has a text and keeps its selection.
*/
- (void)_replaceTextContainer:(CPTextContainer)oldContainer withTextContainer:(CPTextContainer)newContainer
{
    var textView = [oldContainer textView],
        formerManager = [newContainer layoutManager];

    // The new text container can belong to another layout manager, or stand elsewhere in this one.
    if (formerManager)
        [formerManager removeTextContainerAtIndex:[[formerManager textContainers] indexOfObjectIdenticalTo:newContainer]];

    [self _removeAllLineFragments];
    [_textContainers replaceObjectAtIndex:[_textContainers indexOfObjectIdenticalTo:oldContainer] withObject:newContainer];

    [newContainer setLayoutManager:self];
    [newContainer setTextView:textView];
    [oldContainer setLayoutManager:nil];

    [self _layOutAllText];
}

/* @ignore
    Gives the text storage and all text containers to aLayoutManager, which takes the place of this layout
    manager. The text storage goes first, so the text views always have a text and keep their selections.
*/
- (void)_transferTextObjectsToLayoutManager:(CPLayoutManager)aLayoutManager
{
    var textStorage = _textStorage,
        textContainers = _textContainers;

    [self _removeAllLineFragments];
    _textContainers = [[CPMutableArray alloc] init];

    if (textStorage && [aLayoutManager textStorage] !== textStorage)
    {
        [[aLayoutManager textStorage] removeLayoutManager:aLayoutManager];
        [textStorage addLayoutManager:aLayoutManager];
    }

    [textStorage removeLayoutManager:self];

    for (var i = 0, count = [textContainers count]; i < count; i++)
        [aLayoutManager addTextContainer:textContainers[i]];
}

/* @ignore
    Removes all lines, also from the text views. The next layout then begins with the first character,
    and keeps no line of the old layout. The sender lays the text out again once the text objects are
    connected, so nothing is laid out on demand until then.
*/
- (void)_removeAllLineFragments
{
    [_lineFragments makeObjectsPerformSelector:@selector(_removeFromDOM)];

    _lineFragments = [[CPMutableArray alloc] init];
    _lineFragmentsForRescue = nil;
    _extraLineFragment = nil;
    _lastEditedRange = nil;
    _hasInvalidLayout = NO;
}

/* @ignore
    Lays out all text that is not laid out, and fits the text views to it.
*/
- (void)_layOutAllText
{
    [self _sendDelegateDidInvalidateLayout];
    [self _validateLayoutAndGlyphs];

    for (var i = 0, count = [_textContainers count]; i < count; i++)
    {
        var textView = [_textContainers[i] textView];

        [textView sizeToFit];
        [textView setNeedsDisplay:YES];
    }
}


// MARK: -
// MARK: Layout on demand

/*!
    Lays out the text of a range, if its layout is invalid. The other methods whose names begin with
    \c ensureLayout do the same for a range of glyphs, a text container and an area.

    Each of them lays out all text whose layout is invalid. The methods that return a position or a range do
    this on their own, unless their documentation says otherwise.

    Nothing is laid out between \c -beginEditing and \c -endEditing of the text storage. Until then, the
    layout is that of the text before the changes.
    @param aRange the range of the characters
*/
- (void)ensureLayoutForCharacterRange:(CPRange)aRange
{
    [self _ensureLayout];
}

/*!
    Lays out the text of a range of glyphs, if its layout is invalid. See \c -ensureLayoutForCharacterRange:.
    @param aRange the range of the glyphs
*/
- (void)ensureLayoutForGlyphRange:(CPRange)aRange
{
    [self _ensureLayout];
}

/*!
    Lays out the text in a text container, if its layout is invalid. See \c -ensureLayoutForCharacterRange:.
    @param aContainer the text container
*/
- (void)ensureLayoutForTextContainer:(CPTextContainer)aContainer
{
    [self _ensureLayout];
}

/*!
    Lays out the text in an area of a text container, if its layout is invalid. See
    \c -ensureLayoutForCharacterRange:.
    @param aRect the area, in the coordinate system of the text container
    @param aContainer the text container
*/
- (void)ensureLayoutForBoundingRect:(CGRect)aRect inTextContainer:(CPTextContainer)aContainer
{
    [self _ensureLayout];
}

/* @ignore
    Lays the text out if its layout has been invalidated. A method that needs the lines sends this message
    first. The typesetter uses the same methods, and gets the lines as they are during its layout.

    After an exception, nothing is laid out here until the next change or invalidation. The text view asks for
    positions whenever it is drawn, and an exception that is raised again each time would stop the drawing of
    all windows.
*/
- (void)_ensureLayout
{
    if (!_hasInvalidLayout || _isValidatingLayoutAndGlyphs || ![_textContainers count])
        return;

    if (_textStorage && _textStorage._editCount > 0)
        return;

    [self _layOutAllText];
}

/* @ignore
    Returns how many line fragments are laid out. Those whose layout is invalid stay in place until the next
    layout, at the end of the list, and do not count.
*/
- (unsigned)_numberOfLaidOutLineFragments
{
    var count = _lineFragments.length;

    if (_hasInvalidLayout)
    {
        while (count > 0 && _lineFragments[count - 1]._isInvalid)
            count--;
    }

    return count;
}

// <!> fixme
- (int)numberOfGlyphs
{
    return [_textStorage length];
}

- (int)numberOfCharacters
{
    return [_textStorage length];
}

- (CPTextView)firstTextView
{
    return [_textContainers[0] textView];
}

// from cocoa (?)
- (CPTextView)textViewForBeginningOfSelection
{
   return [[_textContainers objectAtIndex:0] textView];
}

- (BOOL)layoutManagerOwnsFirstResponderInWindow:(CPWindow)aWindow
{
    var firstResponder = [aWindow firstResponder],
        c = [_textContainers count];

    for (var i = 0; i < c; i++)
    {
        if ([_textContainers[i] textView] === firstResponder)
            return YES;
    }

    return NO;
}

/*!
    Returns the smallest rectangle around the glyphs of a range that are in a text container. Only these glyphs
    count: the rectangle is empty if none of the range is in the text container, or if the range begins after the
    end of the text.
    @param aRange the range of the glyphs, which may go on after the end of the text
    @param container the text container
    @return the rectangle, in the coordinate system of the text container

    2026-12-25: Problem: for a range that went on after the end of the text, the rectangle was that of the last
    glyph alone. Cause: such a range was replaced by the range of the last glyph.
*/
- (CGRect)boundingRectForGlyphRange:(CPRange)aRange inTextContainer:(CPTextContainer)container
{
    [self _ensureLayout];

    if (![self numberOfGlyphs])
        return CGRectMake(0, 0, 1, 12);    // crude hack to give a cursor in an empty doc.

    var fragments = _objectsInRange(_lineFragments, aRange),
        rect = nil,
        c = [fragments count];

    for (var i = 0; i < c; i++)
    {
        var fragment = fragments[i];

        if (fragment._textContainer === container)
        {
            var frames = [fragment glyphFrames],
                l = frames ? frames.length : 0;

            for (var j = 0; j < l; j++)
            {
                if (CPLocationInRange(fragment._range.location + j, aRange))
                {
                    if (!rect)
                        rect = CGRectCreateCopy(frames[j]);
                    else
                        rect = CGRectUnion(rect, frames[j]);
                }
            }
        }
    }

    return rect ? rect : CGRectMakeZero();
}

- (CPRange)glyphRangeForTextContainer:(CPTextContainer)aTextContainer
{
    [self _ensureLayout];

    return [self _rangeOfLinesInTextContainer:aTextContainer];
}

/* @ignore
    Returns the range of the lines in a text container, and does not lay the text out. If there are none, the
    location of the range is \c CPNotFound and its length is 0.
*/
- (CPRange)_rangeOfLinesInTextContainer:(CPTextContainer)aTextContainer
{
    var range = nil,
        c = [_lineFragments count];

    for (var i = 0; i < c; i++)
    {
        var fragment = _lineFragments[i];

        if (fragment._textContainer === aTextContainer)
        {
            if (!range)
                range = CPMakeRangeCopy(fragment._range);
            else
                range = CPUnionRange(range, fragment._range);
        }
    }

    return range ? range : CPMakeRange(CPNotFound, 0);
}

/*!
    Returns the index of the first character that is not laid out, or the number of characters if all of them
    are. Text is not laid out if it comes after the maximum number of lines of the last text container, or if
    its layout has been invalidated. This method does not lay it out.
*/
- (unsigned)firstUnlaidCharacterIndex
{
    var count = [self _numberOfLaidOutLineFragments];

    return count ? MIN(CPMaxRange(_lineFragments[count - 1]._range), [self numberOfCharacters]) : 0;
}

/* @ignore
    Returns how many lines are laid out in aTextContainer.
*/
- (unsigned)_numberOfLinesInTextContainer:(CPTextContainer)aTextContainer
{
    [self _ensureLayout];

    var numberOfLines = 0,
        count = _lineFragments.length;

    for (var i = 0; i < count; i++)
    {
        if (_lineFragments[i]._textContainer === aTextContainer)
            numberOfLines++;
    }

    return numberOfLines;
}

- (void)_removeInvalidLineFragments
{
    _lineFragmentsForRescue = [_lineFragments copy];
    [_lineFragmentsForRescue makeObjectsPerformSelector:@selector(_deinvalidate)];

    if (_removeInvalidLineFragmentsRange && _removeInvalidLineFragmentsRange.length && _lineFragments.length)
    {
     //   [[_lineFragments subarrayWithRange:_removeInvalidLineFragmentsRange] makeObjectsPerformSelector:@selector(invalidate)];
        [_lineFragments removeObjectsInRange:_removeInvalidLineFragmentsRange];
        [[_lineFragmentsForRescue subarrayWithRange:_removeInvalidLineFragmentsRange] makeObjectsPerformSelector:@selector(invalidate)];
    }

}

- (void)_cleanUpDOM
{
    var l = _lineFragmentsForRescue? _lineFragmentsForRescue.length : 0;

    for (var i = 0; i < l; i++)
    {
        if (_lineFragmentsForRescue[i]._isInvalid)
            [_lineFragmentsForRescue[i] _removeFromDOM];
    }
}

- (void)_validateLayoutAndGlyphs
{
    // Without a text container there is no place for the text.
    if (_isValidatingLayoutAndGlyphs || ![_textContainers count])
        return;

    var startIndex = CPNotFound,
        removeRange = CPMakeRange(0, 0),
        l = _lineFragments.length;

    if (l)
    {
        for (var i = 0; i < l; i++)
        {
            if (_lineFragments[i]._isInvalid)
            {
                startIndex = _lineFragments[i]._range.location;
                removeRange.location = i;
                removeRange.length = l - i;
                break;
            }
        }

        // start one line above current line to make sure that a word can jump up
        if (startIndex == CPNotFound && CPMaxRange (_lineFragments[l - 1]._range) < [_textStorage length])
            startIndex =  CPMaxRange(_lineFragments[l - 1]._range);
    }
    else
    {
        startIndex = 0;
    }

    /* nothing to validate and layout */
    if (startIndex == CPNotFound)
    {
        _hasInvalidLayout = NO;
        return;
    }

    if (removeRange.length)
        _removeInvalidLineFragmentsRange = CPMakeRangeCopy(removeRange);
    else
        _removeInvalidLineFragmentsRange = nil;

    // The typesetter lays out nothing in an empty text.
    if (![_textStorage length])
        [self setExtraLineFragmentRect:CGRectMakeZero() usedRect:CGRectMakeZero() textContainer:nil];

    /*
        2026-12-25: Problem: after an exception during a layout, for example in a typesetter of the
        application, the text was never laid out again. Cause: the layout manager went on taking that layout
        for one still under way. Its lines are now removed, because some of them can be incomplete, and the
        next change lays out the whole text.
    */
    var isComplete = NO;

    _isValidatingLayoutAndGlyphs = YES;
    _numberOfLayouts++;

    try
    {
        [_typesetter layoutGlyphsInLayoutManager:self startingAtGlyphIndex:startIndex maxNumberOfLineFragments:-1 nextGlyphIndex:nil];

        if (CPDOMAvailable)
            [self _cleanUpDOM];

        isComplete = YES;
    }
    finally
    {
        _isValidatingLayoutAndGlyphs = NO;
        _hasInvalidLayout = NO;

        if (!isComplete)
        {
            [_lineFragmentsForRescue makeObjectsPerformSelector:@selector(_removeFromDOM)];
            [self _removeAllLineFragments];
        }

        // Text can have no room in the text containers.
        _hasCompleteLayout = isComplete && [self firstUnlaidCharacterIndex] === [self numberOfCharacters];
    }

    [self _sendDelegateDidCompleteLayoutFromCharacterAtIndex:startIndex];
}

- (BOOL)_rescuingInvalidFragmentsWasPossibleForGlyphRange:(CPRange)aRange
{
    // 1. EARLY EXIT: If there are no fragments to rescue (e.g. setting new text), do nothing.
    if (!_lineFragmentsForRescue || _lineFragmentsForRescue.length === 0)
        return NO;

    // A line added or removed above the old lines changes how many of them have room, if there is a maximum.
    for (var i = 0; i < _textContainers.length; i++)
    {
        if ([_textContainers[i] maximumNumberOfLines])
            return NO;
    }

    var l = _lineFragments.length,
            location = aRange.location,
            found = NO,
            targetLine = l - 1; // Start from the END of the array

    // 2. REVERSE SEARCH: The fragment we want is almost always at the end.
    for (; targetLine >= 0; targetLine--)
    {
        if (CPLocationInRange(location, _lineFragments[targetLine]._range))
        {
            found = YES;
            break;
        }
    }

    if (!found)
        return NO;

    if (!_lineFragmentsForRescue[targetLine])
        return NO;

    var startLineForDOMRemoval = targetLine,
        isIdentical = YES,
        newLineFragment= _lineFragments[targetLine],
        oldLineFragment = _lineFragmentsForRescue[targetLine],
        oldLength = CPMaxRange([_lineFragmentsForRescue lastObject]._range),
        newLength = [[_textStorage string].length],
        removalSkip = 1;

    if (![oldLineFragment isVisuallyIdenticalToFragment:newLineFragment])
    {
        isIdentical = NO;

        // deleting newline in its own line-> move up instead of re-layouting
        if (newLength < oldLength && oldLineFragment._range.length == 1 && newLineFragment._range.length > 1 && newLineFragment._range.location === oldLineFragment._range.location)
        {
            isIdentical = YES;
            targetLine--;
            removalSkip++;
        }

        // newline entered in its own line-> move down instead of re-layouting
        if (newLength > oldLength && newLineFragment._range.length == 1 && oldLineFragment._range.length > 1 && newLineFragment._range.location === oldLineFragment._range.location)
        {
            isIdentical = YES;
            startLineForDOMRemoval--;
        }
    }

    // patch the linefragments instead of re-layoutung
    if (isIdentical)
    {
        var rangeOffset = CPMaxRange(_lineFragments[targetLine]._range) - CPMaxRange(_lineFragmentsForRescue[startLineForDOMRemoval]._range);

        if (ABS(rangeOffset) !== ABS(newLength - oldLength))
            return NO;

        var verticalOffset = CGRectGetMaxY(_lineFragments[targetLine]._fragmentRect) - CGRectGetMaxY(_lineFragmentsForRescue[startLineForDOMRemoval]._fragmentRect),
            l = _lineFragmentsForRescue.length,
            newTargetLine = startLineForDOMRemoval + removalSkip;

        // Ensure that the remaining lines we are attempting to rescue 
        // start after the end of the edited region.
        if (newTargetLine < l && _lastEditedRange)
        {
            var firstRescuedLineNewLocation = _lineFragmentsForRescue[newTargetLine]._range.location + rangeOffset;

            if (firstRescuedLineNewLocation < CPMaxRange(_lastEditedRange))
                return NO;
        }

        for (; newTargetLine < l; newTargetLine++)
        {
            _lineFragmentsForRescue[newTargetLine]._isInvalid = NO;    // protect them from final removal
            [_lineFragmentsForRescue[newTargetLine] _relocateVerticallyByY:verticalOffset rangeOffset:rangeOffset];
            _lineFragments.push(_lineFragmentsForRescue[newTargetLine]);
        }

        /*
            2026-12-24: Problem: after a change in the first or second line of a text that ends with an empty
            line, the insertion point on the empty line stood in the upper left corner. After a change further
            down that added or removed a line, it stood at its old height. The text view was too short or too
            high. Cause: the rectangle of the empty line is stored at the end of a complete layout. This layout
            ends here, and the rectangle was removed before it began, or was not moved with the lines.
        */
        if (_extraLineFragment)
        {
            _extraLineFragment._fragmentRect.origin.y += verticalOffset;
            _extraLineFragment._usedRect.origin.y += verticalOffset;
        }
    }

    return isIdentical;
}

- (void)invalidateDisplayForGlyphRange:(CPRange)range
{
    var lineFragments = _objectsInRange(_lineFragments, range);

    for (var i = 0; i < lineFragments.length; i++)
    {
        var textView = [lineFragments[i]._textContainer textView],
            origin = [textView textContainerOrigin];

        if (textView)
            [textView setNeedsDisplayInRect:CGRectOffset(lineFragments[i]._fragmentRect, origin.x, origin.y)];
    }
}

/*!
    Does the same as \c -invalidateLayoutForCharacterRange:actualCharacterRange:, whatever \c flag is.
    Deprecated in Cocoa.
*/
- (void)invalidateLayoutForCharacterRange:(CPRange)aRange isSoft:(BOOL)flag actualCharacterRange:(CPRangePointer)actualCharRange
{
    [self invalidateLayoutForCharacterRange:aRange actualCharacterRange:actualCharRange];
}

/*!
    Marks the layout of a range of characters as invalid. This is needed after a change that the text storage
    does not know of, such as a new size of a view in the text.

    The text is not laid out here. That happens when a method needs the layout, and at the latest before the
    text views are drawn.
    @param aRange the range of the characters
    @param actualCharRange returns the range that has become invalid. It goes on to the end of the text. May be
    \c nil.
*/
- (void)invalidateLayoutForCharacterRange:(CPRange)aRange actualCharacterRange:(CPRangePointer)actualCharRange
{
    /*
        A layout ends at the first line that looks as it did before, and the lines below it are moved. That is
        not enough inside an invalid range, where a line further down can have changed as well.
    */
    _lastEditedRange = _hasInvalidLayout && _lastEditedRange ? CPUnionRange(_lastEditedRange, aRange) : CPMakeRangeCopy(aRange);
    _hasInvalidLayout = YES;

    for (var i = 0, count = [_textContainers count]; i < count; i++)
        [[_textContainers[i] textView] setNeedsLayout:YES];

    var firstFragmentIndex = _lineFragments.length ? [_lineFragments _indexOfObject: aRange.location sortedByFunction:_sortRange context:nil] : CPNotFound;

    if (firstFragmentIndex == CPNotFound)
    {
        if (_lineFragments.length)
        {
            firstFragmentIndex = _lineFragments.length - 1;
        }
        else
        {
            if (actualCharRange)
            {
                actualCharRange.length = aRange.length;
                actualCharRange.location = 0;
            }

            [self _sendDelegateDidInvalidateLayout];

            return;
        }
    }
    else
    {
        firstFragmentIndex = firstFragmentIndex + (firstFragmentIndex ? -1 : 0);
    }

    var fragment = _lineFragments[firstFragmentIndex],
        range = CPMakeRangeCopy(fragment._range);

    fragment._isInvalid = YES;

    /* invalidated all fragments that follow */
    for (var i = firstFragmentIndex + 1; i < _lineFragments.length; i++)
    {
        _lineFragments[i]._isInvalid = YES;
        range = CPUnionRange(range, _lineFragments[i]._range);
    }

    if (CPMaxRange(range) < CPMaxRange(aRange))
        range = CPUnionRange(range, aRange);

    if (actualCharRange)
    {
        actualCharRange.length = range.length;
        actualCharRange.location = range.location;
    }

    [self _sendDelegateDidInvalidateLayout];
}

- (void)textStorage:(CPTextStorage)textStorage edited:(unsigned)mask range:(CPRange)charRange changeInLength:(int)delta invalidatedRange:(CPRange)invalidatedRange
{
    var actualRange = CPMakeRange(CPNotFound,0);

    // charRange can also hold characters of which only the attributes have changed.
    if (mask & CPTextStorageEditedCharacters)
        [self _replaceCharactersOfTemporaryAttributesInRange:[textStorage _rangeOfEditedCharacters] changeInLength:delta];

    // Lines whose layout was already invalid are laid out as well. Their characters can have other indexes now,
    // so the whole text is taken.
    if (_hasInvalidLayout)
        invalidatedRange = CPMakeRange(0, [_textStorage length]);

    // Lines after this range are moved and not laid out again. The characters whose attributes were
    // fixed are only in the second range.
    [self invalidateLayoutForCharacterRange:invalidatedRange actualCharacterRange:actualRange];
    [self invalidateDisplayForGlyphRange:actualRange];
    [self _validateLayoutAndGlyphs];

    /*
        2026-12-25: Problem: after a change of a text with several text views, all but the first one kept their
        height, and could be too short for their text. Cause: only the first text view was fitted to its text.
    */
    for (var i = 0, count = [_textContainers count]; i < count; i++)
        [[_textContainers[i] textView] sizeToFit];

    /*
        2026-12-24: Problem: a line added through the text storage was laid out but not drawn, if the
        text view kept its size and its selection. Cause: only the lines that stood there before the
        change were marked for drawing. The lines that the change has made are now marked as well.
    */
    [self invalidateDisplayForGlyphRange:CPMakeRange(actualRange.location, MAX(0, [_textStorage length] - actualRange.location))];
}

- (CPRange)glyphRangeForBoundingRect:(CGRect)aRect inTextContainer:(CPTextContainer)container
{
    [self _ensureLayout];

    return [self glyphRangeForBoundingRectWithoutAdditionalLayout:aRect inTextContainer:container];
}

/*!
    Returns the same range as \c -glyphRangeForBoundingRect:inTextContainer:, but does not lay the text out. If
    its layout is invalid, the range is that of the last layout.
*/
- (CPRange)glyphRangeForBoundingRectWithoutAdditionalLayout:(CGRect)aRect inTextContainer:(CPTextContainer)container
{
    var c = [_lineFragments count],
        range;

    for (var i = 0; i < c; i++)
    {
        var fragment = _lineFragments[i];

        if (fragment._textContainer === container)
        {
            if (CGRectContainsRect(aRect, fragment._usedRect))
            {
                if (!range)
                    range = CPMakeRangeCopy(fragment._range);
                else
                    range = CPUnionRange(range, fragment._range);
            }
            else
            {
                var glyphRange = CPMakeRange(CPNotFound, 0),
                    frames = [fragment glyphFrames];

                /*
                    2026-12-24: Problem: the last character of a line that is partly in view was left out.
                    Cause: the length was counted from the second character on. It is now the distance to the
                    last character in view, because missing text between two characters has no room to count.
                */
                for (var j = 0; j < frames.length; j++)
                {
                    if (CGRectIntersectsRect(aRect, frames[j]))
                    {
                        if (glyphRange.location == CPNotFound)
                            glyphRange.location = fragment._range.location + j;

                        glyphRange.length = fragment._range.location + j + 1 - glyphRange.location;
                    }
                }

                if (glyphRange.location != CPNotFound)
                {
                    // Only the first place of an emoji has a width. The lines can be older than the text.
                    if (CPMaxRange(glyphRange) <= [_textStorage length])
                        glyphRange = [[_textStorage string] rangeOfComposedCharacterSequencesForRange:glyphRange];

                    if (!range)
                        range = CPMakeRangeCopy(glyphRange);
                    else
                        range = CPUnionRange(range, glyphRange);
                }
            }
        }
    }

    return range ? range : CPMakeRange(0,0);
}

/* @ignore
    Returns the range of the lines that are at least partly in a rectangle, from the start of the first line to the
    end of the last one. If there are none, both the location and the length of the range are 0.
    @param aRect the rectangle, in the coordinate system of the text container
*/
- (CPRange)_rangeOfLinesInRect:(CGRect)aRect inTextContainer:(CPTextContainer)aTextContainer
{
    [self _ensureLayout];

    var range = nil,
        count = [_lineFragments count];

    for (var i = 0; i < count; i++)
    {
        var fragment = _lineFragments[i];

        if (fragment._textContainer === aTextContainer && CGRectIntersectsRect(aRect, fragment._fragmentRect))
            range = range ? CPUnionRange(range, fragment._range) : CPMakeRangeCopy(fragment._range);
    }

    return range || CPMakeRange(0, 0);
}

/* @ignore
    Returns whether a subclass overrides one of the methods that draw. Its text view then draws with a graphics
    context, see \c -[CPTextView displayRectIgnoringOpacity:inContext:].
*/
- (BOOL)_hasCustomDrawing
{
    var theClass = [self class];

    return [@selector(drawBackgroundForGlyphRange:atPoint:),
            @selector(drawGlyphsForGlyphRange:atPoint:),
            @selector(fillBackgroundRectArray:count:forCharacterRange:color:),
            @selector(underlineGlyphRange:underlineType:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:),
            @selector(drawUnderlineForGlyphRange:underlineType:baselineOffset:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:),
            @selector(strikethroughGlyphRange:strikethroughType:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:),
            @selector(drawStrikethroughForGlyphRange:strikethroughType:baselineOffset:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:)].some(function(aSelector)
            {
                return [theClass instanceMethodForSelector:aSelector] !== [CPLayoutManager instanceMethodForSelector:aSelector];
            });
}

/*!
    Draws what is behind the glyphs: first the background color of the text, then the highlight of the selection.
    A text view sends this message before \c -drawGlyphsForGlyphRange:atPoint:.

    A subclass can override this method to draw something more or something else, but not to change the layout. It
    draws into the current graphics context, which has the coordinate system of the view that draws. To change only the
    shape or the color of the backgrounds, override \c -fillBackgroundRectArray:count:forCharacterRange:color:.
    @param aRange the range of the glyphs, all of them in one text container
    @param aPoint the origin of the text container in the coordinate system of the view

    2026-12-25: Problem: a subclass could not change the background or the selection. Cause: this method was empty and
    nothing sent it. The element of the text had the background color, and the text view drew the selection itself.
*/
- (void)drawBackgroundForGlyphRange:(CPRange)aRange atPoint:(CGPoint)aPoint
{
    [self _ensureLayout];

    var container = [self textContainerForGlyphAtIndex:aRange.location effectiveRange:nil],
        textView = [container textView],
        charRange = CPIntersectionRange([self characterRangeForGlyphRange:aRange actualGlyphRange:nil], CPMakeRange(0, [_textStorage length])),
        selectedRange = textView ? CPIntersectionRange([textView selectedRange], charRange) : CPMakeRange(0, 0),
        location = charRange.location;

    while (location < CPMaxRange(charRange))
    {
        var coloredRange = CPMakeRange(0, 0),
            color = [self _backgroundColorAtStartOfRange:CPMakeRange(location, CPMaxRange(charRange) - location) effectiveRange:coloredRange];

        if (color)
            [self _fillBackgroundOfCharacterRange:coloredRange
                     withinSelectedCharacterRange:CPMakeRange(CPNotFound, 0)
                                  inTextContainer:container
                                          atPoint:aPoint
                                            color:color];

        location = CPMaxRange(coloredRange);
    }

    if (selectedRange.length)
        [self _fillBackgroundOfCharacterRange:selectedRange
                 withinSelectedCharacterRange:[textView selectedRange]
                              inTextContainer:container
                                      atPoint:aPoint
                                        color:[textView _selectionHighlightColor]];
}

/* @ignore
    Fills the rectangles of characters, see
    \c -rectArrayForCharacterRange:withinSelectedCharacterRange:inTextContainer:rectCount:.
*/
- (void)_fillBackgroundOfCharacterRange:(CPRange)charRange
           withinSelectedCharacterRange:(CPRange)selectedCharRange
                        inTextContainer:(CPTextContainer)aTextContainer
                                atPoint:(CGPoint)aPoint
                                  color:(CPColor)aColor
{
    var context = [CPGraphicsContext currentContext],
        rects = [self rectArrayForCharacterRange:charRange
                    withinSelectedCharacterRange:selectedCharRange
                                 inTextContainer:aTextContainer
                                       rectCount:nil];

    // A line end has no width. On an empty line there is nothing to fill then.
    rects = rects.filter(function(aRect) { return CGRectGetWidth(aRect) > 0.0; })
                 .map(function(aRect) { return CGRectOffset(aRect, aPoint.x, aPoint.y); });

    if (!rects.length || !aColor)
        return;

    [context saveGraphicsState];

    if (context)
        [aColor set];

    [self fillBackgroundRectArray:rects count:rects.length forCharacterRange:charRange color:aColor];
    [context restoreGraphicsState];
}

/*!
    Fills rectangles behind the text with a color. \c -drawBackgroundForGlyphRange:atPoint: sends this message for
    each background color of the text, and for the selection.

    Do not send this message yourself, but override this method to fill another shape, or with another color. The color
    is already set in the current graphics context. If you set another one there, restore the first before you return.
    @param rectArray the rectangles, in the coordinate system of the view
    @param rectCount the number of rectangles
    @param charRange the characters that the rectangles belong to
    @param aColor the color
*/
- (void)fillBackgroundRectArray:(CPArray)rectArray count:(unsigned)rectCount forCharacterRange:(CPRange)charRange color:(CPColor)aColor
{
    var context = [CPGraphicsContext currentContext];

    if (context)
        CGContextFillRects([context graphicsPort], rectArray, rectCount);

    // A text view has a graphics context only for a subclass that draws something itself.
    else
        [[[self textContainerForGlyphAtIndex:charRange.location effectiveRange:nil] textView] _fillBackgroundRectArray:rectArray count:rectCount color:aColor];
}

/*!
    Draws glyphs, with their underlines and strikethroughs, and attachments into the current graphics context. No text
    view is necessary: any view can draw a text in its \c -drawRect: with a text storage, a layout manager and a text
    container. A text view sends this message after \c -drawBackgroundForGlyphRange:atPoint:.

    A subclass can override this method to draw something more or something else, but not to change the layout. A text
    view shows its own letters with elements of the page, not in the graphics context. There, what a subclass draws
    into the context is behind the letters, also after it has sent this message to super.

    The canvas of a graphics context has limits that the elements do not have. It shows an attachment only if that is
    an image, and only after the image has loaded. Text whose \c CPLigatureAttributeName is 2, for all ligatures, has
    the usual ones, and an underline has no gaps where letters reach down through it.
    @param aRange the range of the glyphs, all of them in one text container
    @param aPoint the origin of the text container in the coordinate system of the view

    2026-12-25: Problem: without a text view, this method raised an exception. If another view drew the text of a text
    view, that view stayed empty. Cause: the letters were always elements of the text view, and the graphics context
    was not used.
*/
- (void)drawGlyphsForGlyphRange:(CPRange)aRange atPoint:(CGPoint)aPoint
{
    [self _ensureLayout];

    var lineFragments = _objectsInRange(_lineFragments, aRange);

    if (!lineFragments.length)
        return;

    if (![self _graphicsPortForTextContainer:lineFragments[0]._textContainer])
    {
        lineFragments.forEach(function(aFragment) { [aFragment drawElementsAtPoint:aPoint forRange:aRange]; });
        lineFragments = [self _lineFragmentsInViewWithGlyphRange:aRange];
    }

    lineFragments.forEach(function(aFragment)
    {
        [self _drawGlyphsOfLineFragment:aFragment inGlyphRange:aRange atPoint:aPoint];
    });
}

/* @ignore
    Returns the graphics port into which the glyphs of a text container are drawn, or \c nil if they are shown with
    elements. The latter is so if its text view draws itself, with or without a graphics context of its own, and if
    nothing draws at the moment.
*/
- (CGContext)_graphicsPortForTextContainer:(CPTextContainer)aTextContainer
{
    var context = [CPGraphicsContext currentContext],
        textView = [aTextContainer textView];

    return textView && textView._graphicsContext === context ? nil : [context graphicsPort];
}

/* @ignore
    Draws the glyphs of a line fragment that are in aRange. For each range of glyphs with the same attributes, it draws
    the letters, and then sends the messages that draw the underline and the strikethrough. In a text view the letters
    are there already, and only get their temporary colors and shadows.
*/
- (void)_drawGlyphsOfLineFragment:(_CPLineFragment)aFragment inGlyphRange:(CPRange)aRange atPoint:(CGPoint)aPoint
{
    var graphicsPort = [self _graphicsPortForTextContainer:aFragment._textContainer],
        lineRange = aFragment._range,
        missingRange = aFragment._truncatedRange,
        drawnRange = CPIntersectionRange(CPIntersectionRange(aRange, lineRange), CPMakeRange(0, [_textStorage length])),
        location = drawnRange.location;

    while (location < CPMaxRange(drawnRange))
    {
        // An ellipsis has the attributes of the first character that it stands for. The others are not drawn.
        if (missingRange && CPLocationInRange(location - 1, missingRange))
        {
            location = CPMaxRange(missingRange);

            if (location >= CPMaxRange(drawnRange))
                break;
        }

        var effectiveRange = CPMakeRange(0, 0),
            attributes = [self _drawingAttributesAtIndex:location effectiveRange:effectiveRange],
            glyphRange = CPMakeRange(location, MIN(CPMaxRange(effectiveRange), CPMaxRange(drawnRange)) - location),
            underlineStyle = [attributes objectForKey:CPUnderlineStyleAttributeName],
            strikethroughStyle = [attributes objectForKey:CPStrikethroughStyleAttributeName];

        if (graphicsPort)
            [aFragment _drawGlyphsInRange:glyphRange withAttributes:attributes atPoint:aPoint inGraphicsPort:graphicsPort];
        else
            [aFragment _addColor:[attributes objectForKey:CPForegroundColorAttributeName]
                          shadow:[attributes objectForKey:CPShadowAttributeName]
                    toGlyphRange:glyphRange];

        if (underlineStyle)
            [self underlineGlyphRange:glyphRange
                        underlineType:underlineStyle
                     lineFragmentRect:CGRectMakeCopy(aFragment._fragmentRect)
               lineFragmentGlyphRange:CPMakeRangeCopy(lineRange)
                      containerOrigin:aPoint];

        if (strikethroughStyle)
            [self strikethroughGlyphRange:glyphRange
                        strikethroughType:strikethroughStyle
                         lineFragmentRect:CGRectMakeCopy(aFragment._fragmentRect)
                   lineFragmentGlyphRange:CPMakeRangeCopy(lineRange)
                          containerOrigin:aPoint];

        location = CPMaxRange(glyphRange);
    }
}

/*!
    Underlines glyphs. \c -drawGlyphsForGlyphRange:atPoint: sends this message for each range of glyphs with the same
    attributes, if they have the attribute \c CPUnderlineStyleAttributeName.

    This method finds out which of the glyphs have a line below them, and sends
    \c -drawUnderlineForGlyphRange:underlineType:baselineOffset:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:
    for each range of them. White space at the start and at the end of a line has no underline. If the style is by
    word, no white space has.

    A subclass can override this method to underline other glyphs. To change how the line looks, override the method
    that draws it.
    @param glyphRange the range of the glyphs, all of them on one line
    @param underlineVal the style. A subclass can define styles of its own.
    @param lineRect the line fragment rectangle, see \c -lineFragmentRectForGlyphAtIndex:effectiveRange:
    @param lineGlyphRange the range of all glyphs on the line
    @param containerOrigin the origin of the text container in the coordinate system of the view

    2026-12-25: Problem: a subclass could not change the underlines or the strikethrough, nor define a style of its
    own. Cause: the four methods that draw them were missing. The lines were part of the element of the text.
*/
- (void)underlineGlyphRange:(CPRange)glyphRange underlineType:(CPUnderlineStyle)underlineVal lineFragmentRect:(CGRect)lineRect lineFragmentGlyphRange:(CPRange)lineGlyphRange containerOrigin:(CGPoint)containerOrigin
{
    var ranges = [self _rangesInGlyphRange:glyphRange withLineStyle:underlineVal lineFragmentGlyphRange:lineGlyphRange];

    for (var i = 0; i < ranges.length; i++)
        [self drawUnderlineForGlyphRange:ranges[i]
                           underlineType:underlineVal & ~CPUnderlineStyleByWord
                          baselineOffset:[self _depthOfGlyphsInRange:ranges[i]]
                        lineFragmentRect:lineRect
                  lineFragmentGlyphRange:lineGlyphRange
                         containerOrigin:containerOrigin];
}

/*!
    Draws the line below glyphs. The line has the color of the attribute \c CPUnderlineColorAttributeName, or that of
    the text if there is none.

    \c -underlineGlyphRange:underlineType:lineFragmentRect:lineFragmentGlyphRange:containerOrigin: sends this message.
    You rarely send it yourself. A subclass can override it to draw another line into the current graphics context,
    which has the coordinate system of the view that draws. In a text view, what it draws there is behind the letters.
    The baseline is at the location of the first glyph, see \c -locationForGlyphAtIndex:.
    @param glyphRange the range of the glyphs, all of them on one line
    @param underlineVal the style, without \c CPUnderlineStyleByWord. For a style that is not one of the text system,
    this method draws nothing.
    @param baselineOffset the distance from the bottom of the bounding box of the glyphs to their baseline
    @param lineRect the line fragment rectangle, see \c -lineFragmentRectForGlyphAtIndex:effectiveRange:
    @param lineGlyphRange the range of all glyphs on the line
    @param containerOrigin the origin of the text container in the coordinate system of the view
*/
- (void)drawUnderlineForGlyphRange:(CPRange)glyphRange underlineType:(CPUnderlineStyle)underlineVal baselineOffset:(float)baselineOffset lineFragmentRect:(CGRect)lineRect lineFragmentGlyphRange:(CPRange)lineGlyphRange containerOrigin:(CGPoint)containerOrigin
{
    // Without an offset, the line is at the usual place below the letters.
    [self _drawLine:"underline" style:underlineVal colorAttribute:CPUnderlineColorAttributeName offset:nil inGlyphRange:glyphRange atPoint:containerOrigin];
}

/*!
    Strikes glyphs through, if they have the attribute \c CPStrikethroughStyleAttributeName. This method works like
    \c -underlineGlyphRange:underlineType:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:, and sends
    \c -drawStrikethroughForGlyphRange:strikethroughType:baselineOffset:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:.
    @param glyphRange the range of the glyphs, all of them on one line
    @param strikethroughVal the style. A subclass can define styles of its own.
    @param lineRect the line fragment rectangle, see \c -lineFragmentRectForGlyphAtIndex:effectiveRange:
    @param lineGlyphRange the range of all glyphs on the line
    @param containerOrigin the origin of the text container in the coordinate system of the view
*/
- (void)strikethroughGlyphRange:(CPRange)glyphRange strikethroughType:(CPUnderlineStyle)strikethroughVal lineFragmentRect:(CGRect)lineRect lineFragmentGlyphRange:(CPRange)lineGlyphRange containerOrigin:(CGPoint)containerOrigin
{
    var ranges = [self _rangesInGlyphRange:glyphRange withLineStyle:strikethroughVal lineFragmentGlyphRange:lineGlyphRange];

    for (var i = 0; i < ranges.length; i++)
        [self drawStrikethroughForGlyphRange:ranges[i]
                           strikethroughType:strikethroughVal & ~CPUnderlineStyleByWord
                              baselineOffset:[self _strikethroughOffsetOfGlyphsInRange:ranges[i]]
                            lineFragmentRect:lineRect
                      lineFragmentGlyphRange:lineGlyphRange
                             containerOrigin:containerOrigin];
}

/*!
    Draws the line through glyphs. The line has the color of the attribute \c CPStrikethroughColorAttributeName, or
    that of the text if there is none.

    A subclass can override this method like
    \c -drawUnderlineForGlyphRange:underlineType:baselineOffset:lineFragmentRect:lineFragmentGlyphRange:containerOrigin:.
    @param glyphRange the range of the glyphs, all of them on one line
    @param strikethroughVal the style, without \c CPUnderlineStyleByWord. For a style that is not one of the text
    system, this method draws nothing.
    @param baselineOffset the distance from the baseline up to the line
    @param lineRect the line fragment rectangle, see \c -lineFragmentRectForGlyphAtIndex:effectiveRange:
    @param lineGlyphRange the range of all glyphs on the line
    @param containerOrigin the origin of the text container in the coordinate system of the view
*/
- (void)drawStrikethroughForGlyphRange:(CPRange)glyphRange strikethroughType:(CPUnderlineStyle)strikethroughVal baselineOffset:(float)baselineOffset lineFragmentRect:(CGRect)lineRect lineFragmentGlyphRange:(CPRange)lineGlyphRange containerOrigin:(CGPoint)containerOrigin
{
    [self _drawLine:"line-through" style:strikethroughVal colorAttribute:CPStrikethroughColorAttributeName offset:baselineOffset inGlyphRange:glyphRange atPoint:containerOrigin];
}

/* @ignore
    Returns the ranges in aRange that an underline or a strikethrough with this style covers.
*/
- (CPArray)_rangesInGlyphRange:(CPRange)aRange withLineStyle:(CPUnderlineStyle)aStyle lineFragmentGlyphRange:(CPRange)lineRange
{
    var string = [_textStorage string],
        text = [string substringWithRange:aRange],
        ranges = [];

    if (aStyle & CPUnderlineStyleByWord)
    {
        var words = /\S+/g,
            word;

        while ((word = words.exec(text)))
            ranges.push(CPMakeRange(aRange.location + word.index, word[0].length));

        return ranges;
    }

    // The white space at an end of the range is at the end of the line if there is nothing else between the two.
    var startsLine = !/\S/.test(string.substring(lineRange.location, aRange.location)),
        endsLine = !/\S/.test(string.substring(CPMaxRange(aRange), CPMaxRange(lineRange))),
        start = startsLine ? text.length - text.trimStart().length : 0,
        end = endsLine ? text.trimEnd().length : text.length;

    if (start < end)
        ranges.push(CPMakeRange(aRange.location + start, end - start));

    return ranges;
}

/* @ignore
    Returns the distance from the baseline of the first glyph in aRange down to the bottom of the lowest one.
*/
- (float)_depthOfGlyphsInRange:(CPRange)aRange
{
    var lineFragment = _objectWithLocationInRange(_lineFragments, aRange.location),
        runs = lineFragment ? _objectsInRange(lineFragment._runs, aRange) : [],
        firstRun = lineFragment ? _objectWithLocationInRange(lineFragment._runs, aRange.location) : nil,
        bottom = [self _descentAtLocation:aRange.location];

    // The glyphs of one run have the same font and the same baseline.
    for (var i = 0; i < runs.length; i++)
    {
        var range = CPIntersectionRange(runs[i]._range, aRange);

        if (range.length)
            bottom = MIN(bottom, [self _descentAtLocation:range.location]);
    }

    return (firstRun ? firstRun.baselineOffset : 0.0) - bottom;
}

/* @ignore
    Returns the distance from the baseline up to a strikethrough of the glyphs in aRange. Tabs and attachments have
    no font, so the first text decides.
*/
- (float)_strikethroughOffsetOfGlyphsInRange:(CPRange)aRange
{
    var lineFragment = _objectWithLocationInRange(_lineFragments, aRange.location),
        run = lineFragment ? _objectsInRange(lineFragment._runs, aRange).find(function(aRun) { return aRun.font; }) : nil;

    return run ? _CPStrikethroughOffsetForFont(run.font) : 0.0;
}

/* @ignore
    Draws an underline or a strikethrough of the glyphs in aRange, which are on one line. It has the color that the
    first glyph has for this line. In a text view, the line becomes a part of the elements that show the glyphs.
*/
- (void)_drawLine:(CPString)aLine style:(CPUnderlineStyle)aStyle colorAttribute:(CPString)aName offset:(float)anOffset inGlyphRange:(CPRange)aRange atPoint:(CGPoint)aPoint
{
    // A pattern alone is not a line, nor is a style of a subclass.
    if (!(aStyle & _CPUnderlineLineMask))
        return;

    var lineFragment = _objectWithLocationInRange(_lineFragments, aRange.location);

    if (!lineFragment)
        return;

    var attributes = [self _drawingAttributesAtIndex:aRange.location effectiveRange:nil],
        graphicsPort = [self _graphicsPortForTextContainer:lineFragment._textContainer];

    if (graphicsPort)
        [lineFragment _drawLine:aLine
                          style:aStyle
                 colorAttribute:aName
                         offset:anOffset
                   inGlyphRange:aRange
                 withAttributes:attributes
                        atPoint:aPoint
                 inGraphicsPort:graphicsPort];
    else
        [lineFragment _addLine:aLine style:aStyle color:[attributes objectForKey:aName] offset:anOffset toGlyphRange:aRange];
}

/* @ignore
    The text view sends this message before it has whole lines of text drawn, and
    \c -_endDrawingLinesInGlyphRange: afterwards. Every time, the messages for the underlines and the strikethrough
    say anew which lines there are. A line that is not drawn again disappears. The same goes for the temporary colors
    and shadows.
*/
- (void)_beginDrawingLinesInGlyphRange:(CPRange)aRange
{
    [self _lineFragmentsInViewWithGlyphRange:aRange].forEach(function(aFragment)
    {
        aFragment._runs.forEach(function(aRun)
        {
            aRun.colors = [];
            aRun.lines = [];
        });
    });
}

/* @ignore
    Shows the lines and the temporary colors that were drawn since \c -_beginDrawingLinesInGlyphRange:.
*/
- (void)_endDrawingLinesInGlyphRange:(CPRange)aRange
{
    [self _lineFragmentsInViewWithGlyphRange:aRange].forEach(function(aFragment)
    {
        aFragment._runs.forEach(function(aRun) { [aFragment _updateLinesOfRun:aRun]; });
    });
}

/* @ignore
    Returns the line fragments with glyphs in aRange that are in view. Only these have elements, see
    \c -[_CPLineFragment drawElementsAtPoint:forRange:]. When a text view is scrolled, it is drawn again.
*/
- (CPArray)_lineFragmentsInViewWithGlyphRange:(CPRange)aRange
{
    return _objectsInRange(_lineFragments, aRange).filter(function(aFragment)
    {
        var textView = [aFragment._textContainer textView];

        return CPIntersectionRange(aFragment._range, aRange).length > 0 &&
               (!textView || CGRectIntersectsRect([textView exposedRect], aFragment._fragmentRect));
    });
}

/*!
    Returns the index of the glyph at a point. If no glyph is there, the nearest one is returned: the first or
    the last glyph of a line for a point beside it, the first glyph of the text container for a point above its
    text, and the last one for a point below.

    To change what this method returns, override \c -glyphIndexForPoint:inTextContainer: and
    \c -fractionOfDistanceThroughGlyphForPoint:inTextContainer:, which it calls.
    @param point the point, in the coordinate system of the text container
    @param container the text container
    @param partialFraction returns how much of the glyph lies before the point, from 0 to 1. For more than 0.5,
    an insertion point belongs after the glyph. May be \c nil.
*/
- (unsigned)glyphIndexForPoint:(CGPoint)point inTextContainer:(CPTextContainer)container fractionOfDistanceThroughGlyph:(FloatArray)partialFraction
{
    if (partialFraction)
        partialFraction[0] = [self fractionOfDistanceThroughGlyphForPoint:point inTextContainer:container];

    return [self glyphIndexForPoint:point inTextContainer:container];
}

/*!
    Returns the index of the glyph at a point, or of the nearest one. See
    \c -glyphIndexForPoint:inTextContainer:fractionOfDistanceThroughGlyph:.
*/
- (unsigned)glyphIndexForPoint:(CGPoint)point inTextContainer:(CPTextContainer)container
{
    return [self _glyphNearestToPoint:point inTextContainer:container].index;
}

/*!
    Returns how much of the glyph at a point lies before the point, from 0 to 1. See
    \c -glyphIndexForPoint:inTextContainer:fractionOfDistanceThroughGlyph:.
*/
- (float)fractionOfDistanceThroughGlyphForPoint:(CGPoint)point inTextContainer:(CPTextContainer)container
{
    return [self _glyphNearestToPoint:point inTextContainer:container].fraction;
}

/*!
    Returns the index of the character at a point, or of the nearest one. Each character has a glyph of its own
    here, so the result is that of \c -glyphIndexForPoint:inTextContainer:fractionOfDistanceThroughGlyph:.
    @param point the point, in the coordinate system of the text container
    @param container the text container
    @param partialFraction returns how much of the character lies before the point, from 0 to 1. May be \c nil.
*/
- (unsigned)characterIndexForPoint:(CGPoint)point inTextContainer:(CPTextContainer)container fractionOfDistanceBetweenInsertionPoints:(FloatArray)partialFraction
{
    return [self characterIndexForGlyphAtIndex:[self glyphIndexForPoint:point inTextContainer:container fractionOfDistanceThroughGlyph:partialFraction]];
}

/* @ignore
    Returns the index of the glyph that is nearest to aPoint, and the fraction of it that lies before the point.

    2026-12-25: Problem: a press between two lines put the insertion point at the end of the text. Cause: a point
    between two lines counted as below the text. For any point without a glyph, the nearest glyph is the right
    one, see glyphIndexForPoint:inTextContainer:fractionOfDistanceThroughGlyph: in Apple's NSLayoutManager.h.
*/
- (JSObject)_glyphNearestToPoint:(CGPoint)aPoint inTextContainer:(CPTextContainer)aTextContainer
{
    [self _ensureLayout];

    // The nearest line.
    var fragments = _lineFragments.filter(function(aFragment)
        {
            return aFragment._textContainer === aTextContainer;
        }),
        count = fragments.length,
        nearestFragment = nil,
        nearestDistance = Infinity;

    if (!count)
        return {index: [self firstUnlaidCharacterIndex], fraction: 0.0};

    if (aPoint.y < CGRectGetMinY(fragments[0]._fragmentRect))
        return {index: fragments[0]._range.location, fraction: 0.0};

    if (aPoint.y >= CGRectGetMaxY(fragments[count - 1]._fragmentRect))
        return {index: [self _startOfLastCharacterInLineFragment:fragments[count - 1]], fraction: 1.0};

    for (var i = 0; i < count; i++)
    {
        var rect = fragments[i]._fragmentRect,
            distance = MAX(CGRectGetMinY(rect) - aPoint.y, aPoint.y - CGRectGetMaxY(rect), 0.0);

        // A point on the border of two lines belongs to the lower one.
        if (distance <= nearestDistance)
        {
            nearestDistance = distance;
            nearestFragment = fragments[i];
        }
    }

    // The nearest glyph on that line.
    var frames = [nearestFragment glyphFrames],
        nearestIndex = nearestFragment._range.location,
        nearestFrame = nil;

    nearestDistance = Infinity;

    for (var i = 0; i < frames.length; i++)
    {
        var left = CGRectGetMinX(frames[i]),
            right = CGRectGetMaxX(frames[i]),
            isAtPoint = aPoint.x >= left && aPoint.x < right,
            distance = MAX(left - aPoint.x, aPoint.x - right, 0.0);

        // A line end has no width. To the right of the line it is as near as the glyph before it, and comes last.
        if (isAtPoint || distance < nearestDistance || (distance === nearestDistance && aPoint.x > right))
        {
            nearestDistance = distance;
            nearestFrame = frames[i];
            nearestIndex = nearestFragment._range.location + i;
        }
    }

    // A point beside a line is before the line end, never on the next line.
    if (!nearestFrame || aPoint.x <= CGRectGetMinX(nearestFrame) || _isNewlineCharacter([[_textStorage string] characterAtIndex:nearestIndex]))
        return {index: nearestIndex, fraction: 0.0};

    if (aPoint.x < CGRectGetMaxX(nearestFrame))
        return {index: nearestIndex, fraction: (aPoint.x - CGRectGetMinX(nearestFrame)) / CGRectGetWidth(nearestFrame)};

    return {index: [self _startOfCharacterAtIndex:nearestIndex inLineFragment:nearestFragment], fraction: 1.0};
}

/* @ignore
    Returns where the character at anIndex begins. Most emoji take up several places in the text, and only the
    first of them has a width. A line fragment holds whole characters, so only its own text is searched.
*/
- (unsigned)_startOfCharacterAtIndex:(unsigned)anIndex inLineFragment:(_CPLineFragment)aFragment
{
    var start = aFragment._range.location,
        string = [[_textStorage string] substringWithRange:aFragment._range];

    return start + [string rangeOfComposedCharacterSequenceAtIndex:anIndex - start].location;
}

- (unsigned)_startOfLastCharacterInLineFragment:(_CPLineFragment)aFragment
{
    return [self _startOfCharacterAtIndex:CPMaxRange(aFragment._range) - 1 inLineFragment:aFragment];
}


// MARK: -
// MARK: Temporary attributes

/*!
    Gives characters temporary attributes, in place of those that they have.

    Temporary attributes change how the text is drawn, but not the text: the text storage does not have them, they are
    not copied or saved, and there is nothing to undo. An application uses them to underline misspelled words, to color
    the keywords of a programming language or to show the results of a search. If a character has an attribute with the
    same name in the text storage, the temporary one is drawn.

    Only attributes that do not affect the layout are drawn: \c CPForegroundColorAttributeName,
    \c CPBackgroundColorAttributeName, \c CPShadowAttributeName, and the styles and colors of underlines and
    strikethrough. Others are kept, for a subclass that draws them itself.

    Characters keep their temporary attributes when text before or after them changes. New characters have none, also
    between others that have some. If characters are changed in several places between \c -beginEditing and
    \c -endEditing of the text storage, all text from the first of these places to the last counts as new.

    They belong to this layout manager. Another one with the same text storage can have others.
    @param attrs the names and the values of the attributes
    @param charRange the range of the characters
    @exception CPRangeException if a part of the range is outside the text

    2026-12-25: Problem: temporary attributes had no effect. Cause: this method, the other ones that change them and
    \c -temporaryAttributesAtCharacterIndex:effectiveRange: were empty. The remaining methods were missing.
*/
- (void)setTemporaryAttributes:(CPDictionary)attrs forCharacterRange:(CPRange)charRange
{
    [_temporaryAttributes setAttributes:attrs range:charRange];
    [self invalidateDisplayForGlyphRange:charRange];
}

/*!
    Adds temporary attributes to those that characters have, see \c -setTemporaryAttributes:forCharacterRange:.
    @param attrs the names and the values of the attributes
    @param charRange the range of the characters
    @exception CPRangeException if a part of the range is outside the text
*/
- (void)addTemporaryAttributes:(CPDictionary)attrs forCharacterRange:(CPRange)charRange
{
    [_temporaryAttributes addAttributes:attrs range:charRange];
    [self invalidateDisplayForGlyphRange:charRange];
}

/*!
    Adds a temporary attribute to those that characters have, see \c -setTemporaryAttributes:forCharacterRange:.
    @param attrName the name of the attribute
    @param value its value
    @param charRange the range of the characters
    @exception CPRangeException if a part of the range is outside the text
*/
- (void)addTemporaryAttribute:(CPString)attrName value:(id)value forCharacterRange:(CPRange)charRange
{
    [self addTemporaryAttributes:@{attrName: value} forCharacterRange:charRange];
}

/*!
    Removes a temporary attribute from characters. They are then drawn with the attribute of the text storage again.
    @param attrName the name of the attribute
    @param charRange the range of the characters
    @exception CPRangeException if a part of the range is outside the text
*/
- (void)removeTemporaryAttribute:(CPString)attrName forCharacterRange:(CPRange)charRange
{
    [_temporaryAttributes removeAttribute:attrName range:charRange];
    [self invalidateDisplayForGlyphRange:charRange];
}

/*!
    Returns the temporary attributes of a character. Without any, the dictionary is empty.

    The layout manager reads the temporary attributes with this method when it draws the text. A subclass can override
    it to supply others.
    @param charIndex the index of the character
    @param effectiveCharRange returns a range of characters with the same temporary attributes. It is not always the
    longest one. May be \c nil.
*/
- (CPDictionary)temporaryAttributesAtCharacterIndex:(unsigned)charIndex effectiveRange:(CPRangePointer)effectiveCharRange
{
    return [_temporaryAttributes attributesAtIndex:charIndex effectiveRange:effectiveCharRange];
}

/*!
    Returns the temporary attributes of a character, and the longest range of characters that have the same ones.
    @param location the index of the character
    @param range returns the range. May be \c nil.
    @param rangeLimit the range to search. The one that is returned does not go beyond it.
*/
- (CPDictionary)temporaryAttributesAtCharacterIndex:(unsigned)location longestEffectiveRange:(CPRangePointer)range inRange:(CPRange)rangeLimit
{
    return [_temporaryAttributes attributesAtIndex:location longestEffectiveRange:range inRange:rangeLimit];
}

/*!
    Returns the value of a temporary attribute of a character, or \c nil if it does not have the attribute.
    @param attrName the name of the attribute
    @param location the index of the character
    @param range returns a range of characters with the same value, or without the attribute. It is not always the
    longest one. May be \c nil.
*/
- (id)temporaryAttribute:(CPString)attrName atCharacterIndex:(unsigned)location effectiveRange:(CPRangePointer)range
{
    return [[self temporaryAttributesAtCharacterIndex:location effectiveRange:range] objectForKey:attrName];
}

/*!
    Returns the value of a temporary attribute of a character, or \c nil if it does not have the attribute, and the
    longest range of characters with the same value, or without the attribute.
    @param attrName the name of the attribute
    @param location the index of the character
    @param range returns the range. May be \c nil.
    @param rangeLimit the range to search. The one that is returned does not go beyond it.
*/
- (id)temporaryAttribute:(CPString)attrName atCharacterIndex:(unsigned)location longestEffectiveRange:(CPRangePointer)range inRange:(CPRange)rangeLimit
{
    return [_temporaryAttributes attribute:attrName atIndex:location longestEffectiveRange:range inRange:rangeLimit];
}

/* @ignore
    Removes all temporary attributes. They are kept in an attributed string with the characters of the text storage,
    which moves them when the text changes.
*/
- (void)_removeAllTemporaryAttributes
{
    _temporaryAttributes = [[CPAttributedString alloc] initWithString:_textStorage ? [_textStorage string] : @""];
}

/* @ignore
    Makes the change of the text storage in the characters that hold the temporary attributes.
    @param aRange the range of the new characters
    @param aChange the number of characters that the change has added to the text
*/
- (void)_replaceCharactersOfTemporaryAttributesInRange:(CPRange)aRange changeInLength:(int)aChange
{
    var string = [_textStorage string];

    // A layout manager that was added during a group of changes began with the changed text.
    if (!string.length || [_temporaryAttributes length] + aChange !== string.length)
        [self _removeAllTemporaryAttributes];
    else
        [_temporaryAttributes replaceCharactersInRange:CPMakeRange(aRange.location, aRange.length - aChange)
                                  withAttributedString:[[CPAttributedString alloc] initWithString:[string substringWithRange:aRange]]];
}

/* @ignore
    Returns the attributes that a character is drawn with: those of the text storage, and in their place or in addition
    the temporary ones.
    @param aRange returns a range of characters with the same attributes. May be \c nil.
*/
- (CPDictionary)_drawingAttributesAtIndex:(unsigned)anIndex effectiveRange:(CPRange)aRange
{
    var storedRange = CPMakeRange(anIndex, 1),
        attributes = [_textStorage attributesAtIndex:anIndex effectiveRange:storedRange],
        temporaryRange = CPMakeRangeCopy(storedRange),
        temporaryAttributes = [self temporaryAttributesAtCharacterIndex:anIndex effectiveRange:temporaryRange];

    // All text is drawn to the screen. The browser prints what is there.
    if (_implementedDelegateMethods & CPLayoutManagerDelegate_layoutManager_shouldUseTemporaryAttributes_forDrawingToScreen_)
        temporaryAttributes = [_delegate layoutManager:self
                          shouldUseTemporaryAttributes:temporaryAttributes
                                    forDrawingToScreen:YES
                                      atCharacterIndex:anIndex
                                        effectiveRange:temporaryRange];

    if (aRange)
    {
        var range = CPIntersectionRange(storedRange, temporaryRange);

        // A delegate or a subclass can return a range without the character. The drawing would not get past it.
        if (!CPLocationInRange(anIndex, range))
            range = CPMakeRange(anIndex, 1);

        aRange.location = range.location;
        aRange.length = range.length;
    }

    if ([temporaryAttributes count])
    {
        attributes = [attributes copy];
        [attributes addEntriesFromDictionary:temporaryAttributes];
    }

    return attributes;
}

/* @ignore
    Returns the background color that the character at the beginning of a range is drawn with, or \c nil.
    @param aRange returns the characters from there on that have the same one
*/
- (CPColor)_backgroundColorAtStartOfRange:(CPRange)rangeLimit effectiveRange:(CPRange)aRange
{
    var range = CPMakeRange(0, 0),
        color = [[self _drawingAttributesAtIndex:rangeLimit.location effectiveRange:range] objectForKey:CPBackgroundColorAttributeName],
        end = CPMaxRange(range);

    while (end < CPMaxRange(rangeLimit))
    {
        var nextColor = [[self _drawingAttributesAtIndex:end effectiveRange:range] objectForKey:CPBackgroundColorAttributeName];

        if (nextColor !== color && ![nextColor isEqual:color])
            break;

        end = CPMaxRange(range);
    }

    aRange.location = rangeLimit.location;
    aRange.length = MIN(end, CPMaxRange(rangeLimit)) - rangeLimit.location;

    return color;
}


// MARK: -
// MARK: Text container geometry

/*!
    Lays the text out again after the size or the shape of a text container has changed. A text container
    sends this message when its size or its padding changes. A subclass of CPTextContainer that changes its
    shape in another way has to send it as well.
    @param aContainer the text container
*/
- (void)textContainerChangedGeometry:(CPTextContainer)aContainer
{
    if (_implementedDelegateMethods & CPLayoutManagerDelegate_layoutManager_textContainer_didChangeGeometryFromSize_)
        [_delegate layoutManager:self textContainer:aContainer didChangeGeometryFromSize:[aContainer _sizeBeforeChange]];

    /*
        2026-12-24: Problem: a new height or line fragment padding of a text container had no effect
        until the text was changed. Cause: only a new width laid the text out again.

        The whole text is laid out, not only the part from this text container on. A layout that starts
        further on takes its position from the old line there, which still has the old padding. Old
        lines are not kept: one that looks the same can belong in another text container now.
    */
    [self _removeAllLineFragments];
    [self _layOutAllText];

    /*
        2026-12-24: Problem: after a change of width, the ruler showed the end of the lines where it had
        been before. Cause: the markers were placed only after a change of the selection, the text or the
        paragraph style.
    */
    [[aContainer textView] _updateRulerIfClient];
}

/*!
    Removes the lines of a text container from the text view that showed them, and fits its new text view to
    them. The new text view shows the lines when it is drawn. A text container sends this message when its
    text view changes.
    @param aContainer the text container, which already has its new text view
*/
- (void)textContainerChangedTextView:(CPTextContainer)aContainer
{
    var count = _lineFragments.length;

    for (var i = 0; i < count; i++)
    {
        if (_lineFragments[i]._textContainer === aContainer)
            [_lineFragments[i] _removeFromDOM];
    }

    // Without lines there is nothing to fit the text view to, and it keeps its size.
    if (count)
        [[aContainer textView] sizeToFit];
}

/* @ignore
    Adds a line fragment for the characters in glyphRange after the existing ones, and returns it.
*/
- (_CPLineFragment)_appendNewLineFragmentInTextContainer:(CPTextContainer)aTextContainer forGlyphRange:(CPRange)glyphRange
{
    var fragment = [[_lineFragmentFactory alloc] initWithRange:glyphRange textContainer:aTextContainer textStorage:_textStorage];

    _lineFragments.push(fragment);

    return fragment;
}

- (void)setTextContainer:(CPTextContainer)aTextContainer forGlyphRange:(CPRange)glyphRange
{
    var fragments = _objectsInRange(_lineFragments, glyphRange),
        l = fragments.length;

    for (var i = 0; i < l; i++)
        fragments[i]._textContainer = aTextContainer;
}

/* @ignore
    Returns the line fragment of the line with the character at aLocation. After the last character that is laid
    out, it is that of the last line. Returns \c nil if there is no line.
*/
- (_CPLineFragment)_lineFragmentForLocation:(unsigned)aLocation
{
    return _objectWithLocationInRange(_lineFragments, aLocation) || [_lineFragments lastObject];
}

- (double)_characterOffsetAtLocation:(unsigned)location
{
    var lineFragment = _objectWithLocationInRange(_lineFragments, location);

    if (!lineFragment)
        return 0.0;

    var index = location - lineFragment._range.location;

    if (index < 0 || !lineFragment._glyphsOffsets || index >= lineFragment._glyphsOffsets.length)
        return 0.0;

    var offset = lineFragment._glyphsOffsets[index];
    return (offset === undefined) ? 0.0 : offset;
}

- (double)_descentAtLocation:(unsigned)location
{
    var lineFragment = _objectWithLocationInRange(_lineFragments, location);

    if (!lineFragment)
        return 0.0;

    var index = location - lineFragment._range.location;

    if (index < 0 || !lineFragment._glyphsFrames || index >= lineFragment._glyphsFrames.length)
        return 0.0;

    var frame = lineFragment._glyphsFrames[index];
    return (frame && frame._descent !== undefined) ? frame._descent : 0.0;
}

- (void)setLineFragmentRect:(CGRect)fragmentRect forGlyphRange:(CPRange)glyphRange usedRect:(CGRect)usedRect
{
    var lineFragment = _objectWithLocationInRange(_lineFragments, glyphRange.location);

    if (lineFragment)
    {
        lineFragment._fragmentRect = CGRectCreateCopy(fragmentRect);
        lineFragment._usedRect = CGRectCreateCopy(usedRect);
    }
}

- (void)_setAdvancements:(CPArray)someAdvancements forGlyphRange:(CPRange)glyphRange
{
    var lineFragment = _objectWithLocationInRange(_lineFragments, glyphRange.location);

    if (lineFragment)
        [lineFragment setAdvancements:someAdvancements];
}

- (void)setLocation:(CGPoint)aPoint forStartOfGlyphRange:(CPRange)glyphRange
{
    var lineFragment = _objectWithLocationInRange(_lineFragments, glyphRange.location);

    if (lineFragment)
        lineFragment._location = CGPointCreateCopy(aPoint);
}

/*!
    Returns the rectangle of the empty line after a text that ends with a line end. This method does not lay
    the text out, nor do \c -extraLineFragmentUsedRect and \c -extraLineFragmentTextContainer.
*/
- (CGRect)extraLineFragmentRect
{
    if (_extraLineFragment)
        return CGRectCreateCopy(_extraLineFragment._fragmentRect);

    return CGRectMakeZero();
}

- (CPTextContainer)extraLineFragmentTextContainer
{
    if (_extraLineFragment)
        return _extraLineFragment._textContainer;

    return nil;
}

- (CGRect)extraLineFragmentUsedRect
{
    if (_extraLineFragment)
        return CGRectCreateCopy(_extraLineFragment._usedRect);

    return CGRectMakeZero();
}

- (void)setExtraLineFragmentRect:(CGRect)rect usedRect:(CGRect)usedRect textContainer:(CPTextContainer)textContainer
{
    if (textContainer)
    {
        _extraLineFragment = {};
        _extraLineFragment._fragmentRect = CGRectCreateCopy(rect);
        _extraLineFragment._usedRect = CGRectCreateCopy(usedRect);
        _extraLineFragment._textContainer = textContainer;
    }
    else
    {
        _extraLineFragment = nil;
    }
}

/*!
    Returns the rectangle around the used rectangles of all lines that are laid out in a text container. This
    method does not lay the text out. To measure text whose layout has been invalidated, send
    \c -ensureLayoutForTextContainer: first.
    @param textContainer the text container
    @return the rectangle, in the coordinate system of the text container
*/
- (CGRect)usedRectForTextContainer:(CPTextContainer)textContainer
{
    var rect,
        l = [self _numberOfLaidOutLineFragments];

    for (var i = 0; i < l; i++)
    {
        if (_lineFragments[i]._textContainer === textContainer)
        {
            if (rect)
                rect = CGRectUnion(rect, _lineFragments[i]._usedRect);
            else
                rect = CGRectCreateCopy(_lineFragments[i]._usedRect);
        }
    }

    return rect ? rect : CGRectMakeZero();
}

- (CGRect)lineFragmentRectForGlyphAtIndex:(unsigned)glyphIndex effectiveRange:(CPRangePointer)effectiveGlyphRange
{
    return [self lineFragmentRectForGlyphAtIndex:glyphIndex effectiveRange:effectiveGlyphRange withoutAdditionalLayout:NO];
}

/*!
    Returns the rectangle of the line fragment with a glyph. It is as wide as the text container, and includes
    the line fragment padding, the indents and the space beside aligned text.
    @param glyphIndex the index of the glyph
    @param effectiveGlyphRange returns the range of the line fragment. May be \c nil.
    @param flag if \c YES, the text is not laid out. If its layout is invalid, the rectangle and the range are
    those of the last layout.
*/
- (CGRect)lineFragmentRectForGlyphAtIndex:(unsigned)glyphIndex effectiveRange:(CPRangePointer)effectiveGlyphRange withoutAdditionalLayout:(BOOL)flag
{
    if (!flag)
        [self _ensureLayout];

    var lineFragment = _objectWithLocationInRange(_lineFragments, glyphIndex);

    if (!lineFragment)
        return CGRectMakeZero();

    if (effectiveGlyphRange)
    {
        effectiveGlyphRange.location = lineFragment._range.location;
        effectiveGlyphRange.length = lineFragment._range.length;
    }

    return CGRectCreateCopy(lineFragment._fragmentRect);
}

- (CGRect)lineFragmentUsedRectForGlyphAtIndex:(unsigned)glyphIndex effectiveRange:(CPRangePointer)effectiveGlyphRange
{
    return [self lineFragmentUsedRectForGlyphAtIndex:glyphIndex effectiveRange:effectiveGlyphRange withoutAdditionalLayout:NO];
}

/*!
    Returns the part of the rectangle of a line fragment that holds its text, with the line fragment padding at
    both ends. See \c -lineFragmentRectForGlyphAtIndex:effectiveRange:withoutAdditionalLayout:.
*/
- (CGRect)lineFragmentUsedRectForGlyphAtIndex:(unsigned)glyphIndex effectiveRange:(CPRangePointer)effectiveGlyphRange withoutAdditionalLayout:(BOOL)flag
{
    if (!flag)
        [self _ensureLayout];

    var lineFragment = _objectWithLocationInRange(_lineFragments, glyphIndex);

    if (!lineFragment)
        return CGRectMakeZero();

    if (effectiveGlyphRange)
    {
        effectiveGlyphRange.location = lineFragment._range.location;
        effectiveGlyphRange.length = lineFragment._range.length;
    }

    return CGRectCreateCopy(lineFragment._usedRect);
}

/*!
    Returns the range of the text that is missing from the line with a character, because the line is too long
    and shows an ellipsis instead. If nothing is missing, the location of the range is \c CPNotFound and its
    length is 0.

    Text is missing if the line break mode is \c CPLineBreakByTruncatingHead, \c CPLineBreakByTruncatingTail
    or \c CPLineBreakByTruncatingMiddle.
    @param glyphIndex the index of any character on the line
*/
- (CPRange)truncatedGlyphRangeInLineFragmentForGlyphAtIndex:(unsigned)glyphIndex
{
    [self _ensureLayout];

    var lineFragment = _objectWithLocationInRange(_lineFragments, glyphIndex);

    if (!lineFragment || !lineFragment._truncatedRange)
        return CPMakeRange(CPNotFound, 0);

    return CPMakeRangeCopy(lineFragment._truncatedRange);
}

/*!
    Returns the location of a glyph in its line fragment: the place on the baseline where the glyph begins. It
    is relative to the origin of the line fragment rectangle, see
    \c -lineFragmentRectForGlyphAtIndex:effectiveRange:. Raised or lowered text has a baseline of its own.
    @param index the index of the glyph
*/
- (CGPoint)locationForGlyphAtIndex:(unsigned)index
{
    /*
        2026-12-25: Problem: only the first glyph of a line had its location in the line. For the others, this
        method returned the upper left corner of their frame in the text container. Cause: the frames were
        returned as they are stored. Every location is relative to the line fragment rectangle, see
        locationForGlyphAtIndex: in Apple's NSLayoutManager.h.
    */
    [self _ensureLayout];

    var lineFragment = _objectWithLocationInRange(_lineFragments, index);

    if (!lineFragment)
        return CGPointMakeZero();

    var frame = [lineFragment glyphFrames][index - lineFragment._range.location],
        run = _objectWithLocationInRange(lineFragment._runs, index),
        location = CGPointCreateCopy(lineFragment._location);

    // A typesetter that sets no advancements leaves the glyphs without frames.
    if (frame)
        location.x = CGRectGetMinX(frame) - CGRectGetMinX(lineFragment._fragmentRect);

    if (run)
        location.y -= run.baselineOffset;

    return location;
}

/*!
    Returns the text container in which a glyph is laid out.

    2026-12-25: Problem: an application that went through the text one text container at a time got one line at a
    time. For text that has no room in any text container, it got the last one. Cause: the range was that of the
    line with the glyph, and the last text container stood in for a missing one.
    @param index the index of the glyph
    @param effectiveGlyphRange returns the range of all glyphs in this text container. May be \c nil.
    @param flag if \c YES, the text is not laid out. If its layout is invalid, the text container and the range
    are those of the last layout.
    @return the text container, or \c nil if the glyph is not laid out, for example because it comes after the
    maximum number of lines of the last text container. The range is not changed then.
*/
- (CPTextContainer)textContainerForGlyphAtIndex:(unsigned)index effectiveRange:(CPRangePointer)effectiveGlyphRange withoutAdditionalLayout:(BOOL)flag
{
    if (!flag)
        [self _ensureLayout];

    var lineFragment = _objectWithLocationInRange(_lineFragments, index);

    if (!lineFragment)
        return nil;

    if (effectiveGlyphRange)
    {
        var range = [self _rangeOfLinesInTextContainer:lineFragment._textContainer];

        effectiveGlyphRange.location = range.location;
        effectiveGlyphRange.length = range.length;
    }

    return lineFragment._textContainer;
}

/*!
    Returns the text container in which a glyph is laid out, and lays the text out first if needed. See
    \c -textContainerForGlyphAtIndex:effectiveRange:withoutAdditionalLayout:.
*/
- (CPTextContainer)textContainerForGlyphAtIndex:(unsigned)index effectiveRange:(CPRangePointer)effectiveGlyphRange
{
    return [self textContainerForGlyphAtIndex:index effectiveRange:effectiveGlyphRange withoutAdditionalLayout:NO];
}

- (CPRange)characterRangeForGlyphRange:(CPRange)aRange actualGlyphRange:(CPRangePointer)actualRange
{
    return _MakeRangeFromAbs([self characterIndexForGlyphAtIndex:aRange.location],
                             [self characterIndexForGlyphAtIndex:CPMaxRange(aRange)]);
}

- (unsigned)characterIndexForGlyphAtIndex:(unsigned)index
{
    /* FIXME: stub */
    return index;
}

/*!
    Returns the rectangles that hold characters, to draw their background or their highlight. Each line has a
    rectangle of its own. The rectangles are in the coordinate system of the text container.
    @param charRange the range of the characters
    @param selectedCharRange the selection, if the rectangles are for drawing it. It has to contain charRange. Where it
    goes on in the next line, the rectangle reaches to the edge of the text container. For rectangles that hold only
    the characters, pass a range with the location \c CPNotFound and the length 0.
    @param container the text container. Characters in another one have no rectangle.
    @param rectCount not used. The array has a length.

    2026-12-25: Problem: only the rectangles of the whole selection could be had. Cause: charRange was not used, and
    without a selection the result was empty.
*/
- (CPArray)rectArrayForCharacterRange:(CPRange)charRange
         withinSelectedCharacterRange:(CPRange)selectedCharRange
                      inTextContainer:(CPTextContainer)container
                            rectCount:(CGRectPointer)rectCount
{
    [self _ensureLayout];

    var rectArray = [],
        lineFragments = _objectsInRange(_lineFragments, charRange),
        containerWidth = [container _layoutSize].width,
        endOfSelection = selectedCharRange.location === CPNotFound ? 0 : MIN(CPMaxRange(selectedCharRange), [_textStorage length]);

    for (var i = 0; i < lineFragments.length; i++)
    {
        var fragment = lineFragments[i],
            frames = [fragment glyphFrames],
            rect = nil;

        if (fragment._textContainer !== container || !frames)
            continue;

        for (var j = 0; j < frames.length; j++)
        {
            if (frames[j] && CPLocationInRange(fragment._range.location + j, charRange))
                rect = rect ? CGRectUnion(rect, frames[j]) : CGRectCreateCopy(frames[j]);
        }

        if (!rect)
            continue;

        if (endOfSelection > CPMaxRange(fragment._range))
            rect.size.width = containerWidth - rect.origin.x;

        rectArray.push(rect);
    }

    return rectArray;
}

@end


var CPLayoutManagerTextStorageKey  = @"CPLayoutManagerTextStorageKey";

@implementation CPLayoutManager (CPCoding)

- (id)initWithCoder:(CPCoder)aCoder
{
    self = [super init];

    if (self)
    {
        [self _init];

        [[aCoder decodeObjectForKey:CPLayoutManagerTextStorageKey] addLayoutManager:self];
    }

    return self;
}

- (void)encodeWithCoder:(CPCoder)aCoder
{
    [aCoder encodeObject:_textStorage forKey:CPLayoutManagerTextStorageKey];
}

@end


@implementation CPArray (SortedSearching)

- (unsigned)_indexOfObject:(id)anObject sortedByFunction:(Function)aFunction context:(id)aContext
{
    var length= self.length;

    if (!aFunction)
        return CPNotFound;

    if (length === 0)
        return -1;

    var mid,
        c,
        first = 0,
        last = length - 1;

    while (first <= last)
    {
        mid = FLOOR((first + last) / 2);
        c = aFunction(anObject, self[mid], aContext);

        if (c > 0)
        {
            first = mid + 1;
        }
        else if (c < 0)
        {
            last = mid - 1;
        }
        else
        {
            while (mid < length - 1 && aFunction(anObject, self[mid + 1], aContext) == CPOrderedSame)
                mid++;

            return mid;
        }
    }

    var result = -first - 1;

    return result >= 0 ? result : CPNotFound;
}

@end

var _sortRange = function(location, anObject)
{
    if (CPLocationInRange(location, anObject._range))
        return CPOrderedSame;
    else if (CPMaxRange(anObject._range) <= location)
        return CPOrderedDescending;
    else
        return CPOrderedAscending;
}

var _objectWithLocationInRange = function(aList, aLocation)
{
    var index = [aList _indexOfObject:aLocation sortedByFunction:_sortRange context:nil];

    if (index != CPNotFound)
        return aList[index];

    return nil;
}

var _objectsInRange = function(aList, aRange)
{
    var firstIndex = [aList _indexOfObject:aRange.location sortedByFunction:_sortRange context:nil],
        lastIndex = [aList _indexOfObject:CPMaxRange(aRange) sortedByFunction:_sortRange context:nil];
 
    if (firstIndex === CPNotFound)
        firstIndex = 0;

   if (lastIndex === CPNotFound)
        lastIndex = aList.length - 1;

    return aList.slice(firstIndex, lastIndex + 1);
}

@implementation _CPLineFragment : CPObject
{
    CPArray         _glyphsFrames @accessors(getter=glyphFrames);
    CPArray         _glyphsOffsets;

    BOOL            _isInvalid;
    BOOL            _isClipped;
    CGRect          _fragmentRect;
    CGRect          _usedRect;
    CGPoint         _location;
    CPRange         _range;
    CPRange         _truncatedRange;    // the text that is missing from the line, nil if none is
    CPTextContainer _textContainer;
    CPMutableArray  _runs;
}

// MARK: -
// MARK: Init methods

- (id)createDOMElementWithText:(CPString)aString andFont:(CPFont)aFont andColor:(CPColor)fgColor
{

    if (!aString || aString.length === 0)
        return nil;

    if (!CPDOMAvailable) return nil;

    var style,
        span = document.createElement("span");

    span.oncontextmenu = span.onmousedown = span.onselectstart = _oncontextmenuhandler;

    style = span.style;
    style.position = "absolute";
    style.visibility = "visible";
    style.padding = "0px";
    style.margin = "0px";
    style.whiteSpace = "pre";
    style.backgroundColor = "transparent";
    style.font = [aFont cssString];

    if (fgColor)
        style.color = [fgColor cssString];

    if (CPFeatureIsCompatible(CPJavaScriptInnerTextFeature))
        span.innerText = aString;
    else if (CPFeatureIsCompatible(CPJavaScriptTextContentFeature))
        span.textContent = aString;

    return span;
}

- (id)initWithRange:(CPRange)aRange textContainer:(CPTextContainer)aContainer textStorage:(CPTextStorage)textStorage
{
    if (self = [super init])
    {
        var effectiveRange = CPMakeRange(0,0),
            location;

        _fragmentRect = CGRectMakeZero();
        _usedRect = CGRectMakeZero();
        _location = CGPointMakeZero();
        _range = CPMakeRangeCopy(aRange);
        _textContainer = aContainer;
        _isInvalid = NO;
        _isClipped = NO;
        _runs = [];
        _glyphsFrames = [];
        _glyphsOffsets = [];

        for (location = aRange.location; location < CPMaxRange(aRange); location = CPMaxRange(effectiveRange))
        {
            var attributes = [textStorage attributesAtIndex:location effectiveRange:effectiveRange];

            effectiveRange = attributes ? CPIntersectionRange(aRange, effectiveRange) : aRange;

            var string = [[textStorage string] substringWithRange:effectiveRange],
                paragraphStyle = [attributes objectForKey:CPParagraphStyleAttributeName] || [CPParagraphStyle defaultParagraphStyle],
                currentLoc = effectiveRange.location,
                strLen = string.length,
                startIdx = 0;

            // Each tab and each attachment has a run of its own. If one attachment stands twice in a row, both
            // are in the same range of attributes.
            for (var i = 0; i < strLen; i++)
            {
                var charCode = string.charCodeAt(i),
                    isAttachment = charCode === CPAttachmentCharacter;

                if (charCode !== 9 && !isAttachment)
                    continue;

                if (i > startIdx)
                    _runs.push([self _runWithString:string.substring(startIdx, i)
                                              range:CPMakeRange(currentLoc + startIdx, i - startIdx)
                                         attributes:attributes
                                        textStorage:textStorage]);

                startIdx = i + 1;

                if (isAttachment && [attributes objectForKey:_CPAttachmentInvisible])
                    continue;

                _runs.push({
                    _range: CPMakeRange(currentLoc + i, 1),
                    color: nil,
                    font: nil,
                    elem: nil,
                    string: nil,
                    view: isAttachment ? [attributes objectForKey:_CPAttachmentView] : nil,
                    paragraphStyle: paragraphStyle,
                    baselineOffset: 0.0,
                    wordSpacing: 0.0
                });
            }

            if (startIdx < strLen)
                _runs.push([self _runWithString:string.substring(startIdx, strLen)
                                          range:CPMakeRange(currentLoc + startIdx, strLen - startIdx)
                                     attributes:attributes
                                    textStorage:textStorage]);

            if (!CPMaxRange(effectiveRange))
                break;
        }
    }

    return self;
}

/* @ignore
    Returns the CSS properties for the kerning and the ligatures of text with these attributes, or \c nil if both
    are those of the font. The typesetter measures the text with the same properties.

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
    Returns the font in which text with these attributes is drawn, and how far it stands above the baseline of its
    line. Superscript and subscript have a smaller font. They also have an offset of their own, which a baseline
    offset in the attributes replaces.

    The typesetter measures the text with this font, and the line fragment draws it with the same one.
*/
+ (JSObject)_fontAndBaselineOffsetForAttributes:(CPDictionary)someAttributes textStorage:(CPTextStorage)aTextStorage
{
    var font = [someAttributes objectForKey:CPFontAttributeName] || [aTextStorage font] || [CPFont systemFontOfSize:12.0],
        baselineOffset = [someAttributes objectForKey:CPBaselineOffsetAttributeName],
        superscript = [someAttributes objectForKey:CPSuperscriptAttributeName];

    if (typeof baselineOffset !== "number")
        baselineOffset = 0.0;

    if (typeof superscript === "number" && superscript !== 0)
    {
        var size = [font size];

        font = [CPFont _fontWithName:[font familyName] size:size * 0.65 bold:[font isBold] italic:[font isItalic]];

        if (baselineOffset === 0.0)
            baselineOffset = superscript > 0 ? size * 0.35 : -size * 0.15;
    }

    return {font: font, baselineOffset: baselineOffset};
}

/* @ignore
    Returns a run that shows aString in place of the characters in aRange, which have these attributes.
*/
- (JSObject)_runWithString:(CPString)aString range:(CPRange)aRange attributes:(CPDictionary)attributes textStorage:(CPTextStorage)textStorage
{
    var placement = [_CPLineFragment _fontAndBaselineOffsetForAttributes:attributes textStorage:textStorage];

    return {
        _range: aRange,
        color: [attributes objectForKey:CPForegroundColorAttributeName],
        font: placement.font,
        elem: nil,
        string: aString,
        paragraphStyle: [attributes objectForKey:CPParagraphStyleAttributeName] || [CPParagraphStyle defaultParagraphStyle],
        colors: [],
        lines: [],
        shadow: [attributes objectForKey:CPShadowAttributeName],
        spacing: [_CPLineFragment _spacingForAttributes:attributes],
        baselineOffset: placement.baselineOffset,
        wordSpacing: 0.0
    };
}

- (void)setAdvancements:(CPArray)someAdvancements
{
    var count = someAdvancements.length,
        origin = CGPointMake(_fragmentRect.origin.x + _location.x, _fragmentRect.origin.y),
        height = _usedRect.size.height;

    _glyphsFrames = new Array(count);
    _glyphsOffsets = new Array(count);

    for (var i = 0; i < count; i++)
    {
        _glyphsFrames[i] = CGRectMake(origin.x, origin.y, someAdvancements[i].width, height);
        _glyphsFrames[i]._descent = someAdvancements[i].descent;
        
        // Align the run's baseline with the common line baseline (_location.y)
        _glyphsOffsets[i] = _location.y - someAdvancements[i].height;
        
        origin.x += someAdvancements[i].width;
    }
}

/* @ignore
    Widens the spaces in the text from anIndex on, as a justified line does. The typesetter has added the same
    width to the advancements of these spaces.
    @param aWidth the width that each space gains
    @param anIndex the beginning of the text that is justified: the character after the last tab, or the first
    one of the line
*/
- (void)_setWordSpacing:(float)aWidth fromIndex:(unsigned)anIndex
{
    var count = _runs.length;

    for (var i = 0; i < count; i++)
    {
        if (_runs[i]._range.location >= anIndex)
            _runs[i].wordSpacing = aWidth;
    }
}

/* @ignore
    Shows an ellipsis in place of the text in aRange. The first character of that text gets the width of the
    ellipsis, and the others take no room.
    @param aRange the range of the missing text
    @param anEllipsis a run with the ellipsis and its attributes
    @param aWidth the room that the ellipsis takes
*/
- (void)_replaceGlyphsInRange:(CPRange)aRange withEllipsis:(JSObject)anEllipsis width:(float)aWidth
{
    var index = aRange.location - _range.location,
        runs = [],
        count = _runs.length;

    _truncatedRange = CPMakeRangeCopy(aRange);

    for (var i = 0; i < aRange.length; i++)
        _glyphsFrames[index + i].size.width = 0.0;

    _glyphsFrames[index].size.width = aWidth;
    _glyphsFrames[index]._descent = ([anEllipsis.font descender] || 0.0) + anEllipsis.baselineOffset;
    _glyphsOffsets[index] = _location.y - ([anEllipsis.font ascender] || 0.0) - anEllipsis.baselineOffset;

    for (var i = 0; i < count; i++)
    {
        var run = _runs[i],
            range = run._range,
            missingPart = CPIntersectionRange(aRange, range);

        if (!missingPart.length)
        {
            runs.push(run);
            continue;
        }

        if (range.location < missingPart.location)
            runs.push([self _partOfRun:run range:CPMakeRange(range.location, missingPart.location - range.location)]);

        // Like a tab, missing text has a run without a string. An attachment there has no view, so it does not show.
        if (missingPart.location === aRange.location)
            runs.push(Object.assign({}, anEllipsis, {_range: missingPart}));
        else
            runs.push(Object.assign({}, run, {_range: missingPart, string: nil, view: nil}));

        if (CPMaxRange(missingPart) < CPMaxRange(range))
            runs.push([self _partOfRun:run range:CPMakeRange(CPMaxRange(missingPart), CPMaxRange(range) - CPMaxRange(missingPart))]);
    }

    _runs = runs;
}

/* @ignore
    Returns a run with the text of aRun that is in aRange.
*/
- (JSObject)_partOfRun:(JSObject)aRun range:(CPRange)aRange
{
    return Object.assign({}, aRun, {_range: aRange, string: aRun.string.substr(aRange.location - aRun._range.location, aRange.length)});
}

/* @ignore
    Places the glyphs one after the other again, after their widths or the location of the text have changed.
*/
- (void)_placeGlyphs
{
    var x = _fragmentRect.origin.x + _location.x,
        count = _glyphsFrames.length;

    for (var i = 0; i < count; i++)
    {
        _glyphsFrames[i].origin.x = x;
        x += _glyphsFrames[i].size.width;
    }
}

- (CPString)description
{
    return [super description] +
        "\n\t_fragmentRect="+CPStringFromRect(_fragmentRect) +
        "\n\t_usedRect="+CPStringFromRect(_usedRect) +
        "\n\t_location="+CPStringFromPoint(_location) +
        "\n\t_range="+CPStringFromRange(_range);
}

/* @ignore
    Returns the part of the string of a run that shows the glyphs in aRange, or \c nil if there is none. Tabs and
    attachments have no string. An ellipsis stands for several characters, and is always shown as a whole.
*/
- (CPRange)_rangeInStringOfRun:(JSObject)aRun forGlyphRange:(CPRange)aRange
{
    var range = CPIntersectionRange(aRun._range, aRange);

    if (!aRun.string || !range.length)
        return nil;

    if (aRun.string.length !== aRun._range.length)
        return CPMakeRange(0, aRun.string.length);

    range.location -= aRun._range.location;

    return range;
}

/* @ignore
    Gives the glyphs in aRange a color and a shadow, where they are other ones than their runs have. These are temporary
    attributes, for which the text is not laid out again.
*/
- (void)_addColor:(CPColor)aColor shadow:(CPShadow)aShadow toGlyphRange:(CPRange)aRange
{
    _objectsInRange(_runs, aRange).forEach(function(aRun)
    {
        var range = [self _rangeInStringOfRun:aRun forGlyphRange:aRange];

        if (range && (aColor !== aRun.color || aShadow !== aRun.shadow))
            aRun.colors.push({color: aColor, shadow: aShadow, ranges: [range]});
    });
}

/* @ignore
    Adds an underline or a strikethrough to the glyphs in aRange, as far as they are text. Tabs and attachments have
    no line.
    @param aLine the CSS name of the line: "underline" or "line-through"
    @param aColor the color of the line. If it is \c nil, the line has the color of the text.
    @param anOffset the distance from the baseline up to a strikethrough, or \c nil for an underline
*/
- (void)_addLine:(CPString)aLine style:(CPUnderlineStyle)aStyle color:(CPColor)aColor offset:(float)anOffset toGlyphRange:(CPRange)aRange
{
    _objectsInRange(_runs, aRange).forEach(function(aRun)
    {
        var range = [self _rangeInStringOfRun:aRun forGlyphRange:aRange];

        if (!range)
            return;

        var lastLine = aRun.lines[aRun.lines.length - 1];

        // A line by word has a message for each word.
        if (lastLine && lastLine.name === aLine && lastLine.style === aStyle && lastLine.color === aColor && lastLine.offset === anOffset &&
            range.location >= CPMaxRange(lastLine.ranges[lastLine.ranges.length - 1]))
            lastLine.ranges.push(range);
        else
            aRun.lines.push({name: aLine, style: aStyle, color: aColor, offset: anOffset, ranges: [range]});
    });
}

/* @ignore
    Returns the measures of a line below or through text with this font: whether it is double, its thickness, its top as
    the distance from the top of the letters, and the lengths of its dashes and gaps, as multiples of the thickness. A
    solid line has no such lengths. The second line of a double one is twice the thickness further down.
    @param aLine the CSS name of the line: "underline" or "line-through"
    @param anOffset the distance from the baseline up to the middle of a strikethrough. If it is \c nil, the line is
    at the usual place.
*/
- (JSObject)_geometryOfLine:(CPString)aLine style:(CPUnderlineStyle)aStyle font:(CPFont)aFont offset:(float)anOffset
{
    var isDouble = (aStyle & CPUnderlineStyleDouble) === CPUnderlineStyleDouble,
        thickness = MAX(1.0, ROUND([aFont size] / 16.0)) * (aStyle & CPUnderlineStyleThick ? 2.0 : 1.0),
        height = isDouble ? 3.0 * thickness : thickness,
        offset = anOffset === nil ? _CPStrikethroughOffsetForFont(aFont) : anOffset;

    // An underline begins just below the baseline. The offset of a strikethrough is that of its middle.
    return {
        isDouble: isDouble,
        thickness: thickness,
        top: aLine === "underline" ? ROUND([aFont ascender]) + CEIL(thickness / 2.0) : ROUND([aFont ascender] - offset - height / 2.0),
        patternLengths: _CPUnderlinePatternLengths[aStyle & _CPUnderlinePatternMask]
    };
}

/* @ignore
    Returns the CSS properties that draw a line below or through text with this font.

    The browser draws the lines that CSS has a style for, and leaves a gap where a letter reaches down through an
    underline. CSS has no dashes with dots, no double line with a pattern, and no place for a strikethrough other than
    the usual one. These lines are drawn as a background, which has no such gaps and is behind the letters.
    @param aLine the CSS name of the line: "underline" or "line-through"
    @param aColor the color of the line. If it is \c nil, the line has the color of the text.
    @param anOffset the distance from the baseline up to the middle of a strikethrough. If it is \c nil, the line is
    at the usual place.
*/
- (JSObject)_CSSPropertiesOfLine:(CPString)aLine style:(CPUnderlineStyle)aStyle font:(CPFont)aFont color:(CPColor)aColor offset:(float)anOffset
{
    var geometry = [self _geometryOfLine:aLine style:aStyle font:aFont offset:anOffset],
        isDouble = geometry.isDouble,
        thickness = geometry.thickness,
        top = geometry.top,
        pattern = aStyle & _CPUnderlinePatternMask,
        lineStyle = isDouble ? (pattern ? nil : "double") : _CPUnderlineCSSStyles[pattern],
        color = aColor ? [aColor cssString] : "currentColor";

    if (lineStyle && (anOffset === nil || anOffset === _CPStrikethroughOffsetForFont(aFont)))
        return {
            textDecorationLine: aLine,
            textDecorationStyle: lineStyle,
            textDecorationThickness: aStyle & CPUnderlineStyleThick ? thickness + "px" : "auto",
            textDecorationColor: color
        };

    var lengths = geometry.patternLengths || [1.0],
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

/* @ignore
    Returns the underlines and the strikethrough that were added to a run. Each is an object with the ranges of the
    text that it covers and the CSS properties that draw it. The colors are those of the current drawing appearance.
*/
- (CPArray)_linesOfRun:(JSObject)aRun
{
    return aRun.lines.map(function(aLine)
    {
        return {
            ranges: aLine.ranges,
            properties: [self _CSSPropertiesOfLine:aLine.name style:aLine.style font:aRun.font color:aLine.color offset:aLine.offset]
        };
    });
}

/* @ignore
    Returns the temporary colors and shadows that were added to a run, in the same way as \c -_linesOfRun:. What the
    run has itself is left out, because its element has it already.
*/
- (CPArray)_colorsOfRun:(JSObject)aRun
{
    return aRun.colors.map(function(aPart)
    {
        var properties = {};

        if (aPart.color !== aRun.color)
            properties.color = [aPart.color cssString];

        if (aPart.shadow !== aRun.shadow)
            properties.textShadow = [aPart.shadow cssString];

        return {ranges: aPart.ranges, properties: properties};
    });
}

/* @ignore
    Returns everything that is drawn inside the element of a run. The colors come first, so the lines are inside their
    elements. A line without a color of its own takes that of the text around it.
*/
- (CPArray)_partsOfRun:(JSObject)aRun
{
    return [self _colorsOfRun:aRun].concat([self _linesOfRun:aRun]);
}

/* @ignore
    Writes the lines and the temporary colors of a run in its element, if they are not the ones that it shows. This is
    also the case if a color has another value in the current drawing appearance.
*/
- (void)_updateLinesOfRun:(JSObject)aRun
{
    if (!aRun.elem)
        return;

    var shownLines = aRun.colors.length || aRun.lines.length ? JSON.stringify([self _partsOfRun:aRun]) : "";

    if (shownLines === (aRun.shownLines || ""))
        return;

    aRun.shownLines = shownLines;
    [self _drawLinesOfRun:aRun];
}

/* @ignore
    Draws the lines and the temporary colors of a run in its element. They replace those that are there.
*/
- (void)_drawLinesOfRun:(JSObject)aRun
{
    aRun.elem.textContent = "";
    [self _appendText:aRun.string inRange:CPMakeRange(0, aRun.string.length) withLines:[self _partsOfRun:aRun] toElement:aRun.elem];
}

/* @ignore
    Appends the characters of a string in aRange to an element. Each part that the first line or color covers gets an
    element of its own. The others are drawn inside these elements and between them.
*/
- (void)_appendText:(CPString)aString inRange:(CPRange)aRange withLines:(CPArray)someLines toElement:(DOMElement)anElement
{
    if (!aRange.length)
        return;

    if (!someLines.length)
    {
        anElement.append(aString.substr(aRange.location, aRange.length));
        return;
    }

    var ranges = someLines[0].ranges,
        otherLines = someLines.slice(1),
        location = aRange.location;

    for (var i = 0; i < ranges.length; i++)
    {
        var coveredRange = CPIntersectionRange(ranges[i], aRange);

        if (!coveredRange.length)
            continue;

        [self _appendText:aString inRange:CPMakeRange(location, coveredRange.location - location) withLines:otherLines toElement:anElement];

        var part = document.createElement("span");

        Object.assign(part.style, someLines[0].properties);
        [self _appendText:aString inRange:coveredRange withLines:otherLines toElement:part];
        anElement.append(part);
        location = CPMaxRange(coveredRange);
    }

    [self _appendText:aString inRange:CPMakeRange(location, CPMaxRange(aRange) - location) withLines:otherLines toElement:anElement];
}

- (void)invalidate
{
    _isInvalid = YES;
}

- (void)_deinvalidate
{
    _isInvalid = NO;
}

- (void)_removeFromDOM
{
    var l = _runs.length;

    for (var i = 0; i < l; i++)
    {
        if (_runs[i].view && _runs[i].DOMactive)
        {
            [_runs[i].view removeFromSuperview];

            // The view is shown again on another line, where it may have room.
            if (_isClipped)
                [self _setClipPath:"" ofRun:_runs[i]];
        }

        /*
            2026-12-24: Problem: after a text container with visible text was given another text view, the
            next change of the text raised an exception. Cause: the old text was removed from the text
            view that the text container has now, but it was still in the one that it had before.
        */
        if (_runs[i].elem && _runs[i].DOMactive)
            _runs[i].elem.parentNode.removeChild(_runs[i].elem);

        _runs[i].elem = nil;
        _runs[i].DOMactive = NO;
    }
}

/* @ignore
    Sets the CSS clip path of the text or the attachment of a run.
*/
- (void)_setClipPath:(CPString)aClipPath ofRun:(JSObject)aRun
{
    if (CPDOMAvailable)
        (aRun.elem || aRun.view._DOMElement).style.clipPath = aClipPath;
}

/* @ignore
    Gives the element of a run the colors that the text has in the current drawing appearance and theme.
*/
- (void)_writeColorsOfRun:(JSObject)aRun
{
    if (aRun.color)
        aRun.elem.style.color = [aRun.color cssString];

    if (aRun.shadow)
        aRun.elem.style.textShadow = [aRun.shadow cssString];
}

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
- (void)_drawGlyphsInRange:(CPRange)aRange withAttributes:(CPDictionary)someAttributes atPoint:(CGPoint)aPoint inGraphicsPort:(CGContext)aGraphicsPort
{
    var top = aPoint.y + CGRectGetMinY(_fragmentRect),
        attachment = [someAttributes objectForKey:CPAttachmentAttributeName],
        image = [attachment isKindOfClass:[CPTextAttachment class]] ? [attachment image] : nil;

    CGContextSaveGState(aGraphicsPort);
    [self _clipToMarginAtPoint:aPoint inGraphicsPort:aGraphicsPort];
    CGContextSetFillColor(aGraphicsPort, [someAttributes objectForKey:CPForegroundColorAttributeName] || [CPColor blackColor]);

    // In a text view, an attachment has no shadow either.
    if (!attachment)
        _CPSetShadowOfText(aGraphicsPort, [someAttributes objectForKey:CPShadowAttributeName]);

    _objectsInRange(_runs, aRange).forEach(function(aRun)
    {
        var firstIndex = aRun._range.location - _range.location,
            stringRange = [self _rangeInStringOfRun:aRun forGlyphRange:aRange];

        if (stringRange)
        {
            var baseline = top + _location.y - aRun.baselineOffset;

            aGraphicsPort.font = [aRun.font cssString];
            aGraphicsPort.textAlign = "left";
            aGraphicsPort.textBaseline = "alphabetic";

            [self _partsOfRun:aRun drawnSeparatelyInRange:stringRange].forEach(function(aPart)
            {
                aGraphicsPort.fillText(aRun.string.substr(aPart.location, aPart.length),
                                       aPoint.x + CGRectGetMinX(_glyphsFrames[firstIndex + aPart.location]),
                                       baseline);
            });
        }
        else if (aRun.view && CPLocationInRange(aRun._range.location, aRange) && [image loadStatus] === CPImageLoadStatusCompleted)
        {
            var size = [aRun.view frameSize];

            CGContextDrawImage(aGraphicsPort, CGRectMake(aPoint.x + CGRectGetMinX(_glyphsFrames[firstIndex]), top + _glyphsOffsets[firstIndex], size.width, size.height), image);
        }
    });

    CGContextRestoreGState(aGraphicsPort);
}

/* @ignore
    Returns the parts of the string of a run that are drawn one by one into a graphics port, each at the place of its
    first glyph. A canvas draws a text with the kerning and the usual ligatures of its font. Not every browser can
    change that, or make the spaces wider. So with a kerning of its own or without ligatures, each character is a part,
    and in a justified line each word is.
*/
- (CPArray)_partsOfRun:(JSObject)aRun drawnSeparatelyInRange:(CPRange)aRange
{
    var spacing = aRun.spacing,
        parts = [];

    if (spacing && (spacing.letterSpacing !== "normal" || spacing.fontVariantLigatures === _CPLigatureCSSValues[0]))
    {
        for (var location = aRange.location; location < CPMaxRange(aRange); location = CPMaxRange(parts[parts.length - 1]))
            parts.push(CPIntersectionRange([aRun.string rangeOfComposedCharacterSequenceAtIndex:location], aRange));

        return parts;
    }

    if (aRun.wordSpacing)
    {
        var words = /\S+/g,
            text = aRun.string.substr(aRange.location, aRange.length),
            word;

        while ((word = words.exec(text)))
            parts.push(CPMakeRange(aRange.location + word.index, word[0].length));

        return parts;
    }

    return [aRange];
}

/* @ignore
    Draws an underline or a strikethrough of the glyphs in aRange into a graphics port, as far as they are text. All of
    the glyphs have the same attributes.
    @param aLine the CSS name of the line: "underline" or "line-through"
    @param aName the name of the attribute with the color of the line. Without it, the line has the color of the text.
    @param anOffset the distance from the baseline up to a strikethrough, or \c nil for an underline
    @param aPoint the origin of the text container in the graphics port
*/
- (void)_drawLine:(CPString)aLine style:(CPUnderlineStyle)aStyle colorAttribute:(CPString)aName offset:(float)anOffset inGlyphRange:(CPRange)aRange withAttributes:(CPDictionary)someAttributes atPoint:(CGPoint)aPoint inGraphicsPort:(CGContext)aGraphicsPort
{
    var rects = [];

    _objectsInRange(_runs, aRange).forEach(function(aRun)
    {
        if (![self _rangeInStringOfRun:aRun forGlyphRange:aRange])
            return;

        var range = CPIntersectionRange(aRun._range, aRange),
            firstIndex = range.location - _range.location,
            geometry = [self _geometryOfLine:aLine style:aStyle font:aRun.font offset:anOffset],
            thickness = geometry.thickness,
            // A solid line is one dash without an end.
            lengths = geometry.patternLengths || [Infinity],
            x = aPoint.x + CGRectGetMinX(_glyphsFrames[firstIndex]),
            end = aPoint.x + CGRectGetMaxX(_glyphsFrames[firstIndex + range.length - 1]),
            // Between two points, a line would be blurred.
            y = ROUND(aPoint.y + CGRectGetMinY(_fragmentRect) + _glyphsOffsets[firstIndex] + geometry.top);

        // Dashes and gaps take turns.
        for (var i = 0; x < end; x += lengths[i] * thickness, i = (i + 1) % lengths.length)
        {
            if (i % 2)
                continue;

            var width = MIN(lengths[i] * thickness, end - x);

            rects.push(CGRectMake(x, y, width, thickness));

            if (geometry.isDouble)
                rects.push(CGRectMake(x, y + 2.0 * thickness, width, thickness));
        }
    });

    CGContextSaveGState(aGraphicsPort);
    [self _clipToMarginAtPoint:aPoint inGraphicsPort:aGraphicsPort];
    CGContextSetFillColor(aGraphicsPort, [someAttributes objectForKey:aName] || [someAttributes objectForKey:CPForegroundColorAttributeName] || [CPColor blackColor]);
    _CPSetShadowOfText(aGraphicsPort, [someAttributes objectForKey:CPShadowAttributeName]);
    CGContextFillRects(aGraphicsPort, rects, rects.length);
    CGContextRestoreGState(aGraphicsPort);
}

/* @ignore
    Shows the glyphs in aRange in the text view, each run with an element of its own. An element is made when its line
    comes into view, and stays until the text is laid out again.
*/
- (void)drawElementsAtPoint:(CGPoint)aPoint forRange:(CPRange)aRange
{
    var runs = _objectsInRange(_runs, aRange),
        c = runs.length,
        orig = CGPointMake(_fragmentRect.origin.x, _fragmentRect.origin.y),
        textView = _textContainer._textView,
        appearance = [CPAppearance currentDrawingAppearance],
        theme = _CPThemeCurrentDrawing();

    if (_runs.length === 0)
        return;

    for (var i = 0; i < c; i++)
    {
        var run = runs[i];

        if (!run.elem && textView && CPRectIntersectsRect([textView exposedRect], _fragmentRect))
        {
            run.elem = [self createDOMElementWithText:run.string andFont:run.font andColor:run.color];

            if (run.elem)
            {
                if (run.wordSpacing)
                    run.elem.style.wordSpacing = run.wordSpacing + "px";

                if (run.spacing)
                    Object.assign(run.elem.style, run.spacing);

                // The lines that the browser draws are inside this element, so they have the shadow too.
                if (run.shadow)
                    run.elem.style.textShadow = [run.shadow cssString];

                // A new element has no lines yet, see -_updateLinesOfRun:.
                run.shownLines = "";
            }
        }

        /*
            2026-12-25: Problem: after a change between light and dark, text that was already on the screen kept
            its old color, although a system color such as +[CPColor textColor] has another value now. Cause: the
            colors were written once, when the element was made. A dynamic color depends on the appearance and the
            theme that the view draws with, so the colors are written again when one of them is another one.
        */
        else if (run.elem && (run.appearance !== appearance || run.theme !== theme))
            [self _writeColorsOfRun:run];

        run.appearance = appearance;
        run.theme = theme;

        if (run.DOMactive && !run.DOMpatched)
            continue;

        if (!_glyphsFrames)
            continue;

        var loc = run._range.location - _range.location;

        // Safety bounds check to protect against uninitialized/empty glyph frames or offsets
        if (loc < 0 || loc >= _glyphsFrames.length || !_glyphsFrames[loc] || !_glyphsOffsets || loc >= _glyphsOffsets.length)
            continue;

        // The room from the start of the run to the margin. Text past the margin of a clipped line has none.
        var visibleWidth = CGRectGetMaxX(_usedRect) - [_textContainer lineFragmentPadding] - _glyphsFrames[loc].origin.x;

        if (_isClipped && visibleWidth <= 0.0)
            continue;

        orig.x = _glyphsFrames[loc].origin.x + aPoint.x;
        orig.y = _glyphsFrames[loc].origin.y + aPoint.y + _glyphsOffsets[loc];

        // Without a text view there is nothing that could show an attachment.
        if (run.elem || (run.view && textView))
        {
            if (run.elem)
            {
                run.elem.style.left = (orig.x) + "px";
                run.elem.style.top = (orig.y) + "px";
            }

            if (run.view)
                [run.view setFrameOrigin:orig];

            /*
                Cuts the run off where the line ends. The other sides are 1em further out, because parts of a
                letter can stand outside its box, for example in an italic font. A run that ends before the
                line does is not cut.
            */
            if (_isClipped)
                [self _setClipPath:"inset(-1em calc(100% - " + visibleWidth + "px) -1em -1em)" ofRun:run];

            if (!run.DOMactive)
            {
                if (run.view)
                    [textView addSubview:run.view];

                if (run.elem)
                    textView._DOMElement.appendChild(run.elem);
            }

            run.DOMactive = YES;
        }

        run.DOMpatched = NO;
    }
}

- (BOOL)isVisuallyIdenticalToFragment:(_CPLineFragment)newLineFragment
{
    var newFragmentRuns= newLineFragment._runs,
        oldFragmentRuns= _runs;

    if (!oldFragmentRuns || !newFragmentRuns || oldFragmentRuns.length !== newFragmentRuns.length)
        return NO;

    var l = oldFragmentRuns.length;

    for (var i = 0; i < l; i++)
    {
        if (newFragmentRuns[i].string !== oldFragmentRuns[i].string)
            return NO;

        if (!_RectEqualToRectHorizontally(newLineFragment._fragmentRect, _fragmentRect) ||
            !_RectEqualToRectHorizontally(newLineFragment._usedRect, _usedRect))
            return NO;

        if (newFragmentRuns[i].color !== oldFragmentRuns[i].color || 
            newFragmentRuns[i].font !== oldFragmentRuns[i].font ||
            newFragmentRuns[i].wordSpacing !== oldFragmentRuns[i].wordSpacing ||
            newFragmentRuns[i].baselineOffset !== oldFragmentRuns[i].baselineOffset)
            return NO;

        var oldStyle = oldFragmentRuns[i].paragraphStyle || [CPParagraphStyle defaultParagraphStyle],
            newStyle = newFragmentRuns[i].paragraphStyle || [CPParagraphStyle defaultParagraphStyle];

        if (![oldStyle isEqual:newStyle])
            return NO;
    }

    return YES;
}

- (void)_relocateVerticallyByY:(double)verticalOffset rangeOffset:(unsigned)rangeOffset
{
    var l = _runs.length;

    _range.location += rangeOffset;

    if (_truncatedRange)
        _truncatedRange.location += rangeOffset;

    for (var i = 0; i < l; i++)
    {
        _runs[i]._range.location += rangeOffset;

        if (verticalOffset)
        {
            // An attachment view is moved through setFrameOrigin:, which also moves it on the
            // screen. Changing its frame directly would leave it in place, because the next draw's
            // setFrameOrigin: would then find it already at the new origin and do nothing.
            if (_runs[i].view)
            {
                var viewOrigin = [_runs[i].view frameOrigin];

                [_runs[i].view setFrameOrigin:CGPointMake(viewOrigin.x, viewOrigin.y + verticalOffset)];
            }

            // A span that has been placed moves with its line. One that has not is placed when drawn.
            if (_runs[i].elem && _runs[i].elem.style.top)
                _runs[i].elem.style.top = (parseFloat(_runs[i].elem.style.top) + verticalOffset) + 'px';

            _runs[i].DOMpatched = YES;
        }
    }

    if (!verticalOffset)
        return NO;

    _fragmentRect.origin.y += verticalOffset;
    _usedRect.origin.y += verticalOffset;

    var l = _glyphsFrames.length;

    for (var i = 0; i < l ; i++)
    {
        _glyphsFrames[i].origin.y += verticalOffset;
    }
}

@end
