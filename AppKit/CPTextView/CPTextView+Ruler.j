/*
 *  CPTextView+Ruler.j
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

@import <Foundation/CPKeyedArchiver.j>
@import <Foundation/CPKeyedUnarchiver.j>

@import "CPControl.j"
@import "CPImage.j"
@import "CPMenu.j"
@import "CPParagraphStyle.j"
@import "CPPasteboard.j"
@import "CPRulerMarker.j"
@import "CPRulerView.j"
@import "CPText.j"
@import "CPTextStorage.j"
@import "CPTextViewCore.j"

/*
    The represented objects of the markers for the indents. The marker of a tab stop represents its CPTextTab.
*/
var CPTextViewFirstLineIndentMarker = @"CPTextViewFirstLineIndentMarker",
    CPTextViewHeadIndentMarker      = @"CPTextViewHeadIndentMarker",
    CPTextViewTailIndentMarker      = @"CPTextViewTailIndentMarker";

/*
    The space for the markers above the ruler's baseline.
*/
var CPTextViewRulerMarkerThickness = 9.0;

/*
    The distance that a tab stop keeps from its neighbors and from the text in front of its tab.
*/
var CPTextViewRulerTabStopDistance = 2.0;

/*
    The marker images, created on first use: { image, origin } by name.
*/
var CPTextViewRulerMarkerImages = nil;

/*
    Returns an SVG image of the given size. SVG images stay sharp at any display resolution.
*/
var _CPTextViewRulerSVGImage = function(aWidth, aHeight, aBody)
{
    var svg = '<svg xmlns="http://www.w3.org/2000/svg" width="' + aWidth + '" height="' + aHeight + '" viewBox="0 0 ' + aWidth + ' ' + aHeight + '">' + aBody + '</svg>';

    return [[CPImage alloc] initWithContentsOfFile:@"data:image/svg+xml;charset=utf-8," + encodeURIComponent(svg) size:CGSizeMake(aWidth, aHeight)];
};

/*
    Returns the image and image origin for a marker. Tab stop images are triangles above
    the ruler's baseline: a left tab's flat side and a right tab's flat side lie at the
    stop, and a center or decimal tab points down at it. The first line indent marker
    points down at the baseline from above, and the head and tail indent markers point up
    at it from below.
*/
var _CPTextViewRulerMarkerImage = function(aName)
{
    if (!CPTextViewRulerMarkerImages)
    {
        // Tab stops keep the triangles that the ruler has always shown: pointing right for a left tab, left for a
        // right tab and down for a center or decimal tab, with the flat side or the point at the stop.
        var tab = 'fill="#505050" stroke="#303030" stroke-width="1" stroke-linejoin="round"',
            triangle = 'fill="#606060" stroke="#303030" stroke-width="1"';

        CPTextViewRulerMarkerImages = {
            leftTab:    { image: _CPTextViewRulerSVGImage(8, 8, '<path d="M0.5 0.5 L7.5 4 L0.5 7.5 Z" ' + tab + '/>'), origin: CGPointMake(0.0, 8.0) },
            rightTab:   { image: _CPTextViewRulerSVGImage(8, 8, '<path d="M7.5 0.5 L0.5 4 L7.5 7.5 Z" ' + tab + '/>'), origin: CGPointMake(8.0, 8.0) },
            centerTab:  { image: _CPTextViewRulerSVGImage(9, 8, '<path d="M0.5 0.5 H8.5 L4.5 7.5 Z" ' + tab + '/>'), origin: CGPointMake(4.0, 8.0) },
            decimalTab: { image: _CPTextViewRulerSVGImage(9, 8, '<path d="M0.5 0.5 H8.5 L4.5 7.5 Z" ' + tab + '/><circle cx="4.5" cy="3" r="1.2" fill="#f4f4f4"/>'), origin: CGPointMake(4.0, 8.0) },
            downIndent: { image: _CPTextViewRulerSVGImage(9, 6, '<path d="M0.5 0.5 H8.5 L4.5 5.5 Z" ' + triangle + '/>'), origin: CGPointMake(4.0, 6.0) },
            upIndent:   { image: _CPTextViewRulerSVGImage(9, 6, '<path d="M4.5 0.5 L8.5 5.5 H0.5 Z" ' + triangle + '/>'), origin: CGPointMake(4.0, 0.0) }
        };
    }

    return CPTextViewRulerMarkerImages[aName];
};

/*
    Returns the name of the marker image for a tab stop.
*/
var _CPTextViewRulerImageNameForTab = function(aTab)
{
    switch ([aTab tabStopType])
    {
        case CPRightTabStopType:
            return "rightTab";

        case CPCenterTabStopType:
            return "centerTab";

        case CPDecimalTabStopType:
            return "decimalTab";

        default:
            return "leftTab";
    }
};

var _CPTextViewCompareTabStops = function(aTab, anotherTab, aContext)
{
    if ([aTab location] < [anotherTab location])
        return CPOrderedAscending;

    if ([aTab location] > [anotherTab location])
        return CPOrderedDescending;

    return CPOrderedSame;
};

/*
    A text view in a scroll view can show a horizontal ruler with the tab stops and indents of the paragraph at the
    selection. The user changes them by dragging the markers, adds a left tab stop by pressing the ruler, and removes a
    tab stop by dragging it off the ruler. A change applies to all paragraphs that the selection touches.

    The markers are placed in the coordinate system of the text view. An indent and the location of a tab stop are
    measured from the start of the text, where the ruler has its zero.
*/
@implementation CPTextView (Ruler)

// MARK: -
// MARK: Showing the ruler

/*!
    Returns \c YES if the text view uses a ruler. The default is \c YES.
*/
- (BOOL)usesRuler
{
    return _usesRuler;
}

/*!
    Sets whether the text view uses a ruler. A text view that does not use a ruler hides it.
    @param shouldUseRuler \c YES to use a ruler
*/
- (void)setUsesRuler:(BOOL)shouldUseRuler
{
    if (_usesRuler === shouldUseRuler)
        return;

    _usesRuler = shouldUseRuler;

    if (_usesRuler)
        [self updateRuler];
    else
        [self setRulerVisible:NO];
}

/*!
    Returns \c YES if the enclosing scroll view shows its horizontal ruler.
*/
- (BOOL)isRulerVisible
{
    var scrollView = [self enclosingScrollView];

    return !!scrollView && [scrollView hasHorizontalRuler] && [scrollView rulersVisible];
}

/*!
    Shows or hides the enclosing scroll view's horizontal ruler. The ruler is shown only if
    the text view uses a ruler.
    @param shouldBeVisible \c YES to show the ruler
*/
- (void)setRulerVisible:(BOOL)shouldBeVisible
{
    var scrollView = [self enclosingScrollView];

    if (!scrollView || (shouldBeVisible && !_usesRuler))
        return;

    if (shouldBeVisible)
        [scrollView setHasHorizontalRuler:YES];

    [scrollView setRulersVisible:shouldBeVisible];

    if (shouldBeVisible)
        [self updateRuler];
}

/*!
    Shows the ruler if it is hidden, and hides it if it is shown.
    @param aSender the object requesting this
*/
- (@action)toggleRuler:(id)aSender
{
    [self setRulerVisible:![self isRulerVisible]];
}

/*!
    Shows the tab stops and indents of the paragraph at the selection on the ruler, and
    lines the ruler's zero up with the start of the text. Does nothing while the user drags
    a marker, or when the ruler is hidden.
*/
- (void)updateRuler
{
    if (!_usesRuler || ![self isRulerVisible])
        return;

    var scrollView = [self enclosingScrollView],
        ruler = [scrollView horizontalRulerView];

    if (!ruler || [self _rulerHasDraggedMarker:ruler])
        return;

    [ruler setClientView:self];
    [ruler setReservedThicknessForMarkers:CPTextViewRulerMarkerThickness];
    [ruler setOriginOffset:[self convertPoint:CGPointMake([self _rulerTextStart], 0.0) toView:[scrollView documentView]].x];
    [ruler setMarkers:[self _rulerMarkersForParagraphStyle:[self _rulerParagraphStyle] inRuler:ruler]];
}

/* @ignore
    Updates the ruler after a change of the text container or of the text, if the ruler shows this text
    view. A cell of a table in the text has a text view of its own, which shares the ruler with the text
    around it. A change of its width does not take the ruler away from the text view that is in use.
*/
- (void)_updateRulerIfClient
{
    if ([[[self enclosingScrollView] horizontalRulerView] clientView] === self)
        [self updateRuler];
}

/* @ignore */
- (BOOL)_rulerHasDraggedMarker:(CPRulerView)aRulerView
{
    var markers = [aRulerView markers];

    for (var i = 0; i < markers.length; i++)
        if ([markers[i] isDragging])
            return YES;

    return NO;
}

// MARK: -
// MARK: Copying and pasting

/*!
    Copies the paragraph style at the selection, with its tab stops, indents and alignment,
    to the ruler pasteboard, so that Paste Ruler can apply it to other paragraphs.
    @param aSender the object requesting this
*/
- (@action)copyRuler:(id)aSender
{
    var pasteboard = [CPPasteboard pasteboardWithName:CPRulerPboard];

    [pasteboard declareTypes:[CPRulerPboardType] owner:nil];
    [pasteboard setData:[CPKeyedArchiver archivedDataWithRootObject:[self _rulerParagraphStyle]] forType:CPRulerPboardType];
}

/*!
    Applies the paragraph style on the ruler pasteboard to the selected paragraphs, or to
    the paragraph at the insertion point. When the style or the paragraphs belong to text
    lists, the whole paragraphs change, and their list markers are added, removed and
    numbered as for Format > List.
    @param aSender the object requesting this
*/
- (@action)pasteRuler:(id)aSender
{
    var data = [[CPPasteboard pasteboardWithName:CPRulerPboard] dataForType:CPRulerPboardType];

    if (!data)
        return;

    var paragraphStyle = [CPKeyedUnarchiver unarchiveObjectWithData:data];

    if ([[paragraphStyle textLists] count] || [self _selectionTouchesTextList])
        [self _pasteRulerParagraphStyleWithTextLists:paragraphStyle];
    else
        [self _applyRulerParagraphStyle:paragraphStyle];
}

// MARK: -
// MARK: Adding, moving and removing markers

/*!
    Adds a left tab stop where the user presses the ruler, and lets the user drag it into
    place before releasing it.
*/
- (void)rulerView:(CPRulerView)aRulerView handleMouseDown:(CPEvent)anEvent
{
    if (![self isEditable])
        return;

    var point = [aRulerView convertPoint:[anEvent locationInWindow] fromView:nil],
        tab = [self _rulerTabWithType:CPLeftTabStopType atLocation:[aRulerView _locationForRulerPoint:point.x]];

    [aRulerView trackMarker:[self _rulerMarkerForTab:tab inRuler:aRulerView] withMouseEvent:anEvent];
}

- (BOOL)rulerView:(CPRulerView)aRulerView shouldAddMarker:(CPRulerMarker)aMarker
{
    return [self isEditable];
}

- (float)rulerView:(CPRulerView)aRulerView willAddMarker:(CPRulerMarker)aMarker atLocation:(float)aLocation
{
    return [self _constrainedRulerLocation:aLocation forMarker:aMarker];
}

- (void)rulerView:(CPRulerView)aRulerView didAddMarker:(CPRulerMarker)aMarker
{
    var tab = [self _rulerTabWithType:[[aMarker representedObject] tabStopType] atLocation:[aMarker markerLocation]];

    [aMarker setRepresentedObject:tab];
    [self _replaceRulerTab:nil withTab:tab];
}

- (BOOL)rulerView:(CPRulerView)aRulerView shouldMoveMarker:(CPRulerMarker)aMarker
{
    return [self isEditable];
}

- (float)rulerView:(CPRulerView)aRulerView willMoveMarker:(CPRulerMarker)aMarker toLocation:(float)aLocation
{
    return [self _constrainedRulerLocation:aLocation forMarker:aMarker];
}

- (void)rulerView:(CPRulerView)aRulerView didMoveMarker:(CPRulerMarker)aMarker
{
    if (![self _isRulerMarkerOfTab:aMarker])
    {
        [self _setRulerIndent:[self _rulerIndentAtMarker:aMarker] ofMarker:aMarker];
        return;
    }

    var formerTab = [aMarker representedObject],
        tab = [self _rulerTabWithType:[formerTab tabStopType] atLocation:[aMarker markerLocation]];

    [aMarker setRepresentedObject:tab];
    [self _replaceRulerTab:formerTab withTab:tab];
}

- (BOOL)rulerView:(CPRulerView)aRulerView shouldRemoveMarker:(CPRulerMarker)aMarker
{
    return [self isEditable] && [self _isRulerMarkerOfTab:aMarker];
}

- (void)rulerView:(CPRulerView)aRulerView didRemoveMarker:(CPRulerMarker)aMarker
{
    [self _replaceRulerTab:[aMarker representedObject] withTab:nil];
}

// MARK: -
// MARK: The menu of a marker

/* @ignore
    Returns the context menu for a marker: tab stop types and removal for a tab stop, and
    a reset for an indent.
*/
- (CPMenu)_rulerView:(CPRulerView)aRulerView menuForMarker:(CPRulerMarker)aMarker
{
    if (![self isEditable])
        return nil;

    var menu = [[CPMenu alloc] initWithTitle:@""];

    if (![self _isRulerMarkerOfTab:aMarker])
    {
        [self _addItemWithTitle:@"Reset Indent" action:@selector(_resetRulerIndent:) forMarker:aMarker toMenu:menu];

        return menu;
    }

    var types = [[CPLeftTabStopType, @"Left Tab"], [CPCenterTabStopType, @"Center Tab"], [CPRightTabStopType, @"Right Tab"], [CPDecimalTabStopType, @"Decimal Tab"]],
        currentType = [[aMarker representedObject] tabStopType];

    for (var i = 0; i < types.length; i++)
    {
        var item = [self _addItemWithTitle:types[i][1] action:@selector(_changeRulerTabType:) forMarker:aMarker toMenu:menu];

        [item setTag:types[i][0]];
        [item setState:types[i][0] === currentType ? CPOnState : CPOffState];
    }

    [menu addItem:[CPMenuItem separatorItem]];
    [self _addItemWithTitle:@"Remove Tab" action:@selector(_removeRulerTabFromMenu:) forMarker:aMarker toMenu:menu];

    return menu;
}

/* @ignore
    Adds a command for a marker to its menu, and returns the menu item. The marker is its represented object.
*/
- (CPMenuItem)_addItemWithTitle:(CPString)aTitle action:(SEL)anAction forMarker:(CPRulerMarker)aMarker toMenu:(CPMenu)aMenu
{
    var item = [aMenu addItemWithTitle:aTitle action:anAction keyEquivalent:@""];

    [item setTarget:self];
    [item setRepresentedObject:aMarker];

    return item;
}

/* @ignore */
- (void)_changeRulerTabType:(id)aSender
{
    var tab = [[aSender representedObject] representedObject];

    [self _replaceRulerTab:tab withTab:[[CPTextTab alloc] initWithType:[aSender tag] location:[tab location]]];
}

/* @ignore */
- (void)_removeRulerTabFromMenu:(id)aSender
{
    [self _replaceRulerTab:[[aSender representedObject] representedObject] withTab:nil];
}

/* @ignore */
- (void)_resetRulerIndent:(id)aSender
{
    [self _setRulerIndent:0.0 ofMarker:[aSender representedObject]];
}

// MARK: -
// MARK: Changing the paragraphs

/* @ignore
    Returns the paragraph style at the selection, or the typing attributes' style in empty text.
*/
- (CPParagraphStyle)_rulerParagraphStyle
{
    var attributes = _typingAttributes,
        textLength = [_textStorage length];

    if (textLength > 0)
        attributes = [_textStorage attributesAtIndex:MAX(0, MIN(_selectionRange.location, textLength - 1)) effectiveRange:nil];

    return [attributes objectForKey:CPParagraphStyleAttributeName] || [CPParagraphStyle defaultParagraphStyle];
}

/* @ignore
    Returns the range that ruler changes apply to: the whole paragraphs that the selection
    touches, or the paragraph at the insertion point.

    2026-12-23: Problem: with part of a paragraph selected, a change on the ruler could seem to do
    nothing. Cause: only the selected characters took the new paragraph style.
*/
- (CPRange)_rulerTargetRange
{
    if (![_textStorage length])
        return CPMakeRangeCopy(_selectionRange);

    return [_textStorage _paragraphRangeForRange:_selectionRange];
}

/* @ignore
    Changes the tab stops of the paragraphs.
    @param aTab the tab stop that goes, or \c nil if one is added
    @param anotherTab the tab stop that takes its place, or \c nil if aTab is removed
*/
- (void)_replaceRulerTab:(CPTextTab)aTab withTab:(CPTextTab)anotherTab
{
    var paragraphStyle = [[self _rulerParagraphStyle] mutableCopy],
        tabs = [[paragraphStyle tabStops] mutableCopy],
        index = aTab ? [self _indexOfTab:aTab inTabs:tabs] : [tabs count];

    /*
        2026-12-26: Problem: releasing a tab stop could raise an exception. Cause: the application had selected
        other text while the user dragged it, and the paragraph selected then had no such tab stop.
    */
    if (index === CPNotFound)
    {
        [self updateRuler];
        return;
    }

    [tabs replaceObjectsInRange:CPMakeRange(index, aTab ? 1 : 0) withObjectsFromArray:anotherTab ? [anotherTab] : []];
    [tabs sortUsingFunction:_CPTextViewCompareTabStops context:nil];
    [paragraphStyle setTabStops:tabs];

    [self _applyRulerParagraphStyle:paragraphStyle];
}

/* @ignore
    Sets the indent of the paragraphs that a marker stands for.
*/
- (void)_setRulerIndent:(float)anIndent ofMarker:(CPRulerMarker)aMarker
{
    var paragraphStyle = [[self _rulerParagraphStyle] mutableCopy];

    switch ([aMarker representedObject])
    {
        case CPTextViewFirstLineIndentMarker:
            [paragraphStyle setFirstLineHeadIndent:anIndent];
            break;

        case CPTextViewHeadIndentMarker:
            [paragraphStyle setHeadIndent:anIndent];
            break;

        case CPTextViewTailIndentMarker:
            [paragraphStyle setTailIndent:anIndent];
            break;
    }

    [self _applyRulerParagraphStyle:paragraphStyle];
}

/* @ignore
    Gives a paragraph style to the paragraphs and to the text typed next, and shows it on the ruler.
*/
- (void)_applyRulerParagraphStyle:(CPParagraphStyle)aParagraphStyle
{
    var targetRange = [self _rulerTargetRange];

    if (targetRange.length > 0)
    {
        [self _registerUndoOfAttributesInRange:targetRange];
        [_textStorage addAttribute:CPParagraphStyleAttributeName value:aParagraphStyle range:targetRange];
    }

    [_typingAttributes setObject:aParagraphStyle forKey:CPParagraphStyleAttributeName];
    [self _didChangeTypingAttributes];

    [self sizeToFit];
    [self setNeedsDisplay:YES];
    [self updateRuler];
}

// MARK: -
// MARK: Making markers and tab stops

/* @ignore
    Returns the markers for the tab stops and the indents of a paragraph style.
*/
- (CPArray)_rulerMarkersForParagraphStyle:(CPParagraphStyle)aParagraphStyle inRuler:(CPRulerView)aRulerView
{
    var markers = [],
        tabStops = [aParagraphStyle tabStops],
        count = [tabStops count];

    for (var i = 0; i < count; i++)
        markers.push([self _rulerMarkerForTab:tabStops[i] inRuler:aRulerView]);

    markers.push([self _rulerMarkerForObject:CPTextViewFirstLineIndentMarker imageName:"downIndent" indent:[aParagraphStyle firstLineHeadIndent] inRuler:aRulerView]);
    markers.push([self _rulerMarkerForObject:CPTextViewHeadIndentMarker imageName:"upIndent" indent:[aParagraphStyle headIndent] inRuler:aRulerView]);
    markers.push([self _rulerMarkerForObject:CPTextViewTailIndentMarker imageName:"upIndent" indent:[self _rulerTextEndForTailIndent:[aParagraphStyle tailIndent]] inRuler:aRulerView]);

    return markers;
}

/* @ignore
    Returns a marker for a tab stop. The user can remove it, unlike the marker of an indent.
*/
- (CPRulerMarker)_rulerMarkerForTab:(CPTextTab)aTab inRuler:(CPRulerView)aRulerView
{
    var marker = [self _rulerMarkerForObject:aTab imageName:_CPTextViewRulerImageNameForTab(aTab) indent:[aTab location] inRuler:aRulerView];

    [marker setRemovable:YES];

    return marker;
}

/* @ignore
    Returns a marker at a distance of anIndent from the start of the text.
*/
- (CPRulerMarker)_rulerMarkerForObject:(id)aRepresentedObject imageName:(CPString)anImageName indent:(float)anIndent inRuler:(CPRulerView)aRulerView
{
    var imageInfo = _CPTextViewRulerMarkerImage(anImageName),
        marker = [[CPRulerMarker alloc] initWithRulerView:aRulerView
                                           markerLocation:[self _rulerTextStart] + anIndent
                                                    image:imageInfo.image
                                              imageOrigin:imageInfo.origin];

    [marker setRepresentedObject:aRepresentedObject];

    return marker;
}

/* @ignore
    Returns \c YES if a marker stands for a tab stop, and \c NO if it stands for an indent.
*/
- (BOOL)_isRulerMarkerOfTab:(CPRulerMarker)aMarker
{
    return [[aMarker representedObject] isKindOfClass:[CPTextTab class]];
}

/* @ignore
    Returns a tab stop at a location on the ruler.
*/
- (CPTextTab)_rulerTabWithType:(CPTabStopType)aType atLocation:(float)aLocation
{
    return [[CPTextTab alloc] initWithType:aType location:aLocation - [self _rulerTextStart]];
}

/* @ignore */
- (CPInteger)_indexOfTab:(CPTextTab)aTab inTabs:(CPArray)tabs
{
    var count = [tabs count];

    for (var i = 0; i < count; i++)
        if ([tabs[i] location] === [aTab location] && [tabs[i] tabStopType] === [aTab tabStopType])
            return i;

    return CPNotFound;
}

// MARK: -
// MARK: Measuring the text

/* @ignore
    Returns the position, in the text view's coordinate system, where lines of text start.
*/
- (float)_rulerTextStart
{
    return _textContainerOrigin.x + [_textContainer lineFragmentPadding];
}

/* @ignore
    Returns the width available to lines of text.

    2026-12-24: Problem: a text view with a visible ruler raised an exception when it lost its text
    container. Cause: the ruler asked for the width of the text container, and there was none.
*/
- (float)_rulerTextWidth
{
    if (!_textContainer)
        return 0.0;

    return [_textContainer _layoutSize].width - 2.0 * [_textContainer lineFragmentPadding];
}

/* @ignore
    Returns where lines of text end, measured from the start of the text. A positive tail indent is measured from
    there as well, and a zero or negative one from the end of the available width.
*/
- (float)_rulerTextEndForTailIndent:(float)aTailIndent
{
    return aTailIndent > 0.0 ? aTailIndent : [self _rulerTextWidth] + aTailIndent;
}

/* @ignore
    Returns the indent that belongs to the location of a marker. A tail indent keeps the way in which it is measured,
    see -_rulerTextEndForTailIndent:.
*/
- (float)_rulerIndentAtMarker:(CPRulerMarker)aMarker
{
    var indent = [aMarker markerLocation] - [self _rulerTextStart];

    if ([aMarker representedObject] !== CPTextViewTailIndentMarker || [[self _rulerParagraphStyle] tailIndent] > 0.0)
        return indent;

    return MIN(0.0, indent - [self _rulerTextWidth]);
}

// MARK: -
// MARK: The limits of markers

/* @ignore
    Limits the location of a marker, in the text view's coordinate system. An indent stays within the available width.
    A tab stop also stays between its neighbors, and behind the text in front of the tabs that use it.
*/
- (float)_constrainedRulerLocation:(float)aLocation forMarker:(CPRulerMarker)aMarker
{
    var textStart = [self _rulerTextStart],
        location = aLocation - textStart;

    if (![self _isRulerMarkerOfTab:aMarker])
        return textStart + MAX(0.0, MIN([self _rulerTextWidth], location));

    // A tab stop that the user adds is not on the ruler yet.
    var paragraphStyle = [self _rulerParagraphStyle],
        isOnRuler = [[[aMarker ruler] markers] containsObjectIdenticalTo:aMarker],
        index = isOnRuler ? [self _indexOfTab:[aMarker representedObject] inTabs:[paragraphStyle tabStops]] : CPNotFound,
        limits = [self _limitsOfTabAtIndex:index location:location inStyle:paragraphStyle],
        minimum = MAX(limits.minimum, [self _minimumLocationOfTabAtIndex:index behindTextInStyle:paragraphStyle]);

    // If there is no room between the limits, the maximum decides.
    return textStart + MIN(limits.maximum, MAX(minimum, location));
}

/* @ignore
    Returns the limits that the start of the text, the end of its lines and the other tab stops set for a tab stop.
    @param anIndex the index of the tab stop, or CPNotFound for a new one
    @param aLocation the proposed location, which decides between which tab stops a new one is placed
    @return an object with a \c minimum and a \c maximum
*/
- (JSObject)_limitsOfTabAtIndex:(CPInteger)anIndex location:(float)aLocation inStyle:(CPParagraphStyle)aParagraphStyle
{
    var tabStops = [aParagraphStyle tabStops],
        count = [tabStops count],
        minimum = 0.0,
        maximum = MIN([self _rulerTextWidth], [self _rulerTextEndForTailIndent:[aParagraphStyle tailIndent]]);

    for (var i = 0; i < count; i++)
    {
        // Below 0 for a tab stop to the left, above 0 for one to the right, and 0 for the tab stop itself.
        var location = [tabStops[i] location],
            side = anIndex === CPNotFound ? location - aLocation : i - anIndex;

        if (side < 0)
            minimum = MAX(minimum, location + CPTextViewRulerTabStopDistance);
        else if (side > 0)
            maximum = MIN(maximum, location - CPTextViewRulerTabStopDistance);
    }

    return { minimum: minimum, maximum: maximum };
}

/*
    Returns the lowest location at which the tab stop at anIndex clears the text
    before every tab that uses it in the selected paragraphs, or 0 if no tab
    does. Assumes the tabs after each line terminator use the tab stops in
    order; CPNotFound denotes a new tab stop, which must clear the text before
    all tabs.
*/
- (float)_minimumLocationOfTabAtIndex:(CPInteger)anIndex behindTextInStyle:(CPParagraphStyle)aParagraphStyle
{
    var targetRange = [self _rulerTargetRange],
        end = CPMaxRange(targetRange),
        string = [_textStorage string],
        lineStart = targetRange.location,
        lineIndent = [aParagraphStyle firstLineHeadIndent],
        tabCount = 0,
        minimum = 0.0;

    for (var i = targetRange.location; i < end; i++)
    {
        var charCode = string.charCodeAt(i);

        if (_CPIsLineEndCharacter(charCode))
        {
            lineStart = i + 1;
            lineIndent = _CPIsParagraphEndCharacter(charCode) ? [aParagraphStyle firstLineHeadIndent] : [aParagraphStyle headIndent];
            tabCount = 0;
        }
        else if (string.charAt(i) === CPTabCharacter)
        {
            if (anIndex === CPNotFound || anIndex === tabCount)
            {
                var textEnd = i === lineStart ? lineIndent
                                              : CGRectGetMaxX([_layoutManager boundingRectForGlyphRange:CPMakeRange(i - 1, 1) inTextContainer:_textContainer]);

                minimum = MAX(minimum, textEnd + CPTextViewRulerTabStopDistance);
            }

            tabCount++;
        }
    }

    return minimum;
}

@end
