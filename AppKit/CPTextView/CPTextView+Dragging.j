/*
 *  CPTextView+Dragging.j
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

@import <Foundation/CPKeyedUnarchiver.j>

@import "CPColor.j"
@import "CPPasteboard.j"
@import "CPTextStorage.j"
@import "CPTextViewCore.j"

/*
    Dragging selected text to another place, and what happens to text and colors that are dropped on a text view. The
    press that starts a drag comes from CPTextView+Tracking.j.

    From that press on, _movingSelection is the place where the text would go.
*/
@implementation CPTextView (Dragging)

// MARK: -
// MARK: Starting a drag

/* @ignore
    Returns whether a press at aLocation is on selected text. A press below the last line is not, even if text that is
    not laid out is selected.
*/
- (BOOL)_isDraggableTextAtLocation:(int)aLocation
{
    return CPLocationInRange(aLocation, _selectionRange) && aLocation < [self _endOfLaidOutText];
}

/* @ignore
    Starts to drag the selected text after a press at aLocation.
*/
- (void)_dragSelectedTextFromLocation:(int)aLocation withEvent:(CPEvent)anEvent
{
    var imageRange = [self _visibleRangeOfSelectedLines],
        imageRect = CGRectIntersection([_layoutManager boundingRectForGlyphRange:imageRange inTextContainer:_textContainer], _frame);

    _movingSelection = CPMakeRange(aLocation, 0);

    [self dragView:[self _dragImageOfCharactersInRange:imageRange]
                at:imageRect.origin
            offset:nil
             event:anEvent
        pasteboard:[self _dragPasteboardWithSelectedText]
            source:self
         slideBack:YES];
}

/* @ignore
    Returns the range of the lines with selected text, as far as they are in view.
*/
- (CPRange)_visibleRangeOfSelectedLines
{
    var visibleRange = [_layoutManager glyphRangeForBoundingRect:[self exposedRect] inTextContainer:_textContainer],
        firstLine = [_layoutManager _lineFragmentForLocation:_selectionRange.location],
        lastLine = [_layoutManager _lineFragmentForLocation:CPMaxRange(_selectionRange)];

    return CPIntersectionRange(CPUnionRange([firstLine range], [lastLine range]), visibleRange);
}

/* @ignore
    Returns a view with the characters in aRange, which follows the pointer. Characters that are not selected are
    invisible in it.
*/
- (CPView)_dragImageOfCharactersInRange:(CPRange)aRange
{
    var text = [_textStorage attributedSubstringFromRange:aRange],
        rangesToHide = [CPMakeRange(0, _selectionRange.location), _MakeRangeFromAbs(CPMaxRange(_selectionRange), [_textStorage length])];

    for (var i = 0; i < rangesToHide.length; i++)
    {
        /*
            2026-12-24: Problem: if a dragged selection began above the part of the text in view, the image
            under the pointer hid selected letters and showed letters that were not selected. Cause: the
            image holds only the lines in view, but the letters to hide were counted from the first line of
            the selection.
        */
        var hiddenRange = CPIntersectionRange(rangesToHide[i], aRange);

        if (!hiddenRange.length)
            continue;

        hiddenRange.location -= aRange.location;

        [text addAttribute:CPForegroundColorAttributeName value:[CPColor colorWithRed:1 green:1 blue:1 alpha:0] range:hiddenRange];
        [text addAttribute:_CPAttachmentInvisible value:YES range:hiddenRange];
    }

    var image = [[CPTextView alloc] initWithFrame:_frame];

    [[image textStorage] replaceCharactersInRange:CPMakeRange(0, 0) withAttributedString:text];
    [image setBackgroundColor:[CPColor colorWithRed:1 green:1 blue:1 alpha:0]];
    [image setAlphaValue:0.5];

    return image;
}

/* @ignore
    Puts the selected text on the pasteboard for dragging, and returns that pasteboard.
*/
- (CPPasteboard)_dragPasteboardWithSelectedText
{
    var text = [_textStorage attributedSubstringFromRange:CPMakeRangeCopy(_selectionRange)],
        pasteboard = [CPPasteboard pasteboardWithName:CPDragPboard];

    [pasteboard declareTypes:[_CPASPboardType, CPStringPboardType] owner:nil];
    [pasteboard _setArchiveOfObject:text forType:_CPASPboardType];

    // A text view is registered for strings, and is not asked about a drag without one.
    [pasteboard setString:[text string] forType:CPStringPboardType];

    return pasteboard;
}

// MARK: -
// MARK: Receiving a drop

- (void)draggingUpdated:(CPDraggingInfo)info
{
    var location = [self _insertionLocationAtWindowPoint:[info draggingLocation]];

    _movingSelection = CPMakeRange(location, 0);

    if (CPLocationInRange(location, _selectionRange))
        return;

    // FIXME: The origin of the text container is missing.
    [_caret setRect:[self _insertionPointRectAtLocation:location]];
    [_caret setVisible:YES];
}

- (void)performDragOperation:(CPDraggingInfo)aSender
{
    var pasteboard = [aSender draggingPasteboard];

    if ([pasteboard availableTypeFromArray:[_CPASPboardType]])
        [self _moveSelectedTextToDropLocationFromPasteboard:pasteboard];

    // A dropped color does not change text that cannot be edited. See -changeColor:.
    if ([self isEditable] && [pasteboard availableTypeFromArray:[CPColorDragType]])
        [self setTextColor:[CPKeyedUnarchiver unarchiveObjectWithData:[pasteboard dataForType:CPColorDragType]] range:_selectionRange];
}

/* @ignore
    Deletes the selected text, and inserts the text on aPasteboard where it was dropped. If it was dropped on the
    selection, only the insertion point goes there.
*/
- (void)_moveSelectedTextToDropLocationFromPasteboard:(CPPasteboard)aPasteboard
{
    [_caret hide];

    if (CPLocationInRange(_movingSelection.location, _selectionRange))
    {
        [self setSelectedRange:_movingSelection];
        _movingSelection = nil;
        return;
    }

    // Text behind the selection moves up when the selection is deleted.
    // FIXME: So does the place at the end of the selection. Text that is dropped there goes to the wrong place.
    if (_movingSelection.location > CPMaxRange(_selectionRange))
        _movingSelection.location -= _selectionRange.length;

    [self _deleteForRange:_selectionRange];
    [self setSelectedRange:_movingSelection];

    var text = [aPasteboard _objectFromArchiveForType:_CPASPboardType];

    // The delay works around a problem with the groups of the undo manager.
    setTimeout(function()
    {
        [self insertText:text];
    }, 0);
}

@end
