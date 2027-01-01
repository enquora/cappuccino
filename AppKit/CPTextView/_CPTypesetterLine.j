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

@import "CGGeometry.j"
@import "CPControl.j"
@import "CPFont.j"
@import "CPParagraphStyle.j"
@import "CPPlatformString.j"
@import "CPText.j"
@import "CPTextStorage.j"
@import "_CPControlCharacters.j"
@import "_CPTextRun.j"
@import "_CPTypesetterLayout.j"
@import "_CPTypesetterLineMeasurement.j"
@import "_CPTypesetterParagraph.j"

@class CPTextContainer
@class CPTypesetter
@class _CPLineFragment

var Ellipsis = @"\u2026";

/*
    Places a given character range as one immutable line. Alignment,
    justification, and truncation apply to its visible text; trailing white
    space and the line terminator may hang past the trailing margin. An empty
    range at the end of the text makes it the extra line fragment.
*/
@implementation _CPTypesetterLine : CPObject
{
    CPRange                 _range              @accessors(readonly, property=range);
    CPTextContainer         _textContainer;
    CPTextStorage           _textStorage;
    _CPTypesetterParagraph  _paragraph;
    CPParagraphStyle        _paragraphStyle;
    CPLineBreakMode         _lineBreakMode;
    BOOL                    _usesFontLeading;

    // Horizontal extent, in points
    float                   _leadingIndent;
    float                   _room;              // from the leading indent to the trailing margin
    float                   _textWidth;
    float                   _visibleTextWidth;
    CPRange                 _visibleRange;
    BOOL                    _isClipped;

    // Vertical extent, in points above and below the baseline
    float                   _ascent;
    float                   _depth;

    CPArray                 _advancements;      // objects with the width, height, and descent of each glyph
    CPArray                 _attachments;       // objects with the index and size of each attachment

    BOOL                    _isExtraLineFragment;
    CPDictionary            _extraLineFragmentAttributes;

    float                   _wordSpacing;       // width that justification adds to each space
    unsigned                _justifiedLocation;

    CPRange                 _truncatedRange;    // nil if the line is not truncated
    JSObject                _ellipsis;          // object with a run and its width
    float                   _ellipsisWidth;     // width within the room

    CGRect                  _lineFragmentRect;
    CGRect                  _usedRect;
    CGPoint                 _location;
}

/*
    Returns vertical metrics for the given attributes, relative to the line's
    baseline:

    ascent      Distance up to the top of the text.
    descent     Offset of the bottom of the text, negative below the baseline.
    depth       Distance down to the next line, which includes any font leading.
*/
+ (JSObject)metricsForAttributes:(CPDictionary)someAttributes textStorage:(CPTextStorage)aTextStorage usesFontLeading:(BOOL)flag
{
    var placement = [_CPTextRun fontAndBaselineOffsetForAttributes:someAttributes textStorage:aTextStorage],
        font = placement.font,
        ascent = ([font ascender] || 0.0) + placement.baselineOffset,
        descent = ([font descender] || 0.0) + placement.baselineOffset;

    return {
        ascent: ascent,
        descent: descent,
        depth: flag ? ([font defaultLineHeightForFont] || 0.0) - ascent : -descent
    };
}

/*
    Prepares the next line of aLayout from aRange, which must start at the
    layout's next glyph and contain no line terminator except at its end.
*/
- (id)initWithRange:(CPRange)aRange layout:(_CPTypesetterLayout)aLayout typesetter:(CPTypesetter)aTypesetter
{
    if (self = [self initUnplacedWithRange:aRange layout:aLayout typesetter:aTypesetter])
        [self _placeInLayout:aLayout typesetter:aTypesetter];

    return self;
}

/*
    Supplies the height from which the typesetter calculates a line's rectangles,
    by measuring the line without placing it in these rectangles.
*/
- (id)initUnplacedWithRange:(CPRange)aRange layout:(_CPTypesetterLayout)aLayout typesetter:(CPTypesetter)aTypesetter
{
    if (self = [super init])
    {
        _range = CPMakeRangeCopy(aRange);
        _textContainer = [aLayout textContainer];
        _textStorage = [aLayout textStorage];
        _isExtraLineFragment = !_range.length && _range.location >= [_textStorage length];
        _paragraph = [aLayout paragraph];
        _paragraphStyle = [aLayout paragraphStyle];
        _lineBreakMode = [aLayout lineBreakMode];
        _usesFontLeading = [aTypesetter usesFontLeading];
        _leadingIndent = [aLayout leadingIndent];
        _room = MAX(0.0, [aLayout trailingMargin] - _leadingIndent);
        _visibleRange = [self _rangeOfVisibleText];
        _isClipped = NO;
        _wordSpacing = 0.0;
        _truncatedRange = nil;

        [self _measureTextWithTrailingMargin:[aLayout trailingMargin] typesetter:aTypesetter];
        [self _fitTextToRoom];
    }

    return self;
}

/*
    Lets a subclass of the typesetter change what the layout manager stores, by
    committing the line through the typesetter's public methods.
*/
- (void)storeWithTypesetter:(CPTypesetter)aTypesetter
{
    var layoutManager = [aTypesetter layoutManager];

    if (_isExtraLineFragment)
    {
        var topOfText = CGRectGetMinY(_lineFragmentRect) + _location.y - _ascent;

        [layoutManager setExtraLineFragmentRect:_lineFragmentRect usedRect:_usedRect textContainer:_textContainer];
        [layoutManager _setExtraLineFragmentAttributes:_extraLineFragmentAttributes
                                       characterOffset:topOfText - CGRectGetMinY(_usedRect)];
        return;
    }

    // Creates the line that the following messages modify.
    [layoutManager setTextContainer:_textContainer forGlyphRange:_range];

    [aTypesetter setLineFragmentRect:_lineFragmentRect forGlyphRange:_range usedRect:_usedRect baselineOffset:_location.y];
    [aTypesetter setLocation:_location
            withAdvancements:_advancements.map(function(anAdvancement) { return anAdvancement.width; })
        forStartOfGlyphRange:_range];

    [self _hideControlCharactersWithTypesetter:aTypesetter];

    _attachments.forEach(function(anAttachment)
    {
        [aTypesetter setAttachmentSize:anAttachment.size forGlyphRange:CPMakeRange(anAttachment.index, 1)];
    });

    [self _completeLineFragment:[layoutManager _lineFragmentWithGlyphAtIndex:_range.location effectiveRange:nil withoutAdditionalLayout:YES]];
}

/*
    Separates the text on both sides of each control character that has a width,
    since the browser would otherwise draw it as one string without the gap.
*/
- (void)_hideControlCharactersWithTypesetter:(CPTypesetter)aTypesetter
{
    for (var index = _range.location; index < CPMaxRange(_range); index++)
    {
        var action = [_paragraph actionAtIndex:index];

        if (action === CPControlCharacterActionHorizontalTab || action === CPControlCharacterActionWhitespace)
            [aTypesetter setNotShownAttribute:YES forGlyphRange:CPMakeRange(index, 1)];
    }
}

/*
    Stores the properties that AppKit's public methods cannot express: the
    vertical extent of each glyph, clipping, justification, and the ellipsis.
*/
- (void)_completeLineFragment:(_CPLineFragment)aFragment
{
    [aFragment setAscents:_advancements.map(function(anAdvancement) { return anAdvancement.height; })
                 descents:_advancements.map(function(anAdvancement) { return anAdvancement.descent; })];
    [aFragment setClipped:_isClipped];

    if (_wordSpacing)
        [aFragment setWordSpacing:_wordSpacing fromIndex:_justifiedLocation];

    if (_truncatedRange)
    {
        [aFragment replaceGlyphsInRange:_truncatedRange withEllipsis:_ellipsis.run width:_ellipsisWidth];
        [aFragment placeGlyphs];
    }
}

// MARK: -
// MARK: Measuring

- (CPRange)_rangeOfVisibleText
{
    var end = CPMaxRange(_range);

    while (end > _range.location && ([_paragraph isWhiteSpaceAtIndex:end - 1] || [_paragraph endsLineAtIndex:end - 1]))
        end = [_paragraph rangeOfCharacterAtIndex:end - 1].location;

    return CPMakeRange(_range.location, end - _range.location);
}

- (void)_measureTextWithTrailingMargin:(float)aTrailingMargin typesetter:(CPTypesetter)aTypesetter
{
    var measurement = [[_CPTypesetterLineMeasurement alloc] initWithParagraph:_paragraph
                                                                    lineStart:_range.location
                                                                leadingIndent:_leadingIndent
                                                               trailingMargin:aTrailingMargin
                                                                   typesetter:aTypesetter];

    while (CPMaxRange([measurement range]) < CPMaxRange(_range))
        [measurement addCharacter];

    _textWidth = [measurement endPosition] - _leadingIndent;
    _visibleTextWidth = [measurement visibleEndPosition] - _leadingIndent;

    [self _readGlyphsFromMeasurement:measurement];

    if (_isExtraLineFragment)
    {
        _extraLineFragmentAttributes = [aTypesetter attributesForExtraLineFragment];
        [self _fitFontOfAttributes:_extraLineFragmentAttributes];
    }
}

/*
    Expands the line's height to cover the font of someAttributes, and returns
    the font's vertical metrics.
*/
- (JSObject)_fitFontOfAttributes:(CPDictionary)someAttributes
{
    var metrics = [[self class] metricsForAttributes:someAttributes textStorage:_textStorage usesFontLeading:_usesFontLeading];

    _ascent = MAX(_ascent, metrics.ascent);
    _depth = MAX(_depth, metrics.depth);

    return metrics;
}

/*
    Pairs each glyph's advance width with its vertical metrics and expands the
    line's height to cover every character, reserving font space for attachments
    and line terminators alike.
*/
- (void)_readGlyphsFromMeasurement:(_CPTypesetterLineMeasurement)aMeasurement
{
    var widths = [aMeasurement advancements],
        attributesRange = CPMakeRange(0, 0),
        attributes,
        metrics;

    _ascent = 0.0;
    _depth = 0.0;
    _advancements = [];
    _attachments = [];

    for (var index = _range.location; index < CPMaxRange(_range); index++)
    {
        if (!CPLocationInRange(index, attributesRange))
        {
            attributes = [_textStorage attributesAtIndex:index effectiveRange:attributesRange];
            metrics = [self _fitFontOfAttributes:attributes];
        }

        var advancement = {width: widths[index - _range.location], height: metrics.ascent, descent: metrics.descent};

        if ([_paragraph isAttachmentAtIndex:index])
        {
            // Attachment bounds originate on the baseline, with the y axis pointing up.
            var bounds = [aMeasurement boundsForGlyphAtIndex:index];

            advancement.height = CGRectGetMaxY(bounds);
            advancement.descent = MIN(metrics.descent, CGRectGetMinY(bounds));

            _ascent = MAX(_ascent, CGRectGetMaxY(bounds));
            _depth = MAX(_depth, -CGRectGetMinY(bounds));
            _attachments.push({index: index, size: bounds.size});
        }

        _advancements.push(advancement);
    }
}

// MARK: -
// MARK: Fitting the text to the room

- (void)_fitTextToRoom
{
    var maximumWidth = _room + _CPTypesetterRoundingTolerance;

    switch (_lineBreakMode)
    {
        case CPLineBreakByClipping:
            if (_textWidth > maximumWidth)
                [self _clipText];

            break;

        case CPLineBreakByTruncatingHead:
        case CPLineBreakByTruncatingTail:
        case CPLineBreakByTruncatingMiddle:
            if (_visibleTextWidth > maximumWidth)
                [self _truncateVisibleText];

            break;

        default:
            // The last line of a justified paragraph falls back to natural alignment.
            if ([_paragraphStyle alignment] === CPJustifiedTextAlignment &&
                CPMaxRange(_range) < CPMaxRange([_paragraph range]) &&
                _visibleTextWidth < _room)
                [self _justifyVisibleText];
    }
}

/*
    Clamps glyph widths to the room: the glyph crossing the trailing margin
    keeps only the part before it, and all later glyphs collapse to zero width.
*/
- (void)_clipText
{
    var remainingWidth = _room;

    _advancements.forEach(function(anAdvancement)
    {
        anAdvancement.width = MIN(anAdvancement.width, remainingWidth);
        remainingWidth -= anAdvancement.width;
    });

    _textWidth = _room;
    _visibleTextWidth = MIN(_visibleTextWidth, _room);
    _isClipped = YES;
}

/*
    Distributes the unused room evenly across the visible spaces after the last
    tab, so a widened space cannot shift a later column off its tab stop.
*/
- (void)_justifyVisibleText
{
    var string = [_textStorage string],
        location = CPMaxRange(_visibleRange),
        unusedWidth = _room - _visibleTextWidth,
        spaces = [];

    while (location > _range.location && [_paragraph actionAtIndex:location - 1] !== CPControlCharacterActionHorizontalTab)
    {
        location--;

        // Includes the no-break space U+00A0, to which browsers also apply word spacing.
        if (string.charCodeAt(location) === 0x20 || string.charCodeAt(location) === 0xA0)
            spaces.push(_advancements[location - _range.location]);
    }

    if (!spaces.length)
        return;

    _justifiedLocation = location;
    _wordSpacing = unusedWidth / spaces.length;
    _textWidth += unusedWidth;
    _visibleTextWidth = _room;

    spaces.forEach(function(anAdvancement) { anAdvancement.width += _wordSpacing; });
}

/*
    Elides the fewest characters that make room for an ellipsis. Middle
    truncation splits the kept text evenly, favoring the start by at most one
    character; an ellipsis wider than the room is clipped.
*/
- (void)_truncateVisibleText
{
    var hangingWidth = _textWidth - _visibleTextWidth,
        missingRange = CPMakeRangeCopy(_visibleRange),
        ellipsis = [self _ellipsisForGlyphAtIndex:missingRange.location],
        keptWidth = 0.0,
        countAtStart = 0,
        countAtEnd = 0;

    while (YES)
    {
        var isAtStart = _lineBreakMode === CPLineBreakByTruncatingTail ||
                        (_lineBreakMode === CPLineBreakByTruncatingMiddle && countAtStart <= countAtEnd),
            characterRange = [_paragraph rangeOfCharacterAtIndex:isAtStart ? missingRange.location : CPMaxRange(missingRange) - 1],
            remainingLength = missingRange.length - characterRange.length;

        // The ellipsis replaces at least one character.
        if (!remainingLength)
            break;

        var remainingRange = CPMakeRange(isAtStart ? CPMaxRange(characterRange) : missingRange.location, remainingLength),
            nextEllipsis = isAtStart ? [self _ellipsisForGlyphAtIndex:remainingRange.location] : ellipsis,
            nextWidth = keptWidth + _advancements[characterRange.location - _range.location].width;

        if (nextWidth + nextEllipsis.width > _room + _CPTypesetterRoundingTolerance)
            break;

        if (isAtStart)
            countAtStart++;
        else
            countAtEnd++;

        missingRange = remainingRange;
        ellipsis = nextEllipsis;
        keptWidth = nextWidth;
    }

    _truncatedRange = missingRange;
    _ellipsis = ellipsis;
    _ellipsisWidth = MIN(ellipsis.width, _room);
    _isClipped = _ellipsisWidth < ellipsis.width;
    _visibleTextWidth = keptWidth + _ellipsisWidth;
    _textWidth = _visibleTextWidth + hangingWidth;
}

/*
    Returns an ellipsis with the attributes of the character at anIndex, the
    first one it replaces.
*/
- (JSObject)_ellipsisForGlyphAtIndex:(unsigned)anIndex
{
    var run = [[_CPTextRun alloc] initWithString:Ellipsis
                                           range:CPMakeRange(anIndex, 1)
                                      attributes:[_textStorage attributesAtIndex:anIndex effectiveRange:nil]
                                     textStorage:_textStorage];

    return {run: run, width: [Ellipsis _widthWithFont:[run font] spacing:[run spacing]]};
}

// MARK: -
// MARK: Placing

/*
    Places the line in the rectangles supplied by the typesetter. The used
    rectangle spans the text, line fragment padding, and line spacing; the line
    fragment rectangle spans the text container's full width and adds paragraph
    spacing.
*/
- (void)_placeInLayout:(_CPTypesetterLayout)aLayout typesetter:(CPTypesetter)aTypesetter
{
    var origin = CGPointMake(0.0, [aLayout top]),
        height = [self height];

    _lineFragmentRect = CGRectMakeZero();
    _usedRect = CGRectMakeZero();

    if (CPEqualRanges(_range, [_paragraph separatorRange]))
        [aTypesetter getLineFragmentRect:_lineFragmentRect usedRect:_usedRect forParagraphSeparatorGlyphRange:_range atProposedOrigin:origin];
    else
        [aTypesetter _getLineFragmentRect:_lineFragmentRect usedRect:_usedRect forGlyphRange:_range lineHeight:height atProposedOrigin:origin];

    var padding = [_textContainer lineFragmentPadding],
        textStart = [self _startOfTextInWidth:[_textContainer _layoutSize].width - 2.0 * padding],
        // Height adjustments of the paragraph style apply above the baseline only.
        addedHeight = height - (_ascent + _depth),
        baselineOffset = CGRectGetMinY(_usedRect) - CGRectGetMinY(_lineFragmentRect) + _ascent + addedHeight;

    [self _fitUsedRectToTextStartingAt:textStart padding:padding];

    if (!_isExtraLineFragment)
        [aTypesetter willSetLineFragmentRect:_lineFragmentRect
                               forGlyphRange:_range
                                    usedRect:_usedRect
                              baselineOffset:@ref(baselineOffset)];

    _location = CGPointMake(padding + textStart, baselineOffset);
}

/*
    Excludes unused room beside the text from the used rectangle, by narrowing it
    to the text and its line fragment padding; clamped to the line fragment
    rectangle, since text can be wider than the line.
*/
- (void)_fitUsedRectToTextStartingAt:(float)aTextStart padding:(float)aPadding
{
    var width = CGRectGetWidth(_lineFragmentRect),
        start = MIN(MAX(0.0, aTextStart), width),
        end = MIN(MAX(start, aTextStart + _textWidth + 2.0 * aPadding), width);

    _usedRect.origin.x = CGRectGetMinX(_lineFragmentRect) + start;
    _usedRect.size.width = end - start;
}

/*
    Returns the line height excluding spacing, applying the line height multiple
    before the minimum and maximum limits.
*/
- (float)height
{
    var height = _ascent + _depth,
        multiple = [_paragraphStyle lineHeightMultiple],
        minimumLineHeight = [_paragraphStyle minimumLineHeight],
        maximumLineHeight = [_paragraphStyle maximumLineHeight];

    if (multiple > 0.0)
        height *= multiple;

    if (minimumLineHeight > height)
        height = minimumLineHeight;

    if (maximumLineHeight > 0.0 && maximumLineHeight < height)
        height = maximumLineHeight;

    return height;
}

/*
    Returns the text's offset from the left edge of aWidth, the container width
    inside the line fragment padding. Right-to-left text takes its leading
    indent from the right edge and resolves natural alignment to the right.
*/
- (float)_startOfTextInWidth:(float)aWidth
{
    var isRightToLeft = [_paragraph writingDirection] === CPWritingDirectionRightToLeft,
        leftEdge = isRightToLeft ? aWidth - _leadingIndent - _room : _leadingIndent,
        unusedWidth = _room - _visibleTextWidth;

    switch ([_paragraphStyle alignment])
    {
        case CPLeftTextAlignment:
            return leftEdge;

        case CPCenterTextAlignment:
            return leftEdge + unusedWidth / 2.0;

        case CPRightTextAlignment:
            return leftEdge + unusedWidth;
    }

    return isRightToLeft ? leftEdge + unusedWidth : leftEdge;
}

@end
