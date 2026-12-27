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
