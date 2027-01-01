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

@import "CGGeometry.j"
@import "CPFont.j"
@import "CPParagraphStyle.j"
@import "CPText.j"
@import "CPTextAttachment.j"
@import "CPTextStorage.j"
@import "_CPControlCharacters.j"
@import "_CPTextRun.j"
@import "_CPTypesetterLayout.j"
@import "_CPTypesetterLine.j"
@import "_CPTypesetterLineBreaker.j"
@import "_CPTypesetterParagraph.j"

// forward declare these classes for type matching
@class CPLayoutManager
@class CPTextContainer

/*
    CPTypesetterControlCharacterAction
*/
CPTypesetterZeroAdvancementAction = 1 << 0;
CPTypesetterWhitespaceAction      = 1 << 1;
CPSTypesetterHorizontalTabAction  = 1 << 2;
CPTypesetterLineBreakAction       = 1 << 3;
CPTypesetterParagraphBreakAction  = 1 << 4;
CPTypesetterContainerBreakAction  = 1 << 5;

var CPSystemTypesetterFactory,
    _sharedSimpleTypesetter;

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

/*!
    Returns what the typesetter does with a control character, such as a tab or a line feed, in the text that it lays
    out. Returns \c CPTypesetterZeroAdvancementAction for any other character, and while it lays out no text.

    The typesetter sends this message for each control character. A subclass can override it to give a character
    another action.
    @param charIndex the index of the character
*/
- (CPTypesetterControlCharacterAction)actionForControlCharacterAtIndex:(unsigned)charIndex
{
    var string = [[[self layoutManager] textStorage] string] || @"";

    return _CPDefaultActionForControlCharacter(string.charCodeAt(charIndex));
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

/*!
    Returns the attributes used to lay out the extra line fragment, the empty line in an empty document or after a
    trailing line terminator. These are the typing attributes of the text view if its insertion point is at the end of
    the text, and otherwise the attributes of the last character.
*/
- (CPDictionary)attributesForExtraLineFragment
{
    var textView = [[self currentTextContainer] textView],
        textStorage = [[self layoutManager] textStorage],
        length = [textStorage length];

    if (textView)
        return [[textView _attributesForExtraLineFragment] copy];

    return length ? [[textStorage attributesAtIndex:length - 1 effectiveRange:nil] copy] : @{};
}

/*!
    Lays out the paragraphs that contain the characters of a range, and stores the lines in the layout manager. The
    layout manager sends this message whenever text needs a layout.

    This class lays out the text with
    \c -layoutGlyphsInLayoutManager:startingAtGlyphIndex:maxNumberOfLineFragments:nextGlyphIndex:, which a direct
    subclass has to implement. The layout then goes on to the end of the text.
    @param characterRange the range of the characters
    @param layoutManager the layout manager
    @param maxNumLines the number of lines after which the layout stops, or -1 if there is no limit
    @return the range of the characters that were laid out
*/
- (CPRange)layoutCharactersInRange:(CPRange)characterRange
                  forLayoutManager:(CPLayoutManager)layoutManager
      maximumNumberOfLineFragments:(unsigned)maxNumLines
{
    var start = [[layoutManager textStorage] _paragraphRangeForIndex:characterRange.location].location,
        nextIndex = start;

    [self layoutGlyphsInLayoutManager:layoutManager
                 startingAtGlyphIndex:start
             maxNumberOfLineFragments:maxNumLines
                       nextGlyphIndex:@ref(nextIndex)];

    return CPMakeRange(start, nextIndex - start);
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
    Lays out text paragraph by paragraph, filling each line with as much text as
    fits. A layout pass sends these messages:

    -layoutCharactersInRange:forLayoutManager:maximumNumberOfLineFragments:
        -layoutParagraphAtPoint:                for each paragraph
            -beginParagraph
            -beginLineWithGlyphAtIndex:         for each line
            -endLineWithGlyphRange:
            -endParagraph

    Layout managers share this typesetter by default, so per-pass state belongs in
    _CPTypesetterLayout.
*/
@implementation CPSimpleTypesetter : CPTypesetter
{
    _CPTypesetterLayout _layout;    // nil except during a layout
}


// MARK: -
// MARK: Class methods

+ (id)sharedInstance
{
    if (!_sharedSimpleTypesetter)
        _sharedSimpleTypesetter = [[CPSimpleTypesetter alloc] init];

    return _sharedSimpleTypesetter;
}

// MARK: -
// MARK: The layout in progress

/*!
    Returns the layout manager whose text the typesetter lays out, or \c nil if there is no layout in progress.
*/
- (CPLayoutManager)layoutManager
{
    return [_layout layoutManager];
}

/*!
    Returns the text container of the line that the typesetter lays out, or \c nil if there is no layout in progress.
*/
- (CPTextContainer)currentTextContainer
{
    return [_layout textContainer];
}

/*!
    Returns the text containers of the layout manager whose text the typesetter lays out, or \c nil if there is no
    layout in progress.
*/
- (CPArray)textContainers
{
    return [[self layoutManager] textContainers];
}

// MARK: -
// MARK: Layout

/*!
    Lays out the paragraphs that contain the characters of a range, and stores the lines in the layout manager. The
    layout ends earlier if the text containers have no more room.
    @param characterRange the range of the characters
    @param layoutManager the layout manager
    @param maxNumLines the number of lines after which no other paragraph is laid out, or -1 if there is no limit
    @return the range of the characters that were laid out
*/
- (CPRange)layoutCharactersInRange:(CPRange)characterRange
                  forLayoutManager:(CPLayoutManager)layoutManager
      maximumNumberOfLineFragments:(unsigned)maxNumLines
{
    var laidOutRange = nil;

    [self _layOutTextOfLayoutManager:layoutManager usingFunction:function()
    {
        var start = [_CPTypesetterParagraph startOfParagraphAtIndex:characterRange.location
                                                      inTextStorage:[_layout textStorage]
                                                         typesetter:self],
            end = CPMaxRange(characterRange);

        [_layout startAtGlyphIndex:start maximumNumberOfLines:-1 typesetter:self];

        while ([_layout hasNextLine] && [_layout nextGlyphIndex] < end && (maxNumLines < 0 || [_layout numberOfLines] < maxNumLines))
            [self layoutParagraphAtPoint:CGPointMake(0.0, [_layout top])];

        laidOutRange = CPMakeRange(start, [_layout nextGlyphIndex] - start);
    }];

    return laidOutRange;
}

/*!
    Lays out the text from a glyph on, and stores the lines in the layout manager.
    @param layoutManager the layout manager
    @param glyphIndex the glyph to begin with. It has to be the first one of a line.
    @param maxNumLines the number of lines after which the layout stops, or -1 if there is no limit
    @param nextGlyph returns the index of the next glyph that has to be laid out. May be \c nil.
*/
- (void)layoutGlyphsInLayoutManager:(CPLayoutManager)layoutManager
        startingAtGlyphIndex:(unsigned)glyphIndex
        maxNumberOfLineFragments:(unsigned)maxNumLines
        nextGlyphIndex:(UIntegerReference)nextGlyph
{
    [self _layOutTextOfLayoutManager:layoutManager usingFunction:function()
    {
        [_layout startAtGlyphIndex:glyphIndex maximumNumberOfLines:maxNumLines typesetter:self];

        while ([_layout hasNextLine])
            [self layoutParagraphAtPoint:CGPointMake(0.0, [_layout top])];

        if (nextGlyph)
            @deref(nextGlyph) = [_layout nextGlyphIndex];
    }];
}

- (void)_layOutTextOfLayoutManager:(CPLayoutManager)aLayoutManager usingFunction:(Function)aFunction
{
    var interruptedLayout = _layout;

    _layout = [[_CPTypesetterLayout alloc] initWithLayoutManager:aLayoutManager];

    try
    {
        aFunction();

        if ([_layout hasExtraLineFragment])
            [self _layOutExtraLineFragment];
    }
    finally
    {
        _layout = interruptedLayout;
    }
}

/*!
    Lays out the lines of a paragraph, from the glyph after the last line on.
    @param lineFragmentOrigin the upper left corner of the first line. Returns the origin of the next one.
    @return the index of the next glyph. It is in the same paragraph if the layout ends there.
*/
- (unsigned)layoutParagraphAtPoint:(CGPoint)lineFragmentOrigin
{
    [_layout setTop:lineFragmentOrigin.y];
    [self beginParagraph];

    var paragraph = [_layout paragraph],
        lineBreaker = [[_CPTypesetterLineBreaker alloc] initWithParagraph:paragraph typesetter:self];

    while ([_layout hasNextLine] && [_layout nextGlyphIndex] < CPMaxRange([paragraph range]))
    {
        var lineStart = [_layout nextGlyphIndex];

        [self beginLineWithGlyphAtIndex:lineStart];
        [self endLineWithGlyphRange:[lineBreaker rangeOfLineStartingAtIndex:lineStart
                                                              leadingIndent:[_layout leadingIndent]
                                                             trailingMargin:[_layout trailingMargin]
                                                              lineBreakMode:[_layout lineBreakMode]]];
    }

    [self endParagraph];

    lineFragmentOrigin.y = [_layout top];

    return [_layout nextGlyphIndex];
}

/*!
    Prepares the layout of the paragraph that contains the next glyph.
*/
- (void)beginParagraph
{
    [_layout beginParagraphWithTypesetter:self];
}

/*!
    Concludes the layout of a paragraph. This class has nothing to do here, but a subclass can override the method.
*/
- (void)endParagraph
{
}

/*!
    Begins a line. This class has nothing to do here, but a subclass can override the method.
    @param glyphIndex the index of the first glyph of the line
*/
- (void)beginLineWithGlyphAtIndex:(unsigned)glyphIndex
{
}

/*!
    Places a complete line, stores it in the layout manager, and moves on to the next one.
    @param lineGlyphRange the range of its glyphs. It begins with the glyph of the last
    \c -beginLineWithGlyphAtIndex: message.
*/
- (void)endLineWithGlyphRange:(CPRange)lineGlyphRange
{
    [_layout addLine:[[_CPTypesetterLine alloc] initWithRange:lineGlyphRange layout:_layout typesetter:self]];
}

- (void)_layOutExtraLineFragment
{
    [_layout beginParagraphWithTypesetter:self];

    var line = [[_CPTypesetterLine alloc] initWithRange:CPMakeRange([_layout nextGlyphIndex], 0) layout:_layout typesetter:self];

    [line storeInLayoutManager:[_layout layoutManager]];
}

// MARK: -
// MARK: Line spacing and paragraph spacing

/*!
    Returns the space below the text of a line. It is a part of the rectangle of the line and of its used rectangle.

    The typesetter sends this message and the two below when it stores a line. A subclass can override them to give the
    lines another spacing than that of their paragraph style.
    @param glyphIndex the index of the last glyph of the line, or the number of glyphs for the extra line fragment
    @param rect the rectangle of the line without any spacing
*/
- (float)lineSpacingAfterGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect
{
    return [[_layout paragraphStyle] lineSpacing] || 0.0;
}

/*!
    Returns the space before a paragraph. It is a part of the rectangle of the first line, but not of its used
    rectangle. This space separates a paragraph from the one above it. A paragraph at the top of a text container has
    none, and the typesetter does not send this message for it.
    @param glyphIndex the index of the first glyph of the paragraph, or the number of glyphs for the extra line fragment
    @param rect the rectangle of the first line without any spacing
*/
- (float)paragraphSpacingBeforeGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect
{
    return [[_layout paragraphStyle] paragraphSpacingBefore] || 0.0;
}

/*!
    Returns the space after a paragraph. It is a part of the rectangle of the last line, but not of its used rectangle.
    If the text does not end with a paragraph separator, no paragraph follows the last one, and the typesetter does not
    send this message for it.
    @param glyphIndex the index of the last glyph of the paragraph, which is its paragraph separator
    @param rect the rectangle of the last line without any spacing
*/
- (float)paragraphSpacingAfterGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect
{
    return [[_layout paragraphStyle] paragraphSpacing] || 0.0;
}

// MARK: -
// MARK: Tabs and attachments

/*
    Returns the first tab stop past aWidth, the tab's distance from the leading
    margin. Past the paragraph style's last tab stop, returns a left tab stop at
    the next multiple of its default tab interval, or nil without a positive
    interval.
*/
- (CPTextTab)textTabForWidth:(double)aWidth writingDirection:(CPWritingDirection)direction
{
    var paragraphStyle = [_layout paragraphStyle],
        tabStops = [paragraphStyle tabStops],
        interval = [paragraphStyle defaultTabInterval];

    for (var i = 0, count = [tabStops count]; i < count; i++)
    {
        if ([tabStops[i] location] > aWidth)
            return tabStops[i];
    }

    if (!(interval > 0.0))
        return nil;

    return [[CPTextTab alloc] initWithType:CPLeftTabStopType location:(FLOOR(aWidth / interval) + 1) * interval];
}

/*
    Returns the rectangle an attachment occupies, relative to its glyph position
    on the baseline. Converts aPosition, measured from the leading margin, to
    line fragment coordinates, whose x axis points right in either writing
    direction.
*/
- (CGRect)_boundsForGlyphAtIndex:(unsigned)anIndex atPosition:(float)aPosition
{
    var attributes = [[_layout textStorage] attributesAtIndex:anIndex effectiveRange:nil],
        attachment = [attributes objectForKey:CPAttachmentAttributeName];

    if (![attachment isKindOfClass:[CPTextAttachment class]])
    {
        var size = [[attributes objectForKey:_CPAttachmentView] frameSize] || CGSizeMakeZero();

        return CGRectMake(0.0, 0.0, size.width, size.height);
    }

    var textContainer = [_layout textContainer],
        metrics = [_CPTypesetterLine metricsForAttributes:attributes textStorage:[_layout textStorage]],
        lineRect = CGRectMake(0.0, [_layout top], [textContainer _layoutSize].width, metrics.ascent + metrics.depth),
        x = [textContainer lineFragmentPadding] + aPosition;

    if ([[_layout paragraph] writingDirection] === CPWritingDirectionRightToLeft)
        x = CGRectGetWidth(lineRect) - x;

    return [attachment attachmentBoundsForTextContainer:textContainer
                                   proposedLineFragment:lineRect
                                          glyphPosition:CGPointMake(x, metrics.ascent)
                                         characterIndex:anIndex];
}

@end
