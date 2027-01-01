/*
 *  CPTextView+Lists.j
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

@import <Foundation/CPAttributedString.j>
@import <Foundation/CPDictionary.j>

@import "CPParagraphStyle.j"
@import "CPTextList.j"
@import "CPTextStorage.j"
@import "CPTextViewCore.j"

/*
    The indent of each list level, and the distance from the start of a level to its markers, in points. As in
    TextEdit, the markers of the first level start 11 points in, and its text starts 36 points in.
*/
var CPTextViewTextListLevelIndent  = 36.0,
    CPTextViewTextListMarkerIndent = 11.0;

/*
    A new marker, without its number or bullet. Every change of the text ends with numbering the lists around it, and
    that puts the number between the two tabs.
*/
var CPTextViewNewTextListMarker = @"\t\t";

/*
    The list styles that -changeTextList: applies, by the tag of the sender. Tag 0, or any tag not listed, removes
    the list.
*/
var CPTextViewTextListStyles = {
        1:  {format: @"{disc}",          options: 0},
        2:  {format: @"{circle}",        options: 0},
        3:  {format: @"{square}",        options: 0},
        4:  {format: @"{hyphen}",        options: 0},
        10: {format: @"{decimal}.",      options: 0},
        11: {format: @"{lower-alpha}.",  options: 0},
        12: {format: @"{upper-alpha}.",  options: 0},
        13: {format: @"{lower-roman}.",  options: 0},
        14: {format: @"{upper-roman}.",  options: 0},
        20: {format: @"{decimal}.",      options: CPTextListPrependEnclosingMarker}
    };

/*
    Returns where a location is after some paragraphs have changed their lists. Each change has the range of a
    paragraph, the start of its text, and the start of its text afterwards. The changes are in the order of the text.
    A location in the text of a paragraph stays in front of the same letter. A location in or before its old marker
    goes to the start of the text.
*/
var _CPTextViewLocationAfterListChanges = function(aLocation, someChanges)
{
    // Where two paragraphs meet, the location belongs to the second one.
    for (var i = someChanges.length - 1; i >= 0; i--)
    {
        var change = someChanges[i];

        if (aLocation >= change.range.location && aLocation <= CPMaxRange(change.range))
            return change.newTextStart + MAX(0, aLocation - change.textStart);
    }

    return aLocation;
};

/*
    Returns where a location is after aLength characters have replaced those in aRange. A location inside the range
    goes to its new end.
*/
var _CPTextViewLocationAfterReplacement = function(aLocation, aRange, aLength)
{
    if (aLocation >= CPMaxRange(aRange))
        return aLocation + aLength - aRange.length;

    return aLocation > aRange.location ? aRange.location + aLength : aLocation;
};

/*
    Lists. As in Cocoa, the markers of a list are ordinary text at the start of each item: a tab, the marker and another
    tab. The paragraph style of an item has its text lists, outermost first, and the indents and tab stops that place
    the marker and the text. After every change of the text, the markers of the lists around it are numbered again.
*/
@implementation CPTextView (Lists)

// MARK: -
// MARK: The menu

/*!
    Applies the list style that the sender's tag selects to the selected paragraphs, or to the paragraph at the
    insertion point. The tags are: 0 for no list; 1 bullet, 2 circle, 3 square and 4 hyphen; 10 for 1. 2. 3., 11 for
    a. b. c., 12 for A. B. C., 13 for i. ii. iii. and 14 for I. II. III.; 20 for 1. with nested items numbered 1.1.
    A paragraph next to a list of the same style at the same level joins that list, so that its numbering continues.
    @param aSender the menu item or control that requests the change
*/
- (@action)changeTextList:(id)aSender
{
    var style = CPTextViewTextListStyles[[aSender tag]];

    [self setTextList:style ? [self _textListWithMarkerFormat:style.format options:style.options] : nil];
}

/* @ignore
    Returns the list of the paragraph just before or after the selected paragraphs if it has the marker format and the
    options, and is at the level of the selection. Otherwise returns a new list.
*/
- (CPTextList)_textListWithMarkerFormat:(CPString)aFormat options:(unsigned)aMask
{
    var paragraphsRange = [_textStorage _paragraphRangeForRange:_selectionRange],
        level = MAX(1, [[self _textListsAtSelectionStart] count]),
        neighbors = [
            [_textStorage _textListsOfParagraphBeforeIndex:paragraphsRange.location],
            [_textStorage _textListsOfParagraphAtIndex:CPMaxRange(paragraphsRange)]
        ];

    for (var i = 0; i < neighbors.length; i++)
    {
        var list = [neighbors[i] lastObject];

        if ([neighbors[i] count] === level && [list _hasMarkerFormat:aFormat options:aMask])
            return list;
    }

    return [[CPTextList alloc] initWithMarkerFormat:aFormat options:aMask];
}

/* @ignore
    Returns YES if the menu item's tag selects the style of the innermost list at the selection, or no list if the
    selection is not in a list.
*/
- (BOOL)_textListStyleMatchesItem:(id)anItem
{
    var list = [[self _textListsAtSelectionStart] lastObject],
        style = CPTextViewTextListStyles[[anItem tag]];

    if (!list)
        return !style;

    return !!style && [list _hasMarkerFormat:style.format options:style.options];
}

// MARK: -
// MARK: Changing the lists of paragraphs

/*!
    Makes the selected paragraphs, or the paragraph at the insertion point, items of a list. A paragraph that is
    already an item stays at its level. The first paragraph becomes an item of aList, and so do those that follow at
    the same level, up to the first item of an enclosing list. The other items get lists of their own with the marker
    format and the options of aList. With \c nil, the paragraphs are removed from their lists, at every level.
    @param aList the list, or \c nil
*/
- (void)setTextList:(CPTextList)aList
{
    if (![self isRichText])
        return;

    // The new lists of the paragraph before.
    var previousLists = nil;

    [self _changeTextListsOfParagraphsInRange:[_textStorage _paragraphRangeForRange:_selectionRange] usingFunction:function(someLists)
    {
        if (!aList)
            return [];

        if (previousLists)
            previousLists = [self _textListsLikeTextList:aList forItemOfTextLists:someLists afterItemOfTextLists:previousLists];
        else
            previousLists = someLists.slice(0, -1).concat([aList]);

        return previousLists;
    }];
}

/* @ignore
    Returns the lists for an item of someLists that takes the style of aList and stays at its level. The item before it
    is in previousLists now. The item is nested in the same lists as that one. It joins the list there at its own
    level, if that has the style of aList, and begins a new list otherwise.

    2026-12-26: Problem: a style from the menu for items of several levels numbered them all as one list: "1.", nested
    "2.", then "3." Cause: every item got the same list, whatever its level. But a list has the items of one level.
*/
- (CPArray)_textListsLikeTextList:(CPTextList)aList forItemOfTextLists:(CPArray)someLists afterItemOfTextLists:(CPArray)previousLists
{
    // A plain paragraph becomes an item of the first level.
    var innermostLevel = MAX(0, someLists.length - 1),
        enclosingLists = previousLists.slice(0, innermostLevel).concat(someLists.slice(previousLists.length, innermostLevel)),
        format = [aList markerFormat],
        options = [aList listOptions],
        list = previousLists[innermostLevel];

    if (![list _hasMarkerFormat:format options:options])
        list = [[CPTextList alloc] initWithMarkerFormat:format options:options];

    return enclosingLists.concat([list]);
}

/* @ignore
    Makes the item at the insertion point an item of a list nested in its list. It joins the nested list of the item
    before it, if there is one, so that the numbering continues. Otherwise it begins a new nested list, which has the
    marker format and the options of the enclosing list.
*/
- (void)_indentTextListItem
{
    var paragraphRange = [_textStorage _paragraphRangeForIndex:_selectionRange.location],
        previousLists = [_textStorage _textListsOfParagraphBeforeIndex:paragraphRange.location];

    [self _changeTextListsOfParagraphsInRange:paragraphRange usingFunction:function(someLists)
    {
        var level = someLists.length,
            enclosingList = someLists[level - 1];

        if (previousLists.length > level && [previousLists.slice(0, level) isEqualToArray:someLists])
            return previousLists.slice(0, level + 1);

        return someLists.concat([[[CPTextList alloc] initWithMarkerFormat:[enclosingList markerFormat] options:[enclosingList listOptions]]]);
    }];
}

/* @ignore
    Returns the item at the start of the selection to the enclosing list, or removes it from its list if that is not
    nested.
*/
- (void)_outdentTextListItem
{
    [self _changeTextListsOfParagraphsInRange:[_textStorage _paragraphRangeForIndex:_selectionRange.location] usingFunction:function(someLists)
    {
        return someLists.slice(0, -1);
    }];
}

/* @ignore
    Gives each paragraph in aParagraphsRange the lists that aFunction returns for its present ones, with the indents
    and tab stops of its new level. The function is called once for each paragraph, in the order of the text.
*/
- (void)_changeTextListsOfParagraphsInRange:(CPRange)aParagraphsRange usingFunction:(Function)aFunction
{
    [self _changeStylesAndMarkersOfParagraphsInRange:aParagraphsRange usingFunction:function(aParagraphStyle, someLists)
    {
        return [self _paragraphStyle:aParagraphStyle withTextLists:aFunction(someLists)];
    }];
}

/* @ignore
    Gives each paragraph in aParagraphsRange the style that aFunction returns for its present style and its present
    lists. A paragraph has a marker afterwards if its new style has lists. The selection keeps its place in the text
    behind the markers. The range starts with the paragraph in which the selection starts.
*/
- (void)_changeStylesAndMarkersOfParagraphsInRange:(CPRange)aParagraphsRange usingFunction:(Function)aFunction
{
    if (![self _shouldBeginChangingTextInRange:aParagraphsRange replacementString:nil])
        return;

    var paragraphRanges = [_textStorage _paragraphRangesInRange:aParagraphsRange],
        newText = [[CPAttributedString alloc] initWithString:@""],
        changes = [];

    for (var i = 0; i < paragraphRanges.length; i++)
    {
        var paragraphRange = paragraphRanges[i],
            textStart = [self _startOfTextInParagraphRange:paragraphRange],
            text = [_textStorage attributedSubstringFromRange:CPMakeRange(textStart, CPMaxRange(paragraphRange) - textStart)],
            attributes = [self _attributesForTextListMarkerInParagraphRange:paragraphRange],
            newStyle = aFunction([attributes objectForKey:CPParagraphStyleAttributeName], [_textStorage _textListsOfParagraphAtIndex:paragraphRange.location]);

        [attributes setObject:newStyle forKey:CPParagraphStyleAttributeName];
        [text addAttribute:CPParagraphStyleAttributeName value:newStyle range:CPMakeRange(0, [text length])];

        if ([[newStyle textLists] count])
            [newText appendAttributedString:[[CPAttributedString alloc] initWithString:CPTextViewNewTextListMarker attributes:attributes]];

        changes.push({
                range: paragraphRange,
                textStart: textStart,
                newTextStart: aParagraphsRange.location + [newText length],
                newStyle: newStyle
            });

        [newText appendAttributedString:text];
    }

    var selectionStart = _CPTextViewLocationAfterListChanges(_selectionRange.location, changes),
        selectionEnd = _CPTextViewLocationAfterListChanges(CPMaxRange(_selectionRange), changes);

    [self _replaceCharactersInRange:CPMakeRangeCopy(aParagraphsRange)
               withAttributedString:newText
                     selectionRange:CPMakeRange(selectionStart, MAX(0, selectionEnd - selectionStart))];
    [self _updateTextListMarkersAroundRange:CPMakeRange(aParagraphsRange.location, [newText length])];

    // Text typed next goes where the selection starts, in the first paragraph.
    [_typingAttributes setObject:changes[0].newStyle forKey:CPParagraphStyleAttributeName];
    [self _didChangeTypingAttributes];

    [self updateRuler];
    [self didChangeText];
}

// MARK: -
// MARK: Paste Ruler

/* @ignore
    Returns YES if any paragraph that the selection touches is an item of a list.
*/
- (BOOL)_selectionTouchesTextList
{
    var paragraphRanges = [_textStorage _paragraphRangesInRange:[_textStorage _paragraphRangeForRange:_selectionRange]];

    return paragraphRanges.some(function(aParagraphRange)
    {
        return [[_textStorage _textListsOfParagraphAtIndex:aParagraphRange.location] count] > 0;
    });
}

/* @ignore
    Gives the selected paragraphs a pasted paragraph style, if that has lists or if they are items of lists. Their
    markers come and go with the lists. The pasted lists are new objects, made from the data on the pasteboard. So the
    paragraphs join the lists of the paragraph just before or after the selection, as far as these have the same
    styles, level by level.
*/
- (void)_pasteRulerParagraphStyleWithTextLists:(CPParagraphStyle)aParagraphStyle
{
    var paragraphsRange = [_textStorage _paragraphRangeForRange:_selectionRange],
        neighborLists = [_textStorage _textListsOfParagraphBeforeIndex:paragraphsRange.location],
        pastedLists = [aParagraphStyle textLists],
        paragraphStyle = [aParagraphStyle mutableCopy],
        level = 0;

    if (![neighborLists count])
        neighborLists = [_textStorage _textListsOfParagraphAtIndex:CPMaxRange(paragraphsRange)];

    while (level < MIN(neighborLists.length, pastedLists.length) &&
           [neighborLists[level] _hasMarkerFormat:[pastedLists[level] markerFormat] options:[pastedLists[level] listOptions]])
        level++;

    [paragraphStyle setTextLists:neighborLists.slice(0, level).concat(pastedLists.slice(level))];

    [self _changeStylesAndMarkersOfParagraphsInRange:paragraphsRange usingFunction:function()
    {
        return [paragraphStyle mutableCopy];
    }];
}

// MARK: -
// MARK: Return, Tab and Delete

/* @ignore
    Return in an item of a list starts the next item, with the same paragraph style. Return in an empty item ends the
    list there, or returns a nested item to the enclosing list. Returns \c NO if the selection does not start in an
    item that has a marker.
*/
- (BOOL)_insertNewlineInTextList
{
    var paragraphRange = [_textStorage _paragraphRangeForIndex:_selectionRange.location],
        markerRange = [self isRichText] ? [self _textListMarkerRangeInParagraphRange:paragraphRange] : nil;

    if (!markerRange)
        return NO;

    var textStart = CPMaxRange(markerRange),
        isEmpty = textStart === [_textStorage _endOfParagraphAtLocation:paragraphRange.location];

    if (isEmpty && !_selectionRange.length && _selectionRange.location >= textStart)
        [self _outdentTextListItem];
    else if ([self _shouldBeginChangingTextInRange:_selectionRange replacementString:@"\n"])
        [self _breakTextListItemInParagraphRange:paragraphRange textStart:textStart];

    return YES;
}

/* @ignore
    Replaces the selection, which starts in the item in aParagraphRange, with a line break and a new marker. The text
    of the item starts at aTextStart.

    2026-12-23: Problem: Return before a marker added a line without a marker, and the first number shown was 2. With a
    whole item selected, up to the start of the next, Return left a second marker in the next item. Cause: the insertion
    point was expected after the marker, and every line break got a new marker after it. In canonical AppKit, Return
    before a marker does the same as Return at the start of the item's text. Inside a marker it splits the marker, and
    what remains of it is text.
*/
- (void)_breakTextListItemInParagraphRange:(CPRange)aParagraphRange textStart:(unsigned)aTextStart
{
    var start = _selectionRange.location,
        end = CPMaxRange(_selectionRange),
        attributes = [_typingAttributes mutableCopy],
        newText = [[CPAttributedString alloc] initWithString:@""];

    [attributes setObject:[_textStorage attribute:CPParagraphStyleAttributeName atIndex:aParagraphRange.location effectiveRange:nil] forKey:CPParagraphStyleAttributeName];

    var newMarker = [[CPAttributedString alloc] initWithString:CPTextViewNewTextListMarker attributes:attributes];

    // The line before the break has lost its marker, or the end of it. What is left behind the first tab becomes text.
    if (start < aTextStart)
    {
        var restStart = aParagraphRange.location + 1;

        [newText appendAttributedString:newMarker];
        [newText appendAttributedString:[_textStorage attributedSubstringFromRange:CPMakeRange(restStart, MAX(0, start - restStart))]];
        start = aParagraphRange.location;
    }

    [newText appendAttributedString:[[CPAttributedString alloc] initWithString:@"\n" attributes:attributes]];

    // A selection that ends where a paragraph starts leaves that paragraph and its marker alone.
    var nextParagraphRange = [_textStorage _paragraphRangeForIndex:end],
        nextTextStart = [self _startOfTextInParagraphRange:nextParagraphRange],
        keepsNextParagraph = end === nextParagraphRange.location && end < [_textStorage length];

    if (!keepsNextParagraph)
    {
        // The last tab of a split marker becomes part of the new one.
        if (end === nextTextStart - 1)
            end++;

        [newText appendAttributedString:newMarker];
    }

    [self _insertAttributedString:newText
                          inRange:CPMakeRange(start, end - start)
                   insertionPoint:start + [newText length] + (keepsNextParagraph ? nextTextStart - end : 0)];

    // The next paragraph may have another style than the item, or be no list item at all.
    if (keepsNextParagraph)
        [self setTypingAttributes:[self _typingAttributesForSelectionRange:_selectionRange]];
}

/* @ignore
    Tab at the start of an item makes it an item of a nested list. Returns \c NO if the insertion point is not at the
    start of an item.
*/
- (BOOL)_insertTabInTextList
{
    if (![self _isAtStartOfTextListItem])
        return NO;

    [self _indentTextListItem];

    return YES;
}

/* @ignore
    Shift-Tab in an item of a nested list returns it to the enclosing list. In an item of a list that is not nested, it
    does nothing. Returns \c NO if the selection does not start in an item of a list.
*/
- (BOOL)_insertBacktabInTextList
{
    var level = [self isRichText] ? [[self _textListsAtSelectionStart] count] : 0;

    if (level > 1)
        [self _outdentTextListItem];

    return level > 0;
}

/* @ignore
    Delete at the start of an item returns a nested item to the enclosing list, or removes the item from its list, with
    its marker. Returns \c NO if the insertion point is not at the start of an item.
*/
- (BOOL)_deleteBackwardInTextList
{
    if (![self _isAtStartOfTextListItem])
        return NO;

    [self _outdentTextListItem];

    return YES;
}

/* @ignore
    Returns YES if the insertion point is at the start of the text of an item, or in front of it, in or before the
    marker.

    2026-12-23: Problem: Delete before a marker joined the item to the line above, with the marker left between them.
    Inside a marker, it deleted one character of the marker. Cause: only the start of the text counted as the start of
    the item. In canonical AppKit, Delete removes the whole marker from all of these places, and the lines stay apart.
*/
- (BOOL)_isAtStartOfTextListItem
{
    if (_selectionRange.length || ![self isRichText])
        return NO;

    var markerRange = [self _textListMarkerRangeInParagraphRange:[_textStorage _paragraphRangeForIndex:_selectionRange.location]];

    return !!markerRange && _selectionRange.location <= CPMaxRange(markerRange);
}

// MARK: -
// MARK: Numbering

/* @ignore
    Numbers again the lists in aRange and next to it, after a change of the text there. Only the markers change. The
    selection keeps its place in the text.
*/
- (void)_updateTextListMarkersAroundRange:(CPRange)aRange
{
    var length = [_textStorage length];

    if (!length || ![self isRichText])
        return;

    // From the paragraph before the change to the one after it.
    var start = [_textStorage _paragraphRangeForIndex:MAX(0, aRange.location - 1)].location,
        end = CPMaxRange([_textStorage _paragraphRangeForIndex:MIN(length, CPMaxRange(aRange))]),
        paragraphRanges = [_textStorage _paragraphRangesInRange:CPMakeRange(start, CPMaxRange([_textStorage _paragraphRangeForIndex:end]) - start)],
        numberedEnd = 0,
        replacements = [];

    for (var i = 0; i < paragraphRanges.length; i++)
    {
        var location = paragraphRanges[i].location,
            lists = [_textStorage _textListsOfParagraphAtIndex:location];

        // A list is numbered as a whole, with the lists nested in it.
        if (location < numberedEnd || !lists.length)
            continue;

        var listRange = [_textStorage rangeOfTextList:lists[0] atIndex:location];

        replacements = replacements.concat([self _textListMarkerReplacementsInRange:listRange]);
        numberedEnd = CPMaxRange(listRange);
    }

    if (replacements.length)
        [self _replaceTextListMarkers:replacements];
}

/* @ignore
    Returns a replacement for each marker in aListRange that does not show the number of its item, see
    -_replaceTextListMarkers:. The items are counted in one pass, with a number for each list.
*/
- (CPArray)_textListMarkerReplacementsInRange:(CPRange)aListRange
{
    var string = [_textStorage string],
        paragraphRanges = [_textStorage _paragraphRangesInRange:aListRange],
        itemNumbers = {},
        replacements = [];

    for (var i = 0; i < paragraphRanges.length; i++)
    {
        var lists = [_textStorage _textListsOfParagraphAtIndex:paragraphRanges[i].location],
            list = [lists lastObject],
            identifier = [list UID];

        itemNumbers[identifier] = itemNumbers.hasOwnProperty(identifier) ? itemNumbers[identifier] + 1 : [list startingItemNumber];

        var marker = "\t" + [self _markerForTextLists:lists itemNumbers:itemNumbers] + "\t",
            range = [self _textListMarkerRangeInParagraphRange:paragraphRanges[i]];

        if (range && string.substr(range.location, range.length) !== marker)
            replacements.push({
                    range: range,
                    marker: [[CPAttributedString alloc] initWithString:marker attributes:[_textStorage attributesAtIndex:range.location effectiveRange:nil]]
                });
    }

    return replacements;
}

/* @ignore
    Returns the marker of an item of someLists, without the tabs around it. The object itemNumbers holds the number of
    the present item of each list, by the UID of the list. A list that has had no item of its own yet takes its first
    number. As in Cocoa, a list with the option CPTextListPrependEnclosingMarker puts the marker of the enclosing item
    before its own.
*/
- (CPString)_markerForTextLists:(CPArray)someLists itemNumbers:(JSObject)itemNumbers
{
    var marker = @"";

    for (var level = 0; level < someLists.length; level++)
    {
        var list = someLists[level],
            identifier = [list UID],
            itemNumber = itemNumbers.hasOwnProperty(identifier) ? itemNumbers[identifier] : [list startingItemNumber],
            markerOfLevel = [list markerForItemNumber:itemNumber];

        marker = ([list listOptions] & CPTextListPrependEnclosingMarker) ? marker + markerOfLevel : markerOfLevel;
    }

    return marker;
}

/* @ignore
    Replaces markers and registers the reverse, so that undoing it registers redo. Each replacement has the range of a
    marker before any of them is replaced, and the new marker as an attributed string. They are in the order of the
    text. The selection keeps its place in the text.

    2026-12-23: Problem: Undo in a list left stray characters in the text. Cause: a change was registered for undo with
    its length before the markers were filled in. Filling them in is now a step of its own, which Undo reverses first.
*/
- (void)_replaceTextListMarkers:(CPArray)someReplacements
{
    [self _removeMarkedText];

    var selectionStart = _selectionRange.location,
        selectionEnd = CPMaxRange(_selectionRange);

    [[[self _registeringUndoManager] prepareWithInvocationTarget:self] _replaceTextListMarkers:[self _reverseOfTextListMarkerReplacements:someReplacements]];

    [_textStorage beginEditing];

    // Replace from the end, so that the earlier ranges stay valid.
    for (var i = someReplacements.length - 1; i >= 0; i--)
    {
        var range = someReplacements[i].range,
            marker = someReplacements[i].marker;

        [_textStorage replaceCharactersInRange:CPMakeRangeCopy(range) withAttributedString:marker];

        selectionStart = _CPTextViewLocationAfterReplacement(selectionStart, range, [marker length]);
        selectionEnd = _CPTextViewLocationAfterReplacement(selectionEnd, range, [marker length]);
    }

    [_textStorage endEditing];

    [self _setSelectedRange:CPMakeRange(selectionStart, selectionEnd - selectionStart) affinity:0 stillSelecting:NO overwriteTypingAttributes:NO];
    [self sizeToFit];
    [self setNeedsDisplay:YES];
}

/* @ignore
    Returns the replacements that put the present markers back after someReplacements have been made.
*/
- (CPArray)_reverseOfTextListMarkerReplacements:(CPArray)someReplacements
{
    var lengthChange = 0;

    return someReplacements.map(function(aReplacement)
    {
        var range = aReplacement.range,
            newRange = CPMakeRange(range.location + lengthChange, [aReplacement.marker length]);

        lengthChange += newRange.length - range.length;

        return {range: newRange, marker: [_textStorage attributedSubstringFromRange:CPMakeRangeCopy(range)]};
    });
}

// MARK: -
// MARK: The parts of an item

/* @ignore
    Returns the lists of the paragraph in which the selection starts, outermost first.
*/
- (CPArray)_textListsAtSelectionStart
{
    return [_textStorage _textListsOfParagraphAtIndex:[_textStorage _paragraphRangeForIndex:_selectionRange.location].location];
}

/* @ignore
    Returns the range of the marker at the start of an item: a tab, the marker and another tab. Returns \c nil if the
    paragraph is not an item of a list, or if its text does not start with a marker.
*/
- (CPRange)_textListMarkerRangeInParagraphRange:(CPRange)aParagraphRange
{
    var string = [_textStorage string],
        start = aParagraphRange.location;

    if (![[_textStorage _textListsOfParagraphAtIndex:start] count] || string.charAt(start) !== "\t")
        return nil;

    for (var i = start + 1; i < CPMaxRange(aParagraphRange); i++)
        if (string.charAt(i) === "\t")
            return CPMakeRange(start, i - start + 1);

    return nil;
}

/* @ignore
    Returns where the text of a paragraph starts: behind the marker, if it has one.
*/
- (unsigned)_startOfTextInParagraphRange:(CPRange)aParagraphRange
{
    var markerRange = [self _textListMarkerRangeInParagraphRange:aParagraphRange];

    return markerRange ? CPMaxRange(markerRange) : aParagraphRange.location;
}

/* @ignore
    Returns a copy of the attributes that the marker of a paragraph should have, with the paragraph style. They are
    those of the first letter of its text. In a paragraph without text they are those of its marker or its line end,
    and in an empty paragraph at the end of the text, those of the text typed next.
*/
- (CPDictionary)_attributesForTextListMarkerInParagraphRange:(CPRange)aParagraphRange
{
    if (!aParagraphRange.length)
        return [_typingAttributes mutableCopy];

    var textStart = [self _startOfTextInParagraphRange:aParagraphRange],
        hasText = textStart < CPMaxRange(aParagraphRange) && ![_textStorage _isParagraphEndAtIndex:textStart];

    return [[_textStorage attributesAtIndex:hasText ? textStart : aParagraphRange.location effectiveRange:nil] mutableCopy];
}

/*
    Returns a copy of aParagraphStyle set up for the text lists someLists. A
    marker starts CPTextViewTextListMarkerIndent points into its level and the
    text at the next level; the default tab interval moves the text past a wider
    marker to a further level. Without lists, head indents and tab stops revert
    to their defaults.
*/
- (CPParagraphStyle)_paragraphStyle:(CPParagraphStyle)aParagraphStyle withTextLists:(CPArray)someLists
{
    var paragraphStyle = [(aParagraphStyle || [CPParagraphStyle defaultParagraphStyle]) mutableCopy],
        level = [someLists count];

    [paragraphStyle setTextLists:someLists];

    if (level)
    {
        var levelStart = (level - 1) * CPTextViewTextListLevelIndent,
            textStart = level * CPTextViewTextListLevelIndent;

        [paragraphStyle setFirstLineHeadIndent:levelStart];
        [paragraphStyle setHeadIndent:textStart];
        [paragraphStyle setTabStops:[[[CPTextTab alloc] initWithType:CPLeftTabStopType location:levelStart + CPTextViewTextListMarkerIndent],
                                     [[CPTextTab alloc] initWithType:CPLeftTabStopType location:textStart]]];
        [paragraphStyle setDefaultTabInterval:CPTextViewTextListLevelIndent];
    }
    else
    {
        [paragraphStyle setFirstLineHeadIndent:0.0];
        [paragraphStyle setHeadIndent:0.0];
        [paragraphStyle setTabStops:nil];
        [paragraphStyle setDefaultTabInterval:0.0];
    }

    return paragraphStyle;
}

@end
