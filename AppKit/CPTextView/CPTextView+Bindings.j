/*
 *  CPTextView+Bindings.j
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

@import "CPTextField.j"
@import "CPTextViewCore.j"

@class _CPInputManager

/*
    The text of a text view can be bound as a value or as an attributed string. If there is no value to show, for
    example because nothing is selected in a table, the binding gives the text view a placeholder.
*/
@implementation CPTextView (Bindings)

+ (Class)_binderClassForBinding:(CPString)aBinding
{
    if (aBinding === CPValueBinding || aBinding === CPAttributedStringBinding)
        return [_CPTextViewValueBinder class];

    return [super _binderClassForBinding:aBinding];
}

- (void)_setPlaceholderString:(CPString)aString
{
    if (_placeholderString === aString)
        return;

    _placeholderString = aString;

    [self setString:[[CPAttributedString alloc] initWithString:_placeholderString attributes:@{CPForegroundColorAttributeName:[CPColor colorWithRed:0.66 green:0.66 blue:0.66 alpha:1]}]];

    /* Updates the current input context. A text view with a placeholder has none. */
    [[_CPInputManager sharedInputManager] updateContext];
}

/* @ignore
    Returns the binding of the text, or nil if the text is not bound.
*/
- (CPBinder)_textBinding
{
    return [CPBinder getBinding:CPAttributedStringBinding forObject:self] || [CPBinder getBinding:CPValueBinding forObject:self];
}

/* @ignore
    Stores the text in the object that it is bound to, after a change of the text. A binding does this only if it
    updates its value continuously.
*/
- (void)_continuouslyReverseSetBinding
{
    var binding = [self _textBinding];

    if ([binding continuouslyUpdatesValue])
        [binding reverseSetValueFor:@"objectValue"];
}

/* @ignore
    Stores the text in the object that it is bound to, at the end of editing.
*/
- (void)_reverseSetBinding
{
    if ([self isEditable])
        [[self _textBinding] reverseSetValueFor:@"objectValue"];
}

@end

@implementation _CPTextViewValueBinder : _CPTextFieldValueBinder

- (void)setPlaceholderValue:(id)aValue withMarker:(CPString)aMarker forBinding:(CPString)aBinding
{
    [_source _setPlaceholderString:aValue];
}

- (void)setValue:(id)aValue forBinding:(CPString)aBinding
{
    if (aValue == nil || (aValue.isa && [aValue isMemberOfClass:CPNull]))
        [_source _setPlaceholderString:[self _placeholderForMarker:CPNullMarker]];
    else
        [_source _setPlaceholderString:nil];

    [_source setObjectValue:aValue];
}

@end
