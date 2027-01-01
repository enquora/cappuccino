/*
 *  _CPTypesetterLineBreaker.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-31.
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

@import <Foundation/CPObject.j>
@import <Foundation/CPRange.j>

@import "CPControl.j"
@import "_CPTypesetterLineMeasurement.j"
@import "_CPTypesetterParagraph.j"

@class CPTypesetter

/*
    Divides a paragraph into lines. Each line takes as much text as fits.
*/
@implementation _CPTypesetterLineBreaker : CPObject
{
    _CPTypesetterParagraph  _paragraph;
    CPTypesetter            _typesetter;
}

- (id)initWithParagraph:(_CPTypesetterParagraph)aParagraph typesetter:(CPTypesetter)aTypesetter
{
    if (self = [super init])
    {
        _paragraph = aParagraph;
        _typesetter = aTypesetter;
    }

    return self;
}

/*
    Returns the range of the line that begins at aLineStart. The line extends to
    the next line terminator, as determined by the typesetter's control character
    actions, or to the end of the paragraph. If the text reaches aTrailingMargin
    first, aLineBreakMode determines where the line ends:

    CPLineBreakByWordWrapping   before the first word that does not fit
    CPLineBreakByCharWrapping   before the first character that does not fit
    all other modes             past the margin, at the line terminator

    The Unicode line breaking rules determine where a word begins. Word wrapping
    divides a word only if it is longer than an entire line, or if the typesetter
    rejects every break opportunity in the line.
*/
- (CPRange)rangeOfLineStartingAtIndex:(unsigned)aLineStart
                        leadingIndent:(float)aLeadingIndent
                       trailingMargin:(float)aTrailingMargin
                        lineBreakMode:(CPLineBreakMode)aLineBreakMode
{
    var measurement = [[_CPTypesetterLineMeasurement alloc] initWithParagraph:_paragraph
                                                                    lineStart:aLineStart
                                                                leadingIndent:aLeadingIndent
                                                               trailingMargin:aTrailingMargin
                                                                   typesetter:_typesetter],
        breaksAtWords = aLineBreakMode === CPLineBreakByWordWrapping,
        wraps = breaksAtWords || aLineBreakMode === CPLineBreakByCharWrapping,
        maximumPosition = wraps ? aTrailingMargin : Infinity,
        end = aLineStart,
        opportunities = [];

    do
    {
        [measurement addCharacter];

        // White space at the end of a line can extend past the margin.
        var position = breaksAtWords ? [measurement visibleEndPosition] : [measurement endPosition];

        // Every line contains at least one character.
        if (end === aLineStart)
            maximumPosition = MAX(maximumPosition, position);

        if (position > maximumPosition + _CPTypesetterRoundingTolerance)
        {
            while (opportunities.length && ![_typesetter shouldBreakLineByWordBeforeCharacterAtIndex:opportunities[opportunities.length - 1]])
                opportunities.pop();

            if (opportunities.length)
                end = opportunities.pop();

            break;
        }

        end = CPMaxRange([measurement range]);

        if (breaksAtWords && [_paragraph isBreakOpportunityAtIndex:end])
            opportunities.push(end);
    }
    while (end < CPMaxRange([_paragraph range]) && ![_paragraph endsLineAtIndex:end - 1]);

    return CPMakeRange(aLineStart, end - aLineStart);
}

@end
