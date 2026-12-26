/*
 *  CPLayoutManagerCore.j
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
@import "CPTypesetter.j"
@import "CPFont.j"
@import "_CPLineFragment.j"

@global _MakeRangeFromAbs

@class CPTextContainer
@class CPTextView

function _isNewlineCharacter(chr)
{
    return (chr === '\n' || chr === '\r');
}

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
    CPMutableArray  _oldLineFragments;      // during a layout, the lines from before it
    JSObject        _extraLineFragment;     // the rectangles and the text container of the empty line after a last line end

    CPAttributedString _temporaryAttributes;    // the characters of the text storage, with the temporary attributes

    BOOL            _isValidatingLayoutAndGlyphs;
    BOOL            _hasInvalidLayout;      // since the layout was invalidated, until the text is laid out again
    BOOL            _hasCompleteLayout;     // all of the text is laid out, and the layout has not changed since then
    unsigned        _numberOfLayouts;       // so far, to notice that the delegate has caused another one
    CPRange         _invalidCharacterRange; // the characters whose layout was invalidated last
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
        firstContainer = [self textContainerForGlyphAtIndex:anIndex effectiveRange:nil withoutAdditionalLayout:YES],
        lastContainer = [self extraLineFragmentTextContainer] || [[_lineFragments lastObject] textContainer],

        // An empty text has no line. It begins and ends in the first text container.
        lastIndex = lastContainer ? [_textContainers indexOfObjectIdenticalTo:lastContainer] : 0,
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

/* @ignore
    Asks the delegate which temporary attributes a character is drawn with, and returns them, or \c nil for none. If the
    delegate does not decide about that, these are the ones that the character has.
    @param someAttributes the temporary attributes that the character has
    @param aRange the range of characters with these temporary attributes, which the delegate can change
*/
- (CPDictionary)_sendDelegateShouldUseTemporaryAttributes:(CPDictionary)someAttributes atCharacterIndex:(unsigned)anIndex effectiveRange:(CPRange)aRange
{
    if (!(_implementedDelegateMethods & CPLayoutManagerDelegate_layoutManager_shouldUseTemporaryAttributes_forDrawingToScreen_))
        return someAttributes;

    // All text is drawn to the screen. The browser prints what is there.
    return [_delegate layoutManager:self
       shouldUseTemporaryAttributes:someAttributes
                 forDrawingToScreen:YES
                   atCharacterIndex:anIndex
                     effectiveRange:aRange];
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


// MARK: -
// MARK: The text and its first text view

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

    var rect = nil;

    [_lineFragments _objectsAroundGlyphRange:aRange].forEach(function(aFragment)
    {
        var lineRect = [aFragment textContainer] === container ? [aFragment rectOfGlyphsInRange:aRange] : nil;

        if (lineRect)
            rect = rect ? CGRectUnion(rect, lineRect) : lineRect;
    });

    return rect || CGRectMakeZero();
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
    return [self _rangeOfLineFragments:[self _lineFragmentsInTextContainer:aTextContainer]] || CPMakeRange(CPNotFound, 0);
}

/* @ignore
    Returns the lines in a text container, and does not lay the text out.
*/
- (CPArray)_lineFragmentsInTextContainer:(CPTextContainer)aTextContainer
{
    return _lineFragments.filter(function(aFragment) { return [aFragment textContainer] === aTextContainer; });
}

/* @ignore
    Returns the range from the start of the first to the end of the last of some lines, or \c nil if there are none.
*/
- (CPRange)_rangeOfLineFragments:(CPArray)someLineFragments
{
    if (!someLineFragments.length)
        return nil;

    return CPUnionRange([someLineFragments[0] range], [[someLineFragments lastObject] range]);
}

/* @ignore
    Returns how many lines are laid out in aTextContainer. When a layout begins, these are the lines above the invalid
    ones.
*/
- (unsigned)_numberOfLinesInTextContainer:(CPTextContainer)aTextContainer
{
    [self _ensureLayout];

    return [self _lineFragmentsInTextContainer:aTextContainer].filter(function(aFragment) { return ![aFragment isInvalid]; }).length;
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
    var range = nil;

    [self _lineFragmentsInTextContainer:container].forEach(function(aFragment)
    {
        var glyphRange = [aFragment range];

        if (!CGRectContainsRect(aRect, [aFragment usedRect]))
        {
            glyphRange = [aFragment rangeOfGlyphsInRect:aRect];

            if (glyphRange.location === CPNotFound)
                return;

            // Only the first place of an emoji has a width. The lines can be older than the text.
            if (CPMaxRange(glyphRange) <= [_textStorage length])
                glyphRange = [[_textStorage string] rangeOfComposedCharacterSequencesForRange:glyphRange];
        }

        range = range ? CPUnionRange(range, glyphRange) : CPMakeRangeCopy(glyphRange);
    });

    return range || CPMakeRange(0, 0);
}

/* @ignore
    Returns the range of the lines that are at least partly in a rectangle, from the start of the first line to the
    end of the last one. If there are none, both the location and the length of the range are 0.
    @param aRect the rectangle, in the coordinate system of the text container
*/
- (CPRange)_rangeOfLinesInRect:(CGRect)aRect inTextContainer:(CPTextContainer)aTextContainer
{
    [self _ensureLayout];

    var lineFragments = [self _lineFragmentsInTextContainer:aTextContainer].filter(function(aFragment)
        {
            return CGRectIntersectsRect(aRect, [aFragment fragmentRect]);
        });

    return [self _rangeOfLineFragments:lineFragments] || CPMakeRange(0, 0);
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
    [[self _lineFragmentsInTextContainer:aContainer] makeObjectsPerformSelector:@selector(removeFromTextView)];

    // Without lines there is nothing to fit the text view to, and it keeps its size.
    if (_lineFragments.length)
        [[aContainer textView] sizeToFit];
}

/* @ignore
    Adds a line fragment for the characters in glyphRange after the existing ones, and returns it. The first one of a
    layout takes the place of the lines whose layout is invalid.
*/
- (_CPLineFragment)_appendNewLineFragmentInTextContainer:(CPTextContainer)aTextContainer forGlyphRange:(CPRange)glyphRange
{
    [self _takeOutInvalidLineFragments];

    var fragment = [[_lineFragmentFactory alloc] initWithRange:glyphRange textContainer:aTextContainer textStorage:_textStorage];

    _lineFragments.push(fragment);

    return fragment;
}

- (void)setTextContainer:(CPTextContainer)aTextContainer forGlyphRange:(CPRange)glyphRange
{
    [_lineFragments _objectsAroundGlyphRange:glyphRange].forEach(function(aFragment) { [aFragment setTextContainer:aTextContainer]; });
}

/* @ignore
    Returns the line fragment of the line with the character at aLocation. After the last character that is laid
    out, it is that of the last line. Returns \c nil if there is no line.
*/
- (_CPLineFragment)_lineFragmentForLocation:(unsigned)aLocation
{
    return [_lineFragments _objectWithGlyphAtIndex:aLocation] || [_lineFragments lastObject];
}

/* @ignore
    Returns the distance from the top of its line down to the top of the character at aLocation.
*/
- (double)_characterOffsetAtLocation:(unsigned)aLocation
{
    return [[_lineFragments _objectWithGlyphAtIndex:aLocation] offsetOfGlyphAtIndex:aLocation] || 0.0;
}

- (void)setLineFragmentRect:(CGRect)fragmentRect forGlyphRange:(CPRange)glyphRange usedRect:(CGRect)usedRect
{
    [[_lineFragments _objectWithGlyphAtIndex:glyphRange.location] setFragmentRect:fragmentRect usedRect:usedRect];
}

- (void)_setAdvancements:(CPArray)someAdvancements forGlyphRange:(CPRange)glyphRange
{
    [[_lineFragments _objectWithGlyphAtIndex:glyphRange.location] setAdvancements:someAdvancements];
}

- (void)setLocation:(CGPoint)aPoint forStartOfGlyphRange:(CPRange)glyphRange
{
    [[_lineFragments _objectWithGlyphAtIndex:glyphRange.location] setLocation:aPoint];
}

/*!
    Returns the rectangle of the empty line after a text that ends with a line end. This method does not lay
    the text out, nor do \c -extraLineFragmentUsedRect and \c -extraLineFragmentTextContainer.
*/
- (CGRect)extraLineFragmentRect
{
    return _extraLineFragment ? CGRectMakeCopy(_extraLineFragment.fragmentRect) : CGRectMakeZero();
}

- (CPTextContainer)extraLineFragmentTextContainer
{
    return _extraLineFragment ? _extraLineFragment.textContainer : nil;
}

- (CGRect)extraLineFragmentUsedRect
{
    return _extraLineFragment ? CGRectMakeCopy(_extraLineFragment.usedRect) : CGRectMakeZero();
}

- (void)setExtraLineFragmentRect:(CGRect)rect usedRect:(CGRect)usedRect textContainer:(CPTextContainer)textContainer
{
    _extraLineFragment = textContainer ? {fragmentRect: CGRectMakeCopy(rect), usedRect: CGRectMakeCopy(usedRect), textContainer: textContainer} : nil;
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
        var usedRect = [_lineFragments[i] usedRect];

        if ([_lineFragments[i] textContainer] === textContainer)
            rect = rect ? CGRectUnion(rect, usedRect) : CGRectMakeCopy(usedRect);
    }

    return rect || CGRectMakeZero();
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

    var lineFragment = [_lineFragments _objectWithGlyphAtIndex:glyphIndex];

    if (!lineFragment)
        return CGRectMakeZero();

    if (effectiveGlyphRange)
    {
        effectiveGlyphRange.location = [lineFragment range].location;
        effectiveGlyphRange.length = [lineFragment range].length;
    }

    return CGRectMakeCopy([lineFragment fragmentRect]);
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

    var lineFragment = [_lineFragments _objectWithGlyphAtIndex:glyphIndex];

    if (!lineFragment)
        return CGRectMakeZero();

    if (effectiveGlyphRange)
    {
        effectiveGlyphRange.location = [lineFragment range].location;
        effectiveGlyphRange.length = [lineFragment range].length;
    }

    return CGRectMakeCopy([lineFragment usedRect]);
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

    var truncatedRange = [[_lineFragments _objectWithGlyphAtIndex:glyphIndex] truncatedRange];

    return truncatedRange ? CPMakeRangeCopy(truncatedRange) : CPMakeRange(CPNotFound, 0);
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

    return [[_lineFragments _objectWithGlyphAtIndex:index] locationOfGlyphAtIndex:index] || CGPointMakeZero();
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

    var textContainer = [[_lineFragments _objectWithGlyphAtIndex:index] textContainer];

    if (textContainer && effectiveGlyphRange)
    {
        var range = [self _rangeOfLinesInTextContainer:textContainer];

        effectiveGlyphRange.location = range.location;
        effectiveGlyphRange.length = range.length;
    }

    return textContainer;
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
        containerWidth = [container _layoutSize].width,
        endOfSelection = selectedCharRange.location === CPNotFound ? 0 : MIN(CPMaxRange(selectedCharRange), [_textStorage length]);

    [_lineFragments _objectsAroundGlyphRange:charRange].forEach(function(aFragment)
    {
        var rect = [aFragment textContainer] === container ? [aFragment rectOfGlyphsInRange:charRange] : nil;

        if (!rect)
            return;

        if (endOfSelection > CPMaxRange([aFragment range]))
            rect.size.width = containerWidth - rect.origin.x;

        rectArray.push(rect);
    });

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
