/*
 *  _CPTypesetterLine.j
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

@import <Foundation/CPObject.j>
@import <Foundation/CPRange.j>

/* @ignore
    The line that the typesetter is making. It grows glyph by glyph.

    If a character does not fit, the line goes back to the last place where it can break, or to the beginning of
    that character. It then has the size that it had there. Larger text that moves to the next line does not make
    this one higher.
*/
@implementation _CPTypesetterLine : CPObject
{
    CPRange     _range              @accessors(readonly, property=range);
    float       _width              @accessors(readonly, property=width);
    float       _baseline           @accessors(readonly, property=baseline);        // from the upper edge
    float       _depth;             // from the baseline to the lower edge
    CPArray     _advancements       @accessors(readonly, property=advancements);    // one for each glyph
    BOOL        _isTooLong          @accessors(getter=isTooLong, setter=setTooLong:);           // if a line that does not wrap reaches past the margin
    BOOL        _isWordWrapped      @accessors(getter=isWordWrapped, setter=setWordWrapped:);   // if the paragraph goes on in the next line

    unsigned    _characterStart;
    unsigned    _characterEnd       @accessors(readonly, property=characterEnd);

    // The line as it was at an earlier glyph, see -_state.
    JSObject    _stateBeforeCharacter;
    JSObject    _stateAtLastBreak;  // nil if the line cannot break
}

- (id)initWithGlyphIndex:(unsigned)anIndex
{
    if (self = [super init])
    {
        _range = CPMakeRange(anIndex, 0);
        _width = 0.0;
        _baseline = 0.0;
        _depth = 0.0;
        _advancements = [];
        _isTooLong = NO;
        _isWordWrapped = NO;

        _characterStart = anIndex;
        _characterEnd = anIndex;
        _stateBeforeCharacter = [self _state];
        _stateAtLastBreak = nil;
    }

    return self;
}

// MARK: -
// MARK: Adding glyphs

/* @ignore
    Begins a character with the next glyph. Most emoji, and a letter with a separate accent, take up several
    glyphs.
    @param anIndex the index after the last glyph of the character
*/
- (void)beginCharacterEndingAtIndex:(unsigned)anIndex
{
    _characterStart = CPMaxRange(_range);
    _characterEnd = anIndex;
    _stateBeforeCharacter = [self _state];
}

/* @ignore
    Makes the line high enough for glyphs that need this much room above and below its baseline.

    2026-12-28: Problem: the text of a line with several fonts, or with raised or lowered text, could reach into the
    next line. Cause: the line was only as high as the highest of its fonts. The glyph that needs the most room above
    the baseline and the glyph that needs the most room below it can have different fonts.
    @param aHeight the room above the baseline
    @param aDepth the room below the baseline
*/
- (void)makeRoomAboveBaseline:(float)aHeight belowBaseline:(float)aDepth
{
    if (aHeight > _baseline)
        _baseline = aHeight;

    if (aDepth > _depth)
        _depth = aDepth;
}

/* @ignore
    Returns the height that the glyphs need. The paragraph style can give the line another height, see
    -[CPSimpleTypesetter _lineHeight].
*/
- (float)height
{
    return _baseline + _depth;
}

/* @ignore
    Adds the next glyph.

    2026-12-25: Problem: a press on an emoji could put the insertion point inside it. Cause: each index had the
    width that the text gained when the browser measured it with this index. Now the first index of a character has
    its whole width, and the others have none, like the null glyphs of AppKit.
    @param aWidth the width of the line with this glyph
*/
- (void)addGlyphUpToWidth:(float)aWidth ascent:(float)anAscent descent:(float)aDescent
{
    _advancements.push({width: 0.0, height: anAscent, descent: aDescent});
    _advancements[_characterStart - _range.location].width += aWidth - _width;

    _range.length++;
    _width = aWidth;
}

// MARK: -
// MARK: Breaking the line

/* @ignore
    Notes that the line can break after its last glyph.
*/
- (void)rememberBreak
{
    _stateAtLastBreak = [self _state];
}

- (void)forgetBreak
{
    _stateAtLastBreak = nil;
}

- (BOOL)canBreak
{
    return !!_stateAtLastBreak;
}

- (void)returnToLastBreak
{
    [self _returnToState:_stateAtLastBreak];
}

/* @ignore
    Removes the current character. The first character of a line stays there, so that each line takes at least one.
*/
- (void)returnToBeginningOfCharacter
{
    if (_characterStart > _range.location)
        [self _returnToState:_stateBeforeCharacter];
}

- (JSObject)_state
{
    return {length: _range.length, width: _width, baseline: _baseline, depth: _depth};
}

/* @ignore
    2026-12-24: Problem: the range of the characters in a rectangle could go on into the next line, and the
    rectangle around characters on two lines could be too wide. Cause: the characters that move to the next line
    had been measured, and their widths stayed with this line.
*/
- (void)_returnToState:(JSObject)aState
{
    _range.length = aState.length;
    _width = aState.width;
    _baseline = aState.baseline;
    _depth = aState.depth;
    _advancements.length = aState.length;
}

@end
