/*
 *  CPTextView+Formatting.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-26.
 *  Copyright David Richardson 2026.
 *  Based on original work by
 *  Daniel Boehringer on 27/12/2013.
 *  Copyright Daniel Boehringer 2013.
 *  Extensive code formatting and review by Andrew Hankinson
 *  Emmanuel Maillard on 27/02/2010.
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

@import <Foundation/CPKeyedArchiver.j>
@import <Foundation/CPKeyedUnarchiver.j>

@import "CPColor.j"
@import "CPColorPanel.j"
@import "CPFont.j"
@import "CPFontManager.j"
@import "CPParagraphStyle.j"
@import "CPPasteboard.j"
@import "CPText.j"
@import "CPTextStorage.j"
@import "CPTextViewCore.j"

/*
    The font, the color, the style and the alignment of text. A command changes the selected text, or, if nothing is
    selected, the text typed next. An alignment always applies to whole paragraphs.

    Text of several fonts or styles is changed run by run, see -_enumerateRunsInRange:usingFunction:. A run is text
    that has the same attributes throughout.
*/
@implementation CPTextView (Formatting)

// MARK: -
// MARK: Font

- (CPFont)font
{
    return _font || [CPFont systemFontOfSize:12.0];
}

- (void)setFont:(CPFont)font
{
    _font = font;

    var length = [_layoutManager numberOfCharacters];

    if (length)
    {
        [_textStorage addAttribute:CPFontAttributeName value:_font range:CPMakeRange(0, length)];
        [_textStorage setFont:_font];
        [self scrollRangeToVisible:CPMakeRange(length, 0)];
    }

    [self updateFontPanel];
}

- (void)setFont:(CPFont)font range:(CPRange)range
{
    [self _setFont:font range:range];
    [self updateFontPanel];
}

/* @ignore
    Sets the font without reporting it to the font manager. -changeFont: uses this method, because the font
    manager records the new font itself, see -setSelectedFont:isMultiple: in Apple's documentation.
*/
- (void)_setFont:(CPFont)font range:(CPRange)range
{
    if (![self isRichText])
    {
        _font = font;
        [_textStorage setFont:_font];
    }

    var currentAttributes = [_textStorage attributesAtIndex:range.location effectiveRange:nil] || _typingAttributes;

    [[[self _registeringUndoManager] prepareWithInvocationTarget:self]
                                                      setFont:[currentAttributes objectForKey:CPFontAttributeName] || [self font]
                                                        range:CPMakeRangeCopy(range)];

    [_textStorage addAttribute:CPFontAttributeName value:font range:CPMakeRangeCopy(range)];
}

/*!
    Lets the sender convert the font of each run of the selected text, or that of the text typed next when nothing
    is selected. The font manager sends this message when the user chooses a font. Plain text has one font, which
    changes everywhere. Text that cannot be edited keeps its font.
    @param sender the object that converts the fonts, usually the font manager
*/
- (void)changeFont:(id)sender
{
    // The user's choice does not change text that cannot be edited. See -changeColor:.
    if (![self isEditable])
        return;

    var endOfChange = CPMaxRange(_selectionRange),
        undoManager = [self _registeringUndoManager];

    [undoManager beginUndoGrouping];

    if (![self isRichText])
    {
        endOfChange = [_textStorage length];
        [self _setFont:[sender convertFont:[self font]] range:CPMakeRange(0, endOfChange)];
    }
    else if (_selectionRange.length)
    {
        [self _enumerateRunsInRange:_selectionRange usingFunction:function(someAttributes, aRunRange)
        {
            var oldFont = [someAttributes objectForKey:CPFontAttributeName] || [self font];

            [self _setFont:[sender convertFont:oldFont] range:aRunRange];
        }];
    }
    else
    {
        // As in Cocoa, without a selection the change applies to the typing attributes, so
        // repeated changes, such as Bigger, build on each other.
        var typingFont = [_typingAttributes objectForKey:CPFontAttributeName] || [self font];

        [_typingAttributes setObject:[sender convertFont:typingFont] forKey:CPFontAttributeName];
        [self _didChangeTypingAttributes];
    }

    [undoManager endUndoGrouping];

    [self sizeToFit];
    [self setNeedsDisplay:YES];
    [self scrollRangeToVisible:CPMakeRange(endOfChange, 0)];
}

// MARK: -
// MARK: Color

/*!
    Gives the selected text the sender's color, or the text typed next when nothing is selected. The
    color panel sends this message when the user chooses a color. Text that cannot be edited keeps
    its color.
    @param sender the object with the color, usually the color panel
*/
- (void)changeColor:(id)sender
{
    /*
        2026-12-23: The color and font panels, and a color dropped on the text, changed text that
        cannot be edited. The methods that receive the user's choice did not check. The check is not
        in -setTextColor:range: and -setFont:range:, because an application may change such text.
    */
    if (![self isEditable])
        return;

    [self setTextColor:[sender color] range:_selectionRange];
}

- (void)setTextColor:(CPColor)aColor
{
    _textColor = [aColor copy];
    [self setTextColor:aColor range:CPMakeRange(0, [_layoutManager numberOfCharacters])];
    [_typingAttributes setObject:_textColor forKey:CPForegroundColorAttributeName];
}

- (void)setTextColor:(CPColor)aColor range:(CPRange)range
{
    var currentAttributes = [_textStorage attributesAtIndex:range.location effectiveRange:nil] || _typingAttributes;

    [[[self _registeringUndoManager] prepareWithInvocationTarget:self]
                                                 setTextColor:[currentAttributes objectForKey:CPForegroundColorAttributeName] || _textColor
                                                        range:CPMakeRangeCopy(range)];

    if (!range.length)
        [_typingAttributes setObject:aColor forKey:CPForegroundColorAttributeName];
    else if (aColor)
        [_textStorage addAttribute:CPForegroundColorAttributeName value:aColor range:CPMakeRangeCopy(range)];
    else
        [_textStorage removeAttribute:CPForegroundColorAttributeName range:CPMakeRangeCopy(range)];
}

// MARK: -
// MARK: What the panels and the menus show

/* @ignore
    Returns the attributes of the text at the start of the selection, or of the text typed next when
    nothing is selected.
*/
- (CPDictionary)_attributesAtSelectionStart
{
    return _selectionRange.length ? [_textStorage attributesAtIndex:_selectionRange.location effectiveRange:nil] : _typingAttributes;
}

/* @ignore
    Returns the font of the text at the start of the selection, or of the text typed next when
    nothing is selected. Plain text has one font.
*/
- (CPFont)_fontAtSelectionStart
{
    if (![self isRichText])
        return [self font];

    return [[self _attributesAtSelectionStart] objectForKey:CPFontAttributeName] || [self font];
}

/* @ignore
    Returns whether the text at the start of the selection is underlined, or the text typed next when nothing
    is selected. It decides whether -underline: adds the underline or removes it, and whether the Underline
    item is checked.
*/
- (BOOL)_isUnderlinedAtSelectionStart
{
    return !![[[self _attributesAtSelectionStart] objectForKey:CPUnderlineStyleAttributeName] intValue];
}

/* @ignore
    Returns the color of the character at aLocation, or of the last character at the end of the text. Returns nil in
    plain text, and if the character has no color of its own. The text may not be empty.
*/
- (CPColor)_textColorAtLocation:(unsigned)aLocation
{
    if (![self isRichText])
        return nil;

    return [_textStorage attribute:CPForegroundColorAttributeName
                           atIndex:MIN(aLocation, [_textStorage length] - 1)
                    effectiveRange:nil];
}

/*!
    Reports the font of the selected text, or of the text typed next when nothing is selected, to the font
    manager. The Font menu shows it. The text view sends itself this message when it becomes the first
    responder and when its selection or the font there changes. The method does nothing if the text view is
    not the first responder, or if it does not use the font panel.

    2026-12-26: Problem: the Font menu did not know the font of the selected text. Cause: the text view
    reported its font only when it became the first responder, and then the font of the view, not that of the
    selection.
*/
- (void)updateFontPanel
{
    if (!_usesFontPanel || ![self _isFirstResponder])
        return;

    var fontRange = CPMakeRange(0, 0);

    if (_selectionRange.length)
        [_textStorage attribute:CPFontAttributeName
                        atIndex:_selectionRange.location
          longestEffectiveRange:fontRange
                        inRange:_selectionRange];

    [[CPFontManager sharedFontManager] setSelectedFont:[self _fontAtSelectionStart] isMultiple:fontRange.length < _selectionRange.length];
}

/* @ignore
    Shows a color in the color panel, or the color of the whole text if aColor is nil. The method does nothing if the
    text view is not the first responder.
*/
- (void)_updateColorPanelWithColor:(CPColor)aColor
{
    if ([self _isFirstResponder])
        [[CPColorPanel sharedColorPanel] setColor:aColor || [self textColor] || [CPColor blackColor]];
}

// MARK: -
// MARK: Bold, italic and underline

/*
    Makes the selected text bold, or the text typed next when nothing is selected. When the
    text at the start of the selection is already bold, the bold is removed instead, as the
    Bold item of AppKit's Font menu does. The font manager sends -changeFont: to the first
    responder.

    2026-11-26: the method only added the trait, so bold text could not be made plain again.
*/
- (void)bold:(id)sender
{
    [[CPFontManager sharedFontManager] addFontTrait:[[self _fontAtSelectionStart] isBold] ? CPUnboldFontMask : CPBoldFontMask];
}

/*
    Makes the selected text italic, or removes the italic, as -bold: does for bold.

    2026-11-26: the method only added the trait, so italic text could not be made plain again.
*/
- (void)italic:(id)sender
{
    [[CPFontManager sharedFontManager] addFontTrait:[[self _fontAtSelectionStart] isItalic] ? CPUnitalicFontMask : CPItalicFontMask];
}

- (void)underline:(id)sender
{
    if (![self _shouldBeginChangingTextInRange:_selectionRange replacementString:nil])
        return;

    var isUnderlined = [self _isUnderlinedAtSelectionStart];

    if (!_selectionRange.length)
        [_typingAttributes setObject:isUnderlined ? CPUnderlineStyleNone : CPUnderlineStyleSingle forKey:CPUnderlineStyleAttributeName];
    else if (isUnderlined)
        [_textStorage removeAttribute:CPUnderlineStyleAttributeName range:CPMakeRangeCopy(_selectionRange)];
    else
        [_textStorage addAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleSingle range:CPMakeRangeCopy(_selectionRange)];
}

// MARK: -
// MARK: Copy Style and Paste Style

/*!
    Copies the character attributes at the start of the selection, or the typing attributes
    when nothing is selected, to the font pasteboard, so that Paste Style can apply them to
    other text. The attributes include the font, colors, underline and baseline. As in Cocoa,
    the paragraph style is not included: Copy Ruler copies it.
    @param aSender the object requesting this
*/
- (@action)copyFont:(id)aSender
{
    var characterStyle = [self _characterStyleFromAttributes:[self _attributesAtSelectionStart]],
        pasteboard = [CPPasteboard pasteboardWithName:CPFontPboard];

    [pasteboard declareTypes:[CPFontPboardType] owner:nil];
    [pasteboard setData:[CPKeyedArchiver archivedDataWithRootObject:characterStyle] forType:CPFontPboardType];
}

/*!
    Applies the character attributes on the font pasteboard to the selected text, or to the
    text typed next when nothing is selected. They replace the text's own character
    attributes. Each paragraph keeps its paragraph style.
    @param aSender the object requesting this
*/
- (@action)pasteFont:(id)aSender
{
    var data = [[CPPasteboard pasteboardWithName:CPFontPboard] dataForType:CPFontPboardType];

    if (!data)
        return;

    var characterStyle = [self _characterStyleFromAttributes:[CPKeyedUnarchiver unarchiveObjectWithData:data]];

    if (!_selectionRange.length)
    {
        var paragraphStyle = [_typingAttributes objectForKey:CPParagraphStyleAttributeName];

        if (paragraphStyle)
            [characterStyle setObject:paragraphStyle forKey:CPParagraphStyleAttributeName];

        [self setTypingAttributes:characterStyle];
        return;
    }

    var didChange = [self _changeAttributesOfSelectionUsingFunction:function(someAttributes)
    {
        [someAttributes removeObjectsForKeys:[[self _characterStyleFromAttributes:someAttributes] allKeys]];
        [someAttributes addEntriesFromDictionary:characterStyle];
    }];

    if (didChange)
        [self updateFontPanel];
}

/* @ignore
    Returns a copy of someAttributes without the attributes that are not part of a character
    style: the paragraph style and the attachment.
*/
- (CPDictionary)_characterStyleFromAttributes:(CPDictionary)someAttributes
{
    var characterStyle = [someAttributes mutableCopy] || [CPDictionary dictionary];

    [characterStyle removeObjectsForKeys:[CPParagraphStyleAttributeName, CPAttachmentAttributeName, _CPAttachmentView, _CPAttachmentInvisible]];

    return characterStyle;
}

// MARK: -
// MARK: Superscript, subscript and baseline

/*!
    Raises the superscript level of the selected text by one, or of the text typed next when
    nothing is selected. Each run of the selection keeps its own level, raised by one.
    @param aSender the object requesting this
*/
- (@action)superscript:(id)aSender
{
    [self _changeCharacterAttribute:CPSuperscriptAttributeName byAmount:1];
}

/*!
    Lowers the superscript level of the selected text by one, or of the text typed next when
    nothing is selected. A negative level is a subscript.
    @param aSender the object requesting this
*/
- (@action)subscript:(id)aSender
{
    [self _changeCharacterAttribute:CPSuperscriptAttributeName byAmount:-1];
}

/*!
    Removes the superscript level and the baseline offset of the selected text, or of the text
    typed next when nothing is selected.
    @param aSender the object requesting this
*/
- (@action)unscript:(id)aSender
{
    [self _changeCharacterAttributesUsingFunction:function(someAttributes)
    {
        [someAttributes removeObjectsForKeys:[CPSuperscriptAttributeName, CPBaselineOffsetAttributeName]];
    }];
}

/*!
    Raises the baseline of the selected text by one point, or of the text typed next when
    nothing is selected.
    @param aSender the object requesting this
*/
- (@action)raiseBaseline:(id)aSender
{
    [self _changeCharacterAttribute:CPBaselineOffsetAttributeName byAmount:1.0];
}

/*!
    Lowers the baseline of the selected text by one point, or of the text typed next when
    nothing is selected.
    @param aSender the object requesting this
*/
- (@action)lowerBaseline:(id)aSender
{
    [self _changeCharacterAttribute:CPBaselineOffsetAttributeName byAmount:-1.0];
}

/* @ignore
    Adds anAmount to a numeric character attribute. A value that reaches zero removes the attribute.
*/
- (void)_changeCharacterAttribute:(CPString)anAttributeName byAmount:(float)anAmount
{
    [self _changeCharacterAttributesUsingFunction:function(someAttributes)
    {
        var newValue = ([someAttributes objectForKey:anAttributeName] || 0) + anAmount;

        if (newValue)
            [someAttributes setObject:newValue forKey:anAttributeName];
        else
            [someAttributes removeObjectForKey:anAttributeName];
    }];
}

// MARK: -
// MARK: Alignment

- (void)alignLeft:(id)sender
{
    [self _setAlignment:CPLeftTextAlignment];
}

- (void)alignCenter:(id)sender
{
    [self _setAlignment:CPCenterTextAlignment];
}

- (void)alignRight:(id)sender
{
    [self _setAlignment:CPRightTextAlignment];
}

- (void)alignJustified:(id)sender
{
    [self _setAlignment:CPJustifiedTextAlignment];
}

/* @ignore
    Aligns every paragraph that the selection touches, or the paragraph at the insertion point,
    and the text typed there next. Each paragraph keeps the rest of its own style.

    2026-12-23: Problem: with part of a paragraph selected, the command seemed to do nothing, and
    Undo could align other text. Cause: only the selected characters took the alignment, but a
    line is aligned by the last paragraph style in it. Undo aligned whatever was selected at that
    time. With only an insertion point, no existing text was aligned. In canonical AppKit the
    command changes whole paragraphs, see -rangeForUserParagraphAttributeChange.
*/
- (void)_setAlignment:(CPTextAlignment)anAlignment
{
    var paragraphsRange = [_textStorage _paragraphRangeForRange:_selectionRange],
        typingStyle;

    if (![self _shouldBeginChangingTextInRange:paragraphsRange replacementString:nil])
        return;

    if (paragraphsRange.length)
    {
        [self _registerUndoOfAttributesInRange:paragraphsRange];
        [self _alignParagraphsInRange:paragraphsRange to:anAlignment];

        // Text typed next goes where the selection starts, in the first paragraph.
        typingStyle = [_textStorage attribute:CPParagraphStyleAttributeName atIndex:paragraphsRange.location effectiveRange:nil];
    }
    else
        // An empty last paragraph has no characters that could hold its style.
        typingStyle = [self _paragraphStyle:[_typingAttributes objectForKey:CPParagraphStyleAttributeName] withAlignment:anAlignment];

    [_typingAttributes setObject:typingStyle forKey:CPParagraphStyleAttributeName];
    [self _didChangeTypingAttributes];

    if (paragraphsRange.length)
        [self _finishChangeOfAttributes];
}

/* @ignore
    Aligns the paragraphs in aRange, which begins and ends with a paragraph. This is one edit, so that the text is
    not laid out again for each paragraph.
*/
- (void)_alignParagraphsInRange:(CPRange)aRange to:(CPTextAlignment)anAlignment
{
    var paragraphRanges = [_textStorage _paragraphRangesInRange:aRange];

    [_textStorage beginEditing];

    for (var i = 0; i < paragraphRanges.length; i++)
    {
        var oldStyle = [_textStorage attribute:CPParagraphStyleAttributeName atIndex:paragraphRanges[i].location effectiveRange:nil];

        [_textStorage addAttribute:CPParagraphStyleAttributeName value:[self _paragraphStyle:oldStyle withAlignment:anAlignment] range:paragraphRanges[i]];
    }

    [_textStorage endEditing];
}

/* @ignore
    Returns a copy of aParagraphStyle, or of the default style for \c nil, with anAlignment.
*/
- (CPParagraphStyle)_paragraphStyle:(CPParagraphStyle)aParagraphStyle withAlignment:(CPTextAlignment)anAlignment
{
    var paragraphStyle = [(aParagraphStyle || [CPParagraphStyle defaultParagraphStyle]) mutableCopy];

    [paragraphStyle setAlignment:anAlignment];

    return paragraphStyle;
}

// MARK: -
// MARK: Changing the attributes of runs

/* @ignore
    Changes the character attributes of the selected text, or of the text typed next when nothing is selected.
    @param aFunction changes the dictionary of attributes that it is given
*/
- (void)_changeCharacterAttributesUsingFunction:(Function)aFunction
{
    if (_selectionRange.length)
    {
        [self _changeAttributesOfSelectionUsingFunction:aFunction];
        return;
    }

    aFunction(_typingAttributes);
    [self _didChangeTypingAttributes];
}

/* @ignore
    Changes the attributes of each run of the selected text, if the text is rich text and may change. This is one
    edit, so that the text is not laid out again for each run, and one step for Undo.
    @param aFunction changes the dictionary of attributes that it is given
    @return NO if the text may not change
*/
- (BOOL)_changeAttributesOfSelectionUsingFunction:(Function)aFunction
{
    var range = CPMakeRangeCopy(_selectionRange);

    if (![self isRichText] || ![self shouldChangeTextInRange:range replacementString:nil])
        return NO;

    [self _registerUndoOfAttributesInRange:range];
    [_textStorage beginEditing];

    [self _enumerateRunsInRange:range usingFunction:function(someAttributes, aRunRange)
    {
        var newAttributes = [someAttributes mutableCopy];

        aFunction(newAttributes);
        [_textStorage setAttributes:newAttributes range:aRunRange];
    }];

    [_textStorage endEditing];
    [self _finishChangeOfAttributes];

    return YES;
}

/* @ignore
    Calls a function for each run in aRange, from the first to the last. The function may change the attributes of the
    run, but not the characters.

    2026-12-26: Problem: Bigger made text of 12 points with text of 13 points behind it 14 points large, not 13.
    Superscript, Subscript and the baseline commands had the same fault. Cause: the changed run had the attributes of
    the next one, and the two became one run. The next step began in this run, went back to its start, and changed it
    again. Each step now begins where the last one ended, and does not look at the text before.
    @param aFunction receives the attributes of the run, which it must not change, and the range of the run
*/
- (void)_enumerateRunsInRange:(CPRange)aRange usingFunction:(Function)aFunction
{
    var location = aRange.location,
        end = MIN(CPMaxRange(aRange), [_textStorage length]);

    while (location < end)
    {
        var runRange = CPMakeRange(location, 0),
            attributes = [_textStorage attributesAtIndex:location longestEffectiveRange:runRange inRange:CPMakeRange(location, end - location)];

        location = CPMaxRange(runRange);
        aFunction(attributes, runRange);
    }
}

/* @ignore
    Follows a change of attributes that is reported as a change of the text. The text view takes the size of the text,
    shows it, and tells the delegate.
*/
- (void)_finishChangeOfAttributes
{
    [self sizeToFit];
    [self setNeedsDisplay:YES];
    [self didChangeText];
}

@end
