/*
 *  CPTextView+Delegate.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-26.
 *  Copyright David Richardson 2026.
 *  Based on original work by
 *  Daniel Boehringer on 27/12/2013.
 *  Copyright Daniel Boehringer 2013.
 *  Extensive code formatting and review by Andrew Hankinson
 *  Emmanuel Maillard on 27/02/2010.
 *  Copyright Emmanuel Maillard 2010.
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

@import "CPTextViewCore.j"

@class CPMenu

/*
    What the text view asks its delegate. A flag is set if the delegate has the method.
*/
var kDelegateRespondsTo_textShouldBeginEditing                                          = 1 << 0,
    kDelegateRespondsTo_textShouldEndEditing                                            = 1 << 1,
    kDelegateRespondsTo_textView_doCommandBySelector                                    = 1 << 2,
    kDelegateRespondsTo_textView_willChangeSelectionFromCharacterRange_toCharacterRange = 1 << 3,
    kDelegateRespondsTo_textView_shouldChangeTextInRange_replacementString              = 1 << 4,
    kDelegateRespondsTo_textView_shouldChangeTypingAttributes_toAttributes              = 1 << 5,
    kDelegateRespondsTo_textView_menu_forEvent_atIndex                                  = 1 << 6;

/*
    What the text view tells its delegate. It posts a notification, and the delegate observes it if it has the method.
*/
var CPTextViewDelegateNotifications = [
    { name: CPTextDidBeginEditingNotification,                 selector: @selector(textDidBeginEditing:) },
    { name: CPTextDidChangeNotification,                       selector: @selector(textDidChange:) },
    { name: CPTextDidEndEditingNotification,                   selector: @selector(textDidEndEditing:) },
    { name: CPTextViewDidChangeSelectionNotification,          selector: @selector(textViewDidChangeSelection:) },
    { name: CPTextViewDidChangeTypingAttributesNotification,   selector: @selector(textViewDidChangeTypingAttributes:) }
];

/*
    The text view and its delegate. The delegate decides about changes of the text and the selection before they are
    made, and learns of them afterwards.
*/
@implementation CPTextView (Delegate)

/*!
    Sets the delegate of the text view. It can have any of the methods of \c CPTextViewDelegate and
    \c CPTextDelegate.
    @param aDelegate the delegate, or \c nil
*/
- (void)setDelegate:(id <CPTextViewDelegate>)aDelegate
{
    if (aDelegate === _delegate)
        return;

    [self _removeDelegateObservers];

    _delegate = aDelegate;
    _delegateRespondsToSelectorMask = 0;

    if ([_delegate respondsToSelector:@selector(textShouldBeginEditing:)])
        _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textShouldBeginEditing;

    if ([_delegate respondsToSelector:@selector(textShouldEndEditing:)])
        _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textShouldEndEditing;

    if ([_delegate respondsToSelector:@selector(textView:doCommandBySelector:)])
        _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textView_doCommandBySelector;

    if ([_delegate respondsToSelector:@selector(textView:willChangeSelectionFromCharacterRange:toCharacterRange:)])
        _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textView_willChangeSelectionFromCharacterRange_toCharacterRange;

    if ([_delegate respondsToSelector:@selector(textView:shouldChangeTextInRange:replacementString:)])
        _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textView_shouldChangeTextInRange_replacementString;

    if ([_delegate respondsToSelector:@selector(textView:shouldChangeTypingAttributes:toAttributes:)])
        _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textView_shouldChangeTypingAttributes_toAttributes;

    if ([_delegate respondsToSelector:@selector(textView:menu:forEvent:atIndex:)])
        _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textView_menu_forEvent_atIndex;

    if (_superview)
        [self _addDelegateObservers];
}

- (void)_addDelegateObservers
{
    var notificationCenter = [CPNotificationCenter defaultCenter];

    for (var i = 0; i < CPTextViewDelegateNotifications.length; i++)
    {
        var notification = CPTextViewDelegateNotifications[i];

        if ([_delegate respondsToSelector:notification.selector])
            [notificationCenter addObserver:_delegate selector:notification.selector name:notification.name object:self];
    }
}

/* @ignore
    Removes only what -_addDelegateObservers has added. The delegate can observe the other notifications by itself.
*/
- (void)_removeDelegateObservers
{
    var notificationCenter = [CPNotificationCenter defaultCenter];

    for (var i = 0; i < CPTextViewDelegateNotifications.length; i++)
    {
        var notification = CPTextViewDelegateNotifications[i];

        if ([_delegate respondsToSelector:notification.selector])
            [notificationCenter removeObserver:_delegate name:notification.name object:self];
    }
}

- (BOOL)_delegateRespondsToShouldChangeTypingAttributesToAttributes
{
    return _delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_shouldChangeTypingAttributes_toAttributes;
}

- (BOOL)_delegateRespondsToWillChangeSelectionFromCharacterRangeToCharacterRange
{
    return _delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_willChangeSelectionFromCharacterRange_toCharacterRange;
}

- (BOOL)_sendDelegateDoCommandBySelector:(SEL)aSelector
{
    if (!(_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_doCommandBySelector))
        return NO;

    return [_delegate textView:self doCommandBySelector:aSelector];
}

- (BOOL)_sendDelegateTextShouldBeginEditing
{
    if (!(_delegateRespondsToSelectorMask & kDelegateRespondsTo_textShouldBeginEditing))
        return YES;

    return [_delegate textShouldBeginEditing:self];
}

- (BOOL)_sendDelegateTextShouldEndEditing
{
    if (!(_delegateRespondsToSelectorMask & kDelegateRespondsTo_textShouldEndEditing))
        return YES;

    return [_delegate textShouldEndEditing:self];
}

- (BOOL)_sendDelegateShouldChangeTextInRange:(CPRange)aRange replacementString:(CPString)aString
{
    if (!(_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_shouldChangeTextInRange_replacementString))
        return YES;

    return [_delegate textView:self shouldChangeTextInRange:aRange replacementString:aString];
}

- (CPDictionary)_sendDelegateShouldChangeTypingAttributes:(CPDictionary)typingAttributes toAttributes:(CPDictionary)attributes
{
    if (!(_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_shouldChangeTypingAttributes_toAttributes))
        return [CPDictionary dictionary];

    return [_delegate textView:self shouldChangeTypingAttributes:typingAttributes toAttributes:attributes];
}

- (CPRange)_sendDelegateWillChangeSelectionFromCharacterRange:(CPRange)selectionRange toCharacterRange:(CPRange)range
{
    if (!(_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_willChangeSelectionFromCharacterRange_toCharacterRange))
        return CPMakeRange(0, 0);

    return [_delegate textView:self willChangeSelectionFromCharacterRange:selectionRange toCharacterRange:range];
}

/* @ignore
    Returns the context menu that the delegate chooses, or aMenu if it does not choose one.
*/
- (CPMenu)_sendDelegateMenu:(CPMenu)aMenu forEvent:(CPEvent)anEvent atIndex:(unsigned)aCharacterIndex
{
    if (!(_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_menu_forEvent_atIndex))
        return aMenu;

    return [_delegate textView:self menu:aMenu forEvent:anEvent atIndex:aCharacterIndex];
}

@end
