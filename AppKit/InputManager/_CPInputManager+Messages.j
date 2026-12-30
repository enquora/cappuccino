/*
 *  _CPInputManager+Messages.j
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
@import <Foundation/CPObjJRuntime.j>
@import <Foundation/CPRange.j>
@import <Foundation/CPString.j>

@import "_CPInputManager+Clipboard.j"
@import "_CPInputManager+Keys.j"
@import "_CPInputManagerCore.j"
@import "CPTextInputClient.j"

var MessageSelectors = {
    InsertText: @selector(_sendInsertText:),
    SetMarkedText: @selector(_sendSetMarkedText:),
    UnmarkText: @selector(_sendUnmarkText:),
    DoCommand: @selector(_sendDoCommand:),
    Comparison: @selector(_valueOfComparison:),
    Query: @selector(_valueOfQuery:),
    SendEvent: @selector(_sendEvent:),
    SendAction: @selector(_sendAction:),
    Replay: @selector(_replayEvent:)
};

/*
    Prefers attributedString, which takes constant time in a document of any
    length, because the text is read after each typed character. The alternative
    copies all text up to the insertion point.

    Either method can return text that begins before aRange. The result therefore
    includes the location of its string in the text of aTextView.
*/
var TextContainingRange = function(aTextView, aRange)
{
    if ([aTextView respondsToSelector:@selector(attributedString)])
        return { string: [[aTextView attributedString] string], location: 0 };

    var actualRange = CPMakeRangeCopy(aRange),
        substring = [aTextView attributedSubstringForProposedRange:aRange actualRange:actualRange];

    if (!substring)
        return { string: @"", location: CPMaxRange(aRange) };

    return { string: [substring string], location: actualRange.location };
};

/*
    The hidden element holds the current paragraph up to the end of the selection,
    because input can revise text that precedes the insertion point. If aTextView
    lacks a selection, it is treated as if the insertion point were at the
    beginning of its text.

    location                    Location of the paragraph in the text of aTextView.
    selection                   Selected range, relative to the paragraph.
    selectedRange               Selected range in the text of aTextView.
*/
var ElementContents = function(aTextView)
{
    var selectedRange = [aTextView selectedRange];

    if (selectedRange.location === CPNotFound)
        selectedRange = CPMakeRange(0, 0);

    var end = CPMaxRange(selectedRange),
        source = TextContainingRange(aTextView, CPMakeRange(0, end)),
        selectionStart = MAX(0, selectedRange.location - source.location),
        paragraphStart = [source.string paragraphRangeForRange:CPMakeRange(selectionStart, 0)].location,
        text = source.string.substring(paragraphStart, end - source.location),
        offset = selectionStart - paragraphStart;

    return {
        text: text,
        selection: CPMakeRange(offset, text.length - offset),
        location: source.location + paragraphStart,
        selectedRange: CPMakeRangeCopy(selectedRange)
    };
};

var MarkedText = function(aTextView)
{
    var markedRange = [aTextView markedRange];

    if (markedRange.location === CPNotFound)
        return @"";

    var source = TextContainingRange(aTextView, CPMakeRangeCopy(markedRange)),
        start = markedRange.location - source.location;

    return source.string.substring(start, start + markedRange.length);
};

/*
    Converts aRange from the text of the hidden element to that of aTextView.
*/
var RangeInTextView = function(aTextView, aRange)
{
    if (!aRange)
        return CPMakeRange(CPNotFound, 0);

    return CPMakeRange(ElementContents(aTextView).location + aRange.location, aRange.length);
};

@implementation _CPInputManager (Messages)

- (id)_sendMessage:(JSObject)aMessage
{
    _delivery = {
        message: aMessage,
        previous: _delivery,
        event: nil,
        unsentAction: nil,
        isHandled: YES,
        isLeftToBrowser: NO
    };

    try
    {
        return [self performSelector:MessageSelectors[aMessage.name] withObject:aMessage];
    }
    finally
    {
        _delivery = _delivery.previous;
    }
}

- (void)_replayEvent:(JSObject)aMessage
{
    [self handleEvent:{
        name: "Replayed",
        event: aMessage.event,
        isMarked: aMessage.isMarked,
        decision: aMessage.decision
    }];
}

// MARK: - CPTextInputClient

- (id <CPTextInputClient>)_textViewOfMessage:(JSObject)aMessage
{
    return [aMessage.session.owner client];
}

- (void)_sendInsertText:(JSObject)aMessage
{
    var textView = [self _textViewOfMessage:aMessage];

    [textView insertText:aMessage.text replacementRange:RangeInTextView(textView, aMessage.replacementRange)];
}

- (void)_sendSetMarkedText:(JSObject)aMessage
{
    var textView = [self _textViewOfMessage:aMessage];

    [textView setMarkedText:aMessage.text
              selectedRange:CPMakeRangeCopy(aMessage.selection)
           replacementRange:RangeInTextView(textView, aMessage.replacementRange)];
}

- (void)_sendUnmarkText:(JSObject)aMessage
{
    [[self _textViewOfMessage:aMessage] unmarkText];
}

- (void)_sendDoCommand:(JSObject)aMessage
{
    [[self _textViewOfMessage:aMessage] doCommandBySelector:CPSelectorFromString(aMessage.selector)];
    [self textDidChangeInContext:aMessage.session.owner];
}

/*
    Withdraws a pending TextViewChanged, because the value reflects the change.
*/
- (JSObject)_valueOfQuery:(JSObject)aMessage
{
    var textView = [self _textViewOfMessage:aMessage],
        contents = ElementContents(textView),
        rect = [textView firstRectForCharacterRange:contents.selectedRange actualRange:nil],
        origin = [aMessage.session.window convertScreenToBase:rect.origin];

    _textViewChanged = NO;

    return {
        text: contents.text,
        selection: contents.selection,
        rect: CGRectMake(origin.x, origin.y, rect.size.width, rect.size.height)
    };
}

- (JSObject)_valueOfComparison:(JSObject)aMessage
{
    var value = [self _valueOfQuery:aMessage];

    value.markedText = MarkedText([self _textViewOfMessage:aMessage]);

    return value;
}

// MARK: - Application

- (BOOL)_sendEvent:(JSObject)aMessage
{
    var delivery = _delivery,
        session = [self _currentSession],
        event = _adapter.applicationEvent(aMessage.event);

    if (!event)
        return NO;

    delivery.event = event;

    if (aMessage.cause)
        [self _writeToGeneralPasteboard:aMessage.cause.contents];

    [_application sendEvent:event];

    /*
        The responder's decision to leave the key press to the browser is now
        final. The text is reserved for the responder that received the key
        press, and refused if another first responder has replaced it.
    */
    if (delivery.isLeftToBrowser && aMessage.event.name === "KeyPress" && session && session.kind === "Native")
        [self _claimEvent:event ofMessage:aMessage forSession:session];

    return delivery.isHandled && !delivery.isLeftToBrowser;
}

@end
