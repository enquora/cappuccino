@import <AppKit/CPView.j>
@import <AppKit/CPApplication.j>
@import <AppKit/CPText.j>

@import <AppKit/CPPlatformWindow+DOMKeys.j>

@implementation CPResponderTest : OJTestCase
{
    CPWindow    theWindow;
    CPResponder responder;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    responder = [TestResponder new];
    responder.doCommandCalls = [];
    responder.insertedTexts = [];
    responder.unhandledSelectors = [];
}

- (void)testInterpretKeyEvents
{
    var tests = [
            CPKeyCodes.PAGE_UP,     CPPageUpFunctionKey,        @selector(scrollPageUp:),
            CPKeyCodes.PAGE_DOWN,   CPPageDownFunctionKey,      @selector(scrollPageDown:),
            CPKeyCodes.LEFT,        CPLeftArrowFunctionKey,     @selector(moveLeft:),
            CPKeyCodes.RIGHT,       CPRightArrowFunctionKey,    @selector(moveRight:),
            CPKeyCodes.UP,          CPUpArrowFunctionKey,       @selector(moveUp:),
            CPKeyCodes.DOWN,        CPDownArrowFunctionKey,     @selector(moveDown:),
            CPKeyCodes.BACKSPACE,   CPDeleteCharacter,          @selector(deleteBackward:),
            CPKeyCodes.ENTER,       CPCarriageReturnCharacter,  @selector(insertNewline:),
            0,                      CPNewlineCharacter,         @selector(insertNewline:),
            CPKeyCodes.ESC,         CPEscapeFunctionKey,        @selector(cancelOperation:),
            CPKeyCodes.TAB,         CPTabCharacter,             @selector(insertTab:)
        ];

    for (var i = 0; i < tests.length; i += 3)
    {
        var keyCode = tests[i],
            character = tests[i + 1],
            selector = tests[i + 2];

        responder.doCommandCalls = [];

        var keyEvent = [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:0
            timestamp:0 windowNumber:0 context:nil
            characters:character charactersIgnoringModifiers:character isARepeat:NO keyCode:keyCode isActionKey:YES];
        [responder interpretKeyEvents:[keyEvent]];
        [self assert:[selector] equals:responder.doCommandCalls];
    }
}

- (void)testInterpretKeyEventsWithModifierFlags
{
    responder.doCommandCalls = [];

    var keyEvent = [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:CPShiftKeyMask
        timestamp:0 windowNumber:0 context:nil
        characters:CPLeftArrowFunctionKey charactersIgnoringModifiers:CPLeftArrowFunctionKey isARepeat:NO keyCode:CPKeyCodes.LEFT isActionKey:YES];
    [responder interpretKeyEvents:[keyEvent]];
    [self assert:[@selector(moveLeftAndModifySelection:)] equals:responder.doCommandCalls];
}

- (void)pressKeyWithCharacters:(CPString)someCharacters modifierFlags:(unsigned)someFlags
{
    var keyEvent = [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:someFlags
        timestamp:0 windowNumber:0 context:nil
        characters:someCharacters charactersIgnoringModifiers:someCharacters.toLowerCase() isARepeat:NO keyCode:0 isActionKey:NO];

    responder.doCommandCalls = [];
    responder.insertedTexts = [];
    [responder interpretKeyEvents:[keyEvent]];
}

- (void)testAKeyThatStandsForTextInsertsIt
{
    var presses = [
        [@"a", 0],
        [@"A", CPShiftKeyMask],
        [@" ", 0],
        [@"é", 0],
        [@"∂", CPAlternateKeyMask],
        [@"\uF8FF", CPAlternateKeyMask | CPShiftKeyMask]
    ];

    for (var i = 0; i < presses.length; i++)
    {
        [self pressKeyWithCharacters:presses[i][0] modifierFlags:presses[i][1]];

        [self assert:[presses[i][0]] equals:responder.insertedTexts];
        [self assert:[] equals:responder.doCommandCalls];
    }
}

- (void)testAKeyThatStandsForNoTextInsertsNone
{
    var keys = [@"", CPF1FunctionKey, CPF6FunctionKey, CPF35FunctionKey, CPInsertFunctionKey, CPHelpFunctionKey, CPModeSwitchFunctionKey, @"\u0001"],
        flags = [0, CPShiftKeyMask, CPAlternateKeyMask, CPAlternateKeyMask | CPShiftKeyMask];

    for (var i = 0; i < keys.length; i++)
    {
        for (var j = 0; j < flags.length; j++)
        {
            var message = @"key " + i + @", modifier flags " + flags[j];

            [self pressKeyWithCharacters:keys[i] modifierFlags:flags[j]];

            [self assert:[] equals:responder.insertedTexts message:message];
            [self assert:[] equals:responder.doCommandCalls message:message];
        }
    }
}

- (void)testReturnAndBackspaceKeepTheirCommandsWithShift
{
    var keys = [
        [CPCarriageReturnCharacter, @selector(insertNewline:)],
        [CPNewlineCharacter, @selector(insertNewline:)],
        [CPEnterCharacter, @selector(insertNewline:)],
        [CPDeleteCharacter, @selector(deleteBackward:)],
        [CPBackspaceCharacter, @selector(deleteBackward:)]
    ];

    for (var i = 0; i < keys.length; i++)
    {
        [self pressKeyWithCharacters:keys[i][0] modifierFlags:CPShiftKeyMask];

        [self assert:[keys[i][1]] equals:responder.doCommandCalls];
        [self assert:[] equals:responder.insertedTexts];
    }
}

- (void)testOnlyAKeyWithoutACommandOrTextIsUnhandled
{
    [self pressKeyWithCharacters:CPDeleteCharacter modifierFlags:0];
    [self pressKeyWithCharacters:@"a" modifierFlags:0];
    [self assert:[] equals:responder.unhandledSelectors];

    [self pressKeyWithCharacters:@"r" modifierFlags:CPCommandKeyMask];
    [self assert:[@selector(keyDown:)] equals:responder.unhandledSelectors];
}

- (void)testAnUnhandledEventReachesTheLastResponder
{
    var firstResponder = [[CPResponder alloc] init],
        selectors = [
            @selector(mouseDown:),
            @selector(rightMouseDown:),
            @selector(mouseDragged:),
            @selector(mouseUp:),
            @selector(rightMouseUp:),
            @selector(mouseMoved:),
            @selector(mouseEntered:),
            @selector(mouseExited:),
            @selector(scrollWheel:),
            @selector(keyDown:),
            @selector(keyUp:),
            @selector(flagsChanged:)
        ];

    [firstResponder setNextResponder:responder];

    selectors.forEach(function(aSelector) { [firstResponder performSelector:aSelector withObject:nil]; });

    [self assert:selectors equals:responder.unhandledSelectors];
}

@end

@implementation TestResponder : CPResponder
{
    CPArray   doCommandCalls;
    CPArray   insertedTexts;
    CPArray   unhandledSelectors;
}

- (void)noResponderFor:(SEL)anEventSelector
{
    unhandledSelectors.push(anEventSelector);
}

- (void)insertText:(CPString)aString
{
    insertedTexts.push(aString);
}

- (void)doCommandBySelector:(SEL)aSelector
{
    doCommandCalls.push(aSelector);
    [super doCommandBySelector:aSelector];
}

@end
