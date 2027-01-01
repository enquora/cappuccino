/*
 *  CPLayoutManager+Points.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-26.
 *  Copyright David Richardson 2026.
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

@import "CPLayoutManagerCore.j"

@class CPTextContainer

/*
    From a point to a character, for example when the pointer is pressed in a text. The layout manager finds the
    nearest line, and the line its nearest glyph.
*/
@implementation CPLayoutManager (Points)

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

    var fragments = [self _lineFragmentsInTextContainer:aTextContainer],
        firstFragment = fragments[0],
        lastFragment = [fragments lastObject];

    if (!firstFragment)
        return {index: [self firstUnlaidCharacterIndex], fraction: 0.0};

    if (aPoint.y < CGRectGetMinY([firstFragment fragmentRect]))
        return {index: [firstFragment range].location, fraction: 0.0};

    if (aPoint.y >= CGRectGetMaxY([lastFragment fragmentRect]))
        return {index: [self _startOfCharacterAtIndex:CPMaxRange([lastFragment range]) - 1 inLineFragment:lastFragment], fraction: 1.0};

    var fragment = [self _lineFragmentNearestToY:aPoint.y inLineFragments:fragments],
        index = [fragment indexOfGlyphNearestToX:aPoint.x],
        fraction = [fragment fractionOfGlyphAtIndex:index beforeX:aPoint.x],
        lineEndRange = [_textStorage _rangeOfLineEndAtIndex:index];

    // Stops at the line terminator; the index after it belongs to the next line.
    if (lineEndRange)
        return {index: lineEndRange.location, fraction: 0.0};

    // Behind an emoji, the nearest glyph is the last of its places in the text.
    if (fraction === 1.0)
        index = [self _startOfCharacterAtIndex:index inLineFragment:fragment];

    return {index: index, fraction: fraction};
}

/* @ignore
    Returns the line that is nearest to a vertical position. The border between two lines belongs to the lower one, and
    so does the middle of the space between them.
    @param y the position, in the coordinate system of the text container
    @param someLineFragments the lines of the text container. There has to be at least one.
*/
- (_CPLineFragment)_lineFragmentNearestToY:(float)y inLineFragments:(CPArray)someLineFragments
{
    var nearestFragment = nil,
        nearestDistance = Infinity;

    for (var i = 0; i < someLineFragments.length; i++)
    {
        var rect = [someLineFragments[i] fragmentRect],
            distance = MAX(CGRectGetMinY(rect) - y, y - CGRectGetMaxY(rect), 0.0);

        if (distance <= nearestDistance)
        {
            nearestDistance = distance;
            nearestFragment = someLineFragments[i];
        }
    }

    return nearestFragment;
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

@end
