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
@import "_CPLineFragment.j"

@class CPTextContainer
@class CPTextView

/*
    Returns aRange to the sender of a method through a range that the sender has passed, such as an effective range. The
    sender can pass nil if it does not need it.
*/
function _CPReturnRangeByReference(aRange, aReference)
{
    if (!aReference)
        return;

    aReference.location = aRange.location;
    aReference.length = aRange.length;
}

/*!
    Lets an application add text containers as the text outgrows them, and change line breaks, spacing, and temporary
    attributes without subclassing \c CPTypesetter or \c CPLayoutManager. Adoption of the protocol and all its methods
    are optional.

    \c -layoutManagerDidInvalidateLayout: reports that a complete layout has become invalid. Further changes before the
    next layout do not send it again.

    \c -layoutManager:didCompleteLayoutForTextContainer:atEnd: reports each text container that has been laid out. The
    flag is \c YES for the text container in which the text ends. If the text containers have no room for all of the
    text, the last message has no text container. The delegate may add and remove text containers here, for example to
    make pages. The layout manager then lays out the text again, and reports the new layout.

    \c -layoutManager:textContainer:didChangeGeometryFromSize: reports a new size or shape of a text container, before
    the text is laid out again.

    \c -layoutManager:shouldUseTemporaryAttributes:forDrawingToScreen:atCharacterIndex:effectiveRange: returns the
    temporary attributes with which text is drawn, or \c nil for none. The layout manager sends this message for all
    text, also if it has no temporary attributes. The delegate can change the range for which its answer is valid.

    The remaining methods determine the layout of lines. The typesetter sends them during a layout, in which the
    delegate must not change the text. Since lines are stored until their text changes, a delegate whose answers change
    must invalidate the layout with \c -invalidateLayoutForCharacterRange:actualCharacterRange:. A subclass of
    \c CPTypesetter that overrides the method of the same purpose takes precedence over the delegate.

    \c -layoutManager:shouldUseAction:forControlCharacterAtIndex: returns what the typesetter does with a control
    character, such as a tab or a line feed. The proposed action is that of the typesetter.

    \c -layoutManager:boundingBoxForControlGlyphAtIndex:forTextContainer:proposedLineFragment:glyphPosition:characterIndex:
    returns a rectangle as wide as a control character with the action \c CPControlCharacterActionWhitespace. See the
    method of \c CPTypesetter for the parameters.

    \c -layoutManager:shouldBreakLineByWordBeforeCharacterAtIndex: returns whether a line can end before a word.

    \c -layoutManager:shouldBreakLineByHyphenatingBeforeCharacterAtIndex: returns whether a word can be hyphenated
    before a character. Only a typesetter that hyphenates sends this message, and those of AppKit do not.

    \c -layoutManager:lineSpacingAfterGlyphAtIndex:withProposedLineFragmentRect: and its two counterparts for the space
    before and after a paragraph return a spacing in points, which replaces that of the paragraph style.

    \c -layoutManager:shouldSetLineFragmentRect:lineFragmentUsedRect:baselineOffset:inTextContainer:forGlyphRange: can
    change the rectangles of a line and the distance from the line's top edge down to its baseline. The changes apply
    only if the delegate returns \c YES.
*/
@protocol CPLayoutManagerDelegate <CPObject>

@optional
- (void)layoutManagerDidInvalidateLayout:(CPLayoutManager)sender;
- (void)layoutManager:(CPLayoutManager)aLayoutManager didCompleteLayoutForTextContainer:(CPTextContainer)textContainer atEnd:(BOOL)layoutFinishedFlag;
- (void)layoutManager:(CPLayoutManager)aLayoutManager textContainer:(CPTextContainer)textContainer didChangeGeometryFromSize:(CGSize)oldSize;

- (CPDictionary)layoutManager:(CPLayoutManager)aLayoutManager shouldUseTemporaryAttributes:(CPDictionary)attrs forDrawingToScreen:(BOOL)toScreen atCharacterIndex:(unsigned)charIndex effectiveRange:(CPRangePointer)effectiveCharRange;

- (CPControlCharacterAction)layoutManager:(CPLayoutManager)aLayoutManager shouldUseAction:(CPControlCharacterAction)anAction forControlCharacterAtIndex:(unsigned)charIndex;
- (CGRect)layoutManager:(CPLayoutManager)aLayoutManager boundingBoxForControlGlyphAtIndex:(unsigned)glyphIndex forTextContainer:(CPTextContainer)textContainer proposedLineFragment:(CGRect)proposedRect glyphPosition:(CGPoint)glyphPosition characterIndex:(unsigned)charIndex;

- (BOOL)layoutManager:(CPLayoutManager)aLayoutManager shouldBreakLineByWordBeforeCharacterAtIndex:(unsigned)charIndex;
- (BOOL)layoutManager:(CPLayoutManager)aLayoutManager shouldBreakLineByHyphenatingBeforeCharacterAtIndex:(unsigned)charIndex;

- (float)layoutManager:(CPLayoutManager)aLayoutManager lineSpacingAfterGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect;
- (float)layoutManager:(CPLayoutManager)aLayoutManager paragraphSpacingBeforeGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect;
- (float)layoutManager:(CPLayoutManager)aLayoutManager paragraphSpacingAfterGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect;

- (BOOL)layoutManager:(CPLayoutManager)aLayoutManager shouldSetLineFragmentRect:(CGRect)lineFragmentRect lineFragmentUsedRect:(CGRect)lineFragmentUsedRect baselineOffset:(FloatReference)baselineOffset inTextContainer:(CPTextContainer)textContainer forGlyphRange:(CPRange)glyphRange;

@end

/*
    Reports whether setting or removing aDelegate makes the stored lines obsolete,
    which is the case if the delegate implements any method that the typesetter
    sends.
*/
var determinesLayoutOfLines = function(aDelegate)
{
    return [
        @selector(layoutManager:shouldUseAction:forControlCharacterAtIndex:),
        @selector(layoutManager:boundingBoxForControlGlyphAtIndex:forTextContainer:proposedLineFragment:glyphPosition:characterIndex:),
        @selector(layoutManager:shouldBreakLineByWordBeforeCharacterAtIndex:),
        @selector(layoutManager:shouldBreakLineByHyphenatingBeforeCharacterAtIndex:),
        @selector(layoutManager:lineSpacingAfterGlyphAtIndex:withProposedLineFragmentRect:),
        @selector(layoutManager:paragraphSpacingBeforeGlyphAtIndex:withProposedLineFragmentRect:),
        @selector(layoutManager:paragraphSpacingAfterGlyphAtIndex:withProposedLineFragmentRect:),
        @selector(layoutManager:shouldSetLineFragmentRect:lineFragmentUsedRect:baselineOffset:inTextContainer:forGlyphRange:)
    ].some(function(aSelector) { return [aDelegate respondsToSelector:aSelector]; });
};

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
    CPTypesetter    _typesetter             @accessors(readonly, property=typesetter);
    CPTypesetterBehavior _typesetterBehavior @accessors(property=typesetterBehavior);   // has no effect on the layout
    BOOL            _usesFontLeading        @accessors(readonly, property=usesFontLeading);

    CPMutableArray  _lineFragments;
    JSObject        _extraLineFragment;     // the trailing empty line, nil if there is none

    /*
        Let a layout pass reuse the preceding layout's trailing lines and extra line
        fragment. The pass sets them aside, stores their replacements, moves the
        reusable lines back to _lineFragments, and removes the rest from the text
        views; nil unless a pass has set them aside.
    */
    CPMutableArray  _oldLineFragments;
    JSObject        _oldExtraLineFragment;

    CPAttributedString _temporaryAttributes;    // the characters of the text storage, with the temporary attributes

    BOOL            _isValidatingLayoutAndGlyphs;
    BOOL            _hasInvalidLayout;      // since the layout was invalidated, until the text is laid out again
    BOOL            _hasCompleteLayout;     // all of the text is laid out, and the layout has not changed since then
    unsigned        _numberOfLayouts;       // so far, to notice that the delegate has caused another one

    /*
        Confine the next layout pass to the paragraphs that contain or adjoin text
        changed or invalidated since the preceding one: the text's length at that
        layout, and the lengths of its unchanged prefix and suffix, in characters.
    */
    unsigned        _laidOutTextLength;
    unsigned        _unchangedPrefixLength;
    unsigned        _unchangedSuffixLength;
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
    _laidOutTextLength              = 0;
    _unchangedPrefixLength          = 0;
    _unchangedSuffixLength          = 0;
    _implementedDelegateMethods     = 0;
    _lineFragmentFactory            = [_CPLineFragment class];
    _lineFragments                  = [[CPMutableArray alloc] init];
    _textContainers                 = [[CPMutableArray alloc] init];
    _typesetter                     = [CPTypesetter sharedSystemTypesetter];
    _typesetterBehavior             = [CPTypesetter defaultTypesetterBehavior];
    _usesFontLeading                = YES;

    [self _removeAllTemporaryAttributes];
}


// MARK: -
// MARK: Delegate methods

/*!
    Sets the delegate. It can implement any of the methods of CPLayoutManagerDelegate, and is told of changes from now
    on. Another layout manager that takes the place of this one does not get the delegate. If the old or the new delegate
    determines the layout of lines, the text is laid out again.
    @param aDelegate the delegate, or \c nil

    2026-12-25: Problem: an application could not find out when the text was laid out, or when it no longer had room.
    Cause: the layout manager had no delegate.
*/
- (void)setDelegate:(id <CPLayoutManagerDelegate>)aDelegate
{
    if (_delegate === aDelegate)
        return;

    var changesLayout = determinesLayoutOfLines(_delegate) || determinesLayoutOfLines(aDelegate);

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

    // Prevents a later edit from mixing lines of the former delegate with those of the new one.
    if (changesLayout)
        [self invalidateLayoutForCharacterRange:CPMakeRange(0, [self numberOfCharacters]) actualCharacterRange:nil];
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

/*
    Notifies the delegate of each text container laid out from the character at
    anIndex on, stopping once the delegate invalidates or repeats the layout, which
    makes the remaining notifications obsolete.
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

        lastIndex = lastContainer ? [_textContainers indexOfObjectIdenticalTo:lastContainer] : 0,

        // Begins an empty text at its extra line fragment, since it has no glyph with a text container.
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

    [[self _textViews] makeObjectsPerformSelector:@selector(_textObjectsDidChange)];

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
// MARK: Typesetter

/*!
    Sets the typesetter that divides the text into lines and places them, and lays the text out again.
    @param aTypesetter the typesetter
*/
- (void)setTypesetter:(CPTypesetter)aTypesetter
{
    if (_typesetter === aTypesetter)
        return;

    _typesetter = aTypesetter;

    [self _removeAllLineFragments];
    [self _layOutAllText];
}

/*!
    Sets whether lines include the leading of their fonts, the space that a font prescribes between two lines, and lays
    the text out again. The default is \c YES.
*/
- (void)setUsesFontLeading:(BOOL)flag
{
    if (_usesFontLeading === flag)
        return;

    _usesFontLeading = flag;

    [self _removeAllLineFragments];
    [self _layOutAllText];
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

    // Prevents reuse of lines broken and placed for the former geometry, since layout detects only text changes.
    [self _removeAllLineFragments];
    [self _layOutAllText];

    [[aContainer textView] _textContainerGeometryDidChange];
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


// MARK: -
// MARK: Text views

/* @ignore
    Returns the text view of each text container, in the order of the text containers. It is \c nil for a text
    container without one.

    nib2cib reads a layout manager from a nib only to write its text storage to the cib. That layout manager is made
    without a list of text containers, but the text container from the nib is added to it, which asks for the text
    views. An application is converted with its own AppKit, also by an older nib2cib, so this has to work here.
*/
- (CPArray)_textViews
{
    if (!_textContainers)
        return [];

    return _textContainers.map(function(aContainer) { return [aContainer textView]; });
}

/*!
    Returns the text view of the first text container, or \c nil if it has none.
*/
- (CPTextView)firstTextView
{
    return [_textContainers[0] textView];
}

/*!
    Returns the text view of the first text container.
*/
- (CPTextView)textViewForBeginningOfSelection
{
    return [[_textContainers objectAtIndex:0] textView];
}

/*!
    Returns whether the first responder of a window is one of the text views that show the text of this layout manager.
    @param aWindow the window
*/
- (BOOL)layoutManagerOwnsFirstResponderInWindow:(CPWindow)aWindow
{
    return [[self _textViews] containsObjectIdenticalTo:[aWindow firstResponder]];
}


// MARK: -
// MARK: Characters and glyphs

/*!
    Returns the number of glyphs. Each character has one glyph.
*/
- (int)numberOfGlyphs
{
    return [_textStorage length];
}

- (int)numberOfCharacters
{
    return [_textStorage length];
}

- (CPRange)characterRangeForGlyphRange:(CPRange)aRange actualGlyphRange:(CPRangePointer)actualRange
{
    var start = [self characterIndexForGlyphAtIndex:aRange.location];

    return CPMakeRange(start, [self characterIndexForGlyphAtIndex:CPMaxRange(aRange)] - start);
}

- (unsigned)characterIndexForGlyphAtIndex:(unsigned)index
{
    /* FIXME: stub */
    return index;
}

@end
