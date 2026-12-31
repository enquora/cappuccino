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

@import "CPCompatibility.j"
@import "CPText.j"

@class CPAttributedString
@class CPFont
@class CPPlatformString

@global document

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

    The editor holds its text and selection as its own state, so the editing
    contract holds, and can be tested, without a DOM. In the browser, an
    input element inside the editor's own element mirrors that state: an
    <input> for a field of one line, and a <textarea> for a field of several
    lines whose text wraps and for a text that the browser's AutoFill must
    not touch, as in a table view, a combo box or a search field (see
    -_inputElementTagName). The element is created in the editor's own
    document, so a field in another platform window edits there. While the
    editor is the first responder of the key window, the element has the
    browser's focus and takes the typing: keys are let through to it, and
    its input events bring the text back into the editor's state.

    A field whose text can be selected but not edited uses the editor too,
    which is then selectable but not editable, and its input element is
    read-only: the browser selects and copies in it, and changes nothing.

    Sources: Apple's NSText, NSTextView and NSWindow documentation; GNUstep's
    NSTextView for the behaviour that Apple's documentation leaves open,
    noted where it applies.
*/

var _CPFieldEditorTextMovementKey = @"CPTextMovement";

/*
    Returns the scroll position nearest to aPosition that shows the text from aStart
    to anEnd, or its beginning if it is longer than aVisibleLength.
*/
var NearestScrollPosition = function(aPosition, aStart, anEnd, aVisibleLength)
{
    return MIN(aStart, MAX(aPosition, anEnd - aVisibleLength));
};

@implementation _CPFieldEditor : CPText
{
    CPString            _string;
    CPRange             _selectedRange;
    id                  _delegate;
    BOOL                _hasBegunEditing;
    BOOL                _isEndingEditing;
    BOOL                _isPerformingCommand;

    CPFont              _font;
    CPColor             _textColor;
    CPColor             _textBackgroundColor;
    BOOL                _drawsBackground;
    CPTextAlignment     _alignment;
    BOOL                _importsGraphics;
    BOOL                _allowsUndo;
    CPWritingDirection  _baseWritingDirection;
    BOOL                _wrapsLines;
    CPRange             _rangeKeptByDrag;
    CPInteger           _clickCountOfPress;

    DOMElement          _DOMInputElement;
    BOOL                _isInputActive;
    BOOL                _isInputFocused;
    BOOL                _isDeactivatingInput;
    BOOL                _isHandlingNativeKeyEvent;
    BOOL                _isInputChangeApproved;
    BOOL                _isChangingInputElement;
    CPString            _stringBeforeComposition;
    CPRange             _selectedRangeBeforeComposition;
}

- (id)initWithFrame:(CGRect)aFrame
{
    self = [super initWithFrame:aFrame];

    if (self)
    {
        _string = @"";
        _selectedRange = CPMakeRange(0, 0);
        _drawsBackground = YES;
        _alignment = CPNaturalTextAlignment;
        _allowsUndo = YES;
        _baseWritingDirection = CPWritingDirectionNatural;

        [self setFieldEditor:YES];
        [self setEditable:YES];
    }

    return self;
}

// MARK: - Field editor

/*
    Sets whether the text wraps over several lines, which the cell decides
    when it sets the editor up. In the browser the editor then edits in a
    <textarea> rather than an <input>.

    2026-12-21: An NSTextView field editor takes this from its text
    container, which the cell configures; Cappuccino's editor has no text
    container, so the cell tells it directly.
*/
- (void)_setWrapsLines:(BOOL)shouldWrap
{
    shouldWrap = !!shouldWrap;

    if (_wrapsLines === shouldWrap)
        return;

    _wrapsLines = shouldWrap;

    if (!_DOMInputElement)
        return;

    var wasActive = _isInputActive;

    [self _detachInputElement];

    if (wasActive)
        [self _activateInputElement];
}

- (BOOL)_wrapsLines
{
    return _wrapsLines;
}

/*!
    Sets whether the user can change the text.

    2026-12-21: While the text can only be selected, the input element is
    read-only: the browser then shows no insertion point in it, and a mobile
    browser does not bring up its keyboard.
*/
- (void)setEditable:(BOOL)flag
{
    [super setEditable:flag];

    if (_DOMInputElement)
        _DOMInputElement.readOnly = !flag;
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
    [self _updateInputElementValue];
}

- (CPRange)selectedRange
{
    [self _takeSelectionFromInputElement];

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

    [self _updateInputElementSelection];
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
    [self _updateInputElementStyle];
}

- (CPColor)textColor
{
    return _textColor;
}

- (void)setTextColor:(CPColor)aColor
{
    _textColor = aColor;
    [self _updateInputElementStyle];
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
    [self _updateInputElementStyle];
}

- (BOOL)drawsBackground
{
    return _drawsBackground;
}

- (void)setDrawsBackground:(BOOL)flag
{
    _drawsBackground = !!flag;
    [self _updateInputElementStyle];
}

- (CPTextAlignment)alignment
{
    return _alignment;
}

- (void)setAlignment:(CPTextAlignment)anAlignment
{
    _alignment = anAlignment;
    [self _updateInputElementStyle];
}

- (BOOL)importsGraphics
{
    return _importsGraphics;
}

- (void)setImportsGraphics:(BOOL)flag
{
    _importsGraphics = !!flag;
}

/*
    2026-12-21: The setting is kept but not applied: the browser's own undo
    in the input element is always available, as it was in the text field's
    own input element. CPCell's default is NO, which archived cells hold, so
    applying it would take undo away from every existing field.
*/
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
    _isEndingEditing = NO;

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

    2026-12-21: During a key press that the browser's input element
    receives, the element inserts the character itself and its input event
    brings the text back; inserting it here as well would insert it twice.
    The same holds for the deletions below.
*/
- (void)insertText:(id)aString
{
    if (_isHandlingNativeKeyEvent)
        return;

    var string = [aString isKindOfClass:[CPAttributedString class]] ? [aString string] : aString;

    [self _replaceCharactersInRange:_selectedRange withTypedString:string || @""];
}

/*!
    Deletes the selection, or the character before the insertion point.
*/
- (void)deleteBackward:(id)sender
{
    if (_isHandlingNativeKeyEvent)
        return;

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
    if (_isHandlingNativeKeyEvent)
        return;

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
    if (_isHandlingNativeKeyEvent)
        return;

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
    [self _insertCharacterIgnoringFieldEditor:CPNewlineCharacter];
}

/*!
    Inserts a tab, which a field editor otherwise takes as the end of
    editing.
*/
- (void)insertTabIgnoringFieldEditor:(id)sender
{
    [self _insertCharacterIgnoringFieldEditor:CPTabCharacter];
}

/*
    2026-12-21: The character is inserted here, not by the browser: the key
    that asks for it (Option-Return, Option-Tab) does nothing, or something
    else, in an input element of its own accord.
*/
- (void)_insertCharacterIgnoringFieldEditor:(CPString)aCharacter
{
    if (_isHandlingNativeKeyEvent)
        [self _stopNativeKeyEvent];

    [self _replaceCharactersInRange:[self selectedRange] withTypedString:aCharacter];
}

/*
    Replaces the characters in aRange with aString as the user's edit, if
    the change is allowed, and puts the insertion point after them.
*/
- (void)_replaceCharactersInRange:(CPRange)aRange withTypedString:(CPString)aString
{
    if (![self _shouldChangeTextInRange:aRange replacementString:aString])
        return;

    var string = _string.substring(0, aRange.location) + aString + _string.substring(CPMaxRange(aRange)),
        insertionPoint = aRange.location + aString.length;

    if (_isInputFocused && _DOMInputElement)
    {
        /*
            execCommand() causes input events, as typing does. The delegate has
            already approved this change, so the editor ignores these events.
        */
        _isChangingInputElement = YES;

        try
        {
            [[self class] _replaceCharactersInRange:aRange ofInputElement:_DOMInputElement withString:aString];
        }
        finally
        {
            _isChangingInputElement = NO;
        }

        /* Takes the text from the element. Its line breaks can differ from those of aString. */
        string = _DOMInputElement.value;
        insertionPoint = _DOMInputElement.selectionEnd;
    }

    [self _setTypedString:string selectedRange:CPMakeRange(insertionPoint, 0)];
}

/*
    Replaces the characters in aRange of anElement with aString and places the
    insertion point after them.

    The value of an <input> element contains no line breaks, and the value of a
    <textarea> element contains only line feeds. The method converts aString
    accordingly.

    document.execCommand() inserts or deletes text in the element that has the
    focus. The browser records the change in the undo history of the element, as it
    records typing. Setting the value of the element discards this history.
    execCommand() is deprecated, but browsers offer no replacement.

    The value is set only if another element has the focus, or if the browser
    refuses the command.
*/
+ (void)_replaceCharactersInRange:(CPRange)aRange ofInputElement:(DOMElement)anElement withString:(CPString)aString
{
    var string = aString.replace(/\r\n?|\n/g, anElement.nodeName === "INPUT" ? "" : "\n"),
        value = anElement.value,
        newValue = value.substring(0, aRange.location) + string + value.substring(CPMaxRange(aRange)),
        insertionPoint = aRange.location + string.length,
        theDocument = anElement.ownerDocument;

    if (newValue !== value && theDocument.activeElement === anElement)
    {
        anElement.setSelectionRange(aRange.location, CPMaxRange(aRange));
        theDocument.execCommand(string ? "insertText" : "delete", false, string);
    }

    if (anElement.value !== newValue)
        anElement.value = newValue;

    anElement.setSelectionRange(insertionPoint, insertionPoint);
}

/*
    Returns YES if the user may replace the characters in aRange with
    aString: the receiver is editable, the delegate agrees to begin editing
    if it has not begun, and the delegate agrees to this change.

    2026-12-21: NSTextView asks the same questions, in this order, in its
    shouldChangeTextInRange:replacementString:. A control answers the last
    one from its formatter, which is how a numeric field refuses a letter.
    A change that is refused does not begin editing.
*/
- (BOOL)_shouldChangeTextInRange:(CPRange)aRange replacementString:(CPString)aString
{
    if (![self isEditable] || ![self _mayBeginEditing])
        return NO;

    if (![_delegate respondsToSelector:@selector(textView:shouldChangeTextInRange:replacementString:)])
        return YES;

    return [_delegate textView:self shouldChangeTextInRange:aRange replacementString:aString];
}

/*
    Makes aString the text and aRange the selection as the user's edit,
    which begins editing if it has not begun and is posted as a change. The
    delegate is not asked. The delegate itself uses it when it refuses a
    change and puts a text of its own in its place.
*/
- (void)_setTypedString:(CPString)aString selectedRange:(CPRange)aRange
{
    [self _beginEditing];

    _string = aString;

    [self setSelectedRange:aRange];
    [self _updateInputElementValue];

    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextDidChangeNotification object:self];
}

/*
    Returns YES if editing has begun, or the delegate agrees that it may.
*/
- (BOOL)_mayBeginEditing
{
    if (_hasBegunEditing || ![_delegate respondsToSelector:@selector(textShouldBeginEditing:)])
        return YES;

    return [_delegate textShouldBeginEditing:self];
}

/*
    Begins the session's editing, unless it has begun, and posts
    CPTextDidBeginEditingNotification.
*/
- (void)_beginEditing
{
    if (_hasBegunEditing)
        return;

    _hasBegunEditing = YES;

    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextDidBeginEditingNotification object:self];
}

// MARK: - Pasteboard

/*!
    Puts the selected text on the general pasteboard.
*/
- (void)copy:(id)sender
{
    var range = [self selectedRange];

    if (range.length < 1)
        return;

    var pasteboard = [CPPasteboard generalPasteboard];

    [pasteboard declareTypes:[CPStringPboardType] owner:nil];
    [pasteboard setString:[_string substringWithRange:range] forType:CPStringPboardType];
}

/*!
    Moves the selected text to the general pasteboard. Text that cannot be
    edited is only copied.
*/
- (void)cut:(id)sender
{
    var range = [self selectedRange];

    [self copy:sender];

    if (![self isEditable] || range.length < 1)
        return;

    [self _replaceCharactersInRange:range withTypedString:@""];
}

/*!
    Inserts the text on the general pasteboard at the insertion point, or in
    place of the selected text.

    2026-12-21: An <input> element drops line breaks, so a paste into a
    field of one line drops them here too; the editor's text and the
    element's would otherwise differ.
*/
- (void)paste:(id)sender
{
    // The browser receives the key press and pastes into the input element itself.
    if (![self isEditable] || _isHandlingNativeKeyEvent)
        return;

    var pasteboard = [CPPasteboard generalPasteboard];

    if (![[pasteboard types] containsObject:CPStringPboardType])
        return;

    var string = [pasteboard stringForType:CPStringPboardType] || @"";

    if (!_wrapsLines)
        string = string.replace(/[\r\n]/g, @"");

    [self _replaceCharactersInRange:[self selectedRange] withTypedString:string];
}

// MARK: - Menus

/*!
    Returns YES if a menu item's action applies: Copy, Cut and Delete need a
    selection, and Cut, Paste and Delete editable text. The commands that
    change the style of text do not apply to a field's plain text.
*/
- (BOOL)validateUserInterfaceItem:(id /*<CPValidatedUserInterfaceItem>*/)anItem
{
    var action = [anItem action];

    if (action === @selector(changeFont:) || action === @selector(copyFont:) || action === @selector(pasteFont:) || action === @selector(underline:))
        return NO;

    if (![self isEditable] && (action === @selector(cut:) || action === @selector(paste:) || action === @selector(delete:)))
        return NO;

    if (action === @selector(copy:) || action === @selector(cut:) || action === @selector(delete:))
        return [self selectedRange].length > 0;

    return YES;
}

/*
    2026-12-21: CPText declares the rest of NSText as methods that raise
    until a subclass implements them. The first responder receives a menu's
    or the font panel's text commands, and a delegate is given the editor as
    a CPText, so the editor answers them all: its text is plain, it has no
    ruler, and its size is the cell's to set.
*/
- (void)changeFont:(id)sender
{
}

- (void)copyFont:(id)sender
{
}

- (void)pasteFont:(id)sender
{
}

- (void)underline:(id)sender
{
}

- (void)setFont:(CPFont)aFont range:(CPRange)aRange
{
    [self setFont:aFont];
}

- (BOOL)usesFontPanel
{
    return NO;
}

- (void)setUsesFontPanel:(BOOL)flag
{
}

- (BOOL)isRulerVisible
{
    return NO;
}

- (BOOL)isHorizontallyResizable
{
    return NO;
}

- (void)setHorizontallyResizable:(BOOL)flag
{
}

- (BOOL)isVerticallyResizable
{
    return NO;
}

- (void)setVerticallyResizable:(BOOL)flag
{
}

- (CGSize)minSize
{
    return CGSizeMakeCopy([self frameSize]);
}

- (void)setMinSize:(CGSize)aSize
{
}

- (CGSize)maxSize
{
    return CGSizeMakeCopy([self frameSize]);
}

- (void)setMaxSize:(CGSize)aSize
{
}

- (void)scrollRangeToVisible:(CPRange)aRange
{
    if (!_DOMInputElement)
        return;

    var visibleSize = [self bounds].size;

    if (!_wrapsLines)
    {
        _DOMInputElement.scrollLeft = NearestScrollPosition(_DOMInputElement.scrollLeft,
                                                            [self _widthOfTextToIndex:aRange.location],
                                                            [self _widthOfTextToIndex:CPMaxRange(aRange)],
                                                            visibleSize.width);
        return;
    }

    var frames = [self _characterFrames],
        lastIndex = frames.length - 1,
        firstFrame = frames[MIN(aRange.location, lastIndex)],
        lastFrame = frames[MIN(MAX(aRange.location, CPMaxRange(aRange) - 1), lastIndex)],
        scrollTop = _DOMInputElement.scrollTop;

    if (firstFrame && lastFrame)
        _DOMInputElement.scrollTop = NearestScrollPosition(scrollTop,
                                                           scrollTop + CGRectGetMinY(firstFrame),
                                                           scrollTop + CGRectGetMaxY(lastFrame),
                                                           visibleSize.height);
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
    Ends editing with the Cancel movement (Escape), and passes Escape on.

    2026-12-21: A popover or a panel closes on Escape, which reaches it up
    the responder chain, so it must not stop here. The window sends Escape
    to the first responder as an action, without -doCommandBySelector:, so
    the delegate is asked about it here.
*/
- (void)cancelOperation:(id)sender
{
    if (!_isPerformingCommand)
        return [self doCommandBySelector:_cmd];

    var nextResponder = [self nextResponder];

    [self _endEditingWithMovement:CPCancelTextMovement];
    [nextResponder tryToPerform:_cmd with:sender];
}

/*
    Ends editing with aMovement, if the delegate agrees.

    2026-12-21: A movement ends editing even when nothing was typed: Return
    in a field that was not changed still ends editing, so that the control
    sends its action and the window moves along the key view loop. The
    notification carries the movement under "CPTextMovement". An editor
    that is not editable ends without asking, as nothing can need
    validating. Apple documents the notification and its movement; GNUstep's
    NSTextView (-_illegalMovement:) shows the order: ask, then post. The key
    that asked for the movement does not reach the input element, which
    would insert a newline or move the browser's focus.
*/
- (void)_endEditingWithMovement:(CPTextMovement)aMovement
{
    if (_isHandlingNativeKeyEvent)
        [self _stopNativeKeyEvent];

    if (![self _delegateAllowsEndEditing])
        return;

    [self _postDidEndEditingWithMovement:aMovement];
}

- (BOOL)_delegateAllowsEndEditing
{
    if (_isEndingEditing || ![self isEditable] || ![_delegate respondsToSelector:@selector(textShouldEndEditing:)])
        return YES;

    return [_delegate textShouldEndEditing:self];
}

/*
    Posts the end of editing with aMovement.

    2026-12-22: The control that edits hears of the end, and tells its own
    delegate and observers, while the receiver is still its editor. One of
    them can change the first responder then, which asks the receiver to
    resign. The session is ending already, so the receiver resigns without
    asking or posting again. A new delegate starts a new session, which
    ends for itself (-setDelegate:).
*/
- (void)_postDidEndEditingWithMovement:(CPTextMovement)aMovement
{
    if (_isEndingEditing)
        return;

    _hasBegunEditing = NO;
    _isEndingEditing = YES;

    try
    {
        [[CPNotificationCenter defaultCenter] postNotificationName:CPTextDidEndEditingNotification
                                                            object:self
                                                          userInfo:[CPDictionary dictionaryWithObject:aMovement forKey:_CPFieldEditorTextMovementKey]];
    }
    finally
    {
        _isEndingEditing = NO;
    }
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
    Becomes first responder, and in the key window gives its input element
    the browser's focus.
*/
- (BOOL)becomeFirstResponder
{
    [super becomeFirstResponder];

    if ([[self window] isKeyWindow])
        [self _activateInputElement];

    return YES;
}

/*!
    Resigns first responder status if the delegate agrees, and ends the
    session's editing.

    2026-12-21: Apple documents that NSTextDidEndEditingNotification is
    posted when focus leaves the text object, whether or not the text was
    changed; the movement is CPOtherTextMovement. The delegate is asked
    first in either case, so that a control can refuse a value that its
    formatter rejects although the user did not change it.
*/
- (BOOL)resignFirstResponder
{
    if (![self _delegateAllowsEndEditing])
        return NO;

    [self _deactivateInputElement];
    [self _postDidEndEditingWithMovement:CPOtherTextMovement];

    return [super resignFirstResponder];
}

/*
    The window sends these to its first responder when it gains or loses
    key status. The text and the selection stay: only the browser's focus
    leaves the input element and comes back.
*/
- (void)becomeKeyWindow
{
    if ([[self window] firstResponder] === self)
        [self _activateInputElement];
}

- (void)resignKeyWindow
{
    [self _deactivateInputElement];
}

/*!
    Returns YES: Tab and Shift-Tab end editing in the field editor, and
    the control moves along the key view loop from itself.
*/
- (BOOL)_wantsTabKey
{
    return YES;
}

/*!
    Returns NO: the field editor stands in for the control it edits and is
    never a key view itself.
*/
- (BOOL)canBecomeKeyView
{
    return NO;
}

/*!
    Offers aSelector to the delegate with textView:doCommandBySelector:,
    and performs it if the delegate does not handle it.

    2026-12-21: A command the receiver does not implement is not passed to
    the next responder. The next responder is the control being edited,
    which must not take the field editor's commands. A command the delegate
    handles does not reach the input element either.

    2026-12-21: Return accepts the text that was typed. In an editor that is
    not editable there is none, so Return does nothing there, and the
    selection stays. GNUstep's NSTextView does not interpret keys at all
    while it is not editable; here Tab and Escape still end the session, and
    the delegate is asked about every command, because a combo box that is
    not editable has a use for the arrow keys and Return.
*/
- (void)doCommandBySelector:(SEL)aSelector
{
    if ([_delegate respondsToSelector:@selector(textView:doCommandBySelector:)] && [_delegate textView:self doCommandBySelector:aSelector])
    {
        if (_isHandlingNativeKeyEvent)
            [self _stopNativeKeyEvent];

        return;
    }

    if (![self respondsToSelector:aSelector])
        return;

    if (aSelector === @selector(insertNewline:) && ![self isEditable])
        return;

    _isPerformingCommand = YES;

    try
    {
        [self performSelector:aSelector withObject:nil];
    }
    finally
    {
        _isPerformingCommand = NO;
    }
}

// MARK: - Events

- (BOOL)_usesNativeTextInput
{
    return YES;
}

/*!
    Interprets a key press. While the input element has the focus, the key press
    is also left to the browser, which edits the text of the element. A command
    performed by the editor or its delegate, such as insertNewline:, revokes this
    decision.
*/
- (void)keyDown:(CPEvent)anEvent
{
    _isHandlingNativeKeyEvent = _isInputFocused && !!anEvent._DOMEvent;

    if (_isHandlingNativeKeyEvent)
        [[[self window] platformWindow] _propagateCurrentDOMEvent:YES];

    try
    {
        [self interpretKeyEvents:[anEvent]];
    }
    finally
    {
        _isHandlingNativeKeyEvent = NO;
    }
}

/*!
    Lets a key release from the browser through to the input element. It
    does not go on to the next responder.
*/
- (void)keyUp:(CPEvent)anEvent
{
    if (_isInputFocused && anEvent._DOMEvent)
        [[[self window] platformWindow] _propagateCurrentDOMEvent:YES];
}

/*
    Leaves a press on the input element to the browser, whose default action follows
    this method. The default action sets the selection, or starts a drag of the
    selected text. A selection set here would replace the text to drag.

    The editor selects the text for a press that the element does not receive. The
    press that begins editing precedes the insertion of the element, and a press
    beside the text is outside the frame of the element.
*/
- (void)mouseDown:(CPEvent)anEvent
{
    var isNativeEvent = [self _isNativeEvent:anEvent],
        index = [self _characterIndexForEvent:anEvent];

    _rangeKeptByDrag = nil;
    _clickCountOfPress = [anEvent clickCount];

    /*
        Excludes the press that begins editing, which precedes the focus of the
        input element. The field has no selection to extend at that time.
    */
    if (_isInputFocused && index !== CPNotFound && ([anEvent modifierFlags] & CPShiftKeyMask))
    {
        _rangeKeptByDrag = CPMakeRange([self _fixedEndOfSelectionForPressAtIndex:index], 0);
        [self _extendSelectionToIndex:index];

        return;
    }

    if (index !== CPNotFound && !(isNativeEvent && [self _browserTracksDragAfterPress:anEvent atIndex:index]))
        _rangeKeptByDrag = [self _rangeSelectedAtIndex:index clickCount:_clickCountOfPress];

    if (isNativeEvent)
        [[[self window] platformWindow] _propagateCurrentDOMEvent:YES];
    else if (_rangeKeptByDrag)
        [self setSelectedRange:_rangeKeptByDrag];
}

/*
    Returns YES for a press on selected text, which starts a drag of that text. The
    editor does not implement this drag.
*/
- (BOOL)_browserTracksDragAfterPress:(CPEvent)aPress atIndex:(CPInteger)anIndex
{
    var selectedRange = [self selectedRange];

    return [aPress clickCount] < 2 && selectedRange.length > 0 &&
           anIndex >= selectedRange.location && anIndex <= CPMaxRange(selectedRange);
}

/*
    Returns the end of the selection that stays in place when a Shift-press at
    anIndex extends the selection. The press moves the nearer end, or the start if
    both are equally near.
*/
- (CPInteger)_fixedEndOfSelectionForPressAtIndex:(CPInteger)anIndex
{
    var selectedRange = [self selectedRange],
        start = selectedRange.location,
        end = CPMaxRange(selectedRange);

    return anIndex - start <= end - anIndex ? end : start;
}

- (void)mouseDragged:(CPEvent)anEvent
{
    if (!_rangeKeptByDrag)
        return;

    var index = [self _characterIndexForEvent:anEvent];

    if (index !== CPNotFound)
        [self _extendSelectionToIndex:index];
}

/*
    Selects the text from _rangeKeptByDrag to anIndex, and scrolls to anIndex.
*/
- (void)_extendSelectionToIndex:(CPInteger)anIndex
{
    /*
        Prevents the browser from extending the selection. Safari stops extending it
        when the pointer leaves the input element.
    */
    [[[self window] platformWindow] _propagateCurrentDOMEvent:NO];

    var range = CPUnionRange(_rangeKeptByDrag, [self _rangeSelectedAtIndex:anIndex clickCount:_clickCountOfPress]),
        isBackward = range.location < _rangeKeptByDrag.location;

    [self setSelectedRange:range];

    /*
        Declares the start of the range as the moving end of the selection, to which
        Firefox scrolls. A direction is wrong in other browsers: Shift-Right would
        move the start instead of extending the selection at its end.
    */
    if (isBackward && _isInputFocused && CPBrowserIsEngine(CPGeckoBrowserEngine))
        _DOMInputElement.selectionDirection = "backward";

    [self scrollRangeToVisible:CPMakeRange(anIndex, 0)];
}

- (void)mouseUp:(CPEvent)anEvent
{
    _rangeKeptByDrag = nil;

    if ([self _isNativeEvent:anEvent])
        [[[self window] platformWindow] _propagateCurrentDOMEvent:YES];
}

- (CPRange)_rangeSelectedAtIndex:(CPInteger)anIndex clickCount:(CPInteger)aClickCount
{
    if (aClickCount < 2)
        return CPMakeRange(anIndex, 0);

    /*
        Uses _shownString, which contains bullets in place of a password. The words
        of _string would reveal the spaces and punctuation marks of the password.
    */
    var text = [[CPAttributedString alloc] initWithString:[self _shownString]];

    if (aClickCount > 2)
        return [text _paragraphRangeForIndex:anIndex];

    /*
        Moves the index from the end of a word to its last letter. A press on the
        right half of that letter is closer to the insertion point after the word,
        and yields the index of the character that follows.
    */
    if (anIndex > 0 && [text _isWordCharacterAtIndex:anIndex - 1] && ![text _isWordCharacterAtIndex:anIndex])
        anIndex--;

    return [text _rangeOfWordsInRange:CPMakeRange(anIndex, 0)];
}

/*
    Returns YES if the target of anEvent is the input element, and the element has
    the browser's focus.
*/
- (BOOL)_isNativeEvent:(CPEvent)anEvent
{
    var domEvent = anEvent._DOMEvent;

    return _isInputFocused && !!domEvent && domEvent.target === _DOMInputElement;
}

/*
    Stops the key press being handled from reaching the input element.
*/
- (void)_stopNativeKeyEvent
{
    [[[self window] platformWindow] _propagateCurrentDOMEvent:NO];
}

/*
    Returns the index of the insertion point nearest to the pointer, or CPNotFound
    if the text cannot be measured.
*/
- (CPInteger)_characterIndexForEvent:(CPEvent)anEvent
{
    if (!CPDOMAvailable || !anEvent || !_font)
        return CPNotFound;

    var point = [self convertPoint:[anEvent locationInWindow] fromView:nil];

    if (_wrapsLines)
        return [self _characterIndexAtPoint:point inCharacterFrames:[self _characterFrames]];

    var shownString = [self _shownString],
        offset = [self _offsetOfX:point.x inLineOfWidth:[shownString sizeWithFont:_font].width];

    return [CPPlatformString charPositionOfString:shownString withFont:_font forPoint:CGPointMake(offset, 0.0)];
}

- (float)_offsetOfX:(float)x inLineOfWidth:(float)aWidth
{
    /*
        The margin is never negative. The browser aligns text that is wider than the
        input element with the left edge, and scrolls it from there.
    */
    var margin = MAX(CGRectGetWidth([self bounds]) - aWidth, 0.0),
        scrollOffset = _DOMInputElement ? _DOMInputElement.scrollLeft : 0.0;

    if (_alignment === CPCenterTextAlignment)
        x -= margin / 2.0;
    else if (_alignment === CPRightTextAlignment)
        x -= margin;

    return x + scrollOffset;
}

- (float)_widthOfTextToIndex:(CPInteger)anIndex
{
    return [[[self _shownString] substringToIndex:anIndex] sizeWithFont:_font].width;
}

/*
    Returns the index of the character at aPoint in text of several lines.
    someFrames holds the frame of each character, or nil for one that has
    none.

    2026-12-21: To the right of a line's end, the insertion point goes
    before the space or the line break that ends the line: after it, the
    insertion point would show at the start of the next line. A point above
    the text counts as one in the first line, and a point below the text is
    after its last character.
*/
- (CPInteger)_characterIndexAtPoint:(CGPoint)aPoint inCharacterFrames:(CPArray)someFrames
{
    var y = aPoint.y,
        lastIndex = CPNotFound,
        isOnLine = NO,
        hasLineBelow = NO;

    for (var i = 0, count = someFrames.length; i < count; i++)
    {
        var frame = someFrames[i];

        if (!frame)
            continue;

        if (lastIndex === CPNotFound)
            y = MAX(y, CGRectGetMinY(frame));

        if (CGRectGetMinY(frame) > y)
        {
            hasLineBelow = YES;
            break;
        }

        isOnLine = CGRectGetMaxY(frame) > y;

        if (isOnLine && aPoint.x < CGRectGetMidX(frame))
            return i;

        lastIndex = i;
    }

    if (lastIndex === CPNotFound)
        return 0;

    var character = _string.charAt(lastIndex),
        endsLine = isOnLine && (character === CPNewlineCharacter || (hasLineBelow && character === " "));

    return endsLine ? lastIndex : lastIndex + 1;
}

/*
    Returns the frame of each character of wrapped text in the editor's
    coordinates, one line high, or nil for a character that has none.

    2026-12-21: A <textarea> does not tell where its characters are. The
    text is laid out for a moment in an element that is not visible and has
    the style of the <textarea>, whose characters can be measured.
*/
- (CPArray)_characterFrames
{
    var inputElement = [self _inputElement];

    [self _updateInputElementStyle];

    var theDocument = inputElement.ownerDocument,
        element = theDocument.createElement("div"),
        textNode = theDocument.createTextNode(_string),
        style = element.style,
        lineHeight = ROUND([_font defaultLineHeightForFont]),
        frames = [];

    style.position = @"absolute";
    style.left = @"0px";
    style.top = @"0px";
    style.width = @"100%";
    style.visibility = @"hidden";
    style.font = inputElement.style.font;
    style.lineHeight = inputElement.style.lineHeight;
    style.textAlign = inputElement.style.textAlign;
    style.whiteSpace = inputElement.style.whiteSpace;
    style.overflowWrap = @"break-word";

    element.appendChild(textNode);
    _DOMElement.appendChild(element);

    var origin = element.getBoundingClientRect(),
        range = theDocument.createRange();

    for (var i = 0, count = _string.length; i < count; i++)
    {
        range.setStart(textNode, i);
        range.setEnd(textNode, i + 1);

        /* A character that starts a line can also have an empty rectangle at the end of the line before. */
        var rects = range.getClientRects(),
            rect = rects[rects.length - 1];

        frames.push(rect ? CGRectMake(rect.left - origin.left, (rect.top + rect.bottom - lineHeight) / 2.0 - origin.top - inputElement.scrollTop, rect.width, lineHeight) : nil);
    }

    _DOMElement.removeChild(element);

    return frames;
}

/*
    Returns the text as the input element shows it, character for character.
    A subclass whose element shows something else in its place returns that.
*/
- (CPString)_shownString
{
    return _string;
}

// MARK: - View hierarchy

/*
    2026-12-21: The input element leaves the browser's focus before the
    editor moves, so that removing a focused element from the document
    does not set off a blur that would end editing (Chrome fires blur
    during removeChild).
*/
- (void)viewWillMoveToSuperview:(CPView)aView
{
    if (aView !== [self superview])
        [self _detachInputElement];

    [super viewWillMoveToSuperview:aView];
}

- (void)viewDidMoveToSuperview
{
    [super viewDidMoveToSuperview];

    var window = [self window];

    if ([self superview] && [window firstResponder] === self && [window isKeyWindow])
        [self _activateInputElement];
}

// MARK: - Input element

/*
    Returns the type of the <input> element that edits a field of one line.
*/
- (CPString)_inputElementType
{
    return @"text";
}

/*
    Returns the tag name of the element that edits the text: a <textarea>
    if the text wraps, or if its delegate excludes it from the browser's
    AutoFill, and otherwise an <input>.

    2026-12-22: Problem: while a file name in a table view was edited,
    Safari showed its password button in the cell. Cause: Safari decides
    from the page which <input> elements belong to a sign-in form, does not
    publish how, and by its documentation ignores autocomplete="off". WebKit
    puts the button only in an <input> (TextFieldInputType), so text that
    is never part of a sign-in form is edited in a <textarea>.
*/
- (CPString)_inputElementTagName
{
    if (_wrapsLines)
        return @"textarea";

    if ([_delegate respondsToSelector:@selector(_excludesTextFromAutoFill)] && [_delegate _excludesTextFromAutoFill])
        return @"textarea";

    return @"input";
}

/*
    Returns the input element for the receiver's kind of text, creating it
    in the editor's own document.
*/
- (DOMElement)_inputElement
{
    var tagName = [self _inputElementTagName];

    if (_DOMInputElement && _DOMInputElement.nodeName.toLowerCase() === tagName)
        return _DOMInputElement;

    [self _detachInputElement];

    var theDocument = _DOMElement.ownerDocument || document,
        element = theDocument.createElement(tagName),
        style = element.style,
        editor = self;

    if (tagName === @"input")
        element.type = [self _inputElementType];

    element.spellcheck = NO;
    element.readOnly = ![self isEditable];

    style.position = @"absolute";
    style.left = @"0px";
    style.top = @"0px";
    style.width = @"100%";
    style.height = @"100%";
    style.boxSizing = @"border-box";
    style.border = @"0px";
    style.padding = @"0px";
    style.margin = @"0px";
    style.outline = @"none";
    style.resize = @"none";
    style.overflow = @"hidden";
    style.cursor = @"auto";

    element.addEventListener("beforeinput", function(anEvent) { [editor _inputElementWillChange:anEvent]; }, NO);
    element.addEventListener("input", function(anEvent) { [editor _inputElementDidChange:anEvent]; }, NO);
    element.addEventListener("compositionstart", function(anEvent) { [editor _inputElementWillCompose:anEvent]; }, NO);
    element.addEventListener("compositionend", function(anEvent) { [editor _inputElementDidCompose:anEvent]; }, NO);
    element.addEventListener("blur", function(anEvent) { [editor _inputElementDidBlur:anEvent]; }, NO);

    _DOMInputElement = element;

    return element;
}

/*
    Puts the input element in the editor's element with the editor's text,
    and gives it the browser's focus with the editor's selection.

    2026-12-21: The focus comes at the end of the current event, as the
    text field gave it: still within the user's gesture, which a mobile
    browser requires before it shows its keyboard. focus({ preventScroll })
    keeps the browser from scrolling the page to the element, which every
    supported browser honours; the text field scrolled the enclosing scroll
    view and back around the focus to the same end.
*/
- (void)_activateInputElement
{
    if (!CPDOMAvailable || ![self superview] || ![self window])
        return;

    var element = [self _inputElement];

    element.value = _string;
    [self _updateInputElementStyle];

    if (element.parentNode !== _DOMElement)
    {
        [self _removeInputElementFromItsParent];
        _DOMElement.appendChild(element);
    }

    _isInputActive = YES;

    var editor = self;

    [[CPRunLoop mainRunLoop] performBlock:function()
    {
        if (!editor._isInputActive || element.parentNode !== editor._DOMElement)
            return;

        element.focus({ preventScroll: YES });
        editor._isInputFocused = YES;
        [editor _updateInputElementSelection];
    } argument:nil order:0 modes:[CPDefaultRunLoopMode]];
}

/*
    Takes the browser's focus away from the input element. The element
    stays, showing the text, until the editor leaves its view.
*/
- (void)_deactivateInputElement
{
    if (!_DOMInputElement)
        return;

    [self _takeSelectionFromInputElement];

    _isInputActive = NO;
    _isInputFocused = NO;
    _isDeactivatingInput = YES;

    try
    {
        _DOMInputElement.blur();
    }
    finally
    {
        _isDeactivatingInput = NO;
    }
}

/*
    Removes the input element from the document.
*/
- (void)_detachInputElement
{
    if (!_DOMInputElement)
        return;

    [self _deactivateInputElement];
    [self _removeInputElementFromItsParent];
}

- (void)_removeInputElementFromItsParent
{
    if (!_DOMInputElement || !_DOMInputElement.parentNode)
        return;

    _isDeactivatingInput = YES;

    try
    {
        _DOMInputElement.parentNode.removeChild(_DOMInputElement);
    }
    catch (anException)
    {
        /* A blur handler may already have removed it. */
    }
    finally
    {
        _isDeactivatingInput = NO;
    }
}

/*
    Styles the input element as the cell draws its text: the font, the text
    colour resolved in the editor's appearance, the alignment, and the
    background only where the cell asks for one.
*/
- (void)_updateInputElementStyle
{
    if (!_DOMInputElement)
        return;

    var style = _DOMInputElement.style,
        previousDrawingValues = _CPViewBeginDrawing(self);

    try
    {
        style.color = _textColor ? [_textColor cssString] : @"";
        style.background = (_drawsBackground && _textBackgroundColor) ? [_textBackgroundColor cssString] : @"transparent";
    }
    finally
    {
        _CPViewEndDrawing(previousDrawingValues);
    }

    style.font = _font ? [_font cssString] : @"";

    switch (_alignment)
    {
        case CPCenterTextAlignment:
            style.textAlign = @"center";
            break;

        case CPRightTextAlignment:
            style.textAlign = @"right";
            break;

        case CPNaturalTextAlignment:
            style.textAlign = @"";
            break;

        default:
            style.textAlign = @"left";
    }

    if (_wrapsLines)
    {
        style.whiteSpace = @"pre-wrap";
        style.lineHeight = _font ? ROUND([_font defaultLineHeightForFont]) + @"px" : @"";
    }
    else
    {
        style.whiteSpace = @"pre";
        style.lineHeight = ROUND(CGRectGetHeight([self bounds])) + @"px";
    }
}

- (void)_updateInputElementValue
{
    if (_DOMInputElement && _DOMInputElement.value !== _string)
        _DOMInputElement.value = _string;

    [self _updateInputElementSelection];
}

- (void)_updateInputElementSelection
{
    if (!_isInputFocused || !_DOMInputElement)
        return;

    try
    {
        _DOMInputElement.setSelectionRange(_selectedRange.location, CPMaxRange(_selectedRange));
    }
    catch (anException)
    {
        /* An element without a text selection, or one leaving the document. */
    }
}

- (void)_takeSelectionFromInputElement
{
    if (!_isInputFocused || !_DOMInputElement)
        return;

    var start = _DOMInputElement.selectionStart,
        end = _DOMInputElement.selectionEnd;

    if (typeof start === "number" && typeof end === "number")
        _selectedRange = CPMakeRange(MIN(start, _string.length), MAX(0, MIN(end, _string.length) - MIN(start, _string.length)));
}

/*
    The browser is about to change the element's text. A change that is not
    allowed is cancelled, so that it never shows.

    2026-12-21: Typed text is judged here, because the event says what will
    be typed and where: in place of the selection. Any other change (a
    paste, a drop, a deletion, the browser's undo or spelling correction)
    is judged once it is made, in -_inputElementDidChange:, because its
    event does not say in every browser which characters it replaces with
    what. Cancelling is preferred where it is possible: it keeps the
    browser's undo, which setting the element's text empties. A change
    made while text is being composed (an input method, a dead key) cannot
    be cancelled; see -_inputElementDidCompose:.
*/
- (void)_inputElementWillChange:(DOMEvent)anEvent
{
    if (_isChangingInputElement)
        return;

    _isInputChangeApproved = NO;
    [self _takeSelectionFromInputElement];

    if (!anEvent.isComposing)
    {
        if (anEvent.inputType === "insertText" && typeof anEvent.data === "string")
        {
            _isInputChangeApproved = [self _shouldChangeTextInRange:CPMakeRangeCopy(_selectedRange) replacementString:anEvent.data];

            if (!_isInputChangeApproved)
                anEvent.preventDefault();
        }
        else if (![self isEditable] || ![self _mayBeginEditing])
            anEvent.preventDefault();
    }

    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
}

/*
    The browser changed the element's text. A change that was approved
    before it was made, or that is still being composed, is taken; any
    other is judged now, and taken back if it is not allowed. An event from
    an element that the editor has given up says nothing.
*/
- (void)_inputElementDidChange:(DOMEvent)anEvent
{
    if (_isChangingInputElement)
        return;

    var isApproved = _isInputChangeApproved || anEvent.isComposing;

    _isInputChangeApproved = NO;

    if (!_DOMInputElement)
        return;

    if (isApproved)
        [self _takeTextFromInputElement];
    else
        [self _judgeChangeOfInputElementFromString:_string selectedRange:_selectedRange];

    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
}

/*
    The user starts to compose text: the editor remembers the text and the
    selection to go back to.
*/
- (void)_inputElementWillCompose:(DOMEvent)anEvent
{
    [self _takeSelectionFromInputElement];

    _stringBeforeComposition = _string;
    _selectedRangeBeforeComposition = CPMakeRangeCopy(_selectedRange);
}

/*
    The composed text is complete, and is judged as one change.

    2026-12-21: While it is composed the text can be something the field
    would refuse, such as an accent waiting for its letter, so it is judged
    only now.
*/
- (void)_inputElementDidCompose:(DOMEvent)anEvent
{
    var string = _stringBeforeComposition,
        range = _selectedRangeBeforeComposition;

    _stringBeforeComposition = nil;
    _selectedRangeBeforeComposition = nil;

    if (string !== nil && string !== undefined)
        [self _judgeChangeOfInputElementFromString:string selectedRange:range];

    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
}

/*
    Takes the element's text and selection as the editor's, and posts the
    change.

    2026-12-21: The application can end editing when it is told that it has
    begun. An editor that gives up its element when editing ends then has no
    text to take.
*/
- (void)_takeTextFromInputElement
{
    if (_DOMInputElement.value === _string)
        return;

    [self _beginEditing];

    if (!_DOMInputElement)
        return;

    _string = _DOMInputElement.value;
    [self _takeSelectionFromInputElement];

    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextDidChangeNotification object:self];
}

/*
    Asks whether the change from aString to the element's text is allowed.
    If it is, the element's text is taken; if not, the element goes back to
    aString and aRange, or to the text the delegate put in its place.
*/
- (void)_judgeChangeOfInputElementFromString:(CPString)aString selectedRange:(CPRange)aRange
{
    var value = _DOMInputElement.value,
        shownString = _string;

    if (value === aString && shownString === aString)
        return;

    if (value !== aString)
    {
        /* The characters that differ: what is left between the common start and the common end. */
        var start = 0,
            end = 0,
            limit = MIN(aString.length, value.length);

        while (start < limit && aString.charAt(start) === value.charAt(start))
            start++;

        while (end < limit - start && aString.charAt(aString.length - 1 - end) === value.charAt(value.length - 1 - end))
            end++;

        var typedString = value.substring(start, value.length - end);

        /*
            2026-12-22: An <input> drops the line breaks of a text that is
            pasted or dropped in it, and a <textarea> keeps them. In one
            line the user would see only the text up to the first of them,
            so they are dropped here, as -paste: drops them.
        */
        if (!_wrapsLines && /[\r\n]/.test(typedString))
        {
            typedString = typedString.replace(/[\r\n]/g, @"");
            value = aString.substring(0, start) + typedString + aString.substring(aString.length - end);

            var insertionPoint = start + typedString.length;

            _DOMInputElement.value = value;
            _DOMInputElement.setSelectionRange(insertionPoint, insertionPoint);

            if (value === aString && shownString === aString)
                return;
        }

        /* The delegate judges the change against the text it is made in. */
        _string = aString;
        _selectedRange = CPMakeRangeCopy(aRange);

        var isAllowed = [self _shouldChangeTextInRange:CPMakeRange(start, aString.length - end - start) replacementString:typedString];

        /* The delegate can end editing while it is asked; see -_takeTextFromInputElement. */
        if (!_DOMInputElement)
            return;

        if (isAllowed)
        {
            _string = shownString;
            [self _takeTextFromInputElement];
            return;
        }
    }

    [self _updateInputElementValue];

    /* Text shown while it was composed was posted, so going back is posted too. */
    if (_string === aString && shownString !== aString)
        [[CPNotificationCenter defaultCenter] postNotificationName:CPTextDidChangeNotification object:self];
}

/*
    The element lost the browser's focus without the editor taking it
    away.

    2026-12-21: As for the text field's input element: in the key window,
    with the editor still first responder, this is the mobile keyboard's
    Done key, which should end editing; the window becomes first responder.
    Presses elsewhere in the page do not blur the element, because the
    platform window cancels their default action.

    When another application or browser tab takes the focus, the element
    loses it just before the page does. Editing then goes on: the platform
    window makes the window resign key, and key again on the return, which
    gives the element back its focus and the selection kept here. The
    element tells the two apart: it is still the document's active element
    when the page loses the focus, and no longer when it alone does.
    document.hasFocus() is not asked, because it can still answer that the
    page has the focus while the element is losing it.
*/
- (void)_inputElementDidBlur:(DOMEvent)anEvent
{
    if (_isDeactivatingInput)
        return;

    [self _takeSelectionFromInputElement];
    _isInputFocused = NO;

    var window = [self window],
        pageLostFocus = !!_DOMInputElement && _DOMInputElement.ownerDocument.activeElement === _DOMInputElement;

    if (!pageLostFocus && [window isKeyWindow] && [window firstResponder] === self)
        [window makeFirstResponder:nil];

    [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
}

@end
