/*
 *  _CPInputManagerTestObjects.j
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

@import <Foundation/CPAttributedString.j>
@import <Foundation/CPObject.j>

@import <AppKit/_CPInputManager.j>
@import <AppKit/CPResponder.j>
@import <AppKit/CPTextInputClient.j>
@import <AppKit/CPTextInputContext.j>

@implementation _CPInputManagerTestApplication : CPObject
{
    id          keyWindow       @accessors;
    CPArray     sentEvents      @accessors;
    CPArray     sentActions     @accessors;     // Array of { action, target, sender }.
    Function    eventHandler    @accessors;     // function(event); called by sendEvent:.
    Function    actionHandler   @accessors;     // function(action) -> boolean; the value of sendAction:to:from:.
}

- (id)init
{
    if (self = [super init])
    {
        sentEvents = [];
        sentActions = [];
    }

    return self;
}

- (void)sendEvent:(CPEvent)anEvent
{
    sentEvents.push(anEvent);

    if (eventHandler)
        eventHandler(anEvent);
}

- (BOOL)sendAction:(SEL)anAction to:(id)aTarget from:(id)aSender
{
    if ([[_CPInputManager sharedInputManager] requestsPasteForAction:anAction to:aTarget from:aSender])
        return YES;

    sentActions.push({ action: anAction, target: aTarget, sender: aSender });

    return actionHandler ? actionHandler(anAction) : YES;
}

@end

/*
    The accessor overrides the method setLeavesCurrentEventToBrowser: of
    _CPInputManager. A test can then read the last decision of a view.
*/
@implementation _CPInputManagerTestDecisionRecorder : _CPInputManager
{
    BOOL        leavesCurrentEventToBrowser     @accessors;
}

- (id)initWithApplication:(CPApplication)anApplication adapter:(JSObject)anAdapter
{
    if (self = [super initWithApplication:anApplication adapter:anAdapter])
        leavesCurrentEventToBrowser = NO;

    return self;
}

@end

@implementation _CPInputManagerTestPlatformWindow : CPObject

- (CGPoint)convertScreenToBase:(CGPoint)aPoint
{
    return CGPointMake(aPoint.x - 10, aPoint.y - 20);
}

@end

@implementation _CPInputManagerTestWindow : CPObject
{
    id      firstResponder      @accessors;
    id      platformWindow      @accessors;
}

- (void)makeFirstResponder:(id)aResponder
{
    firstResponder = aResponder;
    [[_CPInputManager sharedInputManager] updateContext];
}

@end

@implementation _CPInputManagerTestNativeField : CPResponder

- (BOOL)_usesNativeTextInput
{
    return YES;
}

@end

@implementation _CPInputManagerTestInputContext : CPTextInputContext
{
    CPString    name    @accessors;
    CPArray     log     @accessors;     // Array of [message, name, isCurrentContext].
}

- (void)activate
{
    log.push([@"activate", name, [CPTextInputContext currentInputContext] === self]);
}

- (void)deactivate
{
    log.push([@"deactivate", name, [CPTextInputContext currentInputContext] === self]);
}

@end

/*
    The method attributedString of CPTextInputClient is optional, and is missing
    here. The input manager must work without it.
*/
@implementation _CPInputManagerTestMinimalTextView : CPResponder <CPTextInputClient>
{
    CPTextInputContext  inputContext;

    BOOL                isEditable      @accessors(property=editable);
    CPString            string          @accessors;
    CPRange             selectedRange;
    CPRange             markedRange;

    CPArray             messages        @accessors;     // Array of [selector, argument, ...].
    int                 readCount       @accessors;     // Number of selectedRange messages received.
    Function            editHandler     @accessors;     // function(selector); called after each recorded message.
    int                 adjustment      @accessors;     // Number of characters added before the proposed range.
}

- (id)init
{
    if (self = [super init])
    {
        inputContext = [[_CPInputManagerTestInputContext alloc] initWithClient:self];
        [inputContext setLog:[]];

        isEditable = YES;
        string = @"";
        selectedRange = CPMakeRange(0, 0);
        markedRange = CPMakeRange(CPNotFound, 0);
        messages = [];
        readCount = 0;
        adjustment = 0;
    }

    return self;
}

- (CPTextInputContext)inputContext
{
    return isEditable ? inputContext : nil;
}

- (void)setSelectedRange:(CPRange)aRange
{
    selectedRange = aRange;
}

- (void)record:(CPArray)aMessage
{
    messages.push(aMessage);

    if (editHandler)
        editHandler(aMessage[0]);
}

- (int)replaceRange:(CPRange)aRange withString:(CPString)aString
{
    var range = aRange.location !== CPNotFound ? aRange : [self hasMarkedText] ? markedRange : selectedRange;

    string = string.substring(0, range.location) + aString + string.substring(CPMaxRange(range));

    return range.location;
}

// MARK: - CPTextInputClient

- (void)insertText:(id)aString replacementRange:(CPRange)aRange
{
    selectedRange = CPMakeRange([self replaceRange:aRange withString:aString] + aString.length, 0);
    markedRange = CPMakeRange(CPNotFound, 0);

    [self record:[_cmd, aString, aRange]];
}

- (void)doCommandBySelector:(SEL)aSelector
{
    [self record:[_cmd, aSelector]];
}

- (void)setMarkedText:(id)aString selectedRange:(CPRange)aSelectedRange replacementRange:(CPRange)aRange
{
    var location = [self replaceRange:aRange withString:aString];

    markedRange = aString.length ? CPMakeRange(location, aString.length) : CPMakeRange(CPNotFound, 0);
    selectedRange = CPMakeRange(location + aSelectedRange.location, aSelectedRange.length);

    [self record:[_cmd, aString, aSelectedRange, aRange]];
}

- (void)unmarkText
{
    markedRange = CPMakeRange(CPNotFound, 0);

    [self record:[_cmd]];
}

- (CPRange)selectedRange
{
    readCount++;

    return selectedRange;
}

- (CPRange)markedRange
{
    return markedRange;
}

- (BOOL)hasMarkedText
{
    return markedRange.location !== CPNotFound;
}

- (CPAttributedString)attributedSubstringForProposedRange:(CPRange)aRange actualRange:(CPRangePointer)anActualRange
{
    var start = Math.max(0, aRange.location - adjustment),
        end = CPMaxRange(aRange);

    if (anActualRange)
    {
        anActualRange.location = start;
        anActualRange.length = end - start;
    }

    return [[CPAttributedString alloc] initWithString:string.substring(start, end)];
}

- (CPArray)validAttributesForMarkedText
{
    return [];
}

- (CGRect)firstRectForCharacterRange:(CPRange)aRange actualRange:(CPRangePointer)anActualRange
{
    return CGRectMake(100 + 10 * aRange.location, 200, 10 * aRange.length, 15);
}

- (unsigned)characterIndexForPoint:(CGPoint)aPoint
{
    return CPNotFound;
}

@end

@implementation _CPInputManagerTestTextView : _CPInputManagerTestMinimalTextView

- (CPAttributedString)attributedString
{
    return [[CPAttributedString alloc] initWithString:string];
}

@end
