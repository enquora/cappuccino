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

@global CPBaselineOffsetAttributeName
@global CPSuperscriptAttributeName

// forward declare these classes for type matching
@class CPLayoutManager
@class CPTextContainer
@class CPTextView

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

@implementation CPSimpleTypesetter : CPTypesetter
{
    CPLayoutManager     _layoutManager          @accessors(property=layoutManager);
    CPTextContainer     _currentTextContainer   @accessors(property=currentTextContainer);
    CPTextStorage       _textStorage;

    CPRange             _attributesRange;
    CPDictionary        _currentAttributes;
    CPParagraphStyle    _currentParagraph;

    float               _lineHeight;
    float               _lineBase;
    float               _lineWidth;
    CPLineBreakMode     _lineBreakMode;
    BOOL                _isLineTooLong;     // for a line that does not break, if it reaches past the margin

    unsigned            _indexOfCurrentContainer;

    CPArray             _lineFragments;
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
    Returns the end of the character that begins at anIndex. Most emoji, and a letter with a separate accent,
    take up several indexes.

    Only a short part of the text is searched, because the browser copies the string in which it looks for a
    character. The part has to include the next character, which could belong to this one.
*/
- (unsigned)_endOfCharacterAtIndex:(unsigned)anIndex
{
    var string = [_textStorage string],
        partLength = 16,
        part,
        length;

    do
    {
        partLength *= 2;
        part = string.substr(anIndex, partLength);
        length = [part rangeOfComposedCharacterSequenceAtIndex:0].length;
    }
    while (length >= partLength - 1 && part.length === partLength);

    return anIndex + length;
}

- (BOOL)_flushRange:(CPRange)lineRange
         lineOrigin:(CGPoint)lineOrigin
   currentContainer:(CPTextContainer)aContainer
       advancements:(CPArray)advancements
          lineCount:(unsigned)lineCount
           sameLine:(BOOL)sameLine
        wordWrapped:(BOOL)wordWrapped
        rightMargin:(float)rightMargin
{
    // Line positions are computed inside the line fragment padding. The padding is added here, where
    // the line fragment rectangle is stored, and alignment uses the width inside the padding.
    var padding = [aContainer lineFragmentPadding],
        myX = 0,
        rect = CGRectMake(lineOrigin.x + padding, lineOrigin.y, _lineWidth, _lineHeight);

    // As in Cocoa, text is aligned between the indents, and whitespace at the end of the line hangs
    // outside the alignment: it does not count in the line's visible width.
    var theString = [_textStorage string],
        availableWidth = rightMargin - lineOrigin.x,
        visibleLength = lineRange.length,
        visibleWidth = _lineWidth;

    while (visibleLength > 0)
    {
        var trailingCharCode = theString.charCodeAt(lineRange.location + visibleLength - 1);

        if (trailingCharCode !== 32 && trailingCharCode !== 10 && trailingCharCode !== 13)
            break;

        visibleLength--;
        visibleWidth -= advancements[visibleLength].width;
    }

    [_layoutManager _appendNewLineFragmentInTextContainer:_currentTextContainer forGlyphRange:lineRange];

    var fragment = [_layoutManager._lineFragments lastObject];
    fragment._isLast = !sameLine;
    fragment._isClipped = _isLineTooLong && _lineBreakMode === CPLineBreakByClipping;
    _lineFragments.push(fragment);

    [_layoutManager setLineFragmentRect:rect forGlyphRange:lineRange usedRect:rect];

    switch ([_currentParagraph alignment])
    {
        case CPLeftTextAlignment:
            myX = 0;
            break;

        case CPCenterTextAlignment:
            myX = (availableWidth - visibleWidth) / 2;
            break;

        case CPRightTextAlignment:
            myX = availableWidth - visibleWidth;
            break;

        case CPJustifiedTextAlignment:
            // Only a line that wraps is justified. The last line of a paragraph, and the text
            // before a tab on the same line, stay left aligned, as in Cocoa. The spare width is
            // spread evenly over the spaces inside the visible part of the line. The line fragment
            // draws its spans with the same extra word spacing.
            if (wordWrapped && !sameLine)
            {
                var spaceIndexes = [];

                for (var i = 0; i < visibleLength; i++)
                {
                    var charCode = theString.charCodeAt(lineRange.location + i);

                    if (charCode === 32 || charCode === 160)
                        spaceIndexes.push(i);
                }

                var spaceCount = spaceIndexes.length,
                    extraWidth = spaceCount ? (availableWidth - visibleWidth) / spaceCount : 0.0;

                if (extraWidth > 0.0)
                {
                    for (var i = 0; i < spaceCount; i++)
                        advancements[spaceIndexes[i]].width += extraWidth;

                    fragment._wordSpacing = extraWidth;
                }
            }
            break;
    }

    [_layoutManager setLocation:CGPointMake(myX, _lineBase) forStartOfGlyphRange:lineRange];
    [_layoutManager _setAdvancements:advancements forGlyphRange:lineRange];

    // fix the _lineFragments when fontsizes differ
    var l = _lineFragments.length;

    for (var i = 0 ; i < l ; i++)
        [_lineFragments[i] _adjustForHeight:_lineHeight];

    if (!sameLine)
        [self _truncateLineAtRightMargin:rightMargin];

    if (!lineCount)  // do not rescue on first line
        return NO;

    // Only a complete line shows whether an ellipsis is needed, and where. Its first fragments can still change.
    if (sameLine && [self _truncatesLine])
        return NO;

    return ([_layoutManager _rescuingInvalidFragmentsWasPossibleForGlyphRange:lineRange]);
}

/* @ignore
    Returns whether the current line shows an ellipsis if it is too long.
*/
- (BOOL)_truncatesLine
{
    return _lineBreakMode === CPLineBreakByTruncatingHead || _lineBreakMode === CPLineBreakByTruncatingTail || _lineBreakMode === CPLineBreakByTruncatingMiddle;
}

/* @ignore
    Shortens the current line to the room up to the margin, if it is too long and its line break mode shows an
    ellipsis. The line is complete, and _lineFragments holds all of its text.

    As many characters stay as fit beside the ellipsis: those at the end, those at the beginning, or the same
    number at both ends. The beginning then keeps the odd one, as in a cell. The line end is never missing.
    If there is no room for the whole ellipsis, it is cut off at the margin.
*/
- (void)_truncateLineAtRightMargin:(float)rightMargin
{
    if (!_isLineTooLong || ![self _truncatesLine])
        return;

    var count = _lineFragments.length,
        firstFragment = _lineFragments[0],
        lineStart = firstFragment._range.location,
        lineEnd = CPMaxRange(_lineFragments[count - 1]._range),
        x = CGRectGetMinX(firstFragment._fragmentRect),
        availableWidth = MAX(0.0, rightMargin + [_currentTextContainer lineFragmentPadding] - x),
        theString = [_textStorage string],
        lastCharCode = theString.charCodeAt(lineEnd - 1),
        frames = [];

    for (var i = 0; i < count; i++)
        frames = frames.concat([_lineFragments[i] glyphFrames]);

    if (lastCharCode === 10 || lastCharCode === 13)
        lineEnd--;

    var line = theString.substring(lineStart, lineEnd),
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
        glyphOffset = 0.0;

    switch ([_currentParagraph alignment])
    {
        case CPCenterTextAlignment:
            glyphOffset = (availableWidth - keptWidth - ellipsisWidth) / 2.0;
            break;

        case CPRightTextAlignment:
            glyphOffset = availableWidth - keptWidth - ellipsisWidth;
            break;
    }

    for (var i = 0; i < count; i++)
    {
        var fragment = _lineFragments[i];

        [fragment _replaceGlyphsInRange:missingRange withEllipsis:ellipsis.run width:ellipsisWidth];
        [fragment _setOriginX:x glyphOffset:glyphOffset];
        fragment._isClipped = ellipsisWidth < ellipsis.width;

        x = CGRectGetMaxX(fragment._fragmentRect);
    }
}

/* @ignore
    Returns an ellipsis with the attributes of the character that it replaces, and its width.
*/
- (JSObject)_ellipsisForGlyphAtIndex:(unsigned)anIndex
{
    var run = [_lineFragments[0] _runWithString:CPTypesetterEllipsis
                                          range:CPMakeRange(anIndex, 1)
                                     attributes:[_textStorage attributesAtIndex:anIndex effectiveRange:nil]
                                    textStorage:_textStorage];

    return {run: run, width: [CPTypesetterEllipsis sizeWithFont:run.font inWidth:NULL].width};
}

- (void)layoutGlyphsInLayoutManager:(CPLayoutManager)layoutManager
        startingAtGlyphIndex:(unsigned)glyphIndex
        maxNumberOfLineFragments:(unsigned)maxNumLines
        nextGlyphIndex:(UIntegerReference)nextGlyph
{
    var textContainers = [layoutManager textContainers],
        textContainersCount = [textContainers count];

    _layoutManager = layoutManager;
    _textStorage = [_layoutManager textStorage];

    // The text begins in the first container. Later lines continue in the container of the line there.
    _indexOfCurrentContainer = !glyphIndex ? 0 : MAX(0, [textContainers
                                   indexOfObject:[_layoutManager textContainerForGlyphAtIndex:glyphIndex effectiveRange:nil withoutAdditionalLayout:YES]
                                         inRange:CPMakeRange(0, textContainersCount)]);

    _currentTextContainer = textContainers[_indexOfCurrentContainer];

    _attributesRange = CPMakeRange(0, 0);
    _lineHeight = 0;
    _lineBase = 0;
    _lineWidth = 0;
    _lineBreakMode = CPLineBreakByWordWrapping;
    _isLineTooLong = NO;

    // containerSizeWidth is the width inside the line fragment padding at both ends.
    var containerSize = [_currentTextContainer _layoutSize],
        lineFragmentPadding = [_currentTextContainer lineFragmentPadding],
        containerSizeWidth = containerSize.width - 2.0 * lineFragmentPadding,
        containerSizeHeight = containerSize.height,
        lineRange = CPMakeRange(glyphIndex, 0),
        wrapRange = CPMakeRange(0, 0),
        wrapWidth = 0,
        followsAttachment = NO,
        isNewline = NO,
        isTabStop = NO,
        isAttachment = NO,
        isWordWrapped = NO,
        numberOfGlyphs = [_textStorage length],
        leading,
        numLines = 0,
        theString = [_textStorage string],
        lineOrigin,
        ascent,
        descent,
        advancements = [],
        prevRangeWidth = 0,
        measuringRange = CPMakeRange(glyphIndex, 0),
        currentAnchor = 0,
        characterStart = glyphIndex,
        characterEnd = glyphIndex,
        previousLineHeight = 0,
        previousLineBase = 0,
        previousLineWidth = 0,
        currentFont,
        currentFontLineHeight,
        previousFont,
        currentParagraphMinimumLineHeight,
        currentParagraphMaximumLineHeight,
        currentParagraphLineSpacing,
        currentParagraphLineBreakMode;

    // Track physical line starts to prevent overwriting lineOrigin.x in tab segments
    var isStartOfPhysicalLine = YES;

    // Track paragraph indents and margins
    var isFirstLineOfLayout = YES,
        isFirstLineOfParagraph = YES,
        rightMargin = containerSizeWidth;

    if (glyphIndex > 0)
    {
        // Stored line fragment rectangles include the padding, which the layout below does not.
        lineOrigin = CGPointCreateCopy([_layoutManager lineFragmentRectForGlyphAtIndex:glyphIndex effectiveRange:nil].origin);
        lineOrigin.x -= lineFragmentPadding;
    }
    else
        lineOrigin = CGPointMake(0, 0);

    [_layoutManager _removeInvalidLineFragments];

    if (![_textStorage length])
        return;

    // Lines that stay in the first text container count towards its maximum.
    var maximumNumberOfLines = [_currentTextContainer maximumNumberOfLines],
        containerLineBreakMode = [_currentTextContainer lineBreakMode],
        numLinesInContainer = maximumNumberOfLines ? [_layoutManager _numberOfLinesInTextContainer:_currentTextContainer] : 0;

    // The rest of the text has no line, and nothing has changed before it.
    if (maximumNumberOfLines && numLinesInContainer >= maximumNumberOfLines)
        return;

    _lineFragments = [];

    for (; numLines != maxNumLines && glyphIndex < numberOfGlyphs; glyphIndex++)
    {
        // check whether there is any change in the attributes from here on
        if (!CPLocationInRange(glyphIndex, _attributesRange))
        {
            _currentAttributes = [_textStorage attributesAtIndex:glyphIndex effectiveRange:_attributesRange];
            currentFont = [_currentAttributes objectForKey:CPFontAttributeName];
            _currentParagraph = [_currentAttributes objectForKey:CPParagraphStyleAttributeName] || [CPParagraphStyle defaultParagraphStyle];
            currentParagraphMinimumLineHeight = [_currentParagraph minimumLineHeight];
            currentParagraphMaximumLineHeight = [_currentParagraph maximumLineHeight];
            currentParagraphLineSpacing = [_currentParagraph lineSpacing];
            currentParagraphLineBreakMode = [_currentParagraph lineBreakMode];

            // Recalculate right margin on paragraph style change
            var tailIndent = [_currentParagraph tailIndent];
            if (tailIndent > 0.0)
                rightMargin = tailIndent;
            else if (tailIndent < 0.0)
                rightMargin = containerSizeWidth + tailIndent;
            else
                rightMargin = containerSizeWidth;

            // If we are at the start of a physical line, we update lineOrigin.x
            if (isStartOfPhysicalLine)
            {
                if (glyphIndex > 0)
                {
                    var prevChar = theString.charCodeAt(glyphIndex - 1);
                    isFirstLineOfParagraph = (prevChar === 10 || prevChar === 13);
                }
                else
                {
                    isFirstLineOfParagraph = YES;
                }
                lineOrigin.x = isFirstLineOfParagraph ? [_currentParagraph firstLineHeadIndent] : [_currentParagraph headIndent];
                isFirstLineOfLayout = NO;
            }

            // Handle the layout's very first line indentation
            if (isFirstLineOfLayout)
            {
                if (glyphIndex > 0)
                {
                    var prevChar = theString.charCodeAt(glyphIndex - 1);
                    isFirstLineOfParagraph = (prevChar === 10 || prevChar === 13);
                }
                else
                {
                    isFirstLineOfParagraph = YES;
                }
                lineOrigin.x = isFirstLineOfParagraph ? [_currentParagraph firstLineHeadIndent] : [_currentParagraph headIndent];
                isFirstLineOfLayout = NO;
            }

            if (!currentFont)
                currentFont = [_textStorage font] || [CPFont systemFontOfSize:12.0];

            // Safely retrieve and validate CPBaselineOffsetAttributeName
            var baselineOffset = [_currentAttributes objectForKey:CPBaselineOffsetAttributeName];
            if (baselineOffset === nil || baselineOffset === undefined || typeof baselineOffset !== "number")
                baselineOffset = 0.0;

            // Safely retrieve and validate CPSuperscriptAttributeName
            var superscript = [_currentAttributes objectForKey:CPSuperscriptAttributeName];
            if (superscript === nil || superscript === undefined || typeof superscript !== "number")
                superscript = 0;

            if (superscript !== 0)
            {
                var size = [currentFont size],
                    scaledSize = size * 0.65,
                    fontName = [currentFont familyName],
                    isBold = [currentFont isBold],
                    isItalic = [currentFont isItalic];

                currentFont = [CPFont _fontWithName:fontName size:scaledSize bold:isBold italic:isItalic];

                if (baselineOffset === 0.0)
                {
                    if (superscript > 0)
                        baselineOffset = size * 0.35;
                    else
                        baselineOffset = -size * 0.15;
                }
            }

            var fontAscent = [currentFont ascender] || 0.0,
                fontDescent = [currentFont descender] || 0.0;

            ascent = fontAscent + baselineOffset;
            descent = fontDescent + baselineOffset;
            leading = (fontAscent - fontDescent) * 0.2; // FAKE leading

            currentFontLineHeight = ascent - descent + leading;

            if (previousFont !== currentFont)
            {
                measuringRange = CPMakeRange(glyphIndex, 0);
                currentAnchor = prevRangeWidth;
                previousFont = currentFont;
            }

        }

        // The line break mode of a text container is for its last line. Word wrapping, the default, leaves that
        // line to its paragraph.
        var isLastLineInContainer = maximumNumberOfLines && numLinesInContainer === maximumNumberOfLines - 1;

        _lineBreakMode = isLastLineInContainer && containerLineBreakMode !== CPLineBreakByWordWrapping ? containerLineBreakMode : currentParagraphLineBreakMode;

        var currentCharCode = theString.charCodeAt(glyphIndex);

        if (!lineRange.length || glyphIndex >= characterEnd)
        {
            // An attachment has a line fragment of its own, so nothing joins it.
            characterStart = glyphIndex;
            characterEnd = currentCharCode === CPAttachmentCharacter ? glyphIndex + 1 : [self _endOfCharacterAtIndex:glyphIndex];

            // The line as it is before this character. It keeps this size if it breaks here.
            previousLineHeight = _lineHeight;
            previousLineBase = _lineBase;
            previousLineWidth = prevRangeWidth;
        }

        /*
            2026-12-25: Problem: a line that broke at characters could end inside an emoji, or between a letter and
            its separate accent. Both lines then showed broken characters. Cause: each index was compared with the
            margin. Now only the last index of a character is. Until then the browser measures a part of an emoji,
            which can be wider than the whole. In Core Text, CTTypesetterSuggestClusterBreak() also keeps such
            characters whole.
        */
        var isEndOfCharacter = glyphIndex === characterEnd - 1;

        // Clean bounds logic to prevent NaN and layout calculation overhead
        var currentAscent = (ascent === undefined || isNaN(ascent)) ? 0.0 : ascent,
            currentLineHeight = (currentFontLineHeight === undefined || isNaN(currentFontLineHeight)) ? 12.0 : currentFontLineHeight;

        if (currentLineHeight > _lineHeight)
            _lineHeight = currentLineHeight;

        if (currentAscent > _lineBase)
            _lineBase = currentAscent;

        lineRange.length++;
        measuringRange.length++;

        // We are processing characters, so we are no longer at the start of a physical line
        isStartOfPhysicalLine = NO;

        // Text past the end of a clipped line takes no room, so it is not measured. It can be very long.
        var clipsLine = _lineBreakMode === CPLineBreakByClipping,
            truncatesLine = [self _truncatesLine],
            rangeWidth = clipsLine && _isLineTooLong ? prevRangeWidth : [theString.substr(measuringRange.location, measuringRange.length) sizeWithFont:currentFont inWidth:NULL].width + currentAnchor;

        switch (currentCharCode)
        {
            case CPAttachmentCharacter:
            {
                // _lineFragments holds the fragments already stored for this physical line, for
                // example those of a list item's marker, which ends with a tab.
                var attributes = [_textStorage attributesAtIndex:glyphIndex effectiveRange:nil],
                    attachment = [attributes objectForKey:CPAttachmentAttributeName],
                    isFirstOnLine = !_lineFragments.length && lineRange.length === 1;

                /*
                    2026-12-23: AppKit asks an attachment for its bounds during layout, and gives
                    it the proposed line fragment (NSTextAttachmentContainer,
                    -attachmentBoundsForTextContainer:proposedLineFragment:glyphPosition:characterIndex:).
                    An image was fitted to the text container before layout, without the
                    paragraph's indents, so in an indented paragraph it was wider than its line.
                    Only the typesetter knows the line. An image that is not first on its line can
                    still move to a line of its own, which starts at the head indent, so it may be
                    as wide as the larger of the two.
                */
                if ([attachment isKindOfClass:[CPTextAttachment class]])
                {
                    var attachmentStart = lineOrigin.x + prevRangeWidth;

                    if (!isFirstOnLine)
                        attachmentStart = MIN(attachmentStart, [_currentParagraph headIndent]);

                    [attachment _setMaximumWidth:MAX(1.0, rightMargin - attachmentStart)];
                }

                var view = [attributes objectForKey:_CPAttachmentView],
                    viewSize = view ? view._frame.size : CGSizeMake(0, 0);

                rangeWidth = prevRangeWidth + viewSize.width; // undo sizing of dummy character

                isAttachment = YES;
                wrapRange = CPMakeRange(lineRange.location, lineRange.length - 1); // wrap before image

                /*
                    2026-12-23: A line can break before an attachment and after it (Unicode
                    Standard Annex #14, class CB). A break before an attachment that is first on
                    its line leaves that line empty, and the next line starts in the same way. The
                    attachment stayed on its line only if it was wider than the text container. One
                    that was narrower than the container, but wider than the room between the
                    indents, moved from line to line without end, and the browser stopped
                    responding. An attachment that is first on its line now always stays there, so
                    each line takes at least one character. It is clipped if it is too wide, as in
                    AppKit.
                */
                if (isFirstOnLine)
                    wrapRange.length++;

                wrapWidth = rangeWidth;
                wrapRange._height = _lineHeight;
                wrapRange._base = _lineBase;

                if (viewSize.height > _lineBase)
                    _lineBase = viewSize.height;

                if (viewSize.height > _lineHeight)
                    _lineHeight = viewSize.height - descent + leading;

                // An attachment that is first on its line stays there even if it is too wide, so a
                // break there keeps the line's height and baseline with the attachment's size applied.
                // Otherwise the attachment would be placed on the baseline of the text before it,
                // and drawn above its line.
                if (CPMaxRange(wrapRange) === CPMaxRange(lineRange))
                {
                    wrapRange._height = _lineHeight;
                    wrapRange._base = _lineBase;
                }

                ascent = viewSize.height;
                break;
            }
            case 9: // '\t'
            {
                // Measure against the actual text position before the tab stop
                var nextTab = [self textTabForWidth:prevRangeWidth + lineOrigin.x writingDirection:0];

                isTabStop = YES;

                if (nextTab)
                {
                    // Look-ahead to measure the width of the incoming text segment for alignment
                    var nextSegmentWidth = 0.0,
                        tempIndex = glyphIndex + 1,
                        segmentString = "";

                    while (tempIndex < numberOfGlyphs)
                    {
                        var nextCharCode = theString.charCodeAt(tempIndex);
                        if (nextCharCode === 9 || nextCharCode === 10 || nextCharCode === 13)
                            break;
                        segmentString += theString.charAt(tempIndex);
                        tempIndex++;
                    }

                    if (segmentString.length > 0)
                        nextSegmentWidth = [segmentString sizeWithFont:currentFont inWidth:NULL].width;

                    var tabLocation = [nextTab location],
                        tabAlignment = [nextTab alignment];

                    // Mathematically offset the tab character's right boundary
                    if ([nextTab tabStopType] === CPDecimalTabStopType)
                    {
                        // As in Cocoa, the first decimal separator of the user's locale starts at the stop.
                        // A segment without one ends at the stop, like a right tab.
                        var separatorIndex = segmentString.indexOf(_CPTypesetterDecimalSeparator()),
                            widthBeforeSeparator = separatorIndex === -1 ? nextSegmentWidth : [segmentString.substring(0, separatorIndex) sizeWithFont:currentFont inWidth:NULL].width;

                        rangeWidth = (tabLocation - widthBeforeSeparator) - lineOrigin.x;
                    }
                    else if (tabAlignment === CPCenterTextAlignment)
                    {
                        rangeWidth = (tabLocation - nextSegmentWidth / 2.0) - lineOrigin.x;
                    }
                    else if (tabAlignment === CPRightTextAlignment)
                    {
                        rangeWidth = (tabLocation - nextSegmentWidth) - lineOrigin.x;
                    }
                    else // Left align tab stop
                    {
                        rangeWidth = tabLocation - lineOrigin.x;
                    }

                    // Enforce a minimum safety spacer width to avoid character overlapping
                    var minRangeWidth = prevRangeWidth + 5.0;
                    if (rangeWidth < minRangeWidth)
                        rangeWidth = minRangeWidth;
                }
                else
                {
                    rangeWidth = prevRangeWidth + 28.0; // standard fallback spacer
                }
                break;
            }
            case 32: // ' '
                // A space with a separate accent is one character, and the line does not break inside it.
                if (!isEndOfCharacter)
                    break;

                wrapRange = CPMakeRangeCopy(lineRange);
                wrapWidth = rangeWidth;
                wrapRange._height = _lineHeight;
                wrapRange._base = _lineBase;
                
                if (theString.charCodeAt(glyphIndex + 1) !== 32)
                {
                    currentAnchor = rangeWidth;
                    measuringRange = CPMakeRange(glyphIndex + 1, 0);
                }
                
                break;

            case 10:
            case 13:
                isNewline = YES;
        }

        // A clipped line goes on to the end of its paragraph, but is no wider than the room up to the margin. The
        // character at the margin has the width that is left, and the characters after it have none.
        if (clipsLine && isEndOfCharacter && lineOrigin.x + rangeWidth > rightMargin)
        {
            rangeWidth = MAX(0.0, rightMargin - lineOrigin.x);
            _isLineTooLong = YES;
        }

        // A line with an ellipsis also goes on to the end of its paragraph. It is shortened when it is complete.
        if (truncatesLine && isEndOfCharacter)
        {
            if (!isNewline)
                _isLineTooLong = lineOrigin.x + rangeWidth > rightMargin;

            // Text without spaces is measured in parts that are about as long as a line, because it can be very long.
            if (rangeWidth - currentAnchor > containerSizeWidth)
            {
                measuringRange = CPMakeRange(glyphIndex + 1, 0);
                currentAnchor = rangeWidth;
            }
        }

        /*
            2026-12-25: Problem: a press on an emoji could put the insertion point inside it. Cause: each index had
            the width that the text gained when the browser measured it with this index. Now the first index of a
            character has its whole width, and the others have none, like the null glyphs of AppKit.
        */
        advancements.push({width: 0.0, height: ascent, descent: descent});
        advancements[characterStart - lineRange.location].width += rangeWidth - prevRangeWidth;
        prevRangeWidth = _lineWidth = rangeWidth;

        // Wrap lines against the tail indent (rightMargin) instead of container boundaries
        if (isEndOfCharacter && !clipsLine && !truncatesLine && lineOrigin.x + rangeWidth > rightMargin)
        {
            // An attachment is placed in the same way in both wrapping modes, see above.
            var breaksAtCharacter = _lineBreakMode === CPLineBreakByCharWrapping && !isAttachment;

            /*
                2026-12-23: The first letter after an image that filled its line could not be seen.
                The typesetter knew no place to break after an attachment, so the first letter that
                did not fit stayed on the line, outside the margin, and the next line began with
                the letter after it. The line now breaks after the attachment, and the word moves
                down as a whole. wrapRange is empty then: the line holds nothing more.
            */
            if ((wrapWidth || followsAttachment) && !breaksAtCharacter)
            {
                lineRange   = wrapRange;
               _lineWidth   = wrapWidth;
               _lineHeight  = wrapRange._height;
               _lineBase    = wrapRange._base;
            }

            /*
                2026-12-24: Problem: if a word was longer than its line, the last letter on the line stood
                outside the margin. Cause: the line broke after the first character that does not fit, not
                before it. The first character on a line stays there, so that each line takes at least one.
            */
            else if (!isNewline && !isAttachment && (breaksAtCharacter || !isTabStop) && (characterStart > lineRange.location || _lineFragments.length))
            {
                lineRange.length = characterStart - lineRange.location;
               _lineWidth   = previousLineWidth;
               _lineHeight  = previousLineHeight;
               _lineBase    = previousLineBase;
            }

            /*
                2026-12-24: Problem: the range of the characters in a rectangle could go on into the next line,
                and the rectangle around characters on two lines could be too wide. Cause: the characters that
                move to the next line had been measured, and their widths stayed with this line.
            */
            advancements.length = lineRange.length;

            isNewline = YES;
            isWordWrapped = YES;
            glyphIndex = CPMaxRange(lineRange) - 1;
        }

        if (isNewline || isTabStop || isAttachment)
        {
            if ([self _flushRange:lineRange lineOrigin:lineOrigin currentContainer:_currentTextContainer advancements:advancements lineCount:numLines sameLine:!isNewline wordWrapped:isWordWrapped rightMargin:rightMargin])
                return;

            if (isTabStop || isAttachment)
               lineOrigin.x += rangeWidth;

            // Whether an attachment on this line stands directly before the text that follows.
            followsAttachment = isAttachment && !isNewline;

            if (isNewline)
            {
                if (currentParagraphMinimumLineHeight && currentParagraphMinimumLineHeight > _lineHeight)
                    _lineHeight = currentParagraphMinimumLineHeight;

                if (currentParagraphMaximumLineHeight && currentParagraphMaximumLineHeight < _lineHeight)
                    _lineHeight = currentParagraphMaximumLineHeight;

                lineOrigin.y += _lineHeight;

                if (currentParagraphLineSpacing)
                    lineOrigin.y += currentParagraphLineSpacing;

                numLinesInContainer++;

                var hasMaximumNumberOfLines = maximumNumberOfLines && numLinesInContainer >= maximumNumberOfLines;

                if ((hasMaximumNumberOfLines || lineOrigin.y > containerSizeHeight) && _indexOfCurrentContainer < textContainersCount - 1)
                {
                    _currentTextContainer = textContainers[++_indexOfCurrentContainer];
                    containerSize = [_currentTextContainer _layoutSize];
                    lineFragmentPadding = [_currentTextContainer lineFragmentPadding];
                    containerSizeWidth = containerSize.width - 2.0 * lineFragmentPadding;
                    containerSizeHeight = containerSize.height;
                    maximumNumberOfLines = [_currentTextContainer maximumNumberOfLines];
                    containerLineBreakMode = [_currentTextContainer lineBreakMode];
                    numLinesInContainer = 0;
                }
                else if (hasMaximumNumberOfLines)
                {
                    // The last text container is full. The text ends here, without an empty line after it.
                    [_layoutManager setExtraLineFragmentRect:CGRectMakeZero() usedRect:CGRectMakeZero() textContainer:nil];
                    return;
                }

                isFirstLineOfParagraph = !isWordWrapped;
                lineOrigin.x = isFirstLineOfParagraph ? [_currentParagraph firstLineHeadIndent] : [_currentParagraph headIndent];

                numLines++;
                isNewline = NO;
                _isLineTooLong = NO;
                _lineFragments = [];
                _lineHeight    = 0;
                _lineBase      = 0;
                isStartOfPhysicalLine = YES;
            }

            isTabStop       = NO;
            isAttachment    = NO;
            isWordWrapped   = NO;
            _lineWidth      = 0;
            advancements    = [];
            currentAnchor   = 0;
            prevRangeWidth  = 0;
            lineRange       = CPMakeRange(glyphIndex + 1, 0);
            measuringRange  = CPMakeRange(glyphIndex + 1, 0);
            wrapWidth       = 0;

            // A break before the next character leaves the line as high as it is now.
            wrapRange         = CPMakeRange(glyphIndex + 1, 0);
            wrapRange._height = _lineHeight;
            wrapRange._base   = _lineBase;
        }
    }

    // Flush remaining characters
    if (lineRange.length)
        [self _flushRange:lineRange lineOrigin:lineOrigin currentContainer:_currentTextContainer advancements:advancements lineCount:numLines sameLine:NO wordWrapped:NO rightMargin:rightMargin];

    // A text that ends with a tab or an attachment has no characters left, but its last line ends here as well.
    else
        [self _truncateLineAtRightMargin:rightMargin];

    // The empty line after the text starts inside the padding, and at least 1 point in, so the insertion point stays visible.
    var rect = CGRectMake(MAX(1.0, lineFragmentPadding), lineOrigin.y - descent, containerSizeWidth, currentFontLineHeight);
    [_layoutManager setExtraLineFragmentRect:rect usedRect:rect textContainer:_currentTextContainer];

    var fragment = [_layoutManager._lineFragments lastObject];

    if (fragment)
        fragment._isLast = YES;
}

@end
