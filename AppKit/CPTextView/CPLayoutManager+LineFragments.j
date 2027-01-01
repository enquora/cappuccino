/*
 *  CPLayoutManager+LineFragments.j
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

@import <Foundation/CPException.j>

@import "CPLayoutManagerCore.j"

@class CPTextContainer

/*
    The lines that the text is laid out in. The typesetter stores them, with their rectangles and the places of their
    glyphs, and everything that needs to know where the text stands asks for them.
*/
@implementation CPLayoutManager (LineFragments)

// MARK: -
// MARK: Storing lines

/*!
    Replaces the trailing lines starting at glyphRange with a new line for that range. The typesetter sends this message
    first for each line, since the other methods that store properties of a line require the line to exist.

    Raises an exception if glyphRange is empty (which would cause an infinite loop in the typesetter) or does not begin
    at the end of the preceding line, leaving a gap in coverage.
    @param aTextContainer the text container of the line
    @param glyphRange the range of the line
*/
- (void)setTextContainer:(CPTextContainer)aTextContainer forGlyphRange:(CPRange)glyphRange
{
    [self _takeOutLineFragmentsFromGlyphAtIndex:glyphRange.location];

    var end = _lineFragments.length ? CPMaxRange([[_lineFragments lastObject] range]) : 0;

    if (!glyphRange.length || glyphRange.location !== end)
        [CPException raise:CPInternalInconsistencyException
                    reason:@"The line " + CPStringFromRange(glyphRange) + @" is empty or does not start at the end of the preceding line, " + end + @"."];

    _lineFragments.push([[_lineFragmentFactory alloc] initWithRange:glyphRange textContainer:aTextContainer textStorage:_textStorage]);
}

- (void)setLineFragmentRect:(CGRect)fragmentRect forGlyphRange:(CPRange)glyphRange usedRect:(CGRect)usedRect
{
    [[_lineFragments _objectWithGlyphAtIndex:glyphRange.location] setFragmentRect:fragmentRect usedRect:usedRect];
}

- (void)_setAdvancements:(CPArray)someWidths forGlyphRange:(CPRange)glyphRange
{
    [[_lineFragments _objectWithGlyphAtIndex:glyphRange.location] setAdvancements:someWidths];
}

- (void)setLocation:(CGPoint)aPoint forStartOfGlyphRange:(CPRange)glyphRange
{
    [[_lineFragments _objectWithGlyphAtIndex:glyphRange.location] setLocation:aPoint];
}

- (void)_hideGlyphsInRange:(CPRange)glyphRange
{
    [[_lineFragments _objectWithGlyphAtIndex:glyphRange.location] hideGlyphsInRange:glyphRange];
}

/*!
    Fits the view of the attachment at the beginning of glyphRange to the room that its line reserves for it. Has no
    effect if there is no such view, or if the line with the attachment is not stored yet.
*/
- (void)setAttachmentSize:(CGSize)attachmentSize forGlyphRange:(CPRange)glyphRange
{
    [[[_lineFragments _objectWithGlyphAtIndex:glyphRange.location] attachmentViewAtIndex:glyphRange.location] setFrameSize:attachmentSize];
}

- (void)setExtraLineFragmentRect:(CGRect)rect usedRect:(CGRect)usedRect textContainer:(CPTextContainer)textContainer
{
    _extraLineFragment = textContainer ? {fragmentRect: CGRectMakeCopy(rect), usedRect: CGRectMakeCopy(usedRect), textContainer: textContainer} : nil;
}

/*
    Stores the properties that other lines derive from their characters, since the
    extra line fragment has none: the attributes it was laid out with, for
    detecting a change of style, and the distance from the top of its used
    rectangle down to the top of typed text, for placing the insertion point.
*/
- (void)_setExtraLineFragmentAttributes:(CPDictionary)someAttributes characterOffset:(double)anOffset
{
    _extraLineFragment.attributes = someAttributes;
    _extraLineFragment.characterOffset = anOffset;
}

// MARK: -
// MARK: Finding lines

/* @ignore
    Returns the line fragment of the line with the character at aLocation. After the last character that is laid
    out, it is that of the last line. Returns \c nil if there is no line.
*/
- (_CPLineFragment)_lineFragmentForLocation:(unsigned)aLocation
{
    return [_lineFragments _objectWithGlyphAtIndex:aLocation] || [_lineFragments lastObject];
}

/* @ignore
    Returns the line fragment with a glyph, or \c nil if the glyph is not laid out.
    @param effectiveGlyphRange returns the range of the line fragment. It is not changed if there is none. May be
    \c nil.
    @param flag if \c YES, the text is not laid out. If its layout is invalid, the line fragment is that of the last
    layout.
*/
- (_CPLineFragment)_lineFragmentWithGlyphAtIndex:(unsigned)glyphIndex effectiveRange:(CPRangePointer)effectiveGlyphRange withoutAdditionalLayout:(BOOL)flag
{
    if (!flag)
        [self _ensureLayout];

    var lineFragment = [_lineFragments _objectWithGlyphAtIndex:glyphIndex];

    if (lineFragment)
        _CPReturnRangeByReference([lineFragment range], effectiveGlyphRange);

    return lineFragment;
}

/* @ignore
    Returns the lines in a text container, and does not lay the text out.
*/
- (CPArray)_lineFragmentsInTextContainer:(CPTextContainer)aTextContainer
{
    return _lineFragments.filter(function(aFragment) { return [aFragment textContainer] === aTextContainer; });
}

- (unsigned)_numberOfLinesInTextContainer:(CPTextContainer)aTextContainer beforeGlyphAtIndex:(unsigned)anIndex
{
    return [self _lineFragmentsInTextContainer:aTextContainer].filter(function(aLine) { return CPMaxRange([aLine range]) <= anIndex; }).length;
}

// MARK: -
// MARK: The rectangles of lines

- (CGRect)lineFragmentRectForGlyphAtIndex:(unsigned)glyphIndex effectiveRange:(CPRangePointer)effectiveGlyphRange
{
    return [self lineFragmentRectForGlyphAtIndex:glyphIndex effectiveRange:effectiveGlyphRange withoutAdditionalLayout:NO];
}

/*!
    Returns the rectangle of the line fragment with a glyph. It is as wide as the text container, and includes
    the line fragment padding, the indents and the space beside aligned text. The space before a paragraph is a
    part of its first line, and the space after it is a part of its last line.
    @param glyphIndex the index of the glyph
    @param effectiveGlyphRange returns the range of the line fragment. May be \c nil.
    @param flag if \c YES, the text is not laid out. If its layout is invalid, the rectangle and the range are
    those of the last layout.
*/
- (CGRect)lineFragmentRectForGlyphAtIndex:(unsigned)glyphIndex effectiveRange:(CPRangePointer)effectiveGlyphRange withoutAdditionalLayout:(BOOL)flag
{
    var lineFragment = [self _lineFragmentWithGlyphAtIndex:glyphIndex effectiveRange:effectiveGlyphRange withoutAdditionalLayout:flag];

    return lineFragment ? CGRectMakeCopy([lineFragment fragmentRect]) : CGRectMakeZero();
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
    var lineFragment = [self _lineFragmentWithGlyphAtIndex:glyphIndex effectiveRange:effectiveGlyphRange withoutAdditionalLayout:flag];

    return lineFragment ? CGRectMakeCopy([lineFragment usedRect]) : CGRectMakeZero();
}

/*!
    Returns the rectangle of the empty line in an empty document or after a trailing line terminator. This method does
    not lay the text out, nor do \c -extraLineFragmentUsedRect and \c -extraLineFragmentTextContainer.
*/
- (CGRect)extraLineFragmentRect
{
    return _extraLineFragment ? CGRectMakeCopy(_extraLineFragment.fragmentRect) : CGRectMakeZero();
}

- (CGRect)extraLineFragmentUsedRect
{
    return _extraLineFragment ? CGRectMakeCopy(_extraLineFragment.usedRect) : CGRectMakeZero();
}

- (CPTextContainer)extraLineFragmentTextContainer
{
    return _extraLineFragment ? _extraLineFragment.textContainer : nil;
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
        end = [self _endOfValidLineFragments];

    for (var i = 0; i < _lineFragments.length && CPMaxRange([_lineFragments[i] range]) <= end; i++)
    {
        var usedRect = [_lineFragments[i] usedRect];

        if ([_lineFragments[i] textContainer] === textContainer)
            rect = rect ? CGRectUnion(rect, usedRect) : CGRectMakeCopy(usedRect);
    }

    return rect || CGRectMakeZero();
}

// MARK: -
// MARK: The place of a glyph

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

/*
    Returns the distance from the top of a line's used rectangle down to the top
    of the character at aLocation, or of text typed on the extra line fragment if
    aLocation is the end of the text.
*/
- (double)_characterOffsetAtLocation:(unsigned)aLocation
{
    if (_extraLineFragment && aLocation >= [self numberOfCharacters])
        return _extraLineFragment.characterOffset || 0.0;

    return [[_lineFragments _objectWithGlyphAtIndex:aLocation] offsetOfGlyphAtIndex:aLocation] || 0.0;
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
    var textContainer = [[self _lineFragmentWithGlyphAtIndex:index effectiveRange:nil withoutAdditionalLayout:flag] textContainer];

    if (textContainer && effectiveGlyphRange)
        _CPReturnRangeByReference([self _rangeOfLinesInTextContainer:textContainer], effectiveGlyphRange);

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

// MARK: -
// MARK: The glyphs in an area

- (CPRange)glyphRangeForTextContainer:(CPTextContainer)aTextContainer
{
    [self _ensureLayout];

    return [self _rangeOfLinesInTextContainer:aTextContainer];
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
    Returns the range of the lines in a text container, and does not lay the text out. If there are none, the
    location of the range is \c CPNotFound and its length is 0.
*/
- (CPRange)_rangeOfLinesInTextContainer:(CPTextContainer)aTextContainer
{
    return [self _rangeOfLineFragments:[self _lineFragmentsInTextContainer:aTextContainer]] || CPMakeRange(CPNotFound, 0);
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
    Returns the range from the start of the first to the end of the last of some lines, or \c nil if there are none.
*/
- (CPRange)_rangeOfLineFragments:(CPArray)someLineFragments
{
    if (!someLineFragments.length)
        return nil;

    return CPUnionRange([someLineFragments[0] range], [[someLineFragments lastObject] range]);
}

// MARK: -
// MARK: The rectangles around glyphs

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

    var rect = nil;

    [_lineFragments _objectsAroundGlyphRange:aRange].forEach(function(aFragment)
    {
        var lineRect = [aFragment textContainer] === container ? [aFragment rectOfGlyphsInRange:aRange] : nil;

        if (lineRect)
            rect = rect ? CGRectUnion(rect, lineRect) : lineRect;
    });

    return rect || CGRectMakeZero();
}

/*!
    Returns the rectangles that hold characters, to draw their background or their highlight. Each line has a
    rectangle of its own, which is as high as its line fragment rectangle. So the rectangles of two paragraphs
    also cover the space between them. All rectangles are in the coordinate system of the text container.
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

        rect.origin.y = CGRectGetMinY([aFragment fragmentRect]);
        rect.size.height = CGRectGetHeight([aFragment fragmentRect]);

        if (endOfSelection > CPMaxRange([aFragment range]))
            rect.size.width = containerWidth - rect.origin.x;

        rectArray.push(rect);
    });

    return rectArray;
}

@end
