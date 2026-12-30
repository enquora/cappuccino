/*
 *  _CPInputManager+Keys.j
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

@import <Foundation/CPObjJRuntime.j>

@import "_CPInputManagerCore.j"
@import "CPEvent.j"
@import "CPKeyBinding.j"

@implementation _CPInputManager (Keys)

// MARK: - Interpretation

/*
    A command takes effect immediately: the Delete key sends deleteBackward: to
    the CPTextInputClient, which need not report the resulting change; this
    method does, even if the command throws.

    Text takes effect later: the browser delivers the letter "a" after the key
    press, because an accent or an input method can still change it. Until then,
    the text is reserved for the input context.
*/
- (BOOL)interpretEvent:(CPEvent)anEvent forContext:(CPTextInputContext)aContext
{
    var isKeyPress = [anEvent type] === CPKeyDown,
        message = [self _messageDeliveringEvent:anEvent],
        session = [self _sessionOfContext:aContext],
        keyBinding = nil;

    if (isKeyPress)
        keyBinding = [CPKeyBinding _keyBindingForKey:[anEvent charactersIgnoringModifiers]
                                       modifierFlags:[anEvent modifierFlags]
                                         chordPrefix:message ? message.prefix : nil];

    if (isKeyPress && !keyBinding && [anEvent _hasText])
    {
        [self _claimEvent:anEvent ofMessage:message forSession:session];

        return YES;
    }

    try
    {
        if ([keyBinding _chordPrefix])
        {
            if (message && session)
                [self handleEvent:{ name: "ChordBegan", prefix: [keyBinding _chordPrefix] }];
        }
        else
            [self _performKeyBinding:keyBinding inContext:aContext];
    }
    finally
    {
        [self textDidChangeInContext:aContext];
    }

    return !!keyBinding;
}

- (void)_performKeyBinding:(CPKeyBinding)aKeyBinding inContext:(CPTextInputContext)aContext
{
    var selectorNames = [aKeyBinding selectors] || [];

    for (var i = 0; i < selectorNames.length; i++)
        if (selectorNames[i])
            [[aContext client] doCommandBySelector:CPSelectorFromString(selectorNames[i])];
}

/*
    Reserves the text of a key press for one input context, because the browser
    delivers the text only after the key press.

    aMessage                    nil if the application created anEvent, for
                                example to remap a key. The browser knows only
                                the original key, so the characters of anEvent
                                are inserted directly.
    aSession                    nil if the input context is inactive; the text
                                is refused.
*/
- (void)_claimEvent:(CPEvent)anEvent ofMessage:(JSObject)aMessage forSession:(JSObject)aSession
{
    [self handleEvent:{
        name: "Claim",
        browserEvent: aMessage ? aMessage.event.browserEvent : nil,
        characters: [anEvent characters],
        session: aSession
    }];
}

- (JSObject)_messageDeliveringEvent:(CPEvent)anEvent
{
    return _delivery && _delivery.event === anEvent ? _delivery.message : nil;
}

- (JSObject)_sessionOfContext:(CPTextInputContext)aContext
{
    var session = [self _currentSession];

    return session && session.owner === aContext ? session : nil;
}

// MARK: - Decisions of the responders

/*
    Reports that no responder handled the current event. The browser then performs
    its own shortcut, such as Command-R to reload the page.

    The last responder of the responder chain sends this message, because
    sendEvent: has no return value.
*/
- (void)noResponderForCurrentEvent
{
    if (_delivery)
        _delivery.isHandled = NO;
}

/*
    A responder leaves the current event or action to the browser with YES, as
    secure text entry requires, and revokes this decision with NO.

    The decision applies to every message in progress, because a key equivalent
    sends an action during its key press: if the responder leaves paste: to the
    browser, Command-V must be left to it as well.
*/
- (void)setLeavesCurrentEventToBrowser:(BOOL)shouldLeave
{
    for (var delivery = _delivery; delivery; delivery = delivery.previous)
        delivery.isLeftToBrowser = shouldLeave;
}

@end
