@import <Foundation/CPDate.j>
@import <Foundation/CPObject.j>
@import <Foundation/CPRunLoop.j>
@import <Foundation/CPTimer.j>
@import <OJUnit/OJTestCase.j>

@implementation CPRunLoopTest : OJTestCase
{
}

- (void)testDelayedPerform
{
    var aPerformer = [Performer new];

    [aPerformer performSelector:@selector(performWithObject:) withObject:5 afterDelay:0];
    [aPerformer performSelector:@selector(performWithObject:) withObject:1 afterDelay:0 inModes:[CPDefaultRunLoopMode]];
    [aPerformer performSelector:@selector(performWithObject:) withObject:10 afterDelay:9999 inModes:[CPDefaultRunLoopMode]];

    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];

    [self assertTrue:[aPerformer.callArgs containsObject:5]];
    [self assertTrue:[aPerformer.callArgs containsObject:1]];
    [CPObject cancelPreviousPerformRequestsWithTarget:aPerformer];

    var performer1 = [Performer new],
        performer2 = [Performer new];

    [performer1 performSelector:@selector(performWithObject:) withObject:5 afterDelay:0 inModes:[CPDefaultRunLoopMode]];
    [performer2 performSelector:@selector(performWithObject:) withObject:10 afterDelay:0 inModes:[CPDefaultRunLoopMode]];
    [performer1 performSelector:@selector(performWithObject:) withObject:1 afterDelay:0 inModes:[CPDefaultRunLoopMode]];
    [CPObject cancelPreviousPerformRequestsWithTarget:performer1];

    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];

    [self assert:nil equals:performer1.callArgs];
    [self assert:[10] equals:performer2.callArgs];
}

- (void)testPerformBlock
{
    var i = 0;

    [[CPRunLoop mainRunLoop] performBlock:function()
    {i++} argument:nil order:0 modes:[CPDefaultRunLoopMode]];

    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];

    [self assert:i equals:1];
}

/*
    Adds a timer to the run loop that calls aFunction once.
*/
- (CPTimer)addTimerWithFireDate:(CPDate)aDate callback:(Function)aFunction
{
    var timer = [[CPTimer alloc] initWithFireDate:aDate interval:0 callback:aFunction repeats:NO];

    [[CPRunLoop currentRunLoop] addTimer:timer forMode:CPDefaultRunLoopMode];

    return timer;
}

/*
    Letters that are typed within a moment wait for a timer each. They must not change places.
*/
- (void)testTimersThatAreDueTogetherFireInTheOrderInWhichTheyWereAdded
{
    var date = [CPDate dateWithTimeIntervalSinceNow:-1],
        letters = "";

    [self addTimerWithFireDate:date callback:function() { letters += "t"; }];
    [self addTimerWithFireDate:date callback:function() { letters += "w"; }];
    [self addTimerWithFireDate:date callback:function() { letters += "o"; }];

    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];

    [self assert:"two" equals:letters];
}

- (void)testTimersThatAreDueTogetherFireInTheOrderOfTheirDates
{
    var numbers = "";

    [self addTimerWithFireDate:[CPDate dateWithTimeIntervalSinceNow:-1] callback:function() { numbers += "3"; }];
    [self addTimerWithFireDate:[CPDate dateWithTimeIntervalSinceNow:-3] callback:function() { numbers += "1"; }];
    [self addTimerWithFireDate:[CPDate dateWithTimeIntervalSinceNow:-2] callback:function() { numbers += "2"; }];

    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];

    [self assert:"123" equals:numbers];
}

/*
    The second timer is added while another one fires, and both have the same date in the end.
*/
- (void)testATimerThatIsAddedWhileAnotherFiresComesAfterThoseThatWait
{
    var numbers = "",
        dueDate = [CPDate dateWithTimeIntervalSinceNow:-1],
        laterDate = [CPDate dateWithTimeIntervalSinceNow:1000],
        firstTimer = [self addTimerWithFireDate:laterDate callback:function() { numbers += "1"; }],
        secondTimer = nil;

    [self addTimerWithFireDate:dueDate callback:function()
    {
        secondTimer = [self addTimerWithFireDate:laterDate callback:function() { numbers += "2"; }];
    }];

    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
    [self assert:"" equals:numbers];

    [firstTimer setFireDate:dueDate];
    [secondTimer setFireDate:dueDate];

    // The run loop looks at its timers again when one is added.
    [self addTimerWithFireDate:dueDate callback:function() { numbers += "3"; }];

    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
    [self assert:"123" equals:numbers];
}

// MARK: -
// MARK: Exceptions

/*
    Returns a non-repeating timer that is already due.
*/
- (CPTimer)dueTimerWithCallback:(Function)aFunction
{
    var date = [CPDate dateWithTimeIntervalSinceNow:-1];

    return [[CPTimer alloc] initWithFireDate:date interval:0 callback:aFunction repeats:NO];
}

- (void)testATimerThatRaisesAnExceptionDoesNotStopTheOthers
{
    var runLoop = [[CPRunLoop alloc] init],
        letters = "",
        firstTimer = [self dueTimerWithCallback:function() { letters += "a"; }],
        secondTimer = [self dueTimerWithCallback:function() { letters += "b"; throw new Error("b"); }],
        thirdTimer = [self dueTimerWithCallback:function() { letters += "c"; }];

    [runLoop addTimer:firstTimer forMode:CPDefaultRunLoopMode];
    [runLoop addTimer:secondTimer forMode:CPDefaultRunLoopMode];
    [runLoop addTimer:thirdTimer forMode:CPDefaultRunLoopMode];

    [self assertThrows:function() { [runLoop limitDateForMode:CPDefaultRunLoopMode]; }];
    [self assert:"ab" equals:letters];

    [runLoop limitDateForMode:CPDefaultRunLoopMode];
    [self assert:"abc" equals:letters];
}

/*
    The first perform adds a fourth one during the pass.
*/
- (void)testAPerformThatRaisesAnExceptionDoesNotStopTheOthers
{
    var runLoop = [[CPRunLoop alloc] init],
        modes = [CPDefaultRunLoopMode],
        letters = "";

    [runLoop performBlock:function()
    {
        letters += "a";
        [runLoop performBlock:function() { letters += "d"; } argument:nil order:0 modes:modes];
    } argument:nil order:0 modes:modes];
    [runLoop performBlock:function() { letters += "b"; throw new Error("b"); } argument:nil order:0 modes:modes];
    [runLoop performBlock:function() { letters += "c"; } argument:nil order:0 modes:modes];

    [self assertThrows:function() { [runLoop limitDateForMode:CPDefaultRunLoopMode]; }];
    [self assert:"ab" equals:letters];

    [runLoop limitDateForMode:CPDefaultRunLoopMode];
    [self assert:"abcd" equals:letters];
}

- (void)testAnotherPassFollowsIfPerformsStillWait
{
    var runLoop = [[_CPRunLoopWithoutBrowser alloc] init],
        modes = [CPDefaultRunLoopMode],
        timer = [self dueTimerWithCallback:function() { throw new Error("timer"); }],
        letters = "";

    [runLoop addTimer:timer forMode:CPDefaultRunLoopMode];
    [runLoop performBlock:function() { throw new Error("perform"); } argument:nil order:0 modes:modes];
    [runLoop performBlock:function() { letters += "a"; } argument:nil order:0 modes:modes];

    runLoop.scheduledPassCount = 0;
    [self assertThrows:function() { [runLoop limitDateForMode:CPDefaultRunLoopMode]; }];
    [self assert:1 equals:runLoop.scheduledPassCount message:"after the exception in the timer"];

    [self assertThrows:function() { [runLoop limitDateForMode:CPDefaultRunLoopMode]; }];
    [self assert:2 equals:runLoop.scheduledPassCount message:"after the exception in the perform"];

    [runLoop limitDateForMode:CPDefaultRunLoopMode];
    [self assert:2 equals:runLoop.scheduledPassCount message:"after a pass without an exception"];
    [self assert:"a" equals:letters];
}

/*
    Observers are called after the timers and performs have been processed. An immediate further pass would only
    invoke the failing observer again, so none is scheduled.
*/
- (void)testAnObserverThatRaisesAnExceptionDoesNotStopTheRunLoop
{
    var runLoop = [[_CPRunLoopWithoutBrowser alloc] init],
        observer = CFRunLoopObserverCreate(2, true, 0, function() { throw new Error("observer"); }, 0),
        letters = "";

    CFRunLoopAddObserver(runLoop, observer);

    [self assertThrows:function() { [runLoop limitDateForMode:CPDefaultRunLoopMode]; }];
    [self assert:0 equals:runLoop.scheduledPassCount];

    CFRunLoopRemoveObserver(runLoop, observer);

    [runLoop performBlock:function() { letters += "a"; } argument:nil order:0 modes:[CPDefaultRunLoopMode]];
    [runLoop limitDateForMode:CPDefaultRunLoopMode];
    [self assert:"a" equals:letters];
}

- (void)testATimerHasFiredAlsoIfItsCallbackRaisesAnException
{
    var callback = function() { throw new Error("timer"); },
        date = [CPDate dateWithTimeIntervalSinceNow:-1],
        timer = [[CPTimer alloc] initWithFireDate:date interval:1000 callback:callback repeats:NO],
        repeatingTimer = [[CPTimer alloc] initWithFireDate:date interval:1000 callback:callback repeats:YES];

    [self assertThrows:function() { [timer fire]; }];
    [self assertFalse:[timer isValid]];

    [self assertThrows:function() { [repeatingTimer fire]; }];
    [self assertTrue:[repeatingTimer isValid]];
    [self assertTrue:[[repeatingTimer fireDate] timeIntervalSinceNow] > 0];
}

- (void)testATimerInAnotherModeDoesNotStopThePass
{
    var runLoop = [[CPRunLoop alloc] init],
        letters = "";

    [runLoop addTimer:[self dueTimerWithCallback:function() { letters += "a"; }] forMode:@"AnotherMode"];
    [runLoop performBlock:function() { letters += "b"; } argument:nil order:0 modes:[CPDefaultRunLoopMode]];

    [runLoop limitDateForMode:CPDefaultRunLoopMode];
    [self assert:"b" equals:letters];
}

@end

/*
    A run loop that counts the passes scheduled, without involving the browser.
*/
@implementation _CPRunLoopWithoutBrowser : CPRunLoop
{
    int scheduledPassCount;
}

- (id)init
{
    if (self = [super init])
        scheduledPassCount = 0;

    return self;
}

- (void)_scheduleNextPass
{
    scheduledPassCount++;
}

@end

@implementation Performer : CPObject
{
    CPArray callArgs;
}

- (void)performWithObject:(id)anObject
{
    if (!callArgs)
        callArgs = [];

    [callArgs addObject:anObject];
}

@end
