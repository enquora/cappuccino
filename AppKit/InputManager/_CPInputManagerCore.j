/*
 *  _CPInputManagerCore.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-29.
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

@import <Foundation/CPObject.j>
@import <Foundation/CPRunLoop.j>

@import "_CPInputManagerStatechart.j"
@import "_CPStatechartKernel.js"
@import "CPPasteboard.j"

@class CPApplication
@class CPTextInputContext

var Statechart = nil,

    SharedInputManager = nil,
    RunLoopObserver = nil,

    /*
        kCFRunLoopBeforeWaiting
    */
    RunLoopBeforeWaiting = 1 << 5;

/*
    Represents one uninterrupted period during which a responder receives input.
    A responder that resigns and becomes first responder again begins a new
    period. Sessions are therefore compared by identity: text that was reserved
    during the previous period is refused, although the responder is the same.

    kind                        "TextView" or "Native": value of the context
                                property of ContextChanged.
    owner                       CPTextInputContext of the first responder, or the
                                first responder itself, if it leaves text entry
                                to the browser.
    window                      CPPlatformWindow that contains the first responder.
*/
var InputSession = function(aKind, anOwner, aWindow)
{
    this.kind = aKind;
    this.owner = anOwner;
    this.window = aWindow;
};

var logError = function(anError)
{
    CPLog.error("_CPInputManager: " + anError);
};

/*
    The input manager converts input events into messages to the application and
    to the first responder, if it adopts the CPTextInputClient protocol.

    A statechart, implemented as functions and immutable data, determines these
    messages. This class is its object-oriented facade.

    Files:

    _CPInputManagerCore.j           Kernel, current input context, and changes
                                    of the text and the general pasteboard.
    _CPInputManager+Keys.j          Interpretation of key presses.
    _CPInputManager+Messages.j      Messages to the CPTextInputClient, and events
                                    sent to the application.
    _CPInputManager+Clipboard.j     Actions sent to the application, and
                                    contents of the clipboard.
*/
@implementation _CPInputManager : CPObject
{
    CPApplication       _application;
    JSObject            _adapter;
    JSObject            _kernel;

    /*
        Delivery of the innermost message in progress, or nil:

        message             Message of the statechart.
        previous            Delivery of the enclosing message, or nil.
        event               CPEvent sent to the application, or nil.
        unsentAction        Selector of the action about to be sent, or nil.
        isHandled           NO if the event reached noResponderFor:.
        isLeftToBrowser     YES if a view left the event or action to the
                            browser.
    */
    JSObject            _delivery;

    CPTextInputContext  _activatedContext;          // Input context last sent activate; nil after deactivate.
    BOOL                _textViewChanged;           // YES while TextViewChanged is pending.
    unsigned            _synchronizedChangeCount;   // General pasteboard's change count at the last synchronization.
}

+ (_CPInputManager)sharedInputManager
{
    return SharedInputManager;
}

+ (void)setSharedInputManager:(_CPInputManager)anInputManager
{
    var runLoop = [CPRunLoop mainRunLoop];

    if (RunLoopObserver)
        CFRunLoopRemoveObserver(runLoop, RunLoopObserver);

    SharedInputManager = anInputManager;
    RunLoopObserver = nil;

    if (!anInputManager)
        return;

    RunLoopObserver = CFRunLoopObserverCreate(RunLoopBeforeWaiting, true, 0, function()
    {
        [anInputManager _runLoopPassDidEnd];
    }, 0);

    CFRunLoopAddObserver(runLoop, RunLoopObserver);
}

/*
    anApplication               Receives events and actions; provides the key
                                window.
    anAdapter                   Browser adapter; nil outside a browser, for
                                example in a unit test:

        performBrowserEffect    function(effect); performs a browser effect. An
                                exception marks the effect as failed.
        applicationEvent        function(event) -> CPEvent that corresponds to an
                                event of the statechart, or null if there is
                                nothing to send to the application.
*/
- (id)initWithApplication:(CPApplication)anApplication adapter:(JSObject)anAdapter
{
    self = [super init];

    if (self)
    {
        if (!Statechart)
            Statechart = _CPStatechartMake(_CPInputManagerStatechartDescription());

        _application = anApplication;
        _adapter = anAdapter;
        _delivery = nil;
        _activatedContext = nil;
        _textViewChanged = NO;
        _synchronizedChangeCount = [[CPPasteboard generalPasteboard] changeCount];

        _kernel = _CPStatechartKernelMake(Statechart, Statechart.initialConfiguration, {
            performBrowserEffect: function(anEffect) { [self _performBrowserEffect:anEffect]; },
            sendMessage: function(aMessage) { return [self _sendMessage:aMessage]; },
            reportError: logError
        });
    }

    return self;
}

// MARK: - Statechart

- (void)handleEvent:(JSObject)anEvent
{
    try
    {
        _kernel.handleEvent(anEvent);
    }
    finally
    {
        /*
            Notifies the input contexts even after an error. The kernel completes
            all steps before it throws, and a step can change the current input
            context.
        */
        [self _updateActivatedContext];
    }
}

- (void)handleEvents:(CPArray)events
{
    var errors = [];

    /*
        Handles all events, even after an error. The browser reports each event
        only once, and later events depend on earlier ones. For example, composed
        text is refused without a preceding CompositionStart.
    */
    events.forEach(function(anEvent)
    {
        try
        {
            [self handleEvent:anEvent];
        }
        catch (anError)
        {
            errors.push(anError);
        }
    });

    errors.slice(1).forEach(logError);

    if (errors.length > 0)
        throw errors[0];
}

- (JSObject)configuration
{
    return _kernel.configuration();
}

- (void)_performBrowserEffect:(JSObject)anEffect
{
    if (!_adapter)
        return;

    if (anEffect.name === "WriteClipboard")
        anEffect = Object.assign({}, anEffect, { contents: [self _contentsOfGeneralPasteboard] });

    _adapter.performBrowserEffect(anEffect);
}

// MARK: - Input context

/*
    Makes the input context of the key window's first responder the current input
    context. If it already is, a composition in progress continues.

    A change of the key window, its first responder, or the editability of the
    first responder requires this message.
*/
- (void)updateContext
{
    [self _changeContextToSession:[self _sessionOfFirstResponder]];
}

/*
    Ends the current input context. A composition in progress is completed by
    sending unmarkText to its CPTextInputClient.

    A change of the first responder requires endContext before the first responder
    resigns, and updateContext afterwards.
*/
- (void)endContext
{
    [self _changeContextToSession:nil];
}

- (void)_changeContextToSession:(JSObject)aSession
{
    [self handleEvent:{ name: "ContextChanged", context: aSession ? aSession.kind : "None", session: aSession }];
}

- (JSObject)_sessionOfFirstResponder
{
    var keyWindow = [_application keyWindow],
        responder = [keyWindow firstResponder],
        kind = "TextView",
        owner = [responder respondsToSelector:@selector(inputContext)] ? [responder inputContext] : nil;

    if (!owner)
    {
        if (![responder _usesNativeTextInput])
            return nil;

        kind = "Native";
        owner = responder;
    }

    var platformWindow = [keyWindow platformWindow],
        session = [self _currentSession];

    /* An unchanged first responder keeps its session. A composition in progress continues. */
    if (session && session.owner === owner && session.window === platformWindow)
        return session;

    return new InputSession(kind, owner, platformWindow);
}

- (JSObject)_currentSession
{
    return _kernel.configuration().InputContext.session || nil;
}

- (CPTextInputContext)currentInputContext
{
    var state = _kernel.configuration().InputContext;

    return state.name === "ContextActive" ? state.session.owner : nil;
}

/*
    Notifies the previous input context, and then the current one. A subclass of
    CPTextInputContext can, for example, hide or show a palette for entering
    symbols.

    Either method can change the first responder. The current input context is
    therefore determined again before each message.
*/
- (void)_updateActivatedContext
{
    var context;

    while ((context = [self currentInputContext]) !== _activatedContext)
    {
        var previousContext = _activatedContext;

        _activatedContext = previousContext ? nil : context;

        if (previousContext)
            [previousContext deactivate];
        else
            [context activate];
    }
}

// MARK: - Changes of the text

/*
    Postpones TextViewChanged until the end of the run loop pass. The text is then
    read only once for any number of changes.
*/
- (void)textDidChangeInContext:(CPTextInputContext)aContext
{
    if (aContext === [self currentInputContext])
        _textViewChanged = YES;
}

- (void)discardCompositionOfContext:(CPTextInputContext)aContext
{
    if (aContext === [self currentInputContext])
        [self handleEvent:{ name: "CompositionDiscarded" }];
}

/*
    Events remain pending while a message is in progress. Its recipient can still
    change the text or the general pasteboard.
*/
- (void)_runLoopPassDidEnd
{
    if (_delivery)
        return;

    var changeCount = [[CPPasteboard generalPasteboard] changeCount];

    if (changeCount !== _synchronizedChangeCount)
    {
        _synchronizedChangeCount = changeCount;
        [self handleEvent:{ name: "PasteboardChanged" }];
    }

    if (_textViewChanged)
    {
        _textViewChanged = NO;
        [self handleEvent:{ name: "TextViewChanged" }];

        /* Schedules another pass to display marked text changed by the event. */
        [[CPRunLoop mainRunLoop] _scheduleNextPass];
    }
}

@end
