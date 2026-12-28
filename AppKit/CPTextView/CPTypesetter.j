/*
 *  CPTypesetter.j
 *  AppKit
 *
 *  Created by Daniel Boehringer on 27/12/2013.
 *  All modifications copyright Daniel Boehringer 2013.
 *  Extensive code formatting and review by Andrew Hankinson
 *  Based on original work by
 *  Created by Emmanuel Maillard on 27/02/2010.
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

@import <Foundation/CPObject.j>

@import "CPParagraphStyle.j"
@import "CPTextStorage.j"
@import "CPTextAttachment.j"
@import "CPFont.j"
@import "CPPlatformString.j"
@import "_CPTextRun.j"
@import "_CPTypesetterLine.j"

// forward declare these classes for type matching
@class CPLayoutManager
@class CPTextContainer
@class CPTextView
@class _CPLineFragment

/*
    CPTypesetterControlCharacterAction
*/
CPTypesetterZeroAdvancementAction = 1 << 0;
CPTypesetterWhitespaceAction      = 1 << 1;
CPSTypesetterHorizontalTabAction  = 1 << 2;
CPTypesetterLineBreakAction       = 1 << 3;
CPTypesetterParagraphBreakAction  = 1 << 4;
CPTypesetterContainerBreakAction  = 1 << 5;

var CPTypesetterEllipsis = @"…",
    CPTypesetterMinimumTabWidth = 5.0,
    CPSystemTypesetterFactory,
    _sharedSimpleTypesetter,
    _CPTypesetterCachedDecimalSeparator = nil;

/*
    Returns the decimal separator of the user's locale, which a decimal tab stop aligns on.
*/
var _CPTypesetterDecimalSeparator = function()
{
    if (!_CPTypesetterCachedDecimalSeparator)
    {
        var formatted = (1.5).toLocaleString();

        _CPTypesetterCachedDecimalSeparator = formatted.length === 3 ? formatted.charAt(1) : @".";
    }

    return _CPTypesetterCachedDecimalSeparator;
};

@implementation CPTypesetter : CPObject


// MARK: -
// MARK: Class methods

+ (void)initialize
{
    [CPTypesetter _setSystemTypesetterFactory:[CPSimpleTypesetter class]];
}

+ (id)sharedSystemTypesetter
{
    return [CPSystemTypesetterFactory sharedInstance];
}

+ (void)_setSystemTypesetterFactory:(Class)aClass
{
    CPSystemTypesetterFactory = aClass;
}

- (CPTypesetterControlCharacterAction)actionForControlCharacterAtIndex:(unsigned)charIndex
{
    return CPTypesetterZeroAdvancementAction;
}

- (CPLayoutManager)layoutManager
{
    return nil;
}

- (CPTextContainer)currentTextContainer
{
    return nil;
}

- (CPArray)textContainers
{
    return nil;
}

- (void)layoutGlyphsInLayoutManager:(CPLayoutManager)layoutManager
        startingAtGlyphIndex:(unsigned)startGlyphIndex
        maxNumberOfLineFragments:(unsigned)maxNumLines
        nextGlyphIndex:(UIntegerReference)nextGlyph
{
   _CPRaiseInvalidAbstractInvocation(self, _cmd);
}

@end

/*
    A layout goes from paragraph to paragraph, from line to line, and from glyph to glyph:

    -layoutGlyphsInLayoutManager:startingAtGlyphIndex:maxNumberOfLineFragments:nextGlyphIndex:
        -layoutParagraphAtPoint:
            -beginParagraph
            -beginLineWithGlyphAtIndex:
                -_addGlyphAtIndex:
            -endLineWithGlyphRange:
            -endParagraph

    These are the steps of Apple's NSTypesetter.

    While a line is filled, its positions are distances from the leading margin of the paragraph, and do not include the
    line fragment padding. The leading margin is on the left, or on the right if the paragraph is written from right to
    left. Indents and tab stops are measured in the same way, see headIndent in Apple's NSParagraphStyle.h. Only
    -_startOfText:inWidth:, which places the text of a complete line, tells the two directions apart.
*/
@implementation CPSimpleTypesetter : CPTypesetter
{
    CPLayoutManager     _layoutManager          @accessors(property=layoutManager);
    CPTextContainer     _currentTextContainer   @accessors(property=currentTextContainer);
    CPTextStorage       _textStorage;
    CPString            _string;

    // The current text container
    unsigned            _indexOfCurrentContainer;
    float               _containerWidth;                // between the line fragment padding at both ends
    float               _containerHeight;
    unsigned            _maximumNumberOfLines;          // 0 if there is no maximum
    unsigned            _numberOfLinesInContainer;

    // How far the layout is
    unsigned            _nextGlyphIndex;                // the first glyph of the next line
    unsigned            _numberOfLineFragments;         // that this layout has completed
    unsigned            _maximumNumberOfLineFragments;
    BOOL                _isLayoutFinished;              // if the rest of the text needs no layout, or has no room

    // The current paragraph
    CPWritingDirection  _writingDirection;              // from left to right or from right to left, never natural

    // The current line
    _CPTypesetterLine   _line;
    CGPoint             _lineOrigin;                    // the upper edge of the line, and the indent of its text
    float               _trailingMargin;                // where the room for the text ends
    CPLineBreakMode     _lineBreakMode;
    BOOL                _isFirstLineOfParagraph;
    BOOL                _isFirstLineInContainer;

    // The attributes of the current glyph, and what follows from them
    CPRange             _attributesRange;
    CPDictionary        _currentAttributes;
    CPParagraphStyle    _currentParagraph;
    CPFont              _font;
    JSObject            _spacing;                       // kerning and ligatures, nil if they are those of the font
    float               _ascent;                        // how far the text reaches above the baseline of the line
    float               _descent;                       // the bottom of the text, below 0 if it is below the baseline
    float               _depth;                         // the room for the text below the baseline, with its leading

    // The text is measured in parts. The current part begins where the line had this width.
    CPRange             _measuringRange;
    float               _measuringStart;
}


// MARK: -
// MARK: Class methods

+ (id)sharedInstance
{
    if (!_sharedSimpleTypesetter)
        _sharedSimpleTypesetter = [[CPSimpleTypesetter alloc] init];

    return _sharedSimpleTypesetter;
}

- (CPArray)textContainers
{
    return [_layoutManager textContainers];
}

// MARK: -
// MARK: Layout

/*!
    Lays out the text from a glyph on, and stores the lines in the layout manager.
    @param layoutManager the layout manager
    @param glyphIndex the glyph to begin with. It has to be the first one of a line.
    @param maxNumLines the number of lines after which the layout stops, or -1 if there is no limit
    @param nextGlyph not used yet
*/
- (void)layoutGlyphsInLayoutManager:(CPLayoutManager)layoutManager
        startingAtGlyphIndex:(unsigned)glyphIndex
        maxNumberOfLineFragments:(unsigned)maxNumLines
        nextGlyphIndex:(UIntegerReference)nextGlyph
{
    _layoutManager = layoutManager;
    _textStorage = [_layoutManager textStorage];
    _string = [_textStorage string];

    _nextGlyphIndex = glyphIndex;
    _numberOfLineFragments = 0;
    _maximumNumberOfLineFragments = maxNumLines;
    _isLayoutFinished = NO;

    _attributesRange = CPMakeRange(0, 0);
    _font = nil;
    _spacing = nil;

    [self _useTextContainerAtIndex:[self _indexOfTextContainerForGlyphAtIndex:glyphIndex]];

    // The line above is not laid out again. It can be in the text container before this one.
    if (glyphIndex > 0)
        _isFirstLineInContainer = [_layoutManager textContainerForGlyphAtIndex:glyphIndex - 1 effectiveRange:nil withoutAdditionalLayout:YES] !== _currentTextContainer;

    // The old line is there until the first new one is stored. The indent of the line is added when it begins.
    _lineOrigin = CGPointMake(0, glyphIndex > 0 ? CGRectGetMinY([_layoutManager lineFragmentRectForGlyphAtIndex:glyphIndex effectiveRange:nil]) : 0);

    if (![_textStorage length])
        return;

    if (_maximumNumberOfLines)
    {
        // Lines that stay in the first text container count towards its maximum.
        _numberOfLinesInContainer = [_layoutManager _numberOfLinesInTextContainer:_currentTextContainer];

        // The rest of the text has no line, and nothing has changed before it.
        if (_numberOfLinesInContainer >= _maximumNumberOfLines)
            return;
    }

    while (![self _isAtEndOfLayout])
        [self layoutParagraphAtPoint:_lineOrigin];

    if (!_isLayoutFinished)
        [self _layOutExtraLineFragment];
}

- (BOOL)_isAtEndOfLayout
{
    return _isLayoutFinished || _nextGlyphIndex >= _string.length || _numberOfLineFragments == _maximumNumberOfLineFragments;
}

/*!
    Lays out the lines of a paragraph, from the glyph after the last line on.
    @param lineFragmentOrigin the upper left corner of the first line. Returns the origin of the next one.
    @return the index of the next glyph. It is in the same paragraph if the layout ends there.
*/
- (unsigned)layoutParagraphAtPoint:(CGPoint)lineFragmentOrigin
{
    var isAtEndOfParagraph = NO;

    _lineOrigin = lineFragmentOrigin;

    [self beginParagraph];

    while (!isAtEndOfParagraph && ![self _isAtEndOfLayout])
    {
        [self beginLineWithGlyphAtIndex:_nextGlyphIndex];
        [self _fillLine];

        _nextGlyphIndex = CPMaxRange([_line range]);
        isAtEndOfParagraph = _CPIsLineEndCharacter(_string.charCodeAt(_nextGlyphIndex - 1));

        [self endLineWithGlyphRange:[_line range]];
    }

    [self endParagraph];

    return _nextGlyphIndex;
}

/*!
    Prepares the layout of a paragraph. Its first line has an indent of its own. If only the end of the paragraph is
    laid out again, the first line is not among these lines. All lines of the paragraph have the same writing direction.
*/
- (void)beginParagraph
{
    _isFirstLineOfParagraph = !_nextGlyphIndex || _CPIsLineEndCharacter(_string.charCodeAt(_nextGlyphIndex - 1));
    _writingDirection = [_textStorage _writingDirectionOfParagraphAtIndex:_nextGlyphIndex];
}

/*!
    Concludes the layout of a paragraph. This class has nothing to do here, but a subclass can override the method.
*/
- (void)endParagraph
{
}

/*!
    Begins a line. It has no glyphs yet.
    @param glyphIndex the index of its first glyph
*/
- (void)beginLineWithGlyphAtIndex:(unsigned)glyphIndex
{
    _line = [[_CPTypesetterLine alloc] initWithGlyphIndex:glyphIndex];

    [self _measureFromGlyphIndex:glyphIndex lineWidth:0.0];

    if (!CPLocationInRange(glyphIndex, _attributesRange))
        [self _readAttributesAtGlyphIndex:glyphIndex];

    [self _updateLineBreakMode];

    _lineOrigin.x = _isFirstLineOfParagraph ? [_currentParagraph firstLineHeadIndent] : [_currentParagraph headIndent];
}

/*!
    Stores a complete line in the layout manager, and moves on to the next one.
    @param lineGlyphRange the range of its glyphs
*/
- (void)endLineWithGlyphRange:(CPRange)lineGlyphRange
{
    var isUnchangedBelow = [self _storeLineWithGlyphRange:lineGlyphRange];

    // The text ends in this line, without a line end. No line follows.
    if (![_line isWordWrapped] && !_CPIsLineEndCharacter(_string.charCodeAt(CPMaxRange(lineGlyphRange) - 1)))
        return;

    if (isUnchangedBelow)
    {
        _isLayoutFinished = YES;
        return;
    }

    // The next line begins where this one ends.
    _lineOrigin.y = CGRectGetMaxY([_layoutManager lineFragmentRectForGlyphAtIndex:lineGlyphRange.location effectiveRange:nil withoutAdditionalLayout:YES]);

    _isFirstLineOfParagraph = NO;
    _isFirstLineInContainer = NO;
    _numberOfLineFragments++;
    _numberOfLinesInContainer++;

    var isContainerFull = _maximumNumberOfLines && _numberOfLinesInContainer >= _maximumNumberOfLines;

    if ((isContainerFull || _lineOrigin.y > _containerHeight) && _indexOfCurrentContainer < [[_layoutManager textContainers] count] - 1)
        [self _useTextContainerAtIndex:_indexOfCurrentContainer + 1];

    else if (isContainerFull)
    {
        // The last text container is full. The text ends here, without an empty line after it.
        [_layoutManager setExtraLineFragmentRect:CGRectMakeZero() usedRect:CGRectMakeZero() textContainer:nil];
        _isLayoutFinished = YES;
    }
}

/* @ignore
    Stores the empty line after the text. It holds no glyphs, so it uses only the padding.
*/
- (void)_layOutExtraLineFragment
{
    var containerWidth = [_currentTextContainer _layoutSize].width,
        rect = CGRectMake(0.0, _lineOrigin.y - _descent, containerWidth, _ascent + _depth),
        usedRect = CGRectCreateCopy(rect);

    usedRect.size.width = MIN(2.0 * [_currentTextContainer lineFragmentPadding], containerWidth);

    [_layoutManager setExtraLineFragmentRect:rect usedRect:usedRect textContainer:_currentTextContainer];
}

// MARK: -
// MARK: Line spacing and paragraph spacing

/*!
    Returns the space below the text of a line. It is a part of the rectangle of the line and of its used rectangle.

    The typesetter sends this message and the two below when it stores a line. A subclass can override them to give the
    lines another spacing than that of their paragraph style.
    @param glyphIndex the index of the last glyph of the line
    @param rect the rectangle of the line without any spacing
*/
- (float)lineSpacingAfterGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect
{
    return [_currentParagraph lineSpacing] || 0.0;
}

/*!
    Returns the space before a paragraph. It is a part of the rectangle of the first line, but not of its used
    rectangle. This space separates a paragraph from the one above it, see paragraphSpacingBefore in Apple's
    NSParagraphStyle.h. A paragraph at the top of a text container has none, and the typesetter does not send this
    message for it.
    @param glyphIndex the index of the first glyph of the paragraph
    @param rect the rectangle of the first line without any spacing
*/
- (float)paragraphSpacingBeforeGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect
{
    return [_currentParagraph paragraphSpacingBefore] || 0.0;
}

/*!
    Returns the space after a paragraph. It is a part of the rectangle of the last line, but not of its used rectangle.
    If the text does not end with a line end, no paragraph follows the last one, and the typesetter does not send this
    message for it.
    @param glyphIndex the index of the last glyph of the paragraph, which is its line end
    @param rect the rectangle of the last line without any spacing
*/
- (float)paragraphSpacingAfterGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect
{
    return [_currentParagraph paragraphSpacing] || 0.0;
}

// MARK: -
// MARK: Text containers

/* @ignore
    The text begins in the first container. Later lines continue in the container of the line there, and text after
    the last line continues in the last container.
*/
- (unsigned)_indexOfTextContainerForGlyphAtIndex:(unsigned)glyphIndex
{
    if (!glyphIndex)
        return 0;

    var textContainers = [_layoutManager textContainers],
        textContainer = [_layoutManager textContainerForGlyphAtIndex:glyphIndex effectiveRange:nil withoutAdditionalLayout:YES] || [textContainers lastObject];

    return MAX(0, [textContainers indexOfObject:textContainer]);
}

- (void)_useTextContainerAtIndex:(unsigned)anIndex
{
    var textContainers = [_layoutManager textContainers];

    _indexOfCurrentContainer = anIndex;
    _currentTextContainer = textContainers[anIndex];

    var size = [_currentTextContainer _layoutSize];

    _containerWidth = size.width - 2.0 * [_currentTextContainer lineFragmentPadding];
    _containerHeight = size.height;
    _maximumNumberOfLines = [_currentTextContainer maximumNumberOfLines];
    _numberOfLinesInContainer = 0;
    _isFirstLineInContainer = YES;
}

// MARK: -
// MARK: Attributes

/* @ignore
    Reads the attributes of a glyph, and calculates the margin and the metrics that follow from them. They stay the
    same for all glyphs in _attributesRange.

    2026-12-28: Problem: the lines of a text were a fifth higher than those of the same text in a cell. Cause: the
    typesetter added a fifth to the height of the font as leading. The line height of the font, which a cell uses,
    already contains the leading.
*/
- (void)_readAttributesAtGlyphIndex:(unsigned)glyphIndex
{
    _currentAttributes = [_textStorage attributesAtIndex:glyphIndex effectiveRange:_attributesRange];
    _currentParagraph = [_currentAttributes objectForKey:CPParagraphStyleAttributeName] || [CPParagraphStyle defaultParagraphStyle];

    // A tail indent above 0 is measured from the leading margin, and one below 0 from the trailing margin.
    var tailIndent = [_currentParagraph tailIndent] || 0.0;

    _trailingMargin = tailIndent > 0.0 ? tailIndent : _containerWidth + tailIndent;

    var placement = [_CPTextRun fontAndBaselineOffsetForAttributes:_currentAttributes textStorage:_textStorage],
        spacing = [CPPlatformString _spacingForAttributes:_currentAttributes];

    _ascent = ([placement.font ascender] || 0.0) + placement.baselineOffset;
    _descent = ([placement.font descender] || 0.0) + placement.baselineOffset;
    _depth = ([placement.font defaultLineHeightForFont] || 0.0) - _ascent;

    if (_font !== placement.font || _spacing !== spacing)
    {
        _font = placement.font;
        _spacing = spacing;

        [self _measureFromGlyphIndex:glyphIndex lineWidth:[_line width]];
    }
}

/* @ignore
    The line break mode of a text container is for its last line. Word wrapping, the default, leaves that line to its
    paragraph.
*/
- (void)_updateLineBreakMode
{
    var isLastLineInContainer = _maximumNumberOfLines && _numberOfLinesInContainer === _maximumNumberOfLines - 1,
        containerMode = isLastLineInContainer ? [_currentTextContainer lineBreakMode] : CPLineBreakByWordWrapping;

    _lineBreakMode = containerMode !== CPLineBreakByWordWrapping ? containerMode : [_currentParagraph lineBreakMode];
}

/* @ignore
    Returns whether the current line shows an ellipsis if it is too long.
*/
- (BOOL)_truncatesLine
{
    return _lineBreakMode === CPLineBreakByTruncatingHead || _lineBreakMode === CPLineBreakByTruncatingTail || _lineBreakMode === CPLineBreakByTruncatingMiddle;
}

/* @ignore
    Returns whether the text goes on in another line if the current one is too long.
*/
- (BOOL)_wrapsLine
{
    return _lineBreakMode !== CPLineBreakByClipping && ![self _truncatesLine];
}

// MARK: -
// MARK: Filling a line

- (void)_fillLine
{
    var glyphIndex = [_line range].location,
        numberOfGlyphs = _string.length;

    while (glyphIndex < numberOfGlyphs && ![self _addGlyphAtIndex:glyphIndex])
        glyphIndex++;
}

/* @ignore
    Adds a glyph to the line, and returns whether the line is complete. If the text does not fit, the line can have
    fewer glyphs than before.
*/
- (BOOL)_addGlyphAtIndex:(unsigned)glyphIndex
{
    if (!CPLocationInRange(glyphIndex, _attributesRange))
    {
        [self _readAttributesAtGlyphIndex:glyphIndex];
        [self _updateLineBreakMode];
    }

    var charCode = _string.charCodeAt(glyphIndex),
        isAttachment = charCode === CPAttachmentCharacter,
        isTab = charCode === 9,
        isFirstOnLine = ![_line range].length,
        wrapsLine = [self _wrapsLine],
        ascent = _ascent,
        width;

    if (glyphIndex >= [_line characterEnd])
    {
        // An attachment is a character of its own, so nothing joins it.
        var characterEnd = isAttachment ? glyphIndex + 1 : [self _endOfCharacterAtIndex:glyphIndex];

        [_line beginCharacterEndingAtIndex:characterEnd];
    }

    /*
        2026-12-25: Problem: a line that broke at characters could end inside an emoji, or between a letter and
        its separate accent. Both lines then showed broken characters. Cause: each index was compared with the
        margin. Now only the last index of a character is. Until then the browser measures a part of an emoji,
        which can be wider than the whole. In Core Text, CTTypesetterSuggestClusterBreak() also keeps such
        characters whole.
    */
    var isEndOfCharacter = glyphIndex === [_line characterEnd] - 1,
        // A space with a separate accent is one character, and the line does not break inside it.
        isSpace = charCode === 32 && isEndOfCharacter;

    // If the attachment moves to the next line, this line needs no room for its font.
    if (isAttachment && !isFirstOnLine)
        [_line rememberBreak];

    [_line makeRoomAboveBaseline:_ascent belowBaseline:_depth];
    _measuringRange.length++;

    if (isAttachment)
    {
        var size = [self _placeAttachment];

        ascent = size.height;
        width = [_line width] + size.width;
    }
    else if (isTab)
        width = [self _widthOfLineWithTabAtIndex:glyphIndex];
    else
        width = [self _widthOfLineWithText];

    if (isSpace)
        [self _measureWordAfterSpaceAtIndex:glyphIndex lineWidth:width];

    if (isEndOfCharacter && !wrapsLine)
        width = [self _limitWidth:width ofLineWithGlyphAtIndex:glyphIndex];

    [_line addGlyphUpToWidth:width ascent:ascent descent:_descent];

    if (isSpace || (isAttachment && isFirstOnLine))
        [_line rememberBreak];

    // Lines wrap at the margin of the paragraph, not at the edge of the text container.
    if (isEndOfCharacter && wrapsLine && _lineOrigin.x + width > _trailingMargin)
    {
        [self _breakLineAtCharacter:charCode];
        return YES;
    }

    if (_CPIsLineEndCharacter(charCode))
        return YES;

    if (isTab || isAttachment)
    {
        // The text after a tab or an attachment is measured from there on.
        [self _measureFromGlyphIndex:glyphIndex + 1 lineWidth:width];

        // The line can break after an attachment. After a tab, it no longer breaks at a space before the tab.
        if (isAttachment)
            [_line rememberBreak];
        else
            [_line forgetBreak];
    }

    return NO;
}

/* @ignore
    Ends a line whose last character reaches past the margin.
    @param aCharCode that character
*/
- (void)_breakLineAtCharacter:(int)aCharCode
{
    // In both wrapping modes, a line can break before and after an attachment, see -_placeAttachment.
    var breaksAtCharacter = _lineBreakMode === CPLineBreakByCharWrapping && aCharCode !== CPAttachmentCharacter;

    [_line setWordWrapped:YES];

    /*
        2026-12-23: The first letter after an image that filled its line could not be seen. The typesetter knew no
        place to break after an attachment, so the first letter that did not fit stayed on the line, outside the
        margin, and the next line began with the letter after it. The line now breaks after the attachment, and the
        word moves down as a whole.
    */
    if ([_line canBreak] && !breaksAtCharacter)
        [_line returnToLastBreak];

    /*
        2026-12-24: Problem: if a word was longer than its line, the last letter on the line stood outside the
        margin. Cause: the line broke after the first character that does not fit, not before it.
    */
    else if (!_CPIsLineEndCharacter(aCharCode) && (breaksAtCharacter || aCharCode !== 9))
        [_line returnToBeginningOfCharacter];
}

/* @ignore
    Returns the width of a line that does not wrap, up to the end of its current character.

    A clipped line goes on to the end of its paragraph, but is no wider than the room up to the margin. The character
    at the margin has the width that is left, and the characters after it have none.

    A line with an ellipsis also goes on to the end of its paragraph. It is shortened when it is complete.
    @param aWidth the width as measured
*/
- (float)_limitWidth:(float)aWidth ofLineWithGlyphAtIndex:(unsigned)glyphIndex
{
    var isTooLong = _lineOrigin.x + aWidth > _trailingMargin;

    if (_lineBreakMode === CPLineBreakByClipping)
    {
        if (!isTooLong)
            return aWidth;

        [_line setTooLong:YES];

        return MAX(0.0, _trailingMargin - _lineOrigin.x);
    }

    if (!_CPIsLineEndCharacter(_string.charCodeAt(glyphIndex)))
        [_line setTooLong:isTooLong];

    // Text without spaces is measured in parts that are about as long as a line, because it can be very long.
    if (aWidth - _measuringStart > _containerWidth)
        [self _measureFromGlyphIndex:glyphIndex + 1 lineWidth:aWidth];

    return aWidth;
}

/* @ignore
    Returns the end of the character that begins at anIndex. Most emoji, and a letter with a separate accent,
    take up several indexes.

    Only a short part of the text is searched, because the browser copies the string in which it looks for a
    character. The part has to include the next character, which could belong to this one.
*/
- (unsigned)_endOfCharacterAtIndex:(unsigned)anIndex
{
    var partLength = 16,
        part,
        length;

    do
    {
        partLength *= 2;
        part = _string.substr(anIndex, partLength);
        length = [part rangeOfComposedCharacterSequenceAtIndex:0].length;
    }
    while (length >= partLength - 1 && part.length === partLength);

    return anIndex + length;
}

// MARK: -
// MARK: Measuring text

/* @ignore
    Begins another part of the text to measure.
    @param aWidth the width of the line before this part
*/
- (void)_measureFromGlyphIndex:(unsigned)glyphIndex lineWidth:(float)aWidth
{
    _measuringRange = CPMakeRange(glyphIndex, 0);
    _measuringStart = aWidth;
}

/* @ignore
    A word is measured together with the space before it.

    2026-12-25: Problem: with some fonts, the insertion point and the highlight moved away from the letters after a
    word such as "Tax". Cause: each word was measured by itself. A font can have a kerning for the space, which moves
    the "T" closer to it, and the browser draws the line with that kerning.
    @param aWidth the width of the line with the space
*/
- (void)_measureWordAfterSpaceAtIndex:(unsigned)glyphIndex lineWidth:(float)aWidth
{
    if (_string.charCodeAt(glyphIndex + 1) === 32)
        return;

    [self _measureFromGlyphIndex:glyphIndex lineWidth:aWidth - [self _widthOfString:@" "]];
    _measuringRange.length = 1;
}

/* @ignore
    Returns the width of the line up to the end of the part that is measured. Text past the end of a clipped line
    takes no room, so it is not measured. It can be very long.
*/
- (float)_widthOfLineWithText
{
    if (_lineBreakMode === CPLineBreakByClipping && [_line isTooLong])
        return [_line width];

    return [self _widthOfString:_string.substr(_measuringRange.location, _measuringRange.length)] + _measuringStart;
}

- (float)_widthOfString:(CPString)aString
{
    return [aString _widthWithFont:_font spacing:_spacing];
}

// MARK: -
// MARK: Tabs

// Retrieves correct CPTextTab stop accounting for custom stops and default intervals
- (CPTextTab)textTabForWidth:(double)aWidth writingDirection:(CPWritingDirection)direction
{
    var tabStops = [_currentParagraph tabStops],
        defaultInterval = [_currentParagraph defaultTabInterval] || 28.0;

    var l = tabStops ? [tabStops count] : 0;

    // 1. If custom tab stops exist ahead of current position, use the first one encountered
    if (l > 0)
    {
        for (var i = 0; i < l; i++)
        {
            var tab = [tabStops objectAtIndex:i];

            if ([tab location] > aWidth)
                return tab;
        }
    }

    // 2. Otherwise (or when all custom tab stops are behind the text), advance to the next default interval
    var nextLocation = (Math.floor(aWidth / defaultInterval) + 1) * defaultInterval;

    return [[CPTextTab alloc] initWithType:CPLeftTextAlignment location:nextLocation];
}

/* @ignore
    Returns the width of the line with a tab, which ends where the text after it begins. A tab has a smallest width,
    so that this text does not cover the text before the tab.
*/
- (float)_widthOfLineWithTabAtIndex:(unsigned)glyphIndex
{
    var lineWidth = [_line width],
        tab = [self textTabForWidth:lineWidth + _lineOrigin.x writingDirection:_writingDirection],
        width = [tab location] - [self _widthBeforeTabStop:tab ofTextAtIndex:glyphIndex + 1] - _lineOrigin.x;

    return MAX(width, lineWidth + CPTypesetterMinimumTabWidth);
}

/* @ignore
    Returns how much of the text after a tab stands before its tab stop.

    As in Cocoa, the first decimal separator of the user's locale starts at a decimal tab stop. Text without one ends
    at the stop, like text at a right tab stop.
    @param anIndex the beginning of the text. It ends before the next tab or line end.
*/
- (float)_widthBeforeTabStop:(CPTextTab)aTab ofTextAtIndex:(unsigned)anIndex
{
    var alignment = [aTab alignment],
        isDecimal = [aTab tabStopType] === CPDecimalTabStopType;

    if (!isDecimal && alignment !== CPCenterTextAlignment && alignment !== CPRightTextAlignment)
        return 0.0;

    var end = anIndex,
        numberOfGlyphs = _string.length;

    while (end < numberOfGlyphs && _string.charCodeAt(end) !== 9 && !_CPIsLineEndCharacter(_string.charCodeAt(end)))
        end++;

    var text = _string.substring(anIndex, end),
        separatorIndex = isDecimal ? text.indexOf(_CPTypesetterDecimalSeparator()) : CPNotFound;

    if (separatorIndex !== CPNotFound)
        text = text.substring(0, separatorIndex);

    var width = text.length ? [self _widthOfString:text] : 0.0;

    return alignment === CPCenterTextAlignment ? width / 2.0 : width;
}

// MARK: -
// MARK: Attachments

/* @ignore
    Fits the attachment with the current attributes to the line, makes the line high enough for it, and returns its
    size.

    2026-12-23: A line can break before an attachment and after it (Unicode Standard Annex #14, class CB). A break
    before an attachment that is first on its line leaves that line empty, and the next line starts in the same way.
    The attachment stayed on its line only if it was wider than the text container. One that was narrower than the
    container, but wider than the room between the indents, moved from line to line without end, and the browser
    stopped responding. An attachment that is first on its line now always stays there, so each line takes at least one
    character. It is clipped if it is too wide, as in AppKit.

    2026-12-25: Problem: centered or right-aligned text stood too far to the left if the attachment after it went to
    the next line. Cause: the width of the attachment still counted on the line that it had left. The line now breaks
    as it is before the attachment.

    2026-12-28: Problem: a small attachment that moved to the next line could stand too high there. Cause: its height
    replaced the ascent of its font, which was not read again for that line.
*/
- (CGSize)_placeAttachment
{
    var attachment = [_currentAttributes objectForKey:CPAttachmentAttributeName],
        isFirstOnLine = ![_line range].length;

    /*
        2026-12-23: AppKit asks an attachment for its bounds during layout, and gives it the proposed line fragment
        (NSTextAttachmentContainer,
        -attachmentBoundsForTextContainer:proposedLineFragment:glyphPosition:characterIndex:). An image was fitted to
        the text container before layout, without the paragraph's indents, so in an indented paragraph it was wider
        than its line. Only the typesetter knows the line. An image that is not first on its line can still move to a
        line of its own, which starts at the head indent, so it may be as wide as the larger of the two.
    */
    if ([attachment isKindOfClass:[CPTextAttachment class]])
    {
        var attachmentStart = _lineOrigin.x + [_line width];

        if (!isFirstOnLine)
            attachmentStart = MIN(attachmentStart, [_currentParagraph headIndent]);

        [attachment _setMaximumWidth:MAX(1.0, _trailingMargin - attachmentStart)];
    }

    var view = [_currentAttributes objectForKey:_CPAttachmentView],
        size = view ? [view frameSize] : CGSizeMakeZero();

    // An attachment stands on the baseline. The line already has room for the font of the attachment.
    [_line makeRoomAboveBaseline:size.height belowBaseline:0.0];

    return size;
}

// MARK: -
// MARK: Storing a line

/* @ignore
    Stores a complete line as one line fragment, and returns YES if the lines below it are as they were before,
    so that the layout ends here.

    2026-12-25: Problem: in a centered or right-aligned line with a tab, the text after the tab could cover the
    text before it. If the text after the tab was larger, it had a baseline of its own. Cause: each tab and each
    attachment ended a line fragment, and each of these was aligned on its own. Only the first glyph of a line
    starts a line fragment, see setLineFragmentRect:forGlyphRange:usedRect: in Apple's NSLayoutManager.h.
*/
- (BOOL)_storeLineWithGlyphRange:(CPRange)lineRange
{
    // As in Cocoa, text is aligned between the indents, and whitespace at the end of the line hangs
    // outside the alignment: it does not count in the line's visible width.
    var advancements = [_line advancements],
        availableWidth = _trailingMargin - _lineOrigin.x,
        textWidth = [_line width],
        visibleWidth = textWidth,
        visibleLength = lineRange.length;

    while (visibleLength > 0)
    {
        var charCode = _string.charCodeAt(lineRange.location + visibleLength - 1);

        if (charCode !== 32 && !_CPIsLineEndCharacter(charCode))
            break;

        visibleLength--;
        visibleWidth -= advancements[visibleLength].width;
    }

    var fragment = [_layoutManager _appendNewLineFragmentInTextContainer:_currentTextContainer forGlyphRange:lineRange];

    [fragment setClipped:[_line isTooLong] && _lineBreakMode === CPLineBreakByClipping];
    [fragment setWritingDirection:_writingDirection];

    // Only a line that wraps is justified. The last line of a paragraph has natural alignment, see
    // NSTextAlignmentJustified in Apple's NSText.h.
    if ([_currentParagraph alignment] === CPJustifiedTextAlignment && [_line isWordWrapped])
    {
        var addedWidth = [self _justifyLineFragment:fragment visibleLength:visibleLength spareWidth:availableWidth - visibleWidth];

        textWidth += addedWidth;
        visibleWidth += addedWidth;
    }

    [self _placeTextInGlyphRange:lineRange
                            from:[self _startOfText:visibleWidth inWidth:availableWidth]
                           width:textWidth
                             top:_lineOrigin.y];
    [_layoutManager _setAdvancements:advancements forGlyphRange:lineRange];

    [self _truncateLineFragment:fragment];

    return [_layoutManager _keepOldLineFragmentsBelowLastLine];
}

/* @ignore
    Returns the height of the current line without any spacing. The text and the attachments need a certain height. The
    paragraph multiplies it by its line height multiple, and then limits it to its minimum and its maximum line height,
    see lineHeightMultiple in Apple's NSParagraphStyle.h. Text that is higher than the line reaches into the neighboring
    lines.
*/
- (float)_lineHeight
{
    var height = [_line height],
        multiple = [_currentParagraph lineHeightMultiple],
        minimumLineHeight = [_currentParagraph minimumLineHeight],
        maximumLineHeight = [_currentParagraph maximumLineHeight];

    if (multiple > 0.0)
        height *= multiple;

    if (minimumLineHeight && minimumLineHeight > height)
        height = minimumLineHeight;

    if (maximumLineHeight && maximumLineHeight < height)
        height = maximumLineHeight;

    return height;
}

/* @ignore
    Returns where the text of the current line begins, measured from the left without the line fragment padding.

    2026-12-28: Problem: text with natural alignment was always aligned to the left, and the indents of a paragraph that
    is written from right to left were on the wrong side. Cause: the typesetter did not ask in which direction the
    paragraph is written. Natural alignment is left or right, depending on this direction, see
    resolvesNaturalAlignmentWithBaseWritingDirection in Apple's NSTextLayoutManager.h.
    @param aWidth the width of the text
    @param availableWidth the room between the indents
*/
- (float)_startOfText:(float)aWidth inWidth:(float)availableWidth
{
    var isRightToLeft = _writingDirection === CPWritingDirectionRightToLeft,
        leftEdge = isRightToLeft ? _containerWidth - _lineOrigin.x - availableWidth : _lineOrigin.x,
        spareWidth = availableWidth - aWidth;

    switch ([_currentParagraph alignment])
    {
        case CPLeftTextAlignment:
            return leftEdge;

        case CPCenterTextAlignment:
            return leftEdge + spareWidth / 2.0;

        case CPRightTextAlignment:
            return leftEdge + spareWidth;
    }

    // Natural and justified
    return isRightToLeft ? leftEdge + spareWidth : leftEdge;
}

/* @ignore
    Spreads the spare width of the current line evenly over the spaces in its visible text, and returns how much wider
    the text has become. The text before a tab stays as it is, as in Cocoa. The line fragment draws its spans with the
    same extra word spacing.
    @param aLength the length of the line without the whitespace at its end
*/
- (float)_justifyLineFragment:(_CPLineFragment)aFragment visibleLength:(unsigned)aLength spareWidth:(float)aWidth
{
    var advancements = [_line advancements],
        lineStart = [_line range].location,
        justifiedStart = aLength,
        spaceIndexes = [];

    // Goes back to the last tab, or to the beginning of the line.
    for (; justifiedStart > 0; justifiedStart--)
    {
        var charCode = _string.charCodeAt(lineStart + justifiedStart - 1);

        if (charCode === 9)
            break;

        if (charCode === 32 || charCode === 160)
            spaceIndexes.push(justifiedStart - 1);
    }

    var spaceCount = spaceIndexes.length,
        extraWidth = spaceCount ? aWidth / spaceCount : 0.0;

    if (extraWidth <= 0.0)
        return 0.0;

    for (var i = 0; i < spaceCount; i++)
        advancements[spaceIndexes[i]].width += extraWidth;

    [aFragment setWordSpacing:extraWidth fromIndex:lineStart + justifiedStart];

    return extraWidth * spaceCount;
}

/* @ignore
    Stores the rectangles of a line and the location of its text.

    The rectangle of the line is as wide as the text container. The used rectangle is the part of it that
    holds the text, with the line fragment padding at both ends.

    2026-12-25: Problem: applications got a wrong place for centered and right-aligned text. In a text view that
    was scrolled sideways, such text could stay invisible. Cause: both rectangles began at the indent and were
    as wide as the text, wherever the alignment had moved it. The padding does not change the rectangle of the
    line, and the space beside aligned text is in this rectangle, but not in the used one, see "Line Fragment
    Generation" in Apple's Text Layout Programming Guide.

    2026-12-28: Problem: in a paragraph with line spacing or a minimum line height, the highlight of selected text had
    gaps between the lines. Cause: the line spacing and the limits of the line height moved only the next line, and did
    not change the rectangles of the line itself. The line spacing is now below the text. The height that a minimum
    adds is above the text, and a maximum takes height away there, as in Cocoa, see
    https://developer.apple.com/forums/thread/119626.

    2026-12-28: Problem: the space before and after a paragraph and the line height multiple had no effect. Cause: the
    typesetter did not ask the paragraph style for them. The space between two paragraphs is the sum of the space after
    the first and the space before the second, see paragraphSpacing in Apple's NSParagraphStyle.h. It is a part of the
    rectangles of the lines, but not of the used ones, see "Line Fragment Generation" again.
    @param aStart where the text begins, measured from the left without the padding
    @param aWidth the width of the text
    @param aTop the upper edge of the line
*/
- (void)_placeTextInGlyphRange:(CPRange)aGlyphRange from:(float)aStart width:(float)aWidth top:(float)aTop
{
    var padding = [_currentTextContainer lineFragmentPadding],
        lineWidth = [_currentTextContainer _layoutSize].width,
        lineHeight = [self _lineHeight],
        baseline = [_line baseline] + (lineHeight - [_line height]),
        // Text can be wider than its line, but the used rectangle is a part of the line.
        usedStart = MIN(MAX(0.0, aStart), lineWidth),
        usedEnd = MIN(MAX(usedStart, aStart + aWidth + 2.0 * padding), lineWidth),
        firstIndex = aGlyphRange.location,
        lastIndex = CPMaxRange(aGlyphRange) - 1,
        proposedRect = CGRectMake(0.0, aTop, lineWidth, lineHeight),
        usedHeight = lineHeight + [self lineSpacingAfterGlyphAtIndex:lastIndex withProposedLineFragmentRect:proposedRect],
        spaceBefore = 0.0,
        spaceAfter = 0.0;

    if (_isFirstLineOfParagraph && !_isFirstLineInContainer)
        spaceBefore = [self paragraphSpacingBeforeGlyphAtIndex:firstIndex withProposedLineFragmentRect:proposedRect];

    if (_CPIsLineEndCharacter(_string.charCodeAt(lastIndex)))
        spaceAfter = [self paragraphSpacingAfterGlyphAtIndex:lastIndex withProposedLineFragmentRect:proposedRect];

    [_layoutManager setLineFragmentRect:CGRectMake(0.0, aTop, lineWidth, spaceBefore + usedHeight + spaceAfter)
                          forGlyphRange:aGlyphRange
                               usedRect:CGRectMake(usedStart, aTop + spaceBefore, usedEnd - usedStart, usedHeight)];
    [_layoutManager setLocation:CGPointMake(padding + aStart, spaceBefore + baseline) forStartOfGlyphRange:aGlyphRange];
}

// MARK: -
// MARK: Ellipsis

/* @ignore
    Shortens the current line to the room up to the margin, if it is too long and its line break mode shows an
    ellipsis.

    As many characters stay as fit beside the ellipsis: those at the end, those at the beginning, or the same
    number at both ends. The beginning then keeps the odd one, as in a cell. The line end is never missing.
    If there is no room for the whole ellipsis, it is cut off at the margin.
    @param aFragment the line fragment of the current line
*/
- (void)_truncateLineFragment:(_CPLineFragment)aFragment
{
    if (![_line isTooLong] || ![self _truncatesLine])
        return;

    var lineRange = [aFragment range],
        lineStart = lineRange.location,
        lineEnd = CPMaxRange(lineRange),
        availableWidth = MAX(0.0, _trailingMargin - _lineOrigin.x),
        frames = [aFragment glyphFrames];

    if (_CPIsLineEndCharacter(_string.charCodeAt(lineEnd - 1)))
        lineEnd--;

    var line = _string.substring(lineStart, lineEnd),
        missingRange = CPMakeRange(lineStart, lineEnd - lineStart),
        ellipsis = [self _ellipsisForGlyphAtIndex:lineStart],
        keptWidth = 0.0,
        countAtStart = 0,
        countAtEnd = 0;

    // Keeps one more character, until the next one does not fit.
    while (missingRange.length)
    {
        var isAtStart = _lineBreakMode === CPLineBreakByTruncatingTail || (_lineBreakMode === CPLineBreakByTruncatingMiddle && countAtStart <= countAtEnd),
            nextIndex = isAtStart ? missingRange.location : CPMaxRange(missingRange) - 1,
            characterRange = [line rangeOfComposedCharacterSequenceAtIndex:nextIndex - lineStart],
            rangeStart = isAtStart ? lineStart + CPMaxRange(characterRange) : missingRange.location,
            rangeEnd = isAtStart ? CPMaxRange(missingRange) : lineStart + characterRange.location;

        // At least one character is missing.
        if (rangeStart >= rangeEnd)
            break;

        var range = CPMakeRange(rangeStart, rangeEnd - rangeStart),
            rangeEllipsis = isAtStart ? [self _ellipsisForGlyphAtIndex:rangeStart] : ellipsis,
            width = keptWidth;

        for (var i = 0; i < characterRange.length; i++)
            width += frames[characterRange.location + i].size.width;

        if (width + rangeEllipsis.width > availableWidth)
            break;

        if (isAtStart)
            countAtStart++;
        else
            countAtEnd++;

        missingRange = range;
        ellipsis = rangeEllipsis;
        keptWidth = width;
    }

    var ellipsisWidth = MIN(ellipsis.width, availableWidth),
        textWidth = keptWidth + ellipsisWidth;

    [aFragment replaceGlyphsInRange:missingRange withEllipsis:ellipsis.run width:ellipsisWidth];
    [self _placeTextInGlyphRange:lineRange
                            from:[self _startOfText:textWidth inWidth:availableWidth]
                           width:textWidth
                             top:CGRectGetMinY([aFragment fragmentRect])];
    [aFragment placeGlyphs];
    [aFragment setClipped:ellipsisWidth < ellipsis.width];
}

/* @ignore
    Returns an ellipsis with the attributes of the character that it replaces, and its width.
*/
- (JSObject)_ellipsisForGlyphAtIndex:(unsigned)anIndex
{
    var run = [[_CPTextRun alloc] initWithString:CPTypesetterEllipsis
                                           range:CPMakeRange(anIndex, 1)
                                      attributes:[_textStorage attributesAtIndex:anIndex effectiveRange:nil]
                                     textStorage:_textStorage];

    return {run: run, width: [CPTypesetterEllipsis _widthWithFont:[run font] spacing:[run spacing]]};
}

@end
