/*
 *  _CPTextRun.j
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

@import "CGContext.j"
@import "CPFont.j"
@import "CPParagraphStyle.j"
@import "CPPlatformString.j"
@import "CPText.j"
@import "CPTextStorage.j"
@import "_CPControlCharacters.j"
@import "_CPTextDecoration.j"

@class _CPTextRunElement

/* @ignore
    A part of a line that is shown as one piece: text with the same attributes, a tab, or an attachment.

    Only text has a string. In a line that is too long, an ellipsis can stand in place of a part of the text. The first
    run in that part has the ellipsis as its string, whatever the length of its range. Further ones have no string.
*/
@implementation _CPTextRun : CPObject
{
    CPRange             _range              @accessors(readonly, property=range);
    CPString            _string             @accessors(readonly, property=string);          // nil without text
    CPParagraphStyle    _paragraphStyle;
    CPView              _attachmentView     @accessors(readonly, property=attachmentView);  // nil without an attachment

    // How the text looks. A tab and an attachment have no font, color, shadow and spacing.
    CPFont              _font               @accessors(readonly, property=font);
    float               _baselineOffset     @accessors(readonly, property=baselineOffset);  // from the baseline of the line up to that of the text
    CPColor             _color              @accessors(readonly, property=color);
    CPShadow            _shadow             @accessors(readonly, property=shadow);
    JSObject            _spacing            @accessors(readonly, property=spacing);         // see +[CPPlatformString _spacingForAttributes:]
    BOOL                _drawsEachCharacter;                                                // see -_rangesDrawnSeparatelyInRange:
    float               _wordSpacing        @accessors(property=wordSpacing);               // the width that a justified line adds to each space

    // What is drawn with the text, see -removeDecorationsAndColors.
    CPArray             _decorations        @accessors(readonly, property=decorations);
    CPArray             _temporaryColors    @accessors(readonly, property=temporaryColors); // objects with a color, a shadow and ranges of the string

    // What shows the run in a text view. The line fragment makes it when the line is drawn there.
    _CPTextRunElement   _element            @accessors(property=element);
}

// MARK: -
// MARK: Making runs

/* @ignore
    Returns the runs that show the characters of a text storage in aRange, in the order of the text. An attachment
    that is marked as invisible has none.
*/
+ (CPArray)runsForGlyphRange:(CPRange)aRange textStorage:(CPTextStorage)aTextStorage
{
    var runs = [],
        effectiveRange = CPMakeRange(0, 0);

    for (var location = aRange.location; location < CPMaxRange(aRange); location = CPMaxRange(effectiveRange))
    {
        var attributes = [aTextStorage attributesAtIndex:location effectiveRange:effectiveRange];

        effectiveRange = attributes ? CPIntersectionRange(aRange, effectiveRange) : aRange;
        [self _addRunsForGlyphRange:effectiveRange attributes:attributes textStorage:aTextStorage toArray:runs];

        // An empty range at the start of the text would repeat the loop without end.
        if (!CPMaxRange(effectiveRange))
            break;
    }

    return runs;
}

/* @ignore
    Adds the runs for characters that have the same attributes. Each tab and each attachment has a run of its own. If
    one attachment stands twice in a row, both have the same attributes.
*/
+ (void)_addRunsForGlyphRange:(CPRange)aRange attributes:(CPDictionary)someAttributes textStorage:(CPTextStorage)aTextStorage toArray:(CPArray)someRuns
{
    var string = [[aTextStorage string] substringWithRange:aRange],
        length = string.length,
        textStart = 0;

    for (var i = 0; i <= length; i++)
    {
        var charCode = i < length ? string.charCodeAt(i) : nil,
            isAttachment = charCode === CPAttachmentCharacter;

        if (i < length && charCode !== 9 && !isAttachment)
            continue;

        // The text before a tab or an attachment, or at the end.
        if (i > textStart)
            someRuns.push([[self alloc] initWithString:string.substring(textStart, i)
                                                 range:CPMakeRange(aRange.location + textStart, i - textStart)
                                            attributes:someAttributes
                                           textStorage:aTextStorage]);

        textStart = i + 1;

        if (i === length || (isAttachment && [someAttributes objectForKey:_CPAttachmentInvisible]))
            continue;

        someRuns.push([[self alloc] initWithAttachmentView:isAttachment ? [someAttributes objectForKey:_CPAttachmentView] : nil
                                                     range:CPMakeRange(aRange.location + i, 1)
                                                attributes:someAttributes]);
    }
}

/* @ignore
    Initializes the run of an attachment, or of a tab, which has no view.
*/
- (id)initWithAttachmentView:(CPView)aView range:(CPRange)aRange attributes:(CPDictionary)someAttributes
{
    if (self = [super init])
    {
        _range = aRange;
        _attachmentView = aView;
        _paragraphStyle = [someAttributes objectForKey:CPParagraphStyleAttributeName] || [CPParagraphStyle defaultParagraphStyle];
        _baselineOffset = 0.0;
        _wordSpacing = 0.0;
        _drawsEachCharacter = NO;
        _decorations = [];
        _temporaryColors = [];
    }

    return self;
}

/* @ignore
    Initializes a run that shows aString in place of the characters in aRange, which have these attributes.
*/
- (id)initWithString:(CPString)aString range:(CPRange)aRange attributes:(CPDictionary)someAttributes textStorage:(CPTextStorage)aTextStorage
{
    if (self = [self initWithAttachmentView:nil range:aRange attributes:someAttributes])
    {
        var placement = [[self class] fontAndBaselineOffsetForAttributes:someAttributes textStorage:aTextStorage],
            kerning = [someAttributes objectForKey:CPKernAttributeName];

        _string = aString;
        _font = placement.font;
        _baselineOffset = placement.baselineOffset;
        _color = [someAttributes objectForKey:CPForegroundColorAttributeName];
        _shadow = [someAttributes objectForKey:CPShadowAttributeName];
        _spacing = [CPPlatformString _spacingForAttributes:someAttributes];
        _drawsEachCharacter = typeof kerning === "number" || [someAttributes objectForKey:CPLigatureAttributeName] === 0;
    }

    return self;
}

/* @ignore
    Returns the font in which text with these attributes is drawn, and how far it stands above the baseline of its
    line. Superscript and subscript have a smaller font. They also have an offset of their own, which a baseline
    offset in the attributes replaces.

    The typesetter measures the text with this font, and the run draws it with the same one.
*/
+ (JSObject)fontAndBaselineOffsetForAttributes:(CPDictionary)someAttributes textStorage:(CPTextStorage)aTextStorage
{
    var font = [someAttributes objectForKey:CPFontAttributeName] || [aTextStorage font] || [CPFont systemFontOfSize:12.0],
        baselineOffset = [someAttributes objectForKey:CPBaselineOffsetAttributeName],
        superscript = [someAttributes objectForKey:CPSuperscriptAttributeName];

    if (typeof baselineOffset !== "number")
        baselineOffset = 0.0;

    if (typeof superscript === "number" && superscript !== 0)
    {
        var size = [font size];

        font = [CPFont _fontWithName:[font familyName] size:size * 0.65 bold:[font isBold] italic:[font isItalic]];

        if (baselineOffset === 0.0)
            baselineOffset = superscript > 0 ? size * 0.35 : -size * 0.15;
    }

    return {font: font, baselineOffset: baselineOffset};
}

// MARK: -
// MARK: Making runs from a run

/* @ignore
    Returns a run that shows the same in place of the characters in aRange.
*/
- (_CPTextRun)runForGlyphRange:(CPRange)aRange
{
    var run = [[[self class] alloc] initWithAttachmentView:_attachmentView range:aRange attributes:nil];

    run._string = _string;
    run._paragraphStyle = _paragraphStyle;
    run._font = _font;
    run._baselineOffset = _baselineOffset;
    run._color = _color;
    run._shadow = _shadow;
    run._spacing = _spacing;
    run._drawsEachCharacter = _drawsEachCharacter;
    run._wordSpacing = _wordSpacing;

    return run;
}

/* @ignore
    Returns a run with the text that stands for the characters in aRange, a part of the range of this run.
*/
- (_CPTextRun)partForGlyphRange:(CPRange)aRange
{
    var run = [self runForGlyphRange:aRange];

    run._string = _string.substr(aRange.location - _range.location, aRange.length);

    return run;
}

/* @ignore
    Returns a run for characters in aRange that are missing from the line. It shows nothing.
*/
- (_CPTextRun)missingPartForGlyphRange:(CPRange)aRange
{
    var run = [self runForGlyphRange:aRange];

    run._string = nil;
    run._attachmentView = nil;

    return run;
}

// MARK: -
// MARK: Place in the text

/* @ignore
    Moves the run along the text, after a change of the text before it.
    @param anOffset the number of characters that were added, below 0 if some were removed
*/
- (void)moveByGlyphs:(int)anOffset
{
    _range.location += anOffset;
}

/* @ignore
    Returns the part of the string that shows the glyphs in aRange, or \c nil if there is none. An ellipsis stands for
    several characters, and is always shown as a whole.
*/
- (CPRange)rangeInStringForGlyphRange:(CPRange)aRange
{
    var range = CPIntersectionRange(_range, aRange);

    if (!_string || !range.length)
        return nil;

    if (_string.length !== _range.length)
        return CPMakeRange(0, _string.length);

    range.location -= _range.location;

    return range;
}

/* @ignore
    Returns whether another run has the same text with the same color, font, baseline, width of its spaces, and
    paragraph style.
*/
- (BOOL)isVisuallyIdenticalToRun:(_CPTextRun)aRun
{
    return _string === aRun._string &&
           _color === aRun._color &&
           _font === aRun._font &&
           _wordSpacing === aRun._wordSpacing &&
           _baselineOffset === aRun._baselineOffset &&
           [_paragraphStyle isEqual:aRun._paragraphStyle];
}

// MARK: -
// MARK: Decorations and temporary colors

/* @ignore
    Forgets the underlines, the strikethrough and the temporary colors, before the text is drawn again.
*/
- (void)removeDecorationsAndColors
{
    _decorations = [];
    _temporaryColors = [];
}

/* @ignore
    Adds an underline or a strikethrough to the glyphs in aRange, as far as they are text. A tab and an attachment have
    no line.
*/
- (void)addDecoration:(_CPTextDecoration)aDecoration inGlyphRange:(CPRange)aRange
{
    var range = [self rangeInStringForGlyphRange:aRange];

    if (!range)
        return;

    var lastDecoration = _decorations[_decorations.length - 1];

    // A line by word is added once for each word.
    if (lastDecoration && [lastDecoration isVisuallyIdenticalToDecoration:aDecoration] && range.location >= CPMaxRange([[lastDecoration ranges] lastObject]))
        [lastDecoration ranges].push(range);
    else
        _decorations.push([aDecoration decorationWithRange:range]);
}

/* @ignore
    Gives the glyphs in aRange a color and a shadow, if they are other ones than the run has. These are temporary
    attributes, for which the text is not laid out again.
*/
- (void)addTemporaryColor:(CPColor)aColor shadow:(CPShadow)aShadow inGlyphRange:(CPRange)aRange
{
    var range = [self rangeInStringForGlyphRange:aRange];

    if (range && (aColor !== _color || aShadow !== _shadow))
        _temporaryColors.push({color: aColor, shadow: aShadow, ranges: [range]});
}

// MARK: -
// MARK: Drawing into a graphics port

/* @ignore
    Draws a part of the string into a graphics port, in its fill color.
    @param aRange the range in the string, see \c -rangeInStringForGlyphRange:
    @param somePositions the horizontal position of each character of the string
    @param aBaseline the vertical position of the baseline of the text
*/
- (void)drawStringInRange:(CPRange)aRange atPositions:(CPArray)somePositions baseline:(float)aBaseline inGraphicsPort:(CGContext)aGraphicsPort
{
    aGraphicsPort.font = [_font cssString];
    aGraphicsPort.textAlign = "left";
    aGraphicsPort.textBaseline = "alphabetic";

    [self _rangesDrawnSeparatelyInRange:aRange].forEach(function(aPart)
    {
        var text = _CPStringWithoutControlCharacters(_string.substr(aPart.location, aPart.length));

        if (text)
            aGraphicsPort.fillText(text, somePositions[aPart.location], aBaseline);
    });
}

/* @ignore
    Returns the parts of the string that are drawn one by one into a graphics port, each at the position of its first
    character. A canvas draws a text with the kerning and the usual ligatures of its font. Not every browser can
    change that, or make the spaces wider. So with a kerning of its own or without ligatures, each character is a part,
    and in a justified line each word is.
*/
- (CPArray)_rangesDrawnSeparatelyInRange:(CPRange)aRange
{
    var ranges = [];

    if (_drawsEachCharacter)
    {
        for (var location = aRange.location; location < CPMaxRange(aRange); location = CPMaxRange(ranges[ranges.length - 1]))
            ranges.push(CPIntersectionRange([_string rangeOfComposedCharacterSequenceAtIndex:location], aRange));

        return ranges;
    }

    if (_wordSpacing)
    {
        var words = /\S+/g,
            text = _string.substr(aRange.location, aRange.length),
            word;

        while ((word = words.exec(text)))
            ranges.push(CPMakeRange(aRange.location + word.index, word[0].length));

        return ranges;
    }

    return [aRange];
}

@end
