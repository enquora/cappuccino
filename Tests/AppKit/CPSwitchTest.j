/*
 * CPSwitchTest.j
 * AppKit Tests
 *
 * Tests of CPSwitch against canonical AppKit's NSSwitch. The switch is 38 by
 * 22 points with a knob inset of 2: the knob is 18 points wide, at 2 when off
 * and at 18 when on.
 */

@import <AppKit/AppKit.j>

@class _CPSwitchTestTarget

@implementation CPSwitchTest : OJTestCase
{
    CPSwitch            aSwitch;
    _CPSwitchTestTarget target;
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];

    aSwitch = [[CPSwitch alloc] initWithFrame:CGRectMake(0.0, 0.0, 38.0, 22.0)];
    [aSwitch setValue:2.0 forThemeAttribute:@"knob-inset"];

    target = [_CPSwitchTestTarget new];
    [aSwitch setTarget:target];
    [aSwitch setAction:@selector(switchAction:)];
}

- (CPEvent)event:(CPEventType)aType atX:(float)x
{
    return [CPEvent mouseEventWithType:aType location:CGPointMake(x, 11.0) modifierFlags:0 timestamp:0 windowNumber:0 context:nil eventNumber:0 clickCount:1 pressure:0];
}

- (void)pressAt:(float)x
{
    [aSwitch mouseDown:[self event:CPLeftMouseDown atX:x]];
}

- (void)dragTo:(float)x
{
    [CPApp sendEvent:[self event:CPLeftMouseDragged atX:x]];
}

- (void)releaseAt:(float)x
{
    [CPApp sendEvent:[self event:CPLeftMouseUp atX:x]];
}

// MARK: - Contract

- (void)testANewSwitchHasTheDefaultsOfAppKit
{
    [self assertNull:[CPSwitch cellClass]];
    [self assert:CPOffState equals:[aSwitch state]];
    [self assertTrue:[aSwitch isEnabled]];
    [self assertFalse:[aSwitch isContinuous]];
    [self assertTrue:[aSwitch acceptsFirstResponder]];
}

- (void)testTheStateReadsOffMixedOrOn
{
    [aSwitch setState:CPOnState];
    [self assert:CPOnState equals:[aSwitch state]];

    [aSwitch setState:CPMixedState];
    [self assert:CPMixedState equals:[aSwitch state]];

    [aSwitch setState:5];
    [self assert:CPOnState equals:[aSwitch state]];
    [self assert:5 equals:[aSwitch integerValue]];

    [aSwitch setState:-3];
    [self assert:CPOnState equals:[aSwitch state]];
    [self assert:-3 equals:[aSwitch objectValue]];

    [aSwitch setState:CPOffState];
    [self assert:CPOffState equals:[aSwitch state]];
}

- (void)testTheValueSettersSetTheState
{
    [aSwitch setIntegerValue:1];
    [self assert:CPOnState equals:[aSwitch state]];

    [aSwitch setStringValue:@"0"];
    [self assert:CPOffState equals:[aSwitch state]];
}

- (void)testAValueOfYESIsOnAndReadsAsOne
{
    [aSwitch setObjectValue:YES];

    [self assert:CPOnState equals:[aSwitch state]];
    [self assertTrue:[aSwitch hasThemeState:CPThemeStateSelected]];
    [self assert:1 equals:[aSwitch integerValue]];
    [self assert:1 equals:[aSwitch intValue]];
    [self assert:1 equals:[aSwitch doubleValue]];
    [self assert:1 equals:[aSwitch floatValue]];

    [aSwitch setObjectValue:NO];

    [self assert:CPOffState equals:[aSwitch state]];
    [self assertFalse:[aSwitch hasThemeState:CPThemeStateSelected]];
    [self assert:0 equals:[aSwitch integerValue]];
    [self assert:0 equals:[aSwitch intValue]];
    [self assert:0 equals:[aSwitch doubleValue]];
    [self assert:0 equals:[aSwitch floatValue]];
}

- (void)testASwitchBoundToABooleanPropertyFollowsAndSetsIt
{
    [target setAllowed:YES];
    [aSwitch bind:CPValueBinding toObject:target withKeyPath:@"allowed" options:nil];
    [self assert:CPOnState equals:[aSwitch state]];

    [target setAllowed:NO];
    [self assert:CPOffState equals:[aSwitch state]];

    [target setAllowed:YES];
    [self assert:CPOnState equals:[aSwitch state]];

    [aSwitch performClick:nil];
    [self assert:CPOffState equals:[aSwitch state]];
    [self assert:CPOffState equals:[target allowed]];
}

- (void)testAnOnSwitchIsSelectedInItsTheme
{
    [aSwitch setState:CPOnState];
    [self assertTrue:[aSwitch hasThemeState:CPThemeStateSelected]];

    [aSwitch setState:CPOffState];
    [self assertFalse:[aSwitch hasThemeState:CPThemeStateSelected]];
}

- (void)testSizeToFitTakesTheSizeOfTheTheme
{
    [aSwitch setValue:CGSizeMake(38.0, 22.0) forThemeAttribute:@"min-size"];
    [aSwitch setFrameSize:CGSizeMake(100.0, 40.0)];
    [aSwitch sizeToFit];

    [self assert:38 equals:CGRectGetWidth([aSwitch frame])];
    [self assert:22 equals:CGRectGetHeight([aSwitch frame])];
}

// MARK: - Tracking

- (void)testAClickToggles
{
    [self pressAt:10.0];
    [self releaseAt:10.0];

    [self assert:CPOnState equals:[aSwitch state]];
    [self assert:1 equals:[target actions]];

    [self pressAt:30.0];
    [self releaseAt:30.0];

    [self assert:CPOffState equals:[aSwitch state]];
    [self assert:2 equals:[target actions]];
}

- (void)testTheKnobFollowsThePointer
{
    [self pressAt:10.0];
    [self dragTo:16.0];

    [self assert:8 equals:CGRectGetMinX([aSwitch _knobRect])];

    [self dragTo:200.0];
    [self assert:18 equals:CGRectGetMinX([aSwitch _knobRect])];

    [self dragTo:-100.0];
    [self assert:2 equals:CGRectGetMinX([aSwitch _knobRect])];

    [self releaseAt:-100.0];
}

- (void)testADragPastTheMidpointTurnsTheSwitchOn
{
    [self pressAt:10.0];
    [self dragTo:22.0];
    [self releaseAt:22.0];

    [self assert:CPOnState equals:[aSwitch state]];
    [self assert:1 equals:[target actions]];
    [self assert:18 equals:CGRectGetMinX([aSwitch _knobRect])];
}

- (void)testADragShortOfTheMidpointSettlesBack
{
    [self pressAt:10.0];
    [self dragTo:15.0];
    [self releaseAt:15.0];

    [self assert:CPOffState equals:[aSwitch state]];
    [self assert:0 equals:[target actions]];
    [self assert:2 equals:CGRectGetMinX([aSwitch _knobRect])];
}

- (void)testTrackingContinuesOutsideTheSwitch
{
    [self pressAt:10.0];
    [self dragTo:300.0];
    [self releaseAt:300.0];

    [self assert:CPOnState equals:[aSwitch state]];
}

- (void)testADisabledSwitchDoesNotTrack
{
    [aSwitch setEnabled:NO];

    [self pressAt:10.0];
    [self releaseAt:10.0];

    [self assert:CPOffState equals:[aSwitch state]];
    [self assert:0 equals:[target actions]];
    [self assertFalse:[aSwitch acceptsFirstResponder]];
}

// MARK: - Keyboard

- (void)testTheSpaceKeyToggles
{
    var space = [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:0 timestamp:0 windowNumber:0 context:nil characters:@" " charactersIgnoringModifiers:@" " isARepeat:NO keyCode:49];

    [aSwitch keyDown:space];

    [self assert:CPOnState equals:[aSwitch state]];
    [self assert:1 equals:[target actions]];
}

// MARK: - Coding

- (void)testAnArchiveKeepsTheState
{
    [aSwitch setState:CPOnState];

    var decoded = [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:aSwitch]];

    [self assert:CPOnState equals:[decoded state]];
    [self assertTrue:[decoded hasThemeState:CPThemeStateSelected]];
}

@end

/*
    A target that counts its actions, with a Boolean property for a switch to
    be bound to.
*/
@implementation _CPSwitchTestTarget : CPObject
{
    int     _actions;
    BOOL    _allowed    @accessors(property=allowed);
}

- (int)actions
{
    return _actions || 0;
}

- (void)switchAction:(id)sender
{
    _actions = (_actions || 0) + 1;
}

@end
