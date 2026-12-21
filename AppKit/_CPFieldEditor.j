/*
 *  _CPFieldEditor.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-21.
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

@import "CPText.j"

/*
    2026-12-21: The window's field editor, which -[CPWindow fieldEditor:forObject:]
    returns. A cell puts it over its text, gives it its text and attributes,
    and makes it the window's first responder; the control that owns the
    cell is its delegate.

    In canonical AppKit the field editor is an NSTextView whose isFieldEditor
    is YES; the API types it as NSText. Cappuccino's is a private CPText
    subclass, because a field edits in a native input element of the
    browser: password managers, autofill and secure entry recognise only an
    <input> element, and a text view takes its input elsewhere. The API
    contract is unchanged: the window returns a CPText, and the cell, the
    control and the delegate see only the NSText API. Implication: a
    delegate's textView:doCommandBySelector: gets this object, not a
    CPTextView.

    The editor holds its text and selection as its own state. The input
    element mirrors that state in the browser, so the editing contract
    holds, and can be tested, without a DOM.

    Sources: Apple's NSText, NSTextView and NSWindow documentation; GNUstep's
    NSTextView for the behaviour that Apple's documentation leaves open,
    noted where it applies.
*/

var _CPFieldEditorTextMovementKey = @"CPTextMovement";

@implementation _CPFieldEditor : CPText
{
    CPString            _string;
    CPRange             _selectedRange;
    id                  _delegate;
    BOOL                _isFieldEditor;
    BOOL                _hasBegunEditing;

    CPFont              _font;
    CPColor             _textColor;
    CPColor             _textBackgroundColor;
    BOOL                _drawsBackground;
    CPTextAlignment     _alignment;
    BOOL                _importsGraphics;
    BOOL                _allowsUndo;
    CPWritingDirection  _baseWritingDirection;
}

- (id)initWithFrame:(CGRect)aFrame
{
    self = [super initWithFrame:aFrame];

    if (self)
    {
        _string = @"";
        _selectedRange = CPMakeRange(0, 0);
        _isFieldEditor = YES;
        _drawsBackground = YES;
        _alignment = CPNaturalTextAlignment;
        _allowsUndo = YES;
        _baseWritingDirection = CPWritingDirectionNatural;

        [self setEditable:YES];
    }

    return self;
}

// MARK: - Field editor

/*!
    Returns YES: the receiver ends editing on Return, Tab, Backtab and
    Escape, and its delegate is told the movement.
*/
- (BOOL)isFieldEditor
{
    return _isFieldEditor;
}

- (void)setFieldEditor:(BOOL)flag
{
    _isFieldEditor = !!flag;
}

// MARK: - Text and selection

- (CPString)string
{
    return _string;
}

/*!
    Replaces the characters in aRange with aString, as code does: no
    delegate message and no notification is sent.

    2026-12-21: The selection is kept inside the new text. Apple does not
    document where a programmatic replacement leaves the selection; a cell
    that starts editing sets the text and then the selection it wants, so
    the selection only needs to stay valid.
*/
- (void)replaceCharactersInRange:(CPRange)aRange withString:(CPString)aString
{
    _string = _string.substring(0, aRange.location) + (aString || @"") + _string.substring(CPMaxRange(aRange));

    [self setSelectedRange:_selectedRange];
}

- (CPRange)selectedRange
{
    return CPMakeRangeCopy(_selectedRange);
}

/*!
    Selects aRange, limited to the text.
*/
- (void)setSelectedRange:(CPRange)aRange
{
    var length = _string.length,
        location = MIN(MAX(aRange.location, 0), length);

    _selectedRange = CPMakeRange(location, MIN(MAX(aRange.length, 0), length - location));
}

- (void)selectAll:(id)sender
{
    [self setSelectedRange:CPMakeRange(0, _string.length)];
}

// MARK: - Attributes

- (CPFont)font
{
    return _font;
}

- (void)setFont:(CPFont)aFont
{
    _font = aFont;
}

- (CPColor)textColor
{
    return _textColor;
}

- (void)setTextColor:(CPColor)aColor
{
    _textColor = aColor;
}

/*
    2026-12-21: The background colour is NSText's: it is drawn only while
    -drawsBackground is YES. CPView's -setBackgroundColor:, a Cappuccino
    extension with no canonical counterpart, colours the view's element at
    once; the receiver overrides it and keeps the colour apart from the
    view's, so that a cell that turns the background off leaves the editor
    transparent whatever colour it was given.
*/
- (CPColor)backgroundColor
{
    return _textBackgroundColor;
}

- (void)setBackgroundColor:(CPColor)aColor
{
    _textBackgroundColor = aColor;
}

- (BOOL)drawsBackground
{
    return _drawsBackground;
}

- (void)setDrawsBackground:(BOOL)flag
{
    _drawsBackground = !!flag;
}

- (CPTextAlignment)alignment
{
    return _alignment;
}

- (void)setAlignment:(CPTextAlignment)anAlignment
{
    _alignment = anAlignment;
}

- (BOOL)importsGraphics
{
    return _importsGraphics;
}

- (void)setImportsGraphics:(BOOL)flag
{
    _importsGraphics = !!flag;
}

- (BOOL)allowsUndo
{
    return _allowsUndo;
}

- (void)setAllowsUndo:(BOOL)flag
{
    _allowsUndo = !!flag;
}

- (CPWritingDirection)baseWritingDirection
{
    return _baseWritingDirection;
}

- (void)setBaseWritingDirection:(CPWritingDirection)aDirection
{
    _baseWritingDirection = aDirection;
}

// MARK: - Delegate

- (id)delegate
{
    return _delegate;
}

/*!
    Sets the delegate, and registers it for the text notifications that it
    implements a method for, as NSText does.

    2026-12-21: A new delegate starts a new session: its first change begins
    editing again. The window and the cell end a session by setting the
    delegate to nil, so the next control that edits with the shared editor
    gets its own textShouldBeginEditing: and textDidBeginEditing:. Setting
    the same delegate again keeps the session; a cell that takes over its
    own session does that.
*/
- (void)setDelegate:(id)aDelegate
{
    if (_delegate === aDelegate)
        return;

    var center = [CPNotificationCenter defaultCenter];

    if (_delegate)
    {
        [center removeObserver:_delegate name:CPTextDidBeginEditingNotification object:self];
        [center removeObserver:_delegate name:CPTextDidChangeNotification object:self];
        [center removeObserver:_delegate name:CPTextDidEndEditingNotification object:self];
    }

    _delegate = aDelegate;
    _hasBegunEditing = NO;

    if ([_delegate respondsToSelector:@selector(textDidBeginEditing:)])
        [center addObserver:_delegate selector:@selector(textDidBeginEditing:) name:CPTextDidBeginEditingNotification object:self];

    if ([_delegate respondsToSelector:@selector(textDidChange:)])
        [center addObserver:_delegate selector:@selector(textDidChange:) name:CPTextDidChangeNotification object:self];

    if ([_delegate respondsToSelector:@selector(textDidEndEditing:)])
        [center addObserver:_delegate selector:@selector(textDidEndEditing:) name:CPTextDidEndEditingNotification object:self];
}

// MARK: - Editing

/*!
    Inserts aString in place of the selection, as typing does, and puts
    the insertion point after it.
*/
- (void)insertText:(id)aString
{
    var string = [aString isKindOfClass:[CPAttributedString class]] ? [aString string] : aString;

    [self _replaceCharactersInRange:_selectedRange withTypedString:string || @""];
}

/*!
    Deletes the selection, or the character before the insertion point.
*/
- (void)deleteBackward:(id)sender
{
    var range = CPMakeRangeCopy(_selectedRange);

    if (range.length === 0)
    {
        if (range.location === 0)
            return;

        range = CPMakeRange(range.location - 1, 1);
    }

    [self _replaceCharactersInRange:range withTypedString:@""];
}

/*!
    Deletes the selection, or the character after the insertion point.
*/
- (void)deleteForward:(id)sender
{
    var range = CPMakeRangeCopy(_selectedRange);

    if (range.length === 0)
    {
        if (range.location >= _string.length)
            return;

        range = CPMakeRange(range.location, 1);
    }

    [self _replaceCharactersInRange:range withTypedString:@""];
}

/*!
    Deletes the selection; with no selection, deletes nothing.
*/
- (void)delete:(id)sender
{
    if (_selectedRange.length === 0)
        return;

    [self _replaceCharactersInRange:_selectedRange withTypedString:@""];
}

/*!
    Inserts a newline, which a field editor otherwise takes as the end of
    editing.
*/
- (void)insertNewlineIgnoringFieldEditor:(id)sender
{
    [self insertText:CPNewlineCharacter];
}

/*!
    Inserts a tab, which a field editor otherwise takes as the end of
    editing.
*/
- (void)insertTabIgnoringFieldEditor:(id)sender
{
    [self insertText:CPTabCharacter];
}

/*
    Replaces the characters in aRange with aString as the user's edit: the
    first change of a session asks the delegate whether editing may begin,
    and every change posts CPTextDidChangeNotification. A receiver that is
    not editable does not change.
*/
- (void)_replaceCharactersInRange:(CPRange)aRange withTypedString:(CPString)aString
{
    if (![self isEditable] || ![self _beginEditingIfNeeded])
        return;

    _string = _string.substring(0, aRange.location) + aString + _string.substring(CPMaxRange(aRange));
    _selectedRange = CPMakeRange(aRange.location + aString.length, 0);

    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextDidChangeNotification object:self];
}

/*
    Begins the session's editing, unless it has begun: asks the delegate
    with textShouldBeginEditing:, and posts CPTextDidBeginEditingNotification
    if it agrees. Returns NO if the delegate refuses.
*/
- (BOOL)_beginEditingIfNeeded
{
    if (_hasBegunEditing)
        return YES;

    if ([_delegate respondsToSelector:@selector(textShouldBeginEditing:)] && ![_delegate textShouldBeginEditing:self])
        return NO;

    _hasBegunEditing = YES;

    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextDidBeginEditingNotification object:self];

    return YES;
}

// MARK: - Ending editing

/*!
    Ends editing with the Return movement.
*/
- (void)insertNewline:(id)sender
{
    [self _endEditingWithMovement:CPReturnTextMovement];
}

/*!
    Ends editing with the Tab movement.
*/
- (void)insertTab:(id)sender
{
    [self _endEditingWithMovement:CPTabTextMovement];
}

/*!
    Ends editing with the Backtab movement.
*/
- (void)insertBacktab:(id)sender
{
    [self _endEditingWithMovement:CPBacktabTextMovement];
}

/*!
    Ends editing with the Cancel movement (Escape).
*/
- (void)cancelOperation:(id)sender
{
    [self _endEditingWithMovement:CPCancelTextMovement];
}

/*
    Ends editing with aMovement, if the delegate agrees.

    2026-12-21: A movement ends editing even when nothing was typed: Return
    in a field that was not changed still ends editing, so that the control
    sends its action and the window moves along the key view loop. The
    notification carries the movement under "CPTextMovement". An editor
    that is not editable ends without asking, as nothing can need
    validating. Apple documents the notification and its movement; GNUstep's
    NSTextView (-_illegalMovement:) shows the order: ask, then post.
*/
- (void)_endEditingWithMovement:(CPTextMovement)aMovement
{
    if (![self _delegateAllowsEndEditing])
        return;

    [self _postDidEndEditingWithMovement:aMovement];
}

- (BOOL)_delegateAllowsEndEditing
{
    if (![self isEditable] || ![_delegate respondsToSelector:@selector(textShouldEndEditing:)])
        return YES;

    return [_delegate textShouldEndEditing:self];
}

- (void)_postDidEndEditingWithMovement:(CPTextMovement)aMovement
{
    _hasBegunEditing = NO;

    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextDidEndEditingNotification
                                                        object:self
                                                      userInfo:[CPDictionary dictionaryWithObject:aMovement forKey:_CPFieldEditorTextMovementKey]];
}

// MARK: - Responder

/*!
    Returns YES if the receiver's text can be selected.
*/
- (BOOL)acceptsFirstResponder
{
    return [self isSelectable];
}

/*!
    Resigns first responder status if the delegate agrees, and ends the
    session's editing if it has begun.

    2026-12-21: The delegate is asked whether or not the text was changed,
    so that a control can refuse a value that its formatter rejects although
    the user did not change it. CPTextDidEndEditingNotification is posted
    only if editing began, with the movement CPOtherTextMovement, as GNUstep's
    NSTextView does.
*/
- (BOOL)resignFirstResponder
{
    if (![self _delegateAllowsEndEditing])
        return NO;

    if (_hasBegunEditing)
        [self _postDidEndEditingWithMovement:CPOtherTextMovement];

    return YES;
}

/*!
    Offers aSelector to the delegate with textView:doCommandBySelector:,
    and performs it if the delegate does not handle it.

    2026-12-21: A command the receiver does not implement is not passed to
    the next responder. The next responder is the control being edited,
    which must not take the field editor's commands.
*/
- (void)doCommandBySelector:(SEL)aSelector
{
    if ([_delegate respondsToSelector:@selector(textView:doCommandBySelector:)] && [_delegate textView:self doCommandBySelector:aSelector])
        return;

    if ([self respondsToSelector:aSelector])
        [self performSelector:aSelector withObject:nil];
}

@end
