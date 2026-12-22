/*
 * SegmentedDemosViewController.j
 * ControlsKitchenSink
 *
 * Copyright (c) 2026 Daniel Böhringer, David Richardson
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 */

/*
    The Demos pane of the Segmented tab: uses of a segmented control that developers may not have
    thought of, each a complete small interface. They are also the test bed for the cell-based
    CPSegmentedControl: a demo is enabled once the control provides the API it needs, and until
    then it is in place, disabled, with a note that names that API.

    - Navigation: Back and Forward, where a click steps once and a held press shows the history.
    - View Options: a view switcher whose segments each offer that view's sort order on a held
      press, without switching views.
    - Zoom: zoom out, the scale and zoom in over a drawing, where a click on the scale returns to
      100% and a held press offers every level. The drawing zooms by -scaleUnitSquareToSize:, as
      in a drawing program, and a readout shows the model, so the demo also checks scaling. The
      menu enables one of its items by a binding and the others by validation.
    - Audio Transport: waits for tool tips on its segments.

    The first three show one pattern from three sides: a segment that acts on a click and offers
    choices on a held press. None of the demos uses API that does not exist yet, so nothing here
    raises an exception or silently does nothing.

    The pane has two columns, each a stack of demos.
*/

@import <Foundation/Foundation.j>
@import <AppKit/AppKit.j>

@import "KitchenSinkColumnsView.j"

var SegmentedDemosMargin        = 15.0,
    SegmentedDemosInnerX        = 15.0,
    SegmentedDemosControlHeight = 24.0,
    SegmentedDemosCaptionHeight = 16.0,
    SegmentedDemosRowGap        = 10.0,
    SegmentedDemosNoteHeight    = 64.0,
    SegmentedDemosZoomHeight    = 110.0,
    SegmentedDemosPlaces        = [@"Home", @"Music", @"Photos"],
    SegmentedDemosViews         = [@"List", @"Icons", @"Grid"],
    SegmentedDemosSortOrders    = [@"Name", @"Date Modified", @"Size"],
    SegmentedDemosZoomLevels    = [0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 4.0];

/*
    A figure in the zoom demo's drawing: a view styled with CSS. A click on it selects it, so
    that the view the click reaches tells whether hit testing is right at the current scale.
*/
@implementation _SegmentedZoomFigure : CPView

- (void)mouseDown:(CPEvent)anEvent
{
    [[[self superview] superview] selectFigure:self];
}

@end

/*
    A figure that draws itself in -drawRect: with CGContext: a five-pointed star with an outline.
    It stands for the figures of a drawing program, which draw with these primitives, and it is
    the case that matters most under -scaleUnitSquareToSize:: it must stay whole and in place at
    every scale.
*/
@implementation _SegmentedZoomDrawnFigure : _SegmentedZoomFigure

- (void)drawRect:(CGRect)aRect
{
    var context = [[CPGraphicsContext currentContext] graphicsPort],
        bounds = [self bounds],
        centre = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds)),
        outer = MIN(CGRectGetWidth(bounds), CGRectGetHeight(bounds)) / 2.0 - 2.0,
        inner = outer * 0.45;

    [self _addStarPathToContext:context centre:centre outer:outer inner:inner];
    CGContextSetFillColor(context, [CPColor colorWithRed:0.95 green:0.75 blue:0.25 alpha:1.0]);
    CGContextFillPath(context);

    [self _addStarPathToContext:context centre:centre outer:outer inner:inner];
    CGContextSetStrokeColor(context, [CPColor colorWithWhite:0.3 alpha:1.0]);
    CGContextSetLineWidth(context, 1.5);
    CGContextStrokePath(context);
}

/*
    Adds a closed five-pointed star to the path of aContext, its points on a circle of radius
    anOuter and its inner corners on a circle of radius anInner, round aCentre.
*/
- (void)_addStarPathToContext:(CGContext)aContext centre:(CGPoint)aCentre outer:(float)anOuter inner:(float)anInner
{
    CGContextBeginPath(aContext);

    for (var i = 0; i < 10; i++)
    {
        var radius = (i % 2) ? anInner : anOuter,
            angle = -Math.PI / 2.0 + i * Math.PI / 5.0,
            x = aCentre.x + radius * Math.cos(angle),
            y = aCentre.y + radius * Math.sin(angle);

        if (i === 0)
            CGContextMoveToPoint(aContext, x, y);
        else
            CGContextAddLineToPoint(aContext, x, y);
    }

    CGContextClosePath(aContext);
}

@end

/*
    The selection marker: a dashed outline that lets clicks through to the figure beneath it.
*/
@implementation _SegmentedZoomSelectionMarker : CPView

- (CPView)hitTest:(CGPoint)aPoint
{
    return nil;
}

@end

/*
    The drawing of the zoom demo, zoomed as a drawing program zooms its drawing view: by
    -scaleUnitSquareToSize:, which scales the view's own coordinate system, while the frame is
    set to the drawing's size at the scale, so that the scroll view's extent follows. The clip
    view itself is never scaled. Everything inside is in drawing coordinates:
    - a grid in the style of a blueprint, which is the view's CSS background: white lines on a
      blue close to that of Apple's Xcode and TestFlight icons, faint every 20 points and
      stronger every 100;
    - four figures in a group at the centre of the drawing: three styled with CSS and a star
      drawn in -drawRect:, into a canvas;
    - a selection marker, a dashed yellow outline round the selected figure, which shows on the
      blue, placed by converting the figure's bounds into the drawing's coordinates.

    A click on a figure selects it; a click on the background clears the selection. A press and
    drag on the background pans the view; the cursor is the closed hand while it pans. The
    pointer's location in drawing coordinates goes to the delegate as the pointer moves, through
    a tracking area for the visible rectangle. It is document content, so its colours do not
    follow the appearance.
*/
@implementation _SegmentedZoomDrawingView : CPView
{
    id      _delegate @accessors(property=delegate);
    CPView  _figures;
    CPView  _selectionMarker;
    CPView  _selectedFigure;
    CGPoint _panStartLocation;
    CGPoint _panStartOrigin;
}

- (id)initWithFrame:(CGRect)aFrame
{
    self = [super initWithFrame:aFrame];

    if (self)
    {
        [self setBackgroundColor:[CPColor colorWithCSSDictionary:@{
            @"background-color": @"rgb(28, 117, 230)",
            @"background-image": @"linear-gradient(to right, rgba(255, 255, 255, 0.50) 1px, transparent 1px), " +
                                 @"linear-gradient(to bottom, rgba(255, 255, 255, 0.50) 1px, transparent 1px), " +
                                 @"linear-gradient(to right, rgba(255, 255, 255, 0.22) 1px, transparent 1px), " +
                                 @"linear-gradient(to bottom, rgba(255, 255, 255, 0.22) 1px, transparent 1px)",
            @"background-size": @"100px 100px, 100px 100px, 20px 20px, 20px 20px"
        }]];

        _figures = [[CPView alloc] initWithFrame:CGRectMake(0.0, 0.0, 320.0, 240.0)];

        [self _addFigure:[_SegmentedZoomFigure class] frame:CGRectMake(20.0, 20.0, 80.0, 80.0) style:@{ @"background-color": @"rgb(242, 115, 115)", @"border-radius": @"50%" }];
        [self _addFigure:[_SegmentedZoomFigure class] frame:CGRectMake(140.0, 40.0, 100.0, 60.0) style:@{ @"background-color": @"rgb(102, 153, 242)" }];
        [self _addFigure:[_SegmentedZoomFigure class] frame:CGRectMake(260.0, 120.0, 60.0, 100.0) style:@{ @"background-color": @"rgb(115, 204, 128)", @"border-radius": @"50%" }];
        [self _addFigure:[_SegmentedZoomDrawnFigure class] frame:CGRectMake(60.0, 130.0, 100.0, 100.0) style:nil];

        [self addSubview:_figures];

        _selectionMarker = [[_SegmentedZoomSelectionMarker alloc] initWithFrame:CGRectMakeZero()];
        [_selectionMarker setBackgroundColor:[CPColor colorWithCSSDictionary:@{ @"border": @"2px dashed rgb(255, 214, 10)", @"box-sizing": @"border-box" }]];
        [_selectionMarker setHidden:YES];
        [self addSubview:_selectionMarker];

        [self _centreFigures];

        [self addTrackingArea:[[CPTrackingArea alloc] initWithRect:CGRectMakeZero()
                                                          options:CPTrackingMouseMoved | CPTrackingInVisibleRect | CPTrackingActiveInKeyWindow
                                                            owner:self
                                                         userInfo:nil]];
    }

    return self;
}

- (void)_addFigure:(Class)aClass frame:(CGRect)aFrame style:(CPDictionary)aStyle
{
    var figure = [[aClass alloc] initWithFrame:aFrame];

    if (aStyle)
        [figure setBackgroundColor:[CPColor colorWithCSSDictionary:aStyle]];

    [_figures addSubview:figure];
}

/*
    Keeps the group of figures at the centre of the drawing, which is the view's bounds.
*/
- (void)_centreFigures
{
    if (!_figures)
        return;

    var size = [_figures frameSize],
        bounds = [self bounds];

    [_figures setFrameOrigin:CGPointMake(FLOOR(CGRectGetMidX(bounds) - size.width / 2.0), FLOOR(CGRectGetMidY(bounds) - size.height / 2.0))];
    [self _placeSelectionMarker];
}

- (void)setFrameSize:(CGSize)aSize
{
    [super setFrameSize:aSize];
    [self _centreFigures];
}

/*
    The frame of the group of figures, in drawing coordinates.
*/
- (CGRect)figuresFrame
{
    return [_figures frame];
}

/*
    Selects aFigure, or clears the selection for nil.
*/
- (void)selectFigure:(CPView)aFigure
{
    _selectedFigure = aFigure;
    [self _placeSelectionMarker];
}

- (void)_placeSelectionMarker
{
    if (!_selectedFigure)
    {
        [_selectionMarker setHidden:YES];
        return;
    }

    [_selectionMarker setFrame:CGRectInset([self convertRect:[_selectedFigure bounds] fromView:_selectedFigure], -4.0, -4.0)];
    [_selectionMarker setHidden:NO];
}

/*
    A press on the background clears the selection and starts a pan.
*/
- (void)mouseDown:(CPEvent)anEvent
{
    var clipView = [[self enclosingScrollView] contentView];

    [self selectFigure:nil];

    _panStartLocation = [anEvent locationInWindow];
    _panStartOrigin = CGPointMakeCopy([clipView bounds].origin);

    [[CPCursor closedHandCursor] set];
}

/*
    Moves the visible area against the pointer, so that the drawing follows it. The clip view is
    not scaled, so a point of pointer movement is a point of its coordinates.
*/
- (void)mouseDragged:(CPEvent)anEvent
{
    var scrollView = [self enclosingScrollView],
        clipView = [scrollView contentView],
        location = [anEvent locationInWindow];

    [clipView scrollToPoint:CGPointMake(_panStartOrigin.x - (location.x - _panStartLocation.x), _panStartOrigin.y - (location.y - _panStartLocation.y))];
    [scrollView reflectScrolledClipView:clipView];
}

- (void)mouseUp:(CPEvent)anEvent
{
    [[CPCursor arrowCursor] set];
}

/*
    Reports the pointer's location in drawing coordinates.
*/
- (void)mouseMoved:(CPEvent)anEvent
{
    [_delegate drawingView:self pointerDidMoveTo:[self convertPoint:[anEvent locationInWindow] fromView:nil]];
}

@end

@implementation SegmentedDemosViewController : CPViewController
{
    CPSegmentedControl  _navigationControl;
    CPSegmentedControl  _placesControl;
    CPArray             _backHistory;
    CPArray             _forwardHistory;
    CPString            _currentPlace;

    CPSegmentedControl  _viewControl;
    CPTextField         _viewDescription;
    CPArray             _sortOrders;

    CPSegmentedControl  _transportControl;
    CPSegmentedControl  _zoomControl;
    CPMenu              _zoomMenu;
    CPScrollView        _zoomScrollView;
    CPTextField         _zoomReadout;
    float               _zoomScale;
    CGSize              _drawingSize;
    CGPoint             _pointerLocation;
}

- (void)loadView
{
    var containerView = [[KitchenSinkColumnsView alloc] initWithFrame:CGRectMake(0.0, 0.0, 560.0, 460.0)],
        boxWidth = (CGRectGetWidth([containerView bounds]) - 3.0 * SegmentedDemosMargin) / 2.0,
        leftColumn = [self _columnWithBoxes:[[self _makeNavigationBoxWithWidth:boxWidth], [self _makeViewOptionsBoxWithWidth:boxWidth]] width:boxWidth],
        rightColumn = [self _columnWithBoxes:[[self _makeZoomBoxWithWidth:boxWidth], [self _makeTransportBoxWithWidth:boxWidth]] width:boxWidth];

    [containerView setLeftColumn:leftColumn rightColumn:rightColumn margin:SegmentedDemosMargin];
    [self setView:containerView];
}

/*
    A column of demos: the boxes one above another, a margin apart, each as wide as the column.
*/
- (CPView)_columnWithBoxes:(CPArray)someBoxes width:(float)aWidth
{
    var column = [[CPView alloc] initWithFrame:CGRectMake(0.0, 20.0, aWidth, 0.0)],
        y = 0.0;

    for (var i = 0; i < someBoxes.length; i++)
    {
        var box = someBoxes[i];

        [box setFrame:CGRectMake(0.0, y, aWidth, CGRectGetHeight([box frame]))];
        [box setAutoresizingMask:CPViewWidthSizable];
        [column addSubview:box];

        y += CGRectGetHeight([box frame]) + SegmentedDemosMargin;
    }

    [column setFrameSize:CGSizeMake(aWidth, MAX(0.0, y - SegmentedDemosMargin))];

    return column;
}

// --------------------------------------------------------------------------------
// Navigation
// --------------------------------------------------------------------------------

/*
    Back and Forward with history, as in a browser: a momentary pair where a click steps once
    and a press held on either segment shows the places in that direction, the nearest first.
    Neither segment shows the menu indicator, as in Safari: the history is there for those who
    know to hold. A segment with nowhere to go is disabled, and its menu is empty, so a held press
    opens nothing.

    A select-one control below stands for the content: choosing a place goes there, and it
    always shows where the history has arrived.
*/
- (CPBox)_makeNavigationBoxWithWidth:(float)aWidth
{
    var box = [[CPBox alloc] initWithFrame:CGRectMake(0.0, 0.0, aWidth, 100.0)],
        content = [box contentView],
        y = 10.0;

    [box setTitle:@"Navigation"];

    _backHistory = [];
    _forwardHistory = [];
    _currentPlace = SegmentedDemosPlaces[0];

    y = [self _addCaption:@"Back and forward; hold either for its history" toView:content atY:y width:aWidth];

    _navigationControl = [[CPSegmentedControl alloc] initWithFrame:CGRectMake(SegmentedDemosInnerX, y, 0.0, SegmentedDemosControlHeight)];
    [_navigationControl setSegmentCount:2];
    [_navigationControl setLabel:@"‹" forSegment:0];
    [_navigationControl setLabel:@"›" forSegment:1];
    [_navigationControl setWidth:32.0 forSegment:0];
    [_navigationControl setWidth:32.0 forSegment:1];
    [_navigationControl setMenu:[[CPMenu alloc] initWithTitle:@"Back"] forSegment:0];
    [_navigationControl setMenu:[[CPMenu alloc] initWithTitle:@"Forward"] forSegment:1];
    [_navigationControl setTrackingMode:CPSegmentSwitchTrackingMomentary];
    [_navigationControl sizeToFit];
    [_navigationControl setTarget:self];
    [_navigationControl setAction:@selector(navigate:)];
    [content addSubview:_navigationControl];
    y += SegmentedDemosControlHeight + SegmentedDemosRowGap;

    _placesControl = [CPSegmentedControl segmentedControlWithLabels:SegmentedDemosPlaces
                                                       trackingMode:CPSegmentSwitchTrackingSelectOne
                                                             target:self
                                                             action:@selector(choosePlace:)];
    [_placesControl setFrameOrigin:CGPointMake(SegmentedDemosInnerX, y)];
    [content addSubview:_placesControl];
    y += SegmentedDemosControlHeight + SegmentedDemosRowGap;

    y = [self _addNote:@"Choose places below to build a history. Click Back or Forward to step once; hold either to jump to any place in its history."
                toView:content
                   atY:y
                 width:aWidth];

    [box setFrameSize:CGSizeMake(aWidth, y + 25.0)];
    [self _updateNavigation];

    return box;
}

/*
    The places control's action: go to the chosen place.
*/
- (void)choosePlace:(id)sender
{
    var place = SegmentedDemosPlaces[[sender selectedSegment]];

    if (!place || place === _currentPlace)
        return;

    _backHistory.push(_currentPlace);
    _forwardHistory = [];
    _currentPlace = place;

    [self _updateNavigation];
}

/*
    The navigation control's action: one step back or forward. The control is momentary, so the
    selected segment is the one clicked.
*/
- (void)navigate:(id)sender
{
    [self _moveInHistory:[sender selectedSegment] === 0 ? -1 : 1];
}

/*
    A place from a history menu. Its tag is the number of steps, negative going back.
*/
- (void)chooseHistoryItem:(id)sender
{
    [self _moveInHistory:[sender tag]];
}

- (void)_moveInHistory:(int)aCount
{
    for (var i = 0; i < Math.abs(aCount); i++)
    {
        if (aCount < 0 && _backHistory.length)
        {
            _forwardHistory.push(_currentPlace);
            _currentPlace = _backHistory.pop();
        }
        else if (aCount > 0 && _forwardHistory.length)
        {
            _backHistory.push(_currentPlace);
            _currentPlace = _forwardHistory.pop();
        }
    }

    [self _updateNavigation];
}

/*
    Shows the current place, enables each direction that has somewhere to go, and fills each
    history menu with its places, the nearest first.
*/
- (void)_updateNavigation
{
    [_placesControl setSelectedSegment:[SegmentedDemosPlaces indexOfObject:_currentPlace]];
    [_navigationControl setEnabled:_backHistory.length > 0 forSegment:0];
    [_navigationControl setEnabled:_forwardHistory.length > 0 forSegment:1];

    [self _fillHistoryMenu:[_navigationControl menuForSegment:0] withPlaces:_backHistory direction:-1];
    [self _fillHistoryMenu:[_navigationControl menuForSegment:1] withPlaces:_forwardHistory direction:1];
}

- (void)_fillHistoryMenu:(CPMenu)aMenu withPlaces:(CPArray)somePlaces direction:(int)aDirection
{
    [aMenu removeAllItems];

    for (var i = somePlaces.length - 1, steps = 1; i >= 0; i--, steps++)
    {
        var item = [aMenu addItemWithTitle:somePlaces[i] action:@selector(chooseHistoryItem:) keyEquivalent:@""];

        [item setTarget:self];
        [item setTag:aDirection * steps];
    }
}

// --------------------------------------------------------------------------------
// View Options
// --------------------------------------------------------------------------------

/*
    A view switcher with options: a select-one control that chooses how a folder is shown, where
    a press held on any segment offers that view's sort order. Each view keeps its own order, and
    the menu shows it with a checkmark. Every segment shows the menu indicator, because nothing
    else would tell the user that the options are there.

    Choosing an order does not switch views, as in canonical AppKit, where a menu choice never
    changes the selection: holding Icons while List is shown sets the order that Icons will use.
    The description below follows the view that is shown.
*/
- (CPBox)_makeViewOptionsBoxWithWidth:(float)aWidth
{
    var box = [[CPBox alloc] initWithFrame:CGRectMake(0.0, 0.0, aWidth, 100.0)],
        content = [box contentView],
        y = 10.0;

    [box setTitle:@"View Options"];

    _sortOrders = SegmentedDemosViews.map(function() { return SegmentedDemosSortOrders[0]; });

    y = [self _addCaption:@"Choose a view; hold any view for its sort order" toView:content atY:y width:aWidth];

    _viewControl = [CPSegmentedControl segmentedControlWithLabels:SegmentedDemosViews
                                                     trackingMode:CPSegmentSwitchTrackingSelectOne
                                                           target:self
                                                           action:@selector(chooseView:)];

    for (var i = 0; i < SegmentedDemosViews.length; i++)
    {
        [_viewControl setMenu:[self _makeSortMenuForView:i] forSegment:i];
        [_viewControl setShowsMenuIndicator:YES forSegment:i];
    }

    [_viewControl setSelectedSegment:0];
    [_viewControl sizeToFit];
    [_viewControl setFrameOrigin:CGPointMake(SegmentedDemosInnerX, y)];
    [content addSubview:_viewControl];
    y += SegmentedDemosControlHeight + SegmentedDemosRowGap;

    _viewDescription = [CPTextField labelWithTitle:@""];
    [_viewDescription setFrame:CGRectMake(SegmentedDemosInnerX, y, aWidth - 2.0 * SegmentedDemosInnerX, 20.0)];
    [_viewDescription setAutoresizingMask:CPViewWidthSizable];
    [content addSubview:_viewDescription];
    y += 20.0 + SegmentedDemosRowGap;

    y = [self _addNote:@"Hold a view that is not shown and change its order: the view stays as it is, and the order waits for that view."
                toView:content
                   atY:y
                 width:aWidth];

    [box setFrameSize:CGSizeMake(aWidth, y + 25.0)];
    [self _updateViewDescription];

    return box;
}

/*
    The sort menu of one view. Each item's tag is the view's index times ten plus the order's
    index.
*/
- (CPMenu)_makeSortMenuForView:(int)aView
{
    var menu = [[CPMenu alloc] initWithTitle:SegmentedDemosViews[aView]];

    for (var i = 0; i < SegmentedDemosSortOrders.length; i++)
    {
        var item = [menu addItemWithTitle:@"Sort by " + SegmentedDemosSortOrders[i] action:@selector(chooseSortOrder:) keyEquivalent:@""];

        [item setTarget:self];
        [item setTag:aView * 10 + i];
        [item setState:i === 0 ? CPOnState : CPOffState];
    }

    return menu;
}

/*
    The view control's action: show the chosen view with its own order.
*/
- (void)chooseView:(id)sender
{
    [self _updateViewDescription];
}

/*
    An order from a view's menu: it becomes that view's order, and the checkmark moves to it.
*/
- (void)chooseSortOrder:(id)sender
{
    var view = FLOOR([sender tag] / 10),
        order = [sender tag] % 10,
        items = [[_viewControl menuForSegment:view] itemArray];

    _sortOrders[view] = SegmentedDemosSortOrders[order];

    for (var i = 0; i < items.length; i++)
        [items[i] setState:i === order ? CPOnState : CPOffState];

    [self _updateViewDescription];
}

- (void)_updateViewDescription
{
    var view = [_viewControl selectedSegment];

    [_viewDescription setStringValue:SegmentedDemosViews[view] + @" view, sorted by " + _sortOrders[view]];
}

// --------------------------------------------------------------------------------
// Audio Transport
// --------------------------------------------------------------------------------

/*
    An audio transport bar: Previous, Rewind, Play or Pause, Fast Forward and Next, in one
    momentary control. In AppKit Rewind and Fast Forward repeat their action while held, which
    is the momentary accelerator tracking mode, and each segment has a tool tip. The labels are
    the Unicode transport symbols, because the theme has no transport images.
*/
- (CPBox)_makeTransportBoxWithWidth:(float)aWidth
{
    var box = [[CPBox alloc] initWithFrame:CGRectMake(0.0, 0.0, aWidth, 100.0)],
        content = [box contentView],
        labels = [@"⏮", @"⏪", @"▶", @"⏩", @"⏭"],
        y = 10.0;

    [box setTitle:@"Audio Transport"];

    y = [self _addCaption:@"Previous, rewind, play, fast forward, next" toView:content atY:y width:aWidth];

    _transportControl = [[CPSegmentedControl alloc] initWithFrame:CGRectMake(SegmentedDemosInnerX, y, 0.0, SegmentedDemosControlHeight)];
    [_transportControl setSegmentCount:labels.length];

    for (var i = 0; i < labels.length; i++)
    {
        [_transportControl setLabel:labels[i] forSegment:i];
        [_transportControl setTag:i forSegment:i];
    }

    [_transportControl sizeToFit];
    [_transportControl setTrackingMode:CPSegmentSwitchTrackingMomentary];
    [_transportControl setEnabled:NO];
    [content addSubview:_transportControl];
    y += SegmentedDemosControlHeight + SegmentedDemosRowGap;

    y = [self _addNote:@"Waits for momentary accelerator tracking, so that holding rewind or fast forward repeats its action, and for a tool tip on each segment. Enabled when the cell-based CPSegmentedControl provides them."
                toView:content
                   atY:y
                 width:aWidth];

    [box setFrameSize:CGSizeMake(aWidth, y + 25.0)];

    return box;
}

// --------------------------------------------------------------------------------
// Zoom
// --------------------------------------------------------------------------------

/*
    A zoom control over a drawing: zoom out, the scale, and zoom in. The middle segment shows the
    scale and has a menu of levels, marked by the menu indicator. As in AppKit, a click on it
    returns to actual size, centred on the figures, and a press held on it opens the menu. Zoom
    out and zoom in step through the same levels as the menu, from 25% to 400% with 100% in the
    middle.

    The drawing is zoomed as a drawing program zooms: -scaleUnitSquareToSize: scales the drawing
    view's coordinate system, and its frame becomes the drawing's size at the new scale. The scroll
    view does not magnify. A readout below the view shows the scale, the drawing view's bounds and
    the pointer in drawing coordinates, so that the model can be compared with what is drawn: at
    every scale the bounds must stay the drawing's size, and the pointer must match the grid.
*/
- (CPBox)_makeZoomBoxWithWidth:(float)aWidth
{
    var box = [[CPBox alloc] initWithFrame:CGRectMake(0.0, 0.0, aWidth, 100.0)],
        content = [box contentView],
        y = 10.0;

    [box setTitle:@"Zoom"];

    y = [self _addCaption:@"Zoom out, scale, zoom in" toView:content atY:y width:aWidth];

    _zoomControl = [[CPSegmentedControl alloc] initWithFrame:CGRectMake(SegmentedDemosInnerX, y, 0.0, SegmentedDemosControlHeight)];
    [_zoomControl setSegmentCount:3];
    [_zoomControl setLabel:@"−" forSegment:0];
    [_zoomControl setLabel:@"100%" forSegment:1];
    [_zoomControl setLabel:@"+" forSegment:2];

    for (var i = 0; i < 3; i++)
        [_zoomControl setTag:i forSegment:i];

    _zoomMenu = [self _makeZoomMenu];
    [_zoomControl setMenu:_zoomMenu forSegment:1];
    [_zoomControl setShowsMenuIndicator:YES forSegment:1];
    [_zoomControl sizeToFit];
    [_zoomControl setTrackingMode:CPSegmentSwitchTrackingMomentary];
    [_zoomControl setTarget:self];
    [_zoomControl setAction:@selector(zoom:)];
    [content addSubview:_zoomControl];
    y += SegmentedDemosControlHeight + SegmentedDemosRowGap;

    var drawingView = [[_SegmentedZoomDrawingView alloc] initWithFrame:CGRectMake(0.0, 0.0, 400.0, 300.0)];

    [drawingView setDelegate:self];
    _zoomScale = 1.0;
    _drawingSize = CGSizeMake(400.0, 300.0);
    _pointerLocation = nil;

    /*
        A white frame, three points wide, just outside the drawing, so that the drawing reads as a
        sheet anchored in the box. It is a custom box behind the scroll view, the canonical way to
        draw a border of a chosen width and colour; a scroll view's line border is always one
        point, and a heavy black line would overpower the blueprint. A shadow without an offset
        lifts the sheet off the box. It is strong enough to see at a glance, because the demo
        also shows CPView's shadow (canonical AppKit's shadow property): a shadow too faint to
        notice would neither demonstrate nor test it.
    */
    var frame = [[CPBox alloc] initWithFrame:CGRectMake(SegmentedDemosInnerX - 3.0, y - 3.0, aWidth - 2.0 * SegmentedDemosInnerX + 6.0, SegmentedDemosZoomHeight + 6.0)];

    [frame setBoxType:CPBoxCustom];
    [frame setBorderType:CPLineBorder];
    [frame setBorderWidth:3.0];
    [frame setBorderColor:[CPColor whiteColor]];
    [frame setFillColor:[CPColor clearColor]];
    [frame setTitlePosition:CPNoTitle];
    [frame setShadow:[CPShadow shadowWithOffset:CGSizeMakeZero() blurRadius:24.0 color:[CPColor colorWithWhite:0.0 alpha:0.9]]];
    [frame setAutoresizingMask:CPViewWidthSizable];
    [content addSubview:frame];

    _zoomScrollView = [[CPScrollView alloc] initWithFrame:CGRectMake(SegmentedDemosInnerX, y, aWidth - 2.0 * SegmentedDemosInnerX, SegmentedDemosZoomHeight)];
    [_zoomScrollView setBorderType:CPNoBorder];
    [_zoomScrollView setAutohidesScrollers:YES];
    [_zoomScrollView setAutoresizingMask:CPViewWidthSizable];
    [_zoomScrollView setDocumentView:drawingView];
    [_zoomScrollView setPostsFrameChangedNotifications:YES];
    [[CPNotificationCenter defaultCenter] addObserver:self selector:@selector(zoomScrollViewFrameDidChange:) name:CPViewFrameDidChangeNotification object:_zoomScrollView];
    [content addSubview:_zoomScrollView];
    y += SegmentedDemosZoomHeight + 7.0;

    _zoomReadout = [CPTextField labelWithTitle:@""];
    [_zoomReadout setFont:[CPFont systemFontOfSize:11.0]];
    [_zoomReadout setFrame:CGRectMake(SegmentedDemosInnerX, y, aWidth - 2.0 * SegmentedDemosInnerX, SegmentedDemosCaptionHeight)];
    [_zoomReadout setAutoresizingMask:CPViewWidthSizable];
    [content addSubview:_zoomReadout];
    y += SegmentedDemosCaptionHeight + SegmentedDemosRowGap;

    [self _sizeDrawing];
    [self _setZoomScale:1.0 centredAt:[self _figuresCentre]];

    // The binding asks for the scale that fits at once, so it waits for the scroll view.
    [[_zoomMenu itemWithTitle:@"Zoom to Fit"] bind:CPEnabledBinding
                                          toObject:self
                                       withKeyPath:@"zoomedToFit"
                                           options:@{ CPValueTransformerNameBindingOption: CPNegateBooleanTransformerName }];

    y = [self _addNote:@"Drag the background to pan; click a figure to select it. Click the scale for 100%, or hold it for its menu.\n\n" +
                        @"The drawing zooms with scaleUnitSquareToSize:, and the star is drawn with CGContext in drawRect:, as in a drawing program. At every scale:\n" +
                        @"• the star stays whole and in place;\n" +
                        @"• the selection outlines the figure clicked;\n" +
                        @"• the pointer matches the 20-point grid;\n" +
                        @"• the bounds stay the drawing's size."
                toView:content
                   atY:y
                 width:aWidth
                height:140.0];

    [box setFrameSize:CGSizeMake(aWidth, y + 25.0)];

    return box;
}

/*
    The menu of the scale segment: Zoom to Fit and Center Figures, then a level for each step, so
    that the levels form one scale with 100% in the middle. Each level's tag is its percentage,
    and the current level has a checkmark.

    The first two are disabled when they would change nothing, each in one of AppKit's two ways:
    Zoom to Fit by a binding, Center Figures by -validateMenuItem:.
*/
- (CPMenu)_makeZoomMenu
{
    var menu = [[CPMenu alloc] initWithTitle:@"Scale"];

    [[menu addItemWithTitle:@"Zoom to Fit" action:@selector(zoomToFit:) keyEquivalent:@""] setTarget:self];
    [[menu addItemWithTitle:@"Center Figures" action:@selector(centreFigures:) keyEquivalent:@""] setTarget:self];
    [menu addItem:[CPMenuItem separatorItem]];

    for (var i = 0; i < SegmentedDemosZoomLevels.length; i++)
    {
        var level = SegmentedDemosZoomLevels[i],
            item = [menu addItemWithTitle:Math.round(level * 100.0) + @"%" action:@selector(chooseZoomLevel:) keyEquivalent:@""];

        [item setTarget:self];
        [item setTag:Math.round(level * 100.0)];
        [item setState:level === 1.0 ? CPOnState : CPOffState];
    }

    return menu;
}

/*
    The zoom control's action. The control is momentary, so the selected segment is the one
    clicked: zoom out, actual size, or zoom in. Zooming out and in keeps the centre of the visible
    area; actual size centres the figures.
*/
- (void)zoom:(id)sender
{
    switch ([sender selectedSegment])
    {
        case 0:
            var lower = SegmentedDemosZoomLevels.filter(function(aLevel) { return aLevel < _zoomScale - 0.001; });
            [self _setZoomScale:lower.length ? lower[lower.length - 1] : SegmentedDemosZoomLevels[0] centredAt:nil];
            break;

        case 1:
            [self _setZoomScale:1.0 centredAt:[self _figuresCentre]];
            break;

        case 2:
            var higher = SegmentedDemosZoomLevels.filter(function(aLevel) { return aLevel > _zoomScale + 0.001; });
            [self _setZoomScale:higher.length ? higher[0] : SegmentedDemosZoomLevels[SegmentedDemosZoomLevels.length - 1] centredAt:nil];
            break;
    }
}

/*
    A level from the scale menu, keeping the centre of the visible area.
*/
- (void)chooseZoomLevel:(id)sender
{
    [self _setZoomScale:[sender tag] / 100.0 centredAt:nil];
}

/*
    Zoom to Fit: the largest scale at which all the figures are visible, with a margin, centred
    on them.
*/
- (void)zoomToFit:(id)sender
{
    [self _setZoomScale:[self _fittingScale] centredAt:[self _figuresCentre]];
}

- (float)_fittingScale
{
    var visibleSize = [[_zoomScrollView contentView] frameSize],
        figures = CGRectInset([[_zoomScrollView documentView] figuresFrame], -20.0, -20.0);

    return [self _limitedScale:MIN(visibleSize.width / CGRectGetWidth(figures), visibleSize.height / CGRectGetHeight(figures))];
}

/*
    Whether the scale is the one that Zoom to Fit gives. The enabled state of that item is bound
    to the opposite.
*/
- (BOOL)isZoomedToFit
{
    return ABS([self _fittingScale] - _zoomScale) < 0.001;
}

/*
    Center Figures: brings the figures back after a pan, at the same scale.
*/
- (void)centreFigures:(id)sender
{
    [self _setZoomScale:_zoomScale centredAt:[self _figuresCentre]];
}

/*
    Center Figures is disabled while the figures are centred. The drawing places them on whole
    units, which a change of scale can shift by one, so they count as centred within two units, or
    two points at a scale below 100%. Every other menu item in the demos can always be chosen.
*/
- (BOOL)validateMenuItem:(CPMenuItem)anItem
{
    if ([anItem action] !== @selector(centreFigures:))
        return YES;

    var origin = [[_zoomScrollView contentView] bounds].origin,
        centred = [self _scrollPointForCentre:[self _figuresCentre]],
        tolerance = 2.0 * MAX(1.0, _zoomScale);

    return ABS(origin.x - centred.x) > tolerance || ABS(origin.y - centred.y) > tolerance;
}

/*
    The centre of the figures, in drawing coordinates.
*/
- (CGPoint)_figuresCentre
{
    var figures = [[_zoomScrollView documentView] figuresFrame];

    return CGPointMake(CGRectGetMidX(figures), CGRectGetMidY(figures));
}

/*
    Sets the drawing's size: large enough that, at the smallest scale, it still fills the scroll
    view, so that the drawing never ends short of the view; never below 400 by 300 points. The
    drawing view's frame is that size at the current scale.
*/
- (void)_sizeDrawing
{
    var size = [_zoomScrollView frameSize],
        smallest = SegmentedDemosZoomLevels[0];

    _drawingSize = CGSizeMake(Math.ceil(MAX(400.0, size.width / smallest)), Math.ceil(MAX(300.0, size.height / smallest)));

    [[_zoomScrollView documentView] setFrameSize:CGSizeMake(_drawingSize.width * _zoomScale, _drawingSize.height * _zoomScale)];
}

/*
    The scroll view widens with the window: the drawing grows with it, and the figures come back
    to the centre.
*/
- (void)zoomScrollViewFrameDidChange:(CPNotification)aNotification
{
    [self _sizeDrawing];
    [self _setZoomScale:_zoomScale centredAt:[self _figuresCentre]];
}

/*
    Zooms the drawing to aScale, limited to the levels' range, and brings aPoint, in drawing
    coordinates, to the centre of the visible area; for nil, the point at the centre stays there.

    The drawing view's coordinate system is scaled by the ratio of the new scale to the old with
    -scaleUnitSquareToSize:, and its frame becomes the drawing's size at the new scale. Canonical
    AppKit does not redisplay after -scaleUnitSquareToSize:, so the view is marked for display.
*/
- (void)_setZoomScale:(float)aScale centredAt:(CGPoint)aPoint
{
    [self willChangeValueForKey:@"zoomedToFit"];

    var scale = [self _limitedScale:aScale],
        clipView = [_zoomScrollView contentView],
        drawingView = [_zoomScrollView documentView];

    if (!aPoint)
    {
        var visible = [clipView bounds];

        aPoint = [drawingView convertPoint:CGPointMake(CGRectGetMidX(visible), CGRectGetMidY(visible)) fromView:clipView];
    }

    if (scale !== _zoomScale)
    {
        var factor = scale / _zoomScale;

        [drawingView scaleUnitSquareToSize:CGSizeMake(factor, factor)];
        _zoomScale = scale;
        [drawingView setFrameSize:CGSizeMake(_drawingSize.width * scale, _drawingSize.height * scale)];
        [drawingView setNeedsDisplay:YES];
    }

    [clipView scrollToPoint:[self _scrollPointForCentre:aPoint]];
    [_zoomScrollView reflectScrolledClipView:clipView];

    [self didChangeValueForKey:@"zoomedToFit"];
    [self _showZoomScale];
}

- (float)_limitedScale:(float)aScale
{
    return MIN(MAX(aScale, SegmentedDemosZoomLevels[0]), SegmentedDemosZoomLevels[SegmentedDemosZoomLevels.length - 1]);
}

/*
    The point to scroll to so that aPoint, in drawing coordinates, is at the centre of the visible
    area, or as near to it as the drawing's edges allow.
*/
- (CGPoint)_scrollPointForCentre:(CGPoint)aPoint
{
    var clipView = [_zoomScrollView contentView],
        centre = [[_zoomScrollView documentView] convertPoint:aPoint toView:clipView],
        visibleSize = [clipView bounds].size;

    return [clipView constrainScrollPoint:CGPointMake(centre.x - visibleSize.width / 2.0, centre.y - visibleSize.height / 2.0)];
}

/*
    Shows the scale on the scale segment, moves the menu's checkmark to its level (a scale between
    levels, as Zoom to Fit gives, has none), and updates the readout.
*/
- (void)_showZoomScale
{
    var percentage = Math.round(_zoomScale * 100.0),
        items = [_zoomMenu itemArray];

    [_zoomControl setLabel:percentage + @"%" forSegment:1];

    for (var i = 0; i < items.length; i++)
        if ([items[i] action] === @selector(chooseZoomLevel:))
            [items[i] setState:[items[i] tag] === percentage ? CPOnState : CPOffState];

    [self _updateZoomReadout];
}

/*
    The drawing view reports the pointer in drawing coordinates.
*/
- (void)drawingView:(CPView)aView pointerDidMoveTo:(CGPoint)aPoint
{
    _pointerLocation = aPoint;
    [self _updateZoomReadout];
}

/*
    The readout: the scale, the drawing view's bounds, which must stay the drawing's size at every
    scale, and the pointer in drawing coordinates.
*/
- (void)_updateZoomReadout
{
    var bounds = [[_zoomScrollView documentView] bounds],
        text = @"Scale " + Math.round(_zoomScale * 100.0) + @"%   Bounds " + Math.round(CGRectGetWidth(bounds)) + @" × " + Math.round(CGRectGetHeight(bounds));

    if (_pointerLocation)
        text += @"   Pointer " + Math.round(_pointerLocation.x) + @", " + Math.round(_pointerLocation.y);

    [_zoomReadout setStringValue:text];
}

// --------------------------------------------------------------------------------
// Captions and Notes
// --------------------------------------------------------------------------------

- (float)_addCaption:(CPString)aCaption toView:(CPView)aView atY:(float)y width:(float)aWidth
{
    var caption = [CPTextField labelWithTitle:aCaption];

    [caption setFont:[CPFont systemFontOfSize:11.0]];
    [caption setTextColor:[CPColor secondaryLabelColor]];
    [caption setFrame:CGRectMake(SegmentedDemosInnerX, y, aWidth - 2.0 * SegmentedDemosInnerX, SegmentedDemosCaptionHeight)];
    [caption setAutoresizingMask:CPViewWidthSizable];
    [aView addSubview:caption];

    return y + SegmentedDemosCaptionHeight + 2.0;
}

/*
    A wrapping note that says what a demo waits for.
*/
- (float)_addNote:(CPString)aNote toView:(CPView)aView atY:(float)y width:(float)aWidth
{
    return [self _addNote:aNote toView:aView atY:y width:aWidth height:SegmentedDemosNoteHeight];
}

/*
    A wrapping note aHeight points high, for a demo that needs more than the usual few lines. The
    text starts at the top, so that a note follows what is above it without a gap.
*/
- (float)_addNote:(CPString)aNote toView:(CPView)aView atY:(float)y width:(float)aWidth height:(float)aHeight
{
    var note = [CPTextField labelWithTitle:aNote];

    [note setFont:[CPFont systemFontOfSize:11.0]];
    [note setTextColor:[CPColor secondaryLabelColor]];
    [note setLineBreakMode:CPLineBreakByWordWrapping];
    [note setVerticalAlignment:CPTopVerticalTextAlignment];
    [note setFrame:CGRectMake(SegmentedDemosInnerX, y, aWidth - 2.0 * SegmentedDemosInnerX, aHeight)];
    [note setAutoresizingMask:CPViewWidthSizable];
    [aView addSubview:note];

    return y + aHeight;
}

@end
