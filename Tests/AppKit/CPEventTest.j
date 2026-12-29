@import <AppKit/CPApplication.j>
@import <AppKit/CPEvent.j>

@implementation CPEventTest : OJTestCase
{
}

- (void)setUp
{
    // This will init the global var CPApp which are used internally in the AppKit
    [[CPApplication alloc] init];
}

/*!
    This test isn't very useful but it checks for any trouble related to issue #1202.
*/
- (void)testDelta
{
    var anEvent = [CPEvent mouseEventWithType:CPLeftMouseUp location:CGPointMake(50, 50) modifierFlags:0
                           timestamp:0 windowNumber:0 context:nil eventNumber:0 clickCount:2 pressure:0];
    [self assert:0 equals:[anEvent deltaX] message:"default event delta X should be 0"];
    [self assert:0 equals:[anEvent deltaY] message:"default event delta Y should be 0"];
    [self assert:0 equals:[anEvent deltaZ] message:"default event delta Z should be 0"];
    [self assert:0 equals:[anEvent scrollingDeltaX] message:"default event scrolling delta X should be 0"];
    [self assert:0 equals:[anEvent scrollingDeltaY] message:"default event scrolling delta Y should be 0"];
}

- (void)testDescription
{
    var anEvent = [CPEvent mouseEventWithType:CPLeftMouseUp location:CGPointMake(50, 50) modifierFlags:CPShiftKeyMask
                           timestamp:400.5 windowNumber:300 context:nil eventNumber:0 clickCount:2 pressure:0.5];
    [self assert:@"CPEvent: type=2 loc={50, 50} time=400.5 flags=0x20000 win=undefined winNum=0 ctxt=null evNum=0 click=2 buttonNumber=0 pressure=0.5" equals:[anEvent description]];

    anEvent = [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:CPShiftKeyMask | CPCommandKeyMask timestamp:12345.6 windowNumber:10 context:nil characters:"X" charactersIgnoringModifiers:"x" isARepeat:NO keyCode:10 isActionKey:NO];

    [self assert:@"CPEvent: type=10 loc={0, 0} time=12345.6 flags=0x120000 win=null winNum=10 ctxt=null chars=\"X\" unmodchars=\"x\" repeat=0 keyCode=10" equals:[anEvent description]];

    anEvent = [CPEvent otherEventWithType:CPApplicationDefined location:CGPointMakeZero() modifierFlags:0 timestamp:500.5 windowNumber:2 context:nil subtype:5 data1:15 data2:25];

    [self assert:@"CPEvent: type=15 loc={0, 0} time=500.5 flags=0x0 win=null winNum=2 ctxt=null subtype=5 data1=15 data2=25" equals:[anEvent description]];
}

- (void)testDoubleClickIntervalIsATimeInSeconds
{
    [self assertTrue:[CPEvent doubleClickInterval] > 0.0];
    [self assertTrue:[CPEvent doubleClickInterval] <= 1.0];
}

- (void)testModifierFlags
{
    [self assert:0 equals:[CPEvent modifierFlags] message:@"no modifier flags active in a newly started app"];

    var anEvent = [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:CPShiftKeyMask timestamp:0 windowNumber:0 context:nil characters:"A" charactersIgnoringModifiers:"a" isARepeat:NO keyCode:0 isActionKey:NO];
    [CPApp sendEvent:anEvent];

    [self assert:CPShiftKeyMask equals:[CPEvent modifierFlags] message:@"shift key pressed"];

    // When the key up event is sent the modifier flags are cleared.
    anEvent = [CPEvent keyEventWithType:CPKeyUp location:CGPointMakeZero() modifierFlags:0 timestamp:0 windowNumber:0 context:nil characters:"A" charactersIgnoringModifiers:"a" isARepeat:NO keyCode:0 isActionKey:NO];
    [CPApp sendEvent:anEvent];

    [self assert:0 equals:[CPEvent modifierFlags] message:@"shift key released"];
}

- (CPEvent)keyEventWithCharacters:(CPString)someCharacters modifierFlags:(unsigned)someFlags
{
    return [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:someFlags timestamp:0 windowNumber:0 context:nil characters:someCharacters charactersIgnoringModifiers:someCharacters isARepeat:NO keyCode:0 isActionKey:NO];
}

/*
    A text view interprets such a key as a command, and leaves every other key to the browser as
    text. A function key has a character, but the character is no text.
*/
- (void)testAKeyThatStandsForNoTextIsAnActionOrCommand
{
    var keys = [@"", CPF5FunctionKey, CPF6FunctionKey, CPModeSwitchFunctionKey, CPEscapeFunctionKey, CPDeleteCharacter];

    for (var i = 0; i < keys.length; i++)
        [self assertTrue:[[self keyEventWithCharacters:keys[i] modifierFlags:0] _isActionOrCommandEvent] message:@"key " + i];

    [self assertTrue:[[self keyEventWithCharacters:@"a" modifierFlags:CPCommandKeyMask] _isActionOrCommandEvent]];
    [self assertFalse:[[self keyEventWithCharacters:@"a" modifierFlags:0] _isActionOrCommandEvent]];
    [self assertFalse:[[self keyEventWithCharacters:@"é" modifierFlags:0] _isActionOrCommandEvent]];
}

/*
    Returns a key press with distinct values for characters and
    charactersIgnoringModifiers.
*/
- (CPEvent)keyEventWithCharacters:(CPString)someCharacters ignoringModifiers:(CPString)otherCharacters modifierFlags:(unsigned)someFlags
{
    return [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:someFlags timestamp:0 windowNumber:0 context:nil characters:someCharacters charactersIgnoringModifiers:otherCharacters isARepeat:NO keyCode:0 isActionKey:NO];
}

/*
    On macOS, Option changes the character that a key produces, or makes it a
    dead key. A key equivalent specifies the character of the key without Option.
*/
- (void)testAKeyEquivalentWithOptionIsComparedWithTheCharacterOfTheKey
{
    var modifierFlags = CPAlternateKeyMask | CPCommandKeyMask,
        styleKey = [self keyEventWithCharacters:@"ç" ignoringModifiers:@"c" modifierFlags:modifierFlags],
        deadKey = [self keyEventWithCharacters:@"" ignoringModifiers:@"e" modifierFlags:modifierFlags];

    [self assertTrue:[styleKey _couldBeKeyEquivalent]];
    [self assertTrue:[styleKey _triggersKeyEquivalent:@"c" withModifierMask:modifierFlags]];
    [self assertFalse:[styleKey _triggersKeyEquivalent:@"c" withModifierMask:CPCommandKeyMask]];

    [self assertTrue:[deadKey _couldBeKeyEquivalent]];
    [self assertTrue:[deadKey _triggersKeyEquivalent:@"e" withModifierMask:modifierFlags]];
}

- (void)testAKeyWithoutAnyCharacterIsNoKeyEquivalent
{
    [self assertFalse:[[self keyEventWithCharacters:@"" modifierFlags:0] _couldBeKeyEquivalent]];
    [self assertFalse:[[self keyEventWithCharacters:@"" modifierFlags:CPCommandKeyMask] _couldBeKeyEquivalent]];
}

/*
    Key translation maps Control and Command to distinct physical keys on all
    operating systems; the two modifiers are never interchangeable.
*/
- (void)testAKeyEquivalentWithCommandDoesNotRespondToControl
{
    var commandKey = [self keyEventWithCharacters:@"k" modifierFlags:CPCommandKeyMask],
        controlKey = [self keyEventWithCharacters:@"k" modifierFlags:CPControlKeyMask];

    [self assertTrue:[commandKey _triggersKeyEquivalent:@"k" withModifierMask:CPCommandKeyMask]];
    [self assertFalse:[controlKey _triggersKeyEquivalent:@"k" withModifierMask:CPCommandKeyMask]];
    [self assertTrue:[controlKey _triggersKeyEquivalent:@"k" withModifierMask:CPControlKeyMask]];
}

- (void)testAKeyWithControlOrCommandTypesNoText
{
    [self assertTrue:[[self keyEventWithCharacters:@"a" modifierFlags:0] _hasText]];
    [self assertTrue:[[self keyEventWithCharacters:@"A" modifierFlags:CPShiftKeyMask | CPAlphaShiftKeyMask] _hasText]];
    [self assertTrue:[[self keyEventWithCharacters:@"å" modifierFlags:CPAlternateKeyMask] _hasText]];

    [self assertFalse:[[self keyEventWithCharacters:@"a" modifierFlags:CPControlKeyMask] _hasText]];
    [self assertFalse:[[self keyEventWithCharacters:@"a" modifierFlags:CPCommandKeyMask] _hasText]];
    [self assertFalse:[[self keyEventWithCharacters:@"a" modifierFlags:CPCommandKeyMask | CPAlternateKeyMask] _hasText]];
}

@end
