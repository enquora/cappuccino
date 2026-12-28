/*
 * CPRunLoop.j
 * Foundation
 *
 * Created by Francisco Tolmasky.
 * Copyright 2008, 280 North, Inc.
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

@import "CPArray.j"
@import "CPDate.j"
@import "CPObject.j"
@import "CPString.j"

/*!
    @global
    @group CPRunLoopMode
*/
CPDefaultRunLoopMode    = @"CPDefaultRunLoopMode";

function _CPRunLoopPerformCompare(lhs, rhs)
{
    return [rhs order] - [lhs order];
}

function _CPRunLoopTimerCompare(lhs, rhs)
{
    return lhs._fireDate - rhs._fireDate;
}

var _CPRunLoopPerformPool           = [],
    _CPRunLoopPerformPoolCapacity   = 5;

/* @ignore */
@implementation _CPRunLoopPerform : CPObject
{
    Function    _block;
    id          _target;
    SEL         _selector;
    id          _argument;
    unsigned    _order;
    CPArray     _runLoopModes;
    BOOL        _isValid;
}

+ (void)_poolPerform:(_CPRunLoopPerform)aPerform
{
    if (!aPerform || _CPRunLoopPerformPool.length >= _CPRunLoopPerformPoolCapacity)
        return;

    _CPRunLoopPerformPool.push(aPerform);
}

+ (_CPRunLoopPerform)performWithSelector:(SEL)aSelector target:(id)aTarget argument:(id)anArgument order:(unsigned)anOrder modes:(CPArray)modes
{
    if (_CPRunLoopPerformPool.length)
    {
        var perform = _CPRunLoopPerformPool.pop();

        perform._block = nil;
        perform._target = aTarget;
        perform._selector = aSelector;
        perform._argument = anArgument;
        perform._order = anOrder;
        perform._runLoopModes = modes;
        perform._isValid = YES;

        return perform;
    }

    return [[self alloc] initWithSelector:aSelector target:aTarget argument:anArgument order:anOrder modes:modes];
}

+ (_CPRunLoopPerform)performWithBlock:(Function)aBlock argument:(id)anArgument order:(unsigned)anOrder modes:(CPArray)modes
{
    if (_CPRunLoopPerformPool.length)
    {
        var perform = _CPRunLoopPerformPool.pop();

        perform._target = nil;
        perform._selector = nil;
        perform._block = aBlock;
        perform._argument = anArgument;
        perform._order = anOrder;
        perform._runLoopModes = modes;
        perform._isValid = YES;

        return perform;
    }

    return [[self alloc] initWithBlock:aBlock argument:anArgument order:anOrder modes:modes];
}

- (id)initWithSelector:(SEL)aSelector target:(SEL)aTarget argument:(id)anArgument order:(unsigned)anOrder modes:(CPArray)modes
{
    self = [super init];

    if (self)
    {
        _selector = aSelector;
        _target = aTarget;
        _argument = anArgument;
        _order = anOrder;
        _runLoopModes = modes;
        _isValid = YES;
    }

    return self;
}

- (id)initWithBlock:(Function)aBlock argument:(id)anArgument order:(unsigned)anOrder modes:(CPArray)modes
{
    self = [super init];

    if (self)
    {
        _block = aBlock;
        _argument = anArgument;
        _order = anOrder;
        _runLoopModes = modes;
        _isValid = YES;
    }

    return self;
}

- (SEL)selector
{
    return _selector;
}

- (id)target
{
    return _target;
}

- (id)argument
{
    return _argument;
}

- (unsigned)order
{
    return _order;
}

- (BOOL)fireInMode:(CPString)aRunLoopMode
{
    if (!_isValid)
        return YES;

    if ([_runLoopModes containsObject:aRunLoopMode])
    {
        if (_block)
            _block(_argument);
        else
            [_target performSelector:_selector withObject:_argument];

        return YES;
    }

    return NO;
}

- (void)invalidate
{
    _isValid = NO;
}

@end

var CPRunLoopLastNativeRunLoop = 0,
    CPMainRunLoop = nil;

/*!
    @class CPRunLoop
    @ingroup foundation
    @brief The main run loop for the application.

    CPRunLoop instances handle various utility tasks that must be performed repetitively in an application, such as processing input events.

    There is one run loop per application, which may always be obtained through the +currentRunLoop method,
*/
@implementation CPRunLoop : CPObject
{
    BOOL    _runLoopLock;

    Object  _timersForModes; //should be a dictionary to allow lookups by mode
    Object  _nativeTimersForModes;
    CPDate  _nextTimerFireDatesForModes;
    BOOL    _didAddTimer;
    CPDate  _effectiveDate;

    CPArray _orderedPerforms;
    int     _runLoopInsuranceTimer;
    CPArray _observers;
}

/*
    @ignore
*/
+ (void)initialize
{
    if (self !== [CPRunLoop class])
        return;

    CPMainRunLoop = [[CPRunLoop alloc] init];
}

- (id)init
{
    self = [super init];

    if (self)
    {
        _orderedPerforms = [];

        _timersForModes = {};
        _nativeTimersForModes = {};
        _nextTimerFireDatesForModes = {};
        _observers = nil;
    }

    return self;
}

/*!
    Returns the application's singleton CPRunLoop.
*/
+ (CPRunLoop)currentRunLoop
{
    return CPMainRunLoop;
}

/*!
    Returns the application's singleton CPRunLoop.
*/
+ (CPRunLoop)mainRunLoop
{
    return CPMainRunLoop;
}

/*!
    Performs the specified selector on the specified target. The method will be invoked synchronously.
    @param aSelector the selector of the method to invoke
    @param aTarget the target of the selector
    @param anArgument the method argument
    @param anOrder the message priority
    @param modes the modes variable isn't respected.
*/
- (void)performSelector:(SEL)aSelector target:(id)aTarget argument:(id)anArgument order:(int)anOrder modes:(CPArray)modes
{
    var perform = [_CPRunLoopPerform performWithSelector:aSelector target:aTarget argument:anArgument order:anOrder modes:modes],
        count = _orderedPerforms.length;

    // We sort ourselves in reverse because we iterate this list backwards.
    while (count--)
        if (anOrder < [_orderedPerforms[count] order])
            break;

    _orderedPerforms.splice(count + 1, 0, perform);
}


/*!
    @ignore
*/
- (void)performBlock:(Function)aBlock argument:(id)anArgument order:(int)anOrder modes:(CPArray)modes
{
    var perform = [_CPRunLoopPerform performWithBlock:aBlock argument:anArgument order:anOrder modes:modes],
        count = _orderedPerforms.length;

    // We sort ourselves in reverse because we iterate this list backwards.
    while (count--)
        if (anOrder < [_orderedPerforms[count] order])
            break;

    _orderedPerforms.splice(count + 1, 0, perform);
}

/*!
    Cancels the specified selector and target.
    @param aSelector the selector of the method to invoke
    @param aTarget the target to invoke the method on
    @param the argument for the method
*/
- (void)cancelPerformSelector:(SEL)aSelector target:(id)aTarget argument:(id)anArgument
{
    var count = _orderedPerforms.length;

    while (count--)
    {
        var perform = _orderedPerforms[count];

        if ([perform selector] === aSelector && [perform target] == aTarget && [perform argument] == anArgument)
            [_orderedPerforms[count] invalidate];
    }
}

/*
    @ignore
*/
- (void)performSelectors
{
    [self limitDateForMode:CPDefaultRunLoopMode];
}

/*!
    Registers a given timer with a given input mode.
*/
- (void)addTimer:(CPTimer)aTimer forMode:(CPString)aMode
{
    // FIXME: Timer already added...
    if (_timersForModes[aMode])
        _timersForModes[aMode].push(aTimer);
    else
        _timersForModes[aMode] = [aTimer];

    _didAddTimer = YES;

    if (!aTimer._lastNativeRunLoopsForModes)
        aTimer._lastNativeRunLoopsForModes = {};

    aTimer._lastNativeRunLoopsForModes[aMode] = CPRunLoopLastNativeRunLoop;

    [self _scheduleNextPass];
}

/* @ignore
    Schedules a pass to run as soon as the browser has finished its current task.
*/
- (void)_scheduleNextPass
{
    // FIXME: Hack for not doing this in CommonJS
    if ([CFBundle.environments() indexOfObject:("Browser")] !== CPNotFound)
    {
        if (!_runLoopInsuranceTimer)
            _runLoopInsuranceTimer = window.setNativeTimeout(function()
            {
                [self limitDateForMode:CPDefaultRunLoopMode];
            }, 0);
    }
}

/*!
    Performs one pass through the run loop in the specified mode and returns the date at which the next timer is scheduled to fire.

    An exception raised by a timer or a perform ends the pass and propagates to the caller. Unprocessed timers and
    performs remain in the run loop, and a further pass is scheduled.
*/
- (CPDate)limitDateForMode:(CPString)aMode
{
    //simple locking to try to prevent concurrent iterating over timers
    if (_runLoopLock)
        return;

    _runLoopLock = YES;

    // FIXME: Hack for not doing this in CommonJS
    if ([CFBundle.environments() indexOfObject:("Browser")] !== CPNotFound)
    {
        if (_runLoopInsuranceTimer)
        {
            window.clearNativeTimeout(_runLoopInsuranceTimer);
            _runLoopInsuranceTimer = nil;
        }
    }

    var nextFireDate = nil,
        didSendPerforms = NO;

    /*
        2026-12-28: Problem: an exception in a timer, a perform or an observer halted all timers and display updates.
        Cause: the lock remained set, so every subsequent pass returned immediately. An exception in a timer also
        discarded the other timers registered for that mode, and one in a perform discarded the unprocessed performs.
    */
    try
    {
        nextFireDate = [self _fireTimersForMode:aMode];

        [self _sendPerforms];
        didSendPerforms = YES;

        if (_observers)
        {
            var count = _observers.length;
            while(count--)
            {
                var obs = _observers[count];
                obs.callout();

                if (!obs.repeats)
                    _observers.splice(count, 1);
            }
        }
    }
    finally
    {
        _runLoopLock = NO;

        // Otherwise unprocessed performs would be delayed until the next event or timer.
        if (!didSendPerforms)
            [self _scheduleNextPass];
    }

    return nextFireDate;
}

/* @ignore
    Fires the timers that are due and returns the next fire date. Returns nil if no timer was due or newly added, or
    if no valid timer remains.
*/
- (CPDate)_fireTimersForMode:(CPString)aMode
{
    var now = _effectiveDate ? [_effectiveDate laterDate:[CPDate date]] : [CPDate date],
        nextTimerFireDate = _nextTimerFireDatesForModes[aMode];

    if (!_didAddTimer && !(nextTimerFireDate && nextTimerFireDate <= now))
        return nil;

    _didAddTimer = NO;

    // Cancel existing window.setTimeout
    if (_nativeTimersForModes[aMode] != nil)
    {
        window.clearNativeTimeout(_nativeTimersForModes[aMode]);

        _nativeTimersForModes[aMode] = nil;
    }

    // Empty timers to avoid catastrophe if a timer is added during a timer fire.
    var timers = _timersForModes[aMode] || [],
        nextFireDate = nil;

    _timersForModes[aMode] = nil;

    /*
        Timers fire in the order of their dates, and timers with the same date in the order in which they were added.

        2026-12-26: Problem: letters that were typed within a moment changed places in a text view, so "two" became
        "owt" or "tow". Cause: each letter waits for a timer, and timers that were due in the same pass fired from
        the last one to the first. The browser's own setTimeout, which CPTimer replaces, keeps the order.
    */
    timers.sort(_CPRunLoopTimerCompare);

    // If we're running in CommonJS (unit tests) we shouldn't wait for at least 1 native run loop
    // since those will never happen.
    var hasNativeTimers = [CFBundle.environments() indexOfObject:("Browser")] !== CPNotFound;

    try
    {
        for (var i = 0, count = timers.length; i < count; i++)
        {
            var timer = timers[i];

            if ((!hasNativeTimers || timer._lastNativeRunLoopsForModes[aMode] < CPRunLoopLastNativeRunLoop) && timer._isValid && timer._fireDate <= now)
                [timer fire];
        }
    }
    finally
    {
        // Timers may have been added during the firing of timers
        // They do NOT get a shot at firing, because they certainly
        // haven't gone through one native timer.
        nextFireDate = [self _keepValidTimers:timers.concat(_timersForModes[aMode] || []) forMode:aMode];
    }

    return nextFireDate;
}

/* @ignore
    Retains the valid timers for subsequent passes and schedules a pass for the earliest fire date. Returns that
    date, or nil if no timer is valid.
*/
- (CPDate)_keepValidTimers:(CPArray)someTimers forMode:(CPString)aMode
{
    var validTimers = [],
        nextFireDate = nil;

    for (var i = 0, count = someTimers.length; i < count; i++)
    {
        var timer = someTimers[i];

        if (timer._isValid)
        {
            nextFireDate = (nextFireDate == nil) ? timer._fireDate : [nextFireDate earlierDate:timer._fireDate];
            validTimers.push(timer);
        }
        else
        {
            // FIXME: Is there an issue with reseting the fire date in -fire? or adding it back to the run loop?...
            timer._lastNativeRunLoopsForModes[aMode] = 0;
        }
    }

    _timersForModes[aMode] = validTimers;
    _nextTimerFireDatesForModes[aMode] = nextFireDate;

    //initiate a new window.setTimeout if there are any timers
    if (nextFireDate != nil)
        _nativeTimersForModes[aMode] = window.setNativeTimeout(function()
            {
                _effectiveDate = nextFireDate;
                _nativeTimersForModes[aMode] = nil;
                ++CPRunLoopLastNativeRunLoop;
                [self limitDateForMode:aMode];
                _effectiveDate = nil;
            }, MAX(0, [nextFireDate timeIntervalSinceNow] * 1000));

    return nextFireDate;
}

/* @ignore
    Executes the pending performs. Each is removed from the list before execution, so a perform that raises an
    exception is not executed again.
*/
- (void)_sendPerforms
{
    var performs = _orderedPerforms,
        performsForOtherModes = [];

    _orderedPerforms = [];

    try
    {
        // The list is sorted in reverse, so the next perform is its last element.
        while (performs.length)
        {
            var perform = performs.pop();

            if ([perform fireInMode:CPDefaultRunLoopMode])
                [_CPRunLoopPerform _poolPerform:perform];
            else
                performsForOtherModes.unshift(perform);
        }
    }
    finally
    {
        // Performs added during the pass are executed after unprocessed ones of equal order.
        _orderedPerforms = _orderedPerforms.concat(performs, performsForOtherModes);
        _orderedPerforms.sort(_CPRunLoopPerformCompare);
    }
}

@end

function CFRunLoopObserver(activities, repeats, order, callout, context)
{
    this.activities = activities;
    this.repeats = repeats;
    this.order = order;
    this.callout = callout;
    this.context = context;

    this.isvalid = true;
};

function CFRunLoopObserverCreate(activities, repeats, order, callout, context)
{
    return new CFRunLoopObserver(activities, repeats, order, callout, context);
};

function CFRunLoopAddObserver(runloop, observer, mode)
{
    var observers = runloop._observers;

    if (!observers)
        observers = (runloop._observers = []);

    if (observers.indexOf(observer) == -1)
        observers.push(observer);
};

function CFRunLoopObserverInvalidate(runloop, observer, mode)
{
    CFRunLoopRemoveObserver(runloop, observer, mode);
};

function CFRunLoopRemoveObserver(runloop, observer, mode)
{
    var observers = runloop._observers;
    if (observers)
    {
        var idx = observers.indexOf(observer);
        if (idx !== -1)
        {
            observers.splice(idx, 1);

            if (observers.length == 0)
                runloop._observers = nil;
        }
    }
};
