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

@global _CPReturnRangeByReference

@typedef CPTypesetterControlCharacterAction
CPTypesetterZeroAdvancementAction = 1 << 0;
CPTypesetterWhitespaceAction      = 1 << 1;
CPTypesetterHorizontalTabAction   = 1 << 2;
CPTypesetterLineBreakAction       = 1 << 3;
CPTypesetterParagraphBreakAction  = 1 << 4;
CPTypesetterContainerBreakAction  = 1 << 5;

@typedef CPTypesetterBehavior
CPTypesetterLatestBehavior                  = -1;
CPTypesetterOriginalBehavior                = 0;
CPTypesetterBehavior_10_2_WithCompatibility = 1;
CPTypesetterBehavior_10_2                   = 2;
CPTypesetterBehavior_10_3                   = 3;
CPTypesetterBehavior_10_4                   = 4;

var CPSystemTypesetterFactory,
    _sharedSimpleTypesetter;

/*
    Lets a method return several rectangles, by copying aRect into a rectangle
    passed by the sender, since assigning to the argument would not reach the
    sender. The sender passes nil for a rectangle it does not need.
*/
var returnRectByReference = function(aRect, aReference)
{
    if (!aReference)
        return;

    aReference.origin.x = aRect.origin.x;
    aReference.origin.y = aRect.origin.y;
    aReference.size.width = aRect.size.width;
    aReference.size.height = aRect.size.height;
};

/*
    Lets subclasses and the layout manager's delegate control the layout of lines,
    by making each decision a method of its own, whose default implementation asks
    the delegate first. A subclass therefore replaces the delegate's answer by
    overriding the method, or includes it by sending the message to super.

    Derives all values from the text objects of the layout in progress, since
    layout managers can share a typesetter.
*/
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

/*!
    Returns the shared typesetter. All behaviors have the same layout.
*/
+ (id)sharedSystemTypesetterForBehavior:(CPTypesetterBehavior)aBehavior
{
    return [self sharedSystemTypesetter];
}

+ (CPTypesetterBehavior)defaultTypesetterBehavior
{
    return CPTypesetterLatestBehavior;
}

+ (void)_setSystemTypesetterFactory:(Class)aClass
{
    CPSystemTypesetterFactory = aClass;
}

// MARK: -
// MARK: The layout in progress

/*!
    Returns the layout manager whose text the typesetter lays out, or \c nil if there is no layout in progress. This
    class always returns \c nil. A direct subclass overrides this method, \c -currentTextContainer,
    \c -currentParagraphStyle, \c -paragraphGlyphRange, and \c -paragraphSeparatorGlyphRange, from which the other
    methods derive their results.
*/
- (CPLayoutManager)layoutManager
{
    return nil;
}

/*!
    Returns the text container of the line that the typesetter lays out, or \c nil if there is no layout in progress.
*/
- (CPTextContainer)currentTextContainer
{
    return nil;
}

/*!
    Returns the text containers of the layout manager whose text the typesetter lays out, or \c nil if there is no
    layout in progress.
*/
- (CPArray)textContainers
{
    return [[self layoutManager] textContainers];
}

/*!
    Returns the text that the typesetter lays out, or \c nil if there is no layout in progress.
*/
- (CPAttributedString)attributedString
{
    return [[self layoutManager] textStorage];
}

/*!
    Returns the style of the paragraph that the typesetter lays out, or \c nil if there is no layout in progress.
*/
- (CPParagraphStyle)currentParagraphStyle
{
    return nil;
}

/*!
    Returns the range of the paragraph that the typesetter lays out, without its separator. The range is empty if there
    is no layout in progress.
*/
- (CPRange)paragraphGlyphRange
{
    return CPMakeRange(0, 0);
}

/*!
    Returns the range of the separator that ends the paragraph. The range is empty if the paragraph has no separator, or
    if there is no layout in progress.
*/
- (CPRange)paragraphSeparatorGlyphRange
{
    return CPMakeRange(0, 0);
}

- (CPRange)paragraphCharacterRange
{
    return [self characterRangeForGlyphRange:[self paragraphGlyphRange] actualGlyphRange:nil];
}

- (CPRange)paragraphSeparatorCharacterRange
{
    return [self characterRangeForGlyphRange:[self paragraphSeparatorGlyphRange] actualGlyphRange:nil];
}

// MARK: -
// MARK: Properties of the layout manager and the text container

/*!
    Returns whether lines include the leading of their fonts, the space that a font prescribes between two lines. This
    is a property of the layout manager. A subclass can override the method to lay out all text with or without leading.
*/
- (BOOL)usesFontLeading
{
    var layoutManager = [self layoutManager];

    return !layoutManager || [layoutManager usesFontLeading];
}

/*!
    Sets whether lines include the leading of their fonts, by setting the property of the layout manager. Has no effect
    if there is no layout in progress. See \c -[CPLayoutManager setUsesFontLeading:].
*/
- (void)setUsesFontLeading:(BOOL)flag
{
    [[self layoutManager] setUsesFontLeading:flag];
}

/*!
    Returns the typesetter behavior of the layout manager. It has no effect on the layout.
*/
- (CPTypesetterBehavior)typesetterBehavior
{
    var layoutManager = [self layoutManager];

    return layoutManager ? [layoutManager typesetterBehavior] : [CPTypesetter defaultTypesetterBehavior];
}

- (void)setTypesetterBehavior:(CPTypesetterBehavior)aBehavior
{
    [[self layoutManager] setTypesetterBehavior:aBehavior];
}

/*!
    Returns the line fragment padding of the current text container, or 0 if there is no layout in progress.
*/
- (float)lineFragmentPadding
{
    return [[self currentTextContainer] lineFragmentPadding] || 0.0;
}

/*!
    Sets the line fragment padding of the current text container. Has no effect if there is no layout in progress. The
    text is laid out again after this layout.
*/
- (void)setLineFragmentPadding:(float)aPadding
{
    [[self currentTextContainer] setLineFragmentPadding:aPadding];
}

// MARK: -
// MARK: Control characters

/*!
    Returns what the typesetter does with a control character, such as a tab or a line feed, in the text that it lays
    out. Returns \c CPTypesetterZeroAdvancementAction for any other character, and while it lays out no text.

    The typesetter sends this message for each control character. A subclass can override it to give a character
    another action, and so can the delegate of the layout manager with
    \c -layoutManager:shouldUseAction:forControlCharacterAtIndex:.
    @param charIndex the index of the character
*/
- (CPTypesetterControlCharacterAction)actionForControlCharacterAtIndex:(unsigned)charIndex
{
    var layoutManager = [self layoutManager],
        delegate = [layoutManager delegate],
        string = [[layoutManager textStorage] string] || @"",
        action = _CPDefaultActionForControlCharacter(string.charCodeAt(charIndex));

    if ([delegate respondsToSelector:@selector(layoutManager:shouldUseAction:forControlCharacterAtIndex:)])
        return [delegate layoutManager:layoutManager shouldUseAction:action forControlCharacterAtIndex:charIndex];

    return action;
}

/*!
    Returns a rectangle as wide as a control character with the action \c CPTypesetterWhitespaceAction. Only the width
    of the rectangle has an effect. The default width is 0, unless the delegate of the layout manager determines it.
    @param glyphIndex the index of the glyph
    @param textContainer the text container of the line
    @param proposedRect the rectangle of the line, as high as the character's font
    @param glyphPosition the character's position on the baseline, relative to the origin of proposedRect
    @param charIndex the index of the character
*/
- (CGRect)boundingBoxForControlGlyphAtIndex:(unsigned)glyphIndex
                           forTextContainer:(CPTextContainer)textContainer
                       proposedLineFragment:(CGRect)proposedRect
                              glyphPosition:(CGPoint)glyphPosition
                             characterIndex:(unsigned)charIndex
{
    var layoutManager = [self layoutManager],
        delegate = [layoutManager delegate];

    if ([delegate respondsToSelector:@selector(layoutManager:boundingBoxForControlGlyphAtIndex:forTextContainer:proposedLineFragment:glyphPosition:characterIndex:)])
        return [delegate layoutManager:layoutManager
     boundingBoxForControlGlyphAtIndex:glyphIndex
                      forTextContainer:textContainer
                  proposedLineFragment:proposedRect
                         glyphPosition:glyphPosition
                        characterIndex:charIndex];

    return CGRectMakeZero();
}

// MARK: -
// MARK: Line breaks

/*!
    Returns whether a line that wraps at words can end before a character. The typesetter sends this message for each
    break opportunity in a line that is too long, beginning with the last one that fits, until the answer is \c YES. If
    there is none, the line ends after the last character that fits.

    The default is \c YES, unless the delegate of the layout manager answers.
    @param charIndex the index of the character that would begin the next line
*/
- (BOOL)shouldBreakLineByWordBeforeCharacterAtIndex:(unsigned)charIndex
{
    var layoutManager = [self layoutManager],
        delegate = [layoutManager delegate];

    if ([delegate respondsToSelector:@selector(layoutManager:shouldBreakLineByWordBeforeCharacterAtIndex:)])
        return [delegate layoutManager:layoutManager shouldBreakLineByWordBeforeCharacterAtIndex:charIndex];

    return YES;
}

/*!
    Returns whether a word can be hyphenated before a character. The typesetters of AppKit do not hyphenate, and never
    send this message. It is for a subclass that does.

    The default is \c YES, unless the delegate of the layout manager answers.
    @param charIndex the index of the character that would begin the next line
*/
- (BOOL)shouldBreakLineByHyphenatingBeforeCharacterAtIndex:(unsigned)charIndex
{
    var layoutManager = [self layoutManager],
        delegate = [layoutManager delegate];

    if ([delegate respondsToSelector:@selector(layoutManager:shouldBreakLineByHyphenatingBeforeCharacterAtIndex:)])
        return [delegate layoutManager:layoutManager shouldBreakLineByHyphenatingBeforeCharacterAtIndex:charIndex];

    return YES;
}

// MARK: -
// MARK: Line spacing and paragraph spacing

/*!
    Returns the space below the text of a line. It is a part of the rectangle of the line and of its used rectangle.

    The typesetter sends this message and the two below when it places a line. A subclass can override them to give the
    lines another spacing than that of their paragraph style, and so can the delegate of the layout manager.
    @param glyphIndex the index of the last glyph of the line, or the number of glyphs for the extra line fragment
    @param rect the rectangle of the line without any spacing
*/
- (float)lineSpacingAfterGlyphAtIndex:(unsigned)glyphIndex withProposedLineFragmentRect:(CGRect)rect
{
    var layoutManager = [self layoutManager],
        delegate = [layoutManager delegate];

    if ([delegate respondsToSelector:@selector(layoutManager:lineSpacingAfterGlyphAtIndex:withProposedLineFragmentRect:)])
        return [delegate layoutManager:layoutManager lineSpacingAfterGlyphAtIndex:glyphIndex withProposedLineFragmentRect:rect];

    return [[self currentParagraphStyle] lineSpacing] || 0.0;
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
    var layoutManager = [self layoutManager],
        delegate = [layoutManager delegate];

    if ([delegate respondsToSelector:@selector(layoutManager:paragraphSpacingBeforeGlyphAtIndex:withProposedLineFragmentRect:)])
        return [delegate layoutManager:layoutManager paragraphSpacingBeforeGlyphAtIndex:glyphIndex withProposedLineFragmentRect:rect];

    return [[self currentParagraphStyle] paragraphSpacingBefore] || 0.0;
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
    var layoutManager = [self layoutManager],
        delegate = [layoutManager delegate];

    if ([delegate respondsToSelector:@selector(layoutManager:paragraphSpacingAfterGlyphAtIndex:withProposedLineFragmentRect:)])
        return [delegate layoutManager:layoutManager paragraphSpacingAfterGlyphAtIndex:glyphIndex withProposedLineFragmentRect:rect];

    return [[self currentParagraphStyle] paragraphSpacing] || 0.0;
}

// MARK: -
// MARK: Storing lines

/*!
    Allows a change of a line's place before the typesetter stores the line. The following lines move along with the
    bottom edge of the line fragment rectangle. The typesetter does not send this message for the extra line fragment.

    The default implementation offers the values to the delegate of the layout manager, and adopts the delegate's
    changes if the delegate returns \c YES.
    @param lineRect the line fragment rectangle, which the method can change
    @param glyphRange the range of the line
    @param usedRect the used rectangle, which the method can change
    @param baselineOffset the distance from the top edge of lineRect down to the baseline. Returns the new one.
*/
- (void)willSetLineFragmentRect:(CGRect)lineRect
                  forGlyphRange:(CPRange)glyphRange
                       usedRect:(CGRect)usedRect
                 baselineOffset:(FloatReference)baselineOffset
{
    var layoutManager = [self layoutManager],
        delegate = [layoutManager delegate];

    if (![delegate respondsToSelector:@selector(layoutManager:shouldSetLineFragmentRect:lineFragmentUsedRect:baselineOffset:inTextContainer:forGlyphRange:)])
        return;

    // Protects the line from a delegate that changes its arguments but returns NO.
    var newLineRect = CGRectMakeCopy(lineRect),
        newUsedRect = CGRectMakeCopy(usedRect),
        newBaselineOffset = @deref(baselineOffset);

    if (![delegate layoutManager:layoutManager
       shouldSetLineFragmentRect:newLineRect
            lineFragmentUsedRect:newUsedRect
                  baselineOffset:@ref(newBaselineOffset)
                 inTextContainer:[self currentTextContainer]
                   forGlyphRange:glyphRange])
        return;

    returnRectByReference(newLineRect, lineRect);
    returnRectByReference(newUsedRect, usedRect);
    @deref(baselineOffset) = newBaselineOffset;
}

/*!
    Stores the rectangles of a line in the layout manager. The typesetter sends this message and the three below for
    each line, after \c -willSetLineFragmentRect:forGlyphRange:usedRect:baselineOffset:, which is the place to change
    the rectangles and the baseline.
    @param fragmentRect the line fragment rectangle
    @param glyphRange the range of the line
    @param usedRect the used rectangle
    @param baselineOffset the distance from the top edge of fragmentRect down to the baseline. The same distance is
    stored with \c -setLocation:withAdvancements:forStartOfGlyphRange:.
*/
- (void)setLineFragmentRect:(CGRect)fragmentRect
              forGlyphRange:(CPRange)glyphRange
                   usedRect:(CGRect)usedRect
             baselineOffset:(float)baselineOffset
{
    [[self layoutManager] setLineFragmentRect:fragmentRect forGlyphRange:glyphRange usedRect:usedRect];
}

/*!
    Determines where the glyphs of a line are drawn, by storing the location of the first one and the widths of all.
    @param location the location on the baseline, relative to the origin of the line fragment rectangle
    @param advancements the distance from each glyph to the next one
    @param glyphRange the range of the line
*/
- (void)setLocation:(CGPoint)location withAdvancements:(CPArray)advancements forStartOfGlyphRange:(CPRange)glyphRange
{
    var layoutManager = [self layoutManager];

    [layoutManager setLocation:location forStartOfGlyphRange:glyphRange];
    [layoutManager _setAdvancements:advancements forGlyphRange:glyphRange];
}

/*!
    Leaves a gap in a line in place of glyphs that have a width but nothing to draw. The typesetter sends this message
    for each control character with the action \c CPTypesetterHorizontalTabAction or \c CPTypesetterWhitespaceAction.
    @param flag if \c NO, this method does nothing, since all glyphs of a new line are shown
    @param glyphRange the range of the glyphs, which lies within one line
*/
- (void)setNotShownAttribute:(BOOL)flag forGlyphRange:(CPRange)glyphRange
{
    if (flag)
        [[self layoutManager] _hideGlyphsInRange:glyphRange];
}

/*!
    Fits the view of an attachment to the room that the line reserves for it. The typesetter sends this message for each
    attachment.
    @param attachmentSize the size of the room
    @param glyphRange a range that begins with the attachment
*/
- (void)setAttachmentSize:(CGSize)attachmentSize forGlyphRange:(CPRange)glyphRange
{
    [[self layoutManager] setAttachmentSize:attachmentSize forGlyphRange:glyphRange];
}

/*!
    Locates the baseline of the line that contains a glyph, by returning the distance from the top edge of the line
    fragment rectangle down to the baseline. Lays out the text first if its layout is invalid.
    @param aLayoutManager the layout manager that contains the line
    @param glyphIndex the index of a glyph in the line
*/
- (float)baselineOffsetInLayoutManager:(CPLayoutManager)aLayoutManager glyphIndex:(unsigned)glyphIndex
{
    return [[aLayoutManager _lineFragmentWithGlyphAtIndex:glyphIndex effectiveRange:nil withoutAdditionalLayout:NO] baselineOffset] || 0.0;
}

// MARK: -
// MARK: Glyphs and characters

/*!
    Returns the range of the characters that the glyphs in a range stand for. Each character has one glyph, so both
    ranges are equal.
    @param glyphRange the range of the glyphs
    @param actualGlyphRange returns the range of all glyphs of these characters. May be \c nil.
*/
- (CPRange)characterRangeForGlyphRange:(CPRange)glyphRange actualGlyphRange:(CPRangePointer)actualGlyphRange
{
    _CPReturnRangeByReference(glyphRange, actualGlyphRange);

    return CPMakeRangeCopy(glyphRange);
}

/*!
    Returns the range of the glyphs that stand for the characters in a range, see
    \c -characterRangeForGlyphRange:actualGlyphRange:.
*/
- (CPRange)glyphRangeForCharacterRange:(CPRange)charRange actualCharacterRange:(CPRangePointer)actualCharRange
{
    _CPReturnRangeByReference(charRange, actualCharRange);

    return CPMakeRangeCopy(charRange);
}

// MARK: -
// MARK: Layout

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
                -getLineFragmentRect:usedRect:…
                -willSetLineFragmentRect:forGlyphRange:usedRect:baselineOffset:
                -setLineFragmentRect:forGlyphRange:usedRect:baselineOffset:
                -setLocation:withAdvancements:forStartOfGlyphRange:
                -setNotShownAttribute:forGlyphRange:    for each gap
                -setAttachmentSize:forGlyphRange:       for each attachment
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

- (CPLayoutManager)layoutManager
{
    return [_layout layoutManager];
}

- (CPTextContainer)currentTextContainer
{
    return [_layout textContainer];
}

- (CPParagraphStyle)currentParagraphStyle
{
    return [_layout paragraphStyle];
}

- (CPRange)paragraphGlyphRange
{
    var paragraph = [_layout paragraph];

    if (!paragraph)
        return [super paragraphGlyphRange];

    var start = [paragraph range].location;

    return CPMakeRange(start, [paragraph separatorRange].location - start);
}

- (CPRange)paragraphSeparatorGlyphRange
{
    return [[_layout paragraph] separatorRange] || [super paragraphSeparatorGlyphRange];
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
    [_layout addLine:[[_CPTypesetterLine alloc] initWithRange:lineGlyphRange layout:_layout typesetter:self] typesetter:self];
}

- (void)_layOutExtraLineFragment
{
    [_layout beginParagraphWithTypesetter:self];

    var line = [[_CPTypesetterLine alloc] initWithRange:CPMakeRange([_layout nextGlyphIndex], 0) layout:_layout typesetter:self];

    [line storeWithTypesetter:self];
}

// MARK: -
// MARK: Rectangles of lines

/*!
    Determines the height of a blank line, by calculating its rectangles. A blank line contains only a paragraph
    separator, or is the extra line fragment. A subclass can override this method to give blank lines another height.
    @param lineFragmentRect returns the line fragment rectangle, which includes all spacing
    @param lineFragmentUsedRect returns the used rectangle, which includes only the line spacing. The typesetter then
    replaces its horizontal extent by that of the insertion point.
    @param paragraphSeparatorGlyphRange the range of the paragraph separator. It is empty for the extra line fragment.
    @param lineOrigin the upper left corner of the line
*/
- (void)getLineFragmentRect:(CGRect)lineFragmentRect
                   usedRect:(CGRect)lineFragmentUsedRect
forParagraphSeparatorGlyphRange:(CPRange)paragraphSeparatorGlyphRange
           atProposedOrigin:(CGPoint)lineOrigin
{
    var line = [[_CPTypesetterLine alloc] initUnplacedWithRange:paragraphSeparatorGlyphRange layout:_layout typesetter:self];

    [self _getLineFragmentRect:lineFragmentRect
                      usedRect:lineFragmentUsedRect
                 forGlyphRange:paragraphSeparatorGlyphRange
                    lineHeight:[line height]
              atProposedOrigin:lineOrigin];
}

/*!
    Fits a line and its spacing into the text container, which determines the available room with
    \c -lineFragmentRectForProposedRect:atIndex:writingDirection:remainingRect:.
    @param lineFragmentRect returns the line fragment rectangle, which includes all spacing
    @param lineFragmentUsedRect returns the used rectangle, which includes only the line spacing. The typesetter then
    replaces its horizontal extent by that of the text.
    @param remainingRect returns the room beside the line fragment rectangle
    @param startingGlyphIndex the index of the first glyph of the line
    @param proposedRect the rectangle of the line without any spacing
*/
- (void)getLineFragmentRect:(CGRect)lineFragmentRect
                   usedRect:(CGRect)lineFragmentUsedRect
              remainingRect:(CGRect)remainingRect
    forStartingGlyphAtIndex:(unsigned)startingGlyphIndex
               proposedRect:(CGRect)proposedRect
                lineSpacing:(float)lineSpacing
     paragraphSpacingBefore:(float)paragraphSpacingBefore
      paragraphSpacingAfter:(float)paragraphSpacingAfter
{
    var usedHeight = CGRectGetHeight(proposedRect) + lineSpacing,
        rect = CGRectMakeCopy(proposedRect);

    rect.size.height = paragraphSpacingBefore + usedHeight + paragraphSpacingAfter;

    rect = [[_layout textContainer] lineFragmentRectForProposedRect:rect
                                                            atIndex:startingGlyphIndex
                                                   writingDirection:[[_layout paragraph] writingDirection]
                                                      remainingRect:remainingRect];

    returnRectByReference(rect, lineFragmentRect);
    returnRectByReference(CGRectMake(CGRectGetMinX(rect), CGRectGetMinY(rect) + paragraphSpacingBefore, CGRectGetWidth(rect), usedHeight),
                          lineFragmentUsedRect);
}

/*
    Applies the same spacing rules to blank lines and lines of text, by selecting
    the spacing from the next line's place in its paragraph and text container.
    aHeight is the line's height without spacing.
*/
- (void)_getLineFragmentRect:(CGRect)lineFragmentRect
                    usedRect:(CGRect)lineFragmentUsedRect
               forGlyphRange:(CPRange)aRange
                  lineHeight:(float)aHeight
            atProposedOrigin:(CGPoint)anOrigin
{
    var proposedRect = CGRectMake(anOrigin.x, anOrigin.y, [[_layout textContainer] _layoutSize].width, aHeight),
        lastIndex = MAX(aRange.location, CPMaxRange(aRange) - 1),
        lineSpacing = [self lineSpacingAfterGlyphAtIndex:lastIndex withProposedLineFragmentRect:proposedRect],
        spaceBefore = 0.0,
        spaceAfter = 0.0;

    if ([_layout isFirstLineOfParagraph] && ![_layout isFirstLineInContainer])
        spaceBefore = [self paragraphSpacingBeforeGlyphAtIndex:aRange.location withProposedLineFragmentRect:proposedRect];

    if (aRange.length && [[_layout paragraph] actionAtIndex:lastIndex] === CPControlCharacterActionParagraphBreak)
        spaceAfter = [self paragraphSpacingAfterGlyphAtIndex:lastIndex withProposedLineFragmentRect:proposedRect];

    [self getLineFragmentRect:lineFragmentRect
                     usedRect:lineFragmentUsedRect
                remainingRect:CGRectMakeZero()
      forStartingGlyphAtIndex:aRange.location
                 proposedRect:proposedRect
                  lineSpacing:lineSpacing
       paragraphSpacingBefore:spaceBefore
        paragraphSpacingAfter:spaceAfter];
}

// MARK: -
// MARK: Tabs and attachments

/*!
    Returns the tab stop to which a tab extends: the first one past the tab. Past the last tab stop of the paragraph
    style, this is a left tab stop at the next multiple of the default tab interval. Without such an interval, the
    method returns \c nil, and the tab extends to the trailing margin.
    @param glyphLocation the distance from the leading margin to the tab
    @param direction the writing direction of the paragraph, which determines the side of the leading margin
    @param maxLocation the distance from the leading margin to the trailing margin. This class also returns tab stops
    past the trailing margin.
*/
- (CPTextTab)textTabForGlyphLocation:(float)glyphLocation writingDirection:(CPWritingDirection)direction maxLocation:(float)maxLocation
{
    var paragraphStyle = [self currentParagraphStyle],
        tabStops = [paragraphStyle tabStops],
        interval = [paragraphStyle defaultTabInterval];

    for (var i = 0, count = [tabStops count]; i < count; i++)
    {
        if ([tabStops[i] location] > glyphLocation)
            return tabStops[i];
    }

    if (!(interval > 0.0))
        return nil;

    return [[CPTextTab alloc] initWithType:CPLeftTabStopType location:(FLOOR(glyphLocation / interval) + 1) * interval];
}

/*
    Determines the room for a character that no font can measure: an attachment, or
    a control character with the action CPControlCharacterActionWhitespace. The
    rectangle is relative to the glyph position on the baseline. aPosition is
    measured from the leading margin, and converted to line fragment coordinates,
    whose x axis points right in either writing direction.
*/
- (CGRect)_boundsForGlyphAtIndex:(unsigned)anIndex atPosition:(float)aPosition
{
    var attributes = [[_layout textStorage] attributesAtIndex:anIndex effectiveRange:nil],
        attachment = [attributes objectForKey:CPAttachmentAttributeName],
        isAttachment = [[_layout paragraph] isAttachmentAtIndex:anIndex];

    if (isAttachment && ![attachment isKindOfClass:[CPTextAttachment class]])
    {
        var size = [[attributes objectForKey:_CPAttachmentView] frameSize] || CGSizeMakeZero();

        return CGRectMake(0.0, 0.0, size.width, size.height);
    }

    var textContainer = [_layout textContainer],
        metrics = [_CPTypesetterLine metricsForAttributes:attributes textStorage:[_layout textStorage] usesFontLeading:[self usesFontLeading]],
        lineRect = CGRectMake(0.0, [_layout top], [textContainer _layoutSize].width, metrics.ascent + metrics.depth),
        x = [textContainer lineFragmentPadding] + aPosition;

    if ([[_layout paragraph] writingDirection] === CPWritingDirectionRightToLeft)
        x = CGRectGetWidth(lineRect) - x;

    var glyphPosition = CGPointMake(x, metrics.ascent);

    if (!isAttachment)
        return [self boundingBoxForControlGlyphAtIndex:anIndex
                                      forTextContainer:textContainer
                                  proposedLineFragment:lineRect
                                         glyphPosition:glyphPosition
                                        characterIndex:anIndex];

    return [attachment attachmentBoundsForTextContainer:textContainer
                                   proposedLineFragment:lineRect
                                          glyphPosition:glyphPosition
                                         characterIndex:anIndex];
}

@end
