/*
 *  CPTextInputContext.j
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

@import "_CPInputManager.j"
@import "CPTextInputClient.j"
@import "CPView.j"

@class CPEvent

/*!
    @ingroup appkit
    @class CPTextInputContext

    Interprets the key presses of one view and delivers text input to it. The view
    must adopt CPTextInputClient; -[CPView inputContext] returns its input
    context.

    An input context is activated while its view is the first responder of the key
    window and the browser window has keyboard focus.
*/
@implementation CPTextInputContext : CPObject
{
    id <CPTextInputClient>  _client;
}

/*!
    Returns the activated input context, or nil if there is none.
*/
+ (CPTextInputContext)currentInputContext
{
    return [[_CPInputManager sharedInputManager] currentInputContext];
}

/*!
    Initializes an input context.
    @param aClient the view that receives the text
*/
- (id)initWithClient:(id <CPTextInputClient>)aClient
{
    self = [super init];

    if (self)
        _client = aClient;

    return self;
}

/*!
    Returns the view that receives the text.
*/
- (id <CPTextInputClient>)client
{
    return _client;
}

// MARK: - Activation

/*!
    Sent after the input context has been activated. Overridden by subclasses;
    the default implementation is empty.
*/
- (void)activate
{
}

/*!
    Sent after the input context has been deactivated. Overridden by subclasses;
    the default implementation is empty.
*/
- (void)deactivate
{
}

// MARK: - Events

/*!
    Interprets a key press. A key with a key binding sends its commands to the
    view with \c doCommandBySelector:. The text of a key is inserted with
    \c insertText:replacementRange: when the browser delivers it.

    Implies -invalidateCharacterCoordinates, because the view can change its text
    or selection in response to the event.
    @param anEvent the event
    @return whether the event was consumed
*/
- (BOOL)handleEvent:(CPEvent)anEvent
{
    return [[_CPInputManager sharedInputManager] interpretEvent:anEvent forContext:self];
}

/*!
    Ends the composition. The view sends this message after it has relinquished
    its marked text itself, for example because the application has replaced the
    text.
*/
- (void)discardMarkedText
{
    [[_CPInputManager sharedInputManager] discardCompositionOfContext:self];
}

/*!
    Reports a change of the text, the selection, or the position of characters.
    The view sends this message after each such change, including scrolling.
    The change takes effect at the end of the run loop pass.
*/
- (void)invalidateCharacterCoordinates
{
    [[_CPInputManager sharedInputManager] textDidChangeInContext:self];
}

@end

/*
    Replaces an instance variable of CPView, which a category cannot add.
*/
var InputContexts = new WeakMap();

@implementation CPView (CPTextInputContext)

/*!
    Returns the input context of a view that adopts CPTextInputClient; nil for
    any other view. An override can return nil while the view is read-only.
*/
- (CPTextInputContext)inputContext
{
    if (!InputContexts.has(self) && [self conformsToProtocol:@protocol(CPTextInputClient)])
        InputContexts.set(self, [[CPTextInputContext alloc] initWithClient:self]);

    return InputContexts.get(self) || nil;
}

@end

@implementation CPResponder (CPTextInputContext)

/* @ignore
    Returns whether the responder leaves text entry to the browser, as secure
    text entry requires. Such a responder needs no input context.
*/
- (BOOL)_usesNativeTextInput
{
    return NO;
}

@end
