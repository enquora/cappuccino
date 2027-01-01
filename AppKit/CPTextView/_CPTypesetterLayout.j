/*
 *  _CPTypesetterLayout.j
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

@import "CGGeometry.j"
@import "CPControl.j"
@import "CPParagraphStyle.j"
@import "CPTextStorage.j"
@import "_CPControlCharacters.j"
@import "_CPTypesetterParagraph.j"

@class CPLayoutManager
@class CPTextContainer
@class CPTypesetter
@class _CPTypesetterLine

/*
    Holds a typesetter's per-pass state (the next line, text container, and
    paragraph), so a nested layout pass cannot clobber an in-flight one.
*/
@implementation _CPTypesetterLayout : CPObject
{
    CPLayoutManager         _layoutManager                  @accessors(readonly, property=layoutManager);
    CPTextStorage           _textStorage                    @accessors(readonly, property=textStorage);

    unsigned                _containerIndex;
    unsigned                _numberOfLinesInContainer;
    BOOL                    _isFirstLineInContainer         @accessors(readonly, property=isFirstLineInContainer);

    unsigned                _nextGlyphIndex                 @accessors(readonly, property=nextGlyphIndex);
    float                   _top                            @accessors(property=top);   // of the next line
    unsigned                _numberOfLines                  @accessors(readonly, property=numberOfLines);
    int                     _maximumNumberOfLines;          // negative if unbounded
    BOOL                    _isFinished;

    _CPTypesetterParagraph  _paragraph                      @accessors(readonly, property=paragraph);
    CPParagraphStyle        _paragraphStyle                 @accessors(readonly, property=paragraphStyle);
}

- (id)initWithLayoutManager:(CPLayoutManager)aLayoutManager
{
    if (self = [super init])
    {
        _layoutManager = aLayoutManager;
        _textStorage = [aLayoutManager textStorage];
        _containerIndex = 0;
        _numberOfLinesInContainer = 0;
        _isFirstLineInContainer = YES;
        _nextGlyphIndex = 0;
        _top = 0.0;
        _numberOfLines = 0;
        _maximumNumberOfLines = -1;
        _isFinished = ![[aLayoutManager textContainers] count];
    }

    return self;
}

/*
    Starts the pass at the glyph aGlyphIndex, below the line ending before it,
    and stops it after aMaximum lines; a negative maximum is unbounded.
*/
- (void)startAtGlyphIndex:(unsigned)aGlyphIndex maximumNumberOfLines:(int)aMaximum typesetter:(CPTypesetter)aTypesetter
{
    _maximumNumberOfLines = aMaximum;

    if (!aGlyphIndex)
        return;

    var lastIndex = aGlyphIndex - 1,
        textContainer = [_layoutManager textContainerForGlyphAtIndex:lastIndex effectiveRange:nil withoutAdditionalLayout:YES],
        isControlCharacter = _CPIsControlCharacter([_textStorage string].charCodeAt(lastIndex));

    _nextGlyphIndex = aGlyphIndex;
    _containerIndex = MAX(0, [[_layoutManager textContainers] indexOfObjectIdenticalTo:textContainer]);
    _numberOfLinesInContainer = [_layoutManager _numberOfLinesInTextContainer:textContainer beforeGlyphAtIndex:aGlyphIndex];

    [self _moveBelowLineEndingWithAction:isControlCharacter ? [aTypesetter actionForControlCharacterAtIndex:lastIndex] : 0];
}

// MARK: -
// MARK: Text containers

- (CPTextContainer)textContainer
{
    return [_layoutManager textContainers][_containerIndex];
}

/*
    Selects the next line's text container and top edge (or terminates layout)
    from the action of the preceding line's final character.
*/
- (void)_moveBelowLineEndingWithAction:(CPControlCharacterAction)anAction
{
    // Unterminated trailing text admits no following line.
    if (_nextGlyphIndex >= [_textStorage length] && !_CPIsLineEndAction(anAction))
    {
        _isFinished = YES;
        return;
    }

    _top = CGRectGetMaxY([_layoutManager lineFragmentRectForGlyphAtIndex:_nextGlyphIndex - 1 effectiveRange:nil withoutAdditionalLayout:YES]);
    _isFirstLineInContainer = NO;

    var isFull = [self _isTextContainerFull],
        endsContainer = isFull ||
                        _top > [[self textContainer] _layoutSize].height ||
                        anAction === CPControlCharacterActionContainerBreak;

    if (endsContainer && _containerIndex < [[_layoutManager textContainers] count] - 1)
        [self _useNextTextContainer];
    else
        // The last text container retains overflowing lines, up to its maximum number of lines.
        _isFinished = isFull;
}

- (BOOL)_isTextContainerFull
{
    var maximumNumberOfLines = [[self textContainer] maximumNumberOfLines];

    return !!maximumNumberOfLines && _numberOfLinesInContainer >= maximumNumberOfLines;
}

- (void)_useNextTextContainer
{
    _containerIndex++;
    _numberOfLinesInContainer = 0;
    _isFirstLineInContainer = YES;
    _top = 0.0;
}

// MARK: -
// MARK: Progress

- (BOOL)hasNextLine
{
    return !_isFinished && _numberOfLines !== _maximumNumberOfLines && _nextGlyphIndex < [_textStorage length];
}

/*
    Reports whether layout has reached the end of the text with room left in
    the current text container for a trailing empty line.
*/
- (BOOL)hasExtraLineFragment
{
    return !_isFinished && _nextGlyphIndex >= [_textStorage length];
}

/*
    Commits aLine to the layout manager and advances to where the next line begins.
*/
- (void)addLine:(_CPTypesetterLine)aLine typesetter:(CPTypesetter)aTypesetter
{
    [aLine storeWithTypesetter:aTypesetter];

    var lastIndex = CPMaxRange([aLine range]) - 1;

    _nextGlyphIndex = lastIndex + 1;
    _numberOfLines++;
    _numberOfLinesInContainer++;
    [self _moveBelowLineEndingWithAction:[_paragraph actionAtIndex:lastIndex]];
}

// MARK: -
// MARK: Paragraph and room of the next line

/*
    Analyzes the paragraph of the next line, assuming uniform paragraph style
    across its range; see -[CPTextStorage fixParagraphStyleAttributeInRange:].
*/
- (void)beginParagraphWithTypesetter:(CPTypesetter)aTypesetter
{
    var start = [_CPTypesetterParagraph startOfParagraphAtIndex:_nextGlyphIndex inTextStorage:_textStorage typesetter:aTypesetter];

    /*
        No character or separator exists at the end of the text, so fall back to
        the paragraph style for text typed there, or else the default style.
    */
    if (start >= [_textStorage length])
    {
        _paragraphStyle = [[aTypesetter attributesForExtraLineFragment] objectForKey:CPParagraphStyleAttributeName] || [CPParagraphStyle defaultParagraphStyle];
        _paragraph = [[_CPTypesetterParagraph alloc] initEmptyParagraphAtLocation:start style:_paragraphStyle];
        return;
    }

    _paragraph = [[_CPTypesetterParagraph alloc] initWithTextStorage:_textStorage location:start typesetter:aTypesetter];
    _paragraphStyle = [_textStorage attribute:CPParagraphStyleAttributeName atIndex:start effectiveRange:nil] || [CPParagraphStyle defaultParagraphStyle];
}

- (BOOL)isFirstLineOfParagraph
{
    return _nextGlyphIndex === [_paragraph range].location;
}

/*
    Returns the next line's indent from the leading margin.
*/
- (float)leadingIndent
{
    return [self isFirstLineOfParagraph] ? [_paragraphStyle firstLineHeadIndent] : [_paragraphStyle headIndent];
}

/*
    Returns the distance from the leading margin to the end of the available
    line span. A positive tail indent measures from the leading margin; a zero
    or negative tail indent measures inward from the line fragment padding at
    the trailing edge of the text container.
*/
- (float)trailingMargin
{
    var tailIndent = [_paragraphStyle tailIndent],
        textContainer = [self textContainer];

    if (tailIndent > 0.0)
        return tailIndent;

    return [textContainer _layoutSize].width - 2.0 * [textContainer lineFragmentPadding] + tailIndent;
}

/*
    Returns the text container's line break mode for its final permitted line,
    unless that mode is the default CPLineBreakByWordWrapping, and the
    paragraph's line break mode in all other cases.
*/
- (CPLineBreakMode)lineBreakMode
{
    var textContainer = [self textContainer],
        maximumNumberOfLines = [textContainer maximumNumberOfLines],
        isLastLine = maximumNumberOfLines && _numberOfLinesInContainer === maximumNumberOfLines - 1;

    if (isLastLine && [textContainer lineBreakMode] !== CPLineBreakByWordWrapping)
        return [textContainer lineBreakMode];

    return [_paragraphStyle lineBreakMode];
}

@end
