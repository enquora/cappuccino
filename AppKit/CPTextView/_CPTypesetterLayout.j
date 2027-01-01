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
    int                     _remainingNumberOfLines;        // below 0 without a limit
    BOOL                    _isFinished;

    _CPTypesetterParagraph  _paragraph                      @accessors(readonly, property=paragraph);
    CPParagraphStyle        _paragraphStyle                 @accessors(readonly, property=paragraphStyle);
}

/*
    Prepares a layout pass starting at the glyph aGlyphIndex and stopping
    after aMaximum lines; a negative maximum is unbounded.
*/
- (id)initWithLayoutManager:(CPLayoutManager)aLayoutManager
       startingAtGlyphIndex:(unsigned)aGlyphIndex
       maximumNumberOfLines:(int)aMaximum
{
    if (self = [super init])
    {
        _layoutManager = aLayoutManager;
        _textStorage = [aLayoutManager textStorage];
        _nextGlyphIndex = aGlyphIndex;
        _remainingNumberOfLines = aMaximum;
        _containerIndex = [self _indexOfTextContainerForNextLine];

        var textContainer = [self textContainer];

        _isFirstLineInContainer = !aGlyphIndex || [self _textContainerForGlyphAtIndex:aGlyphIndex - 1] !== textContainer;
        _top = _isFirstLineInContainer ? 0.0 : [self _bottomOfLineWithGlyphAtIndex:aGlyphIndex - 1];
        _numberOfLinesInContainer = [_layoutManager _numberOfLinesInTextContainer:textContainer];
        _isFinished = ![_textStorage length] || [self _isTextContainerFull];
    }

    return self;
}

// MARK: -
// MARK: Text containers

- (CPTextContainer)textContainer
{
    return [_layoutManager textContainers][_containerIndex];
}

/*
    Returns the index of the text container holding the next line prior to this
    layout pass; trailing text without a line falls back to the last container.
*/
- (unsigned)_indexOfTextContainerForNextLine
{
    if (!_nextGlyphIndex)
        return 0;

    var textContainers = [_layoutManager textContainers],
        textContainer = [self _textContainerForGlyphAtIndex:_nextGlyphIndex] || [textContainers lastObject];

    return MAX(0, [textContainers indexOfObject:textContainer]);
}

- (CPTextContainer)_textContainerForGlyphAtIndex:(unsigned)anIndex
{
    return [_layoutManager textContainerForGlyphAtIndex:anIndex effectiveRange:nil withoutAdditionalLayout:YES];
}

- (float)_bottomOfLineWithGlyphAtIndex:(unsigned)anIndex
{
    return CGRectGetMaxY([_layoutManager lineFragmentRectForGlyphAtIndex:anIndex effectiveRange:nil withoutAdditionalLayout:YES]);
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
    return !_isFinished && _remainingNumberOfLines !== 0 && _nextGlyphIndex < [_textStorage length];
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
- (void)addLine:(_CPTypesetterLine)aLine
{
    [aLine storeInLayoutManager:_layoutManager];

    var lastIndex = CPMaxRange([aLine range]) - 1,
        length = [_textStorage length],
        keepsLinesBelow = [_layoutManager _keepOldLineFragmentsBelowLastLine];

    _nextGlyphIndex = lastIndex + 1;
    _remainingNumberOfLines--;

    // Unterminated trailing text admits no following line.
    if (_nextGlyphIndex >= length && ![_paragraph endsLineAtIndex:lastIndex])
        return;

    if (keepsLinesBelow)
    {
        _nextGlyphIndex = length;
        _isFinished = YES;
        return;
    }

    _top = [self _bottomOfLineWithGlyphAtIndex:lastIndex];
    _isFirstLineInContainer = NO;
    _numberOfLinesInContainer++;

    var isFull = [self _isTextContainerFull],
        endsContainer = isFull ||
                        _top > [[self textContainer] _layoutSize].height ||
                        [_paragraph actionAtIndex:lastIndex] === CPControlCharacterActionContainerBreak;

    if (endsContainer && _containerIndex < [[_layoutManager textContainers] count] - 1)
        [self _useNextTextContainer];

    else if (isFull)
    {
        [_layoutManager setExtraLineFragmentRect:CGRectMakeZero() usedRect:CGRectMakeZero() textContainer:nil];
        _isFinished = YES;
    }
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
