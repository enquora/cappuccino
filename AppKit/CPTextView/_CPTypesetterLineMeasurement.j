/*
 *  _CPTypesetterLineMeasurement.j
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
@import "CPParagraphStyle.j"
@import "CPText.j"
@import "_CPControlCharacters.j"
@import "_CPTypesetterParagraph.j"

@class CPTypesetter

// In points; keeps text that fits exactly on one line despite rounding errors in its width.
_CPTypesetterRoundingTolerance = 0.001;

/*
    Accumulates the widths of the characters in a line. -addCharacter adds the
    next character of the paragraph, and updates the position at which the text
    ends. All positions are distances from the leading margin: the left margin in
    left-to-right text, and the right margin in right-to-left text.

    A tab and the text up to the next tab form a column. The tab stop aligns the
    beginning, the middle, or the end of this text, or its decimal separator. Each
    added character can therefore change the width of the tab before it. With
    letters of 10 points and a right tab stop at 100 points, the tab in "\tab" is
    80 points wide, and the tab in "\tabc" is 70 points wide.
*/
@implementation _CPTypesetterLineMeasurement : CPObject
{
    _CPTypesetterParagraph  _paragraph;
    CPTypesetter            _typesetter;
    float                   _trailingMargin;

    CPRange                 _range;
    CPArray                 _advancements;                      // for each code unit of the range
    JSObject                _glyphBounds;                       // rectangles that the typesetter returned, by index
    float                   _endPosition                        @accessors(readonly, property=endPosition);

    // The last column, which has no tab if the line contains none
    CPTextTab               _tabStop;                           // nil without a tab, or past the last tab stop
    CPString                _terminator;                        // character that a decimal tab stop aligns
    unsigned                _tabIndex;                          // index of the tab in _advancements
    float                   _columnPosition;
    float                   _textWidth;
    float                   _widthBeforeTerminator;
    BOOL                    _isTerminated;
    float                   _visibleTextWidth;
    BOOL                    _hasVisibleText;
    float                   _visibleEndPositionBeforeColumn;
}

- (id)initWithParagraph:(_CPTypesetterParagraph)aParagraph
              lineStart:(unsigned)aLineStart
          leadingIndent:(float)aLeadingIndent
         trailingMargin:(float)aTrailingMargin
             typesetter:(CPTypesetter)aTypesetter
{
    if (self = [super init])
    {
        _paragraph = aParagraph;
        _typesetter = aTypesetter;
        _trailingMargin = aTrailingMargin;

        _range = CPMakeRange(aLineStart, 0);
        _advancements = [];
        _glyphBounds = {};
        _endPosition = aLeadingIndent;
        _visibleEndPositionBeforeColumn = aLeadingIndent;

        _tabStop = nil;
        _terminator = nil;
        _tabIndex = CPNotFound;

        [self _beginText];
    }

    return self;
}

// MARK: -
// MARK: Results

- (CPRange)range
{
    return CPMakeRangeCopy(_range);
}

/*
    Returns the position at which the last visible character ends. White space and
    line terminators are invisible.
*/
- (float)visibleEndPosition
{
    return _hasVisibleText ? _endPosition - (_textWidth - _visibleTextWidth) : _visibleEndPositionBeforeColumn;
}

/*
    Returns a width for each UTF-16 code unit, a 16-bit value of a JavaScript
    string. The first code unit of a character has the width of the character, and
    its other code units have the width 0.
*/
- (CPArray)advancements
{
    return _advancements.slice();
}

/*
    Returns the rectangle the typesetter supplied for an attachment, or for a
    control character with the action CPControlCharacterActionWhitespace; any
    other character yields nil.
*/
- (CGRect)boundsForGlyphAtIndex:(unsigned)anIndex
{
    return _glyphBounds[anIndex] || nil;
}

// MARK: -
// MARK: Adding characters

/*
    Adds the next character of the paragraph to the line.
*/
- (void)addCharacter
{
    var index = CPMaxRange(_range),
        length = [_paragraph rangeOfCharacterAtIndex:index].length;

    if ([_paragraph actionAtIndex:index] === CPControlCharacterActionHorizontalTab)
        [self _beginColumnWithTab];
    else
        [self _addTextAtIndex:index];

    for (var i = 1; i < length; i++)
        _advancements.push(0.0);

    _range.length += length;
}

- (void)_beginColumnWithTab
{
    _visibleEndPositionBeforeColumn = [self visibleEndPosition];
    _tabStop = [_typesetter textTabForGlyphLocation:_endPosition writingDirection:[_paragraph writingDirection] maxLocation:_trailingMargin];
    _terminator = [_tabStop _columnTerminator];
    _tabIndex = _advancements.length;

    [self _beginText];
    [self _alignText];
}

- (void)_beginText
{
    _columnPosition = _endPosition;
    _textWidth = 0.0;
    _widthBeforeTerminator = 0.0;
    _isTerminated = NO;
    _visibleTextWidth = 0.0;
    _hasVisibleText = NO;
}

- (void)_addTextAtIndex:(unsigned)anIndex
{
    var advancement = [self _advancementAtIndex:anIndex];

    _advancements.push(advancement);
    _textWidth += advancement;

    if (_terminator && [_paragraph stringForCharacterAtIndex:anIndex] === _terminator)
        _isTerminated = YES;

    if (!_isTerminated)
        _widthBeforeTerminator += advancement;

    if (![_paragraph isWhiteSpaceAtIndex:anIndex] && ![_paragraph endsLineAtIndex:anIndex])
    {
        _visibleTextWidth = _textWidth;
        _hasVisibleText = YES;
    }

    if (_tabIndex === CPNotFound)
        _endPosition = _columnPosition + _textWidth;
    else
        [self _alignText];
}

/*
    Sets the width of the tab so that its tab stop aligns the text after it. Past
    the last tab stop, the tab extends to the trailing margin.
*/
- (void)_alignText
{
    var tabStopPosition = _tabStop ? [_tabStop location] : _trailingMargin,
        widthBeforeTabStop = 0.0;

    if (_terminator)
        widthBeforeTabStop = _widthBeforeTerminator;

    else if ([_tabStop alignment] === CPRightTextAlignment)
        widthBeforeTabStop = _textWidth;

    else if ([_tabStop alignment] === CPCenterTextAlignment)
        widthBeforeTabStop = _textWidth / 2.0;

    var tabWidth = MAX(0.0, tabStopPosition - widthBeforeTabStop - _columnPosition);

    _advancements[_tabIndex] = tabWidth;

    // Start at the tab stop to avoid a rounding error: text at a right tab stop ends exactly there.
    if (tabWidth > 0.0)
        _endPosition = tabStopPosition + (_textWidth - widthBeforeTabStop);
    else
        _endPosition = _columnPosition + _textWidth;
}

- (float)_advancementAtIndex:(unsigned)anIndex
{
    if ([_paragraph isAttachmentAtIndex:anIndex] || [_paragraph actionAtIndex:anIndex] === CPControlCharacterActionWhitespace)
    {
        _glyphBounds[anIndex] = [_typesetter _boundsForGlyphAtIndex:anIndex atPosition:_endPosition];

        return CGRectGetWidth(_glyphBounds[anIndex]);
    }

    return [_paragraph advancementAtIndex:anIndex inLineStartingAtIndex:_range.location];
}

@end
