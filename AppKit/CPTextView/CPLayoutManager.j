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
@import "_CPLineFragment.j"
@import "_CPTextDecoration.j"

@global _MakeRangeFromAbs
@global CPTextStorageEditedCharacters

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
    CPMutableArray  _lineFragmentsForRescue;
    JSObject        _extraLineFragment;     // the rectangles and the text container of the empty line after a last line end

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
    [_lineFragments makeObjectsPerformSelector:@selector(removeFromTextView)];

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
        while (count > 0 && [_lineFragments[count - 1] isInvalid])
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

/*!
    Returns the index of the first character that is not laid out, or the number of characters if all of them
    are. Text is not laid out if it comes after the maximum number of lines of the last text container, or if
    its layout has been invalidated. This method does not lay it out.
*/
- (unsigned)firstUnlaidCharacterIndex
{
    var count = [self _numberOfLaidOutLineFragments];

    return count ? MIN(CPMaxRange([_lineFragments[count - 1] range]), [self numberOfCharacters]) : 0;
}

/* @ignore
    Returns how many lines are laid out in aTextContainer.
*/
- (unsigned)_numberOfLinesInTextContainer:(CPTextContainer)aTextContainer
{
    [self _ensureLayout];

    return [self _lineFragmentsInTextContainer:aTextContainer].length;
}

- (void)_removeInvalidLineFragments
{
    _lineFragmentsForRescue = [_lineFragments copy];
    [_lineFragmentsForRescue makeObjectsPerformSelector:@selector(validate)];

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
        if ([_lineFragmentsForRescue[i] isInvalid])
            [_lineFragmentsForRescue[i] removeFromTextView];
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
            if ([_lineFragments[i] isInvalid])
            {
                startIndex = [_lineFragments[i] range].location;
                removeRange.location = i;
                removeRange.length = l - i;
                break;
            }
        }

        // start one line above current line to make sure that a word can jump up
        if (startIndex == CPNotFound && CPMaxRange([_lineFragments[l - 1] range]) < [_textStorage length])
            startIndex = CPMaxRange([_lineFragments[l - 1] range]);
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
            [_lineFragmentsForRescue makeObjectsPerformSelector:@selector(removeFromTextView)];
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
        if (CPLocationInRange(location, [_lineFragments[targetLine] range]))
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
        newLineFragment = _lineFragments[targetLine],
        oldLineFragment = _lineFragmentsForRescue[targetLine],
        newRange = [newLineFragment range],
        oldRange = [oldLineFragment range],
        oldLength = CPMaxRange([[_lineFragmentsForRescue lastObject] range]),
        newLength = [[_textStorage string].length],
        removalSkip = 1;

    if (![oldLineFragment isVisuallyIdenticalToFragment:newLineFragment])
    {
        isIdentical = NO;

        // deleting newline in its own line-> move up instead of re-layouting
        if (newLength < oldLength && oldRange.length == 1 && newRange.length > 1 && newRange.location === oldRange.location)
        {
            isIdentical = YES;
            targetLine--;
            removalSkip++;
        }

        // newline entered in its own line-> move down instead of re-layouting
        if (newLength > oldLength && newRange.length == 1 && oldRange.length > 1 && newRange.location === oldRange.location)
        {
            isIdentical = YES;
            startLineForDOMRemoval--;
        }
    }

    // patch the linefragments instead of re-layoutung
    if (isIdentical)
    {
        var rangeOffset = CPMaxRange([_lineFragments[targetLine] range]) - CPMaxRange([_lineFragmentsForRescue[startLineForDOMRemoval] range]);

        if (ABS(rangeOffset) !== ABS(newLength - oldLength))
            return NO;

        var verticalOffset = CGRectGetMaxY([_lineFragments[targetLine] fragmentRect]) - CGRectGetMaxY([_lineFragmentsForRescue[startLineForDOMRemoval] fragmentRect]),
            l = _lineFragmentsForRescue.length,
            newTargetLine = startLineForDOMRemoval + removalSkip;

        // Ensure that the remaining lines we are attempting to rescue 
        // start after the end of the edited region.
        if (newTargetLine < l && _lastEditedRange)
        {
            var firstRescuedLineNewLocation = [_lineFragmentsForRescue[newTargetLine] range].location + rangeOffset;

            if (firstRescuedLineNewLocation < CPMaxRange(_lastEditedRange))
                return NO;
        }

        for (; newTargetLine < l; newTargetLine++)
        {
            [_lineFragmentsForRescue[newTargetLine] validate];    // protect them from final removal
            [_lineFragmentsForRescue[newTargetLine] moveByGlyphs:rangeOffset downBy:verticalOffset];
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
            _extraLineFragment.fragmentRect.origin.y += verticalOffset;
            _extraLineFragment.usedRect.origin.y += verticalOffset;
        }
    }

    return isIdentical;
}

- (void)invalidateDisplayForGlyphRange:(CPRange)range
{
    [_lineFragments _objectsAroundGlyphRange:range].forEach(function(aFragment)
    {
        var textView = [[aFragment textContainer] textView],
            origin = [textView textContainerOrigin];

        if (textView)
            [textView setNeedsDisplayInRect:CGRectOffset([aFragment fragmentRect], origin.x, origin.y)];
    });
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

    var firstFragmentIndex = [_lineFragments _indexOfObjectWithGlyphAtIndex:aRange.location];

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

    // This line and all that follow.
    var invalidLineFragments = _lineFragments.slice(firstFragmentIndex),
        range = [self _rangeOfLineFragments:invalidLineFragments];

    [invalidLineFragments makeObjectsPerformSelector:@selector(invalidate)];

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

    var lineFragments = [_lineFragments _objectsAroundGlyphRange:aRange];

    if (!lineFragments.length)
        return;

    if (![self _graphicsPortForTextContainer:[lineFragments[0] textContainer]])
    {
        lineFragments.forEach(function(aFragment)
        {
            [aFragment showGlyphsInRange:aRange inTextView:[[aFragment textContainer] textView] atPoint:aPoint];
        });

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
    var graphicsPort = [self _graphicsPortForTextContainer:[aFragment textContainer]],
        lineRange = [aFragment range],
        missingRange = [aFragment truncatedRange],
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
            [aFragment drawGlyphsInRange:glyphRange withAttributes:attributes atPoint:aPoint inGraphicsPort:graphicsPort];
        else
            [aFragment addTemporaryColor:[attributes objectForKey:CPForegroundColorAttributeName]
                                  shadow:[attributes objectForKey:CPShadowAttributeName]
                            inGlyphRange:glyphRange];

        if (underlineStyle)
            [self underlineGlyphRange:glyphRange
                        underlineType:underlineStyle
                     lineFragmentRect:CGRectMakeCopy([aFragment fragmentRect])
               lineFragmentGlyphRange:CPMakeRangeCopy(lineRange)
                      containerOrigin:aPoint];

        if (strikethroughStyle)
            [self strikethroughGlyphRange:glyphRange
                        strikethroughType:strikethroughStyle
                         lineFragmentRect:CGRectMakeCopy([aFragment fragmentRect])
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
                          baselineOffset:[[_lineFragments _objectWithGlyphAtIndex:ranges[i].location] depthOfGlyphsInRange:ranges[i]] || 0.0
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
    // The line begins just below the baseline, however deep the glyphs are.
    [self _drawDecoration:[_CPTextDecoration underlineWithStyle:underlineVal] inGlyphRange:glyphRange atPoint:containerOrigin];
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
                              baselineOffset:[[_lineFragments _objectWithGlyphAtIndex:ranges[i].location] strikethroughOffsetOfGlyphsInRange:ranges[i]] || 0.0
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
    [self _drawDecoration:[_CPTextDecoration strikethroughWithStyle:strikethroughVal offset:baselineOffset] inGlyphRange:glyphRange atPoint:containerOrigin];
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
    Draws an underline or a strikethrough of the glyphs in aRange, which are on one line. It has the color that the
    first glyph has for this line. In a text view, the line becomes a part of the elements that show the glyphs.
*/
- (void)_drawDecoration:(_CPTextDecoration)aDecoration inGlyphRange:(CPRange)aRange atPoint:(CGPoint)aPoint
{
    if (![aDecoration hasLine])
        return;

    var lineFragment = [_lineFragments _objectWithGlyphAtIndex:aRange.location];

    if (!lineFragment)
        return;

    var attributes = [self _drawingAttributesAtIndex:aRange.location effectiveRange:nil],
        graphicsPort = [self _graphicsPortForTextContainer:[lineFragment textContainer]];

    [aDecoration setColor:[attributes objectForKey:[aDecoration colorAttributeName]]];

    if (graphicsPort)
        [lineFragment drawDecoration:aDecoration inGlyphRange:aRange withAttributes:attributes atPoint:aPoint inGraphicsPort:graphicsPort];
    else
        [lineFragment addDecoration:aDecoration inGlyphRange:aRange];
}

/* @ignore
    The text view sends this message before it has whole lines of text drawn, and
    \c -_endDrawingLinesInGlyphRange: afterwards. Every time, the messages for the underlines and the strikethrough
    say anew which lines there are. A line that is not drawn again disappears. The same goes for the temporary colors
    and shadows.
*/
- (void)_beginDrawingLinesInGlyphRange:(CPRange)aRange
{
    [[self _lineFragmentsInViewWithGlyphRange:aRange] makeObjectsPerformSelector:@selector(removeDecorationsAndColors)];
}

/* @ignore
    Shows the lines and the temporary colors that were drawn since \c -_beginDrawingLinesInGlyphRange:.
*/
- (void)_endDrawingLinesInGlyphRange:(CPRange)aRange
{
    [[self _lineFragmentsInViewWithGlyphRange:aRange] makeObjectsPerformSelector:@selector(updateDecorationsAndColors)];
}

/* @ignore
    Returns the line fragments with glyphs in aRange that are in view. The text of the others may not be in the page yet,
    see \c -[_CPLineFragment showGlyphsInRange:inTextView:atPoint:]. When a text view is scrolled, it is drawn again.
*/
- (CPArray)_lineFragmentsInViewWithGlyphRange:(CPRange)aRange
{
    return [_lineFragments _objectsAroundGlyphRange:aRange].filter(function(aFragment)
    {
        var textView = [[aFragment textContainer] textView];

        return CPIntersectionRange([aFragment range], aRange).length > 0 &&
               (!textView || CGRectIntersectsRect([textView exposedRect], [aFragment fragmentRect]));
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
    var fragments = [self _lineFragmentsInTextContainer:aTextContainer],
        count = fragments.length,
        nearestFragment = nil,
        nearestDistance = Infinity;

    if (!count)
        return {index: [self firstUnlaidCharacterIndex], fraction: 0.0};

    if (aPoint.y < CGRectGetMinY([fragments[0] fragmentRect]))
        return {index: [fragments[0] range].location, fraction: 0.0};

    if (aPoint.y >= CGRectGetMaxY([fragments[count - 1] fragmentRect]))
        return {index: [self _startOfLastCharacterInLineFragment:fragments[count - 1]], fraction: 1.0};

    for (var i = 0; i < count; i++)
    {
        var rect = [fragments[i] fragmentRect],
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
        firstIndex = [nearestFragment range].location,
        nearestIndex = firstIndex,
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
            nearestIndex = firstIndex + i;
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
    var start = [aFragment range].location,
        string = [[_textStorage string] substringWithRange:[aFragment range]];

    return start + [string rangeOfComposedCharacterSequenceAtIndex:anIndex - start].location;
}

- (unsigned)_startOfLastCharacterInLineFragment:(_CPLineFragment)aFragment
{
    return [self _startOfCharacterAtIndex:CPMaxRange([aFragment range]) - 1 inLineFragment:aFragment];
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
    [[self _lineFragmentsInTextContainer:aContainer] makeObjectsPerformSelector:@selector(removeFromTextView)];

    // Without lines there is nothing to fit the text view to, and it keeps its size.
    if (_lineFragments.length)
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
