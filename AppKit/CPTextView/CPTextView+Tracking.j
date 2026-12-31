/*
 *  CPTextView+Tracking.j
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

@import <Foundation/CPTimer.j>

@import "CPEvent.j"
@import "CPMenu.j"
@import "CPTextViewCore.j"

@global CPApp

/*
    What the pointer does in a text view: it selects text, and opens the contextual menu. A press on selected text
    starts to drag that text, see CPTextView+Dragging.j.
*/
@implementation CPTextView (Tracking)

// MARK: -
// MARK: Selecting

- (void)mouseDown:(CPEvent)event
{
    if (![self isSelectable])
        return;

    [_caret hide];

    var extendsSelection = [event modifierFlags] & CPShiftKeyMask,
        granularities = [CPNotFound, CPSelectByCharacter, CPSelectByWord, CPSelectByParagraph];

    [self setSelectionGranularity:granularities[[event clickCount]]];

    var location = [self _selectionLocationAtWindowPoint:[event locationInWindow]];

    if (!extendsSelection && [self selectionGranularity] == CPSelectByCharacter && [self _isDraggableTextAtLocation:location])
        [self _dragSelectedTextFromLocation:location withEvent:event];
    else
        [self _startSelectingFromLocation:location extendingSelection:extendsSelection];
}

/* @ignore
    Starts to select with a press at aLocation. From now on one end of the selection stays, and the other one follows
    the pointer.
*/
- (void)_startSelectingFromLocation:(int)aLocation extendingSelection:(BOOL)extendsSelection
{
    if (extendsSelection)
    {
        /*
            A Shift-press moves the end of the selection that is nearer to it, or the start if
            both are equally near, as WebKit bug 36542 describes for NSTextView.

            2026-12-23: Problem: the selection collapsed when the pointer moved after a Shift-press,
            and a Shift-press inside the selection started to drag the text. Cause: the place
            pressed became the end that stays, instead of the other end of the selection.
        */
        var start = _selectionRange.location,
            end = CPMaxRange(_selectionRange);

        _startTrackingLocation = aLocation - start <= end - aLocation ? end : start;
    }
    else
    {
        _startTrackingLocation = aLocation;

        // FIXME: Start it only if the pointer is outside of the part in view, and after a Shift-press as well.
        _scrollingTimer = [CPTimer scheduledTimerWithTimeInterval:0.1 target:self selector:@selector(_supportScrolling:) userInfo:nil repeats:YES];
    }

    // When the pointer is released, the delegate is told of new typing attributes only if the selection has changed.
    _mouseDownOldSelection = _selectionRange;
    [self setSelectedRange:_MakeRangeFromAbs(aLocation, _startTrackingLocation) affinity:0 stillSelecting:YES];
}

- (void)mouseDragged:(CPEvent)event
{
    if (![self isSelectable])
        return;

    // The selected text is dragged.
    if (_movingSelection)
        return;

    var location = [self _selectionLocationAtWindowPoint:[event locationInWindow]];

    [self setSelectedRange:_MakeRangeFromAbs(location, _startTrackingLocation) affinity:0 stillSelecting:YES];
    [self scrollRangeToVisible:CPMakeRange(location, 0)];
}

/* @ignore
    Repeats the last event while the pointer is down. A pointer that is held still sends none, but the text has to go on
    scrolling if it is outside of the part in view.
*/
- (void)_supportScrolling:(CPTimer)aTimer
{
    [self mouseDragged:[CPApp currentEvent]];
}

- (void)mouseUp:(CPEvent)event
{
    _movingSelection = nil;

    // will post CPTextViewDidChangeSelectionNotification
    _previousSelectionGranularity = [self selectionGranularity];
    [self setSelectionGranularity:CPSelectByCharacter];
    [self setSelectedRange:[self selectedRange] affinity:0 stillSelecting:NO];
    _mouseDownOldSelection = nil;

    if (_scrollingTimer)
    {
        [_scrollingTimer invalidate];
        _scrollingTimer = nil;
    }
}

/* @ignore
    Returns the location that the pointer selects from or to: the character under the pointer for words, and otherwise
    the nearest insertion point. The insertion point nearest to the second half of a letter belongs to the next
    character, which can be a space.

    A point after the text is on no character. Its location is the end of the text.
*/
- (int)_selectionLocationAtWindowPoint:(CGPoint)aPoint
{
    var location = [self _insertionLocationAtWindowPoint:aPoint];

    if ([self selectionGranularity] !== CPSelectByWord)
        return location;

    var fraction = [],
        index = [self _characterIndexAtWindowPoint:aPoint fractionOfDistanceThroughCharacter:fraction],
        isAfterText = fraction[0] === 1.0 && location === [_layoutManager numberOfCharacters];

    return isAfterText ? location : index;
}

/* @ignore
    Returns the location in the text that is nearest to a point in the coordinate system of the window. On the second
    half of a character, that is the location after it.
*/
- (int)_insertionLocationAtWindowPoint:(CGPoint)aPoint
{
    var fraction = [],
        index = [self _characterIndexAtWindowPoint:aPoint fractionOfDistanceThroughCharacter:fraction];

    return fraction[0] > 0.5 ? [_textStorage _locationOfCharacterFromLocation:index direction:1] : index;
}

/* @ignore
    Returns the index of the character that is nearest to a point in the coordinate system of the window, or the length
    of the text if there is none.
    @param aFraction returns how much of the character lies before the point, from 0 to 1
*/
- (int)_characterIndexAtWindowPoint:(CGPoint)aPoint fractionOfDistanceThroughCharacter:(FloatArray)aFraction
{
    var point = [self convertPoint:aPoint fromView:nil];

    // The layout manager works in the coordinate system of the text container.
    point.x -= _textContainerOrigin.x;
    point.y -= _textContainerOrigin.y;

    var index = [_layoutManager glyphIndexForPoint:point inTextContainer:_textContainer fractionOfDistanceThroughGlyph:aFraction];

    return index === CPNotFound ? [_layoutManager numberOfCharacters] : index;
}

// MARK: -
// MARK: The contextual menu

+ (CPMenu)defaultMenu
{
    var editMenu = [CPMenu new];

    // FIXME I8N
    [editMenu addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [editMenu addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [editMenu addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];

    return editMenu;
}

/*
    A right click in a selectable text view makes it the first responder before the contextual
    menu opens, as in AppKit, so the menu's commands act on this text view.

    2026-11-26: the first responder stayed where it was. The contextual menu's items, which
    have no target, went to that responder: Cut, Copy and Paste acted on another view, or did
    nothing.
*/
- (void)rightMouseDown:(CPEvent)anEvent
{
    if ([self isSelectable] && [[self window] firstResponder] !== self)
        [[self window] makeFirstResponder:self];

    [super rightMouseDown:anEvent];
}

/*
    2026-12-23: The context menu offered Cut and Paste in text that cannot be edited. The default
    menu did not validate its items. This method disabled the first two items instead when nothing
    was selected, also in a menu set by the application, where they stayed disabled. The default
    menu now validates its items as it opens, like any other menu.
*/
- (CPMenu)menuForEvent:(CPEvent)anEvent
{
    return [self _sendDelegateMenu:[super menuForEvent:anEvent] forEvent:anEvent atIndex:_selectionRange.location];
}

@end
