/*
 *  CPTextViewCore.j
 *  AppKit
 *
 *  Created by Daniel Boehringer on 27/12/2013.
 *  All modifications copyright Daniel Boehringer 2013.
 *  Extensive code formatting and review by Andrew Hankinson
 *  Based on original work by
 *  Created by Emmanuel Maillard on 27/02/2010.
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

@import "CPText.j"
@import "CPPasteboard.j"
@import "CPColorPanel.j"
@import "CPTextStorage.j"
@import "CPLayoutManager.j"
@import "CPTextContainer.j"

@import "_CPCaret.j"

@class CPMenu;
@class CPPlatformPasteboard;
@class _CPNativeInputManager;

@protocol CPTextViewDelegate <CPTextDelegate>

@optional
- (BOOL)textView:(CPTextView)aTextView doCommandBySelector:(SEL)aSelector;
- (BOOL)textView:(CPTextView)aTextView shouldChangeTextInRange:(CPRange)affectedCharRange replacementString:(CPString)replacementString;
- (CPDictionary)textView:(CPTextView)textView shouldChangeTypingAttributes:(CPDictionary)oldTypingAttributes toAttributes:(CPDictionary)newTypingAttributes;
- (CPRange)textView:(CPTextView)aTextView willChangeSelectionFromCharacterRange:(CPRange)oldSelectedCharRange toCharacterRange:(CPRange)newSelectedCharRange;
- (void)textViewDidChangeSelection:(CPNotification)aNotification;
- (void)textViewDidChangeTypingAttributes:(CPNotification)aNotification;
- (CPMenu)textView:(CPTextView)view menu:(CPMenu)menu forEvent:(CPEvent)event atIndex:(unsigned)charIndex;

@end

_MakeRangeFromAbs = function(a1, a2)
{
    return (a1 < a2) ? CPMakeRange(a1, a2 - a1) : CPMakeRange(a2, a1 - a2);
};

/*
    CPSelectionGranularity
*/
@typedef CPSelectionGranularity
CPSelectByCharacter = 0;
CPSelectByWord      = 1;
CPSelectByParagraph = 2;

/*!
    @ingroup appkit
    @class CPTextView
    Copy / Paste is only fully supported with a CPMenu (can be hidden)
*/
@implementation CPTextView : CPText
{
    BOOL                        _allowsUndo                   @accessors(property=allowsUndo);
    BOOL                        _usesRuler;
    BOOL                        _isHorizontallyResizable      @accessors(getter=isHorizontallyResizable, setter=setHorizontallyResizable:);
    BOOL                        _isVerticallyResizable        @accessors(getter=isVerticallyResizable, setter=setVerticallyResizable:);
    BOOL                        _usesFontPanel                @accessors(property=usesFontPanel);
    CGPoint                     _textContainerOrigin          @accessors(getter=textContainerOrigin);
    CGSize                      _minSize                      @accessors(property=minSize);
    CGSize                      _maxSize                      @accessors(property=maxSize);
    CGSize                      _textContainerInset           @accessors(getter=textContainerInset);
    CPColor                     _insertionPointColor          @accessors(property=insertionPointColor);
    CPColor                     _textColor                    @accessors(getter=textColor);
    CPDictionary                _selectedTextAttributes       @accessors(property=selectedTextAttributes);
    CPDictionary                _typingAttributes             @accessors(getter=typingAttributes);
    CPFont                      _font;
    CPLayoutManager             _layoutManager                @accessors(getter=layoutManager);
    CPRange                     _selectionRange               @accessors(getter=selectedRange);
    CPSelectionGranularity      _selectionGranularity         @accessors(property=selectionGranularity);

    CPSelectionGranularity      _previousSelectionGranularity;  // private

    CPTextContainer             _textContainer                @accessors(property=textContainer);
    CPTextStorage               _textStorage                  @accessors(getter=textStorage);
    id <CPTextViewDelegate>     _delegate                     @accessors(getter=delegate);

    unsigned                    _delegateRespondsToSelectorMask;

    /* The end of the selection that stays while the pointer is down. */
    int                         _startTrackingLocation;

    /* The end of the selection that Shift moves: 1 for its end, -1 for its start, 0 for neither yet. */
    int                         _selectionDirection;

    _CPCaret                    _caret;

    /* The place where dragged text would go. */
    CPRange                     _movingSelection;

    /* The column that Up and Down keep, nil after any other change of the selection. */
    float                       _stickyXLocation;

    /* The background colors and the selection in view, in the order in which they were filled. */
    CPArray                     _backgroundBoxes;
    unsigned                    _usedBackgroundBoxCount;

    CPView                      _observedClipView;
    CGRect                      _exposedRect;

    CPTimer                     _scrollingTimer;

    CPString                    _placeholderString;

    BOOL                        _firstResponderButNotEditingYet;

    CPRange                     _mouseDownOldSelection;
}

// MARK: -
// MARK: Init methods

/*!
    Initializes a text view that shows the text of a text container. The text container can be added to a
    layout manager, and the layout manager to a text storage, before or after this. Until then the text
    view has no text, and nothing can be typed.

    \c -initWithFrame: makes a text view together with its text container, layout manager and text storage.
    @param aFrame the frame of the text view
    @param aContainer the text container, or \c nil
*/
- (id)initWithFrame:(CGRect)aFrame textContainer:(CPTextContainer)aContainer
{
    if (self = [super initWithFrame:aFrame])
    {
        [self _init];
        [aContainer setTextView:self];

        [self setEditable:YES];
        [self setSelectable:YES];
        [self setRichText:NO];
        [self setBackgroundColor:[CPColor whiteColor]];

        _usesFontPanel = YES;
        _allowsUndo = YES;

        _selectedTextAttributes = [CPDictionary dictionaryWithObject:[CPColor selectedTextBackgroundColor]
                                                              forKey:CPBackgroundColorAttributeName];

        _insertionPointColor = [CPColor blackColor];

        /*
            2026-12-24: Problem: a text view made for a text that was already there gave the whole text
            the system font. Cause: this method sent -setFont:, which changes all of the text. The
            text now keeps its fonts.
        */
        _textColor = [CPColor blackColor];
        _font = [CPFont systemFontOfSize:12.0];

        _typingAttributes = [[CPDictionary alloc] initWithObjects:[_font, _textColor] forKeys:[CPFontAttributeName, CPForegroundColorAttributeName]];
    }

    return self;
}

/*!
    Initializes a text view, and makes a text container, a layout manager and a text storage for it.
    @param aFrame the frame of the text view
*/
- (id)initWithFrame:(CGRect)aFrame
{
    var textStorage = [[CPTextStorage alloc] init],
        layoutManager = [[CPLayoutManager alloc] init],
        container = [[CPTextContainer alloc] initWithContainerSize:CGSizeMake(aFrame.size.width, 1e7)];

    [textStorage addLayoutManager:layoutManager];
    [layoutManager addTextContainer:container];

    return [self initWithFrame:aFrame textContainer:container];
}

- (void)_init
{
    if (CPDOMAvailable)
    {
        _DOMElement.style.cursor = "text";
    }

    _backgroundBoxes = [];
    _usedBackgroundBoxCount = 0;
    _selectionRange = CPMakeRange(0, 0);
    _selectionDirection = 0;
    _usesRuler = YES;
    _textContainerInset = CGSizeMake(2, 0);
    _textContainerOrigin = CGPointMake(_bounds.origin.x, _bounds.origin.y);

    _selectionGranularity = CPSelectByCharacter;

    _minSize = CGSizeCreateCopy(_frame.size);
    _maxSize = CGSizeMake(_frame.size.width, 1e7);

    _isVerticallyResizable = YES;
    _isHorizontallyResizable = NO;

    /*
        As in Cocoa. In a CPView the notifications are off at first. A text view posted them only while its
        text container tracked its size.
    */
    [self setPostsFrameChangedNotifications:YES];

    _typingAttributes = [CPMutableDictionary new];
    _selectedTextAttributes = [CPMutableDictionary new];

    _caret = [[_CPCaret alloc] initWithTextView:self];
    [_caret setRect:CGRectMake(0, 0, 1, 11)];

    var pboardTypes = [CPStringPboardType, CPColorDragType];

    if ([self isRichText])
        pboardTypes.push(CPRTFPboardType);

    [self registerForDraggedTypes:pboardTypes];
}

- (void)_setObserveWindowKeyNotifications:(BOOL)shouldObserve
{
    if (shouldObserve)
    {
        [[CPNotificationCenter defaultCenter] addObserver:self selector:@selector(_windowDidResignKey:) name:CPWindowDidResignKeyNotification object:[self window]];
        [[CPNotificationCenter defaultCenter] addObserver:self selector:@selector(_windowDidBecomeKey:) name:CPWindowDidBecomeKeyNotification object:[self window]];
    }
    else
    {
        [[CPNotificationCenter defaultCenter] removeObserver:self name:CPWindowDidResignKeyNotification object:[self window]];
        [[CPNotificationCenter defaultCenter] removeObserver:self name:CPWindowDidBecomeKeyNotification object:[self window]];
    }
}

- (void)_removeObservers
{
    if (!_isObserving)
        return;

    [super _removeObservers];
    [self _setObserveWindowKeyNotifications:NO];
    [[CPNotificationCenter defaultCenter] removeObserver:self name:_CPTextAttachmentDidChangeSizeNotification object:nil];
    [self _removeDelegateObservers];
}

- (void)_addObservers
{
    if (_isObserving)
        return;

    [super _addObservers];
    [self _setObserveWindowKeyNotifications:YES];
    [[CPNotificationCenter defaultCenter] addObserver:self selector:@selector(_textAttachmentDidChangeSize:) name:_CPTextAttachmentDidChangeSizeNotification object:nil];
    [self _startObservingClipView];
    [self _addDelegateObservers];
}

- (void)_windowDidResignKey:(CPNotification)aNotification
{
    if (![[self window] isKeyWindow])
        [self _resignFirstResponder];
}

- (void)_windowDidBecomeKey:(CPNotification)aNotification
{
    if ([self _isFocused])
        [self _becomeFirstResponder];
}

// MARK: -
// MARK: Responders method

- (BOOL)acceptsFirstResponder
{
    // Editable text views are automatically selectable. Without a text storage there is no text to select.
    return [self isSelectable] && !!_textStorage;
}

- (BOOL)acceptsFirstMouse:(CPEvent)anEvent
{
    return YES;
}

- (void)_becomeFirstResponder
{
    [self updateInsertionPointStateAndRestartTimer:YES];
    
    // SYNCHRONIZE ACTIVE PARAGRAPH MARKERS ON EDITOR FOCUS
    [self updateRuler];

    [self updateFontPanel];
    [self setNeedsDisplay:YES];
    [[CPRunLoop currentRunLoop] performSelector:@selector(_takeKeyboardFocus) target:self argument:nil order:0 modes:[CPDefaultRunLoopMode]];
}

/*
    Moves the browser's keyboard focus to the hidden element through which text
    views type and copy, with the selected text in it for the browser to copy.

    2026-12-22: A text view that becomes first responder sends this once the
    current event is over. The focus moved even if another view had become
    first responder by then, or if another window was key, and the user could
    no longer type there. When the text view became first responder again, or
    its window key again, the element stayed empty although the text was still
    selected, so the browser had nothing to copy.
*/
- (void)_takeKeyboardFocus
{
    if (![self _isFocused])
        return;

    if (_selectionRange.length > 0)
        [_CPNativeInputManager focusForClipboardOfTextView:self];
    else
        [_CPNativeInputManager focusForTextView:self];
}

- (BOOL)becomeFirstResponder
{
    [super becomeFirstResponder];
    _firstResponderButNotEditingYet = YES;
    [self _becomeFirstResponder];

    return YES;
}

- (void)_resignFirstResponder
{
    [self _reverseSetBinding];
    [_caret stopBlinking];
    [self setNeedsDisplay:YES];
    [_CPNativeInputManager cancelCurrentInputSessionIfNeeded];
}

- (BOOL)resignFirstResponder
{
    if (_firstResponderButNotEditingYet)
        _firstResponderButNotEditingYet = NO;
    else
    {
        if ([self _sendDelegateTextShouldEndEditing])
            [[CPNotificationCenter defaultCenter] postNotificationName:CPTextDidEndEditingNotification object:self];
        else
            return NO;
    }

    [self _resignFirstResponder];

    return YES;
}


// MARK: -
// MARK: Key window methods

- (void)becomeKeyWindow
{
    [self setNeedsDisplay:YES];
}

/*!
    @ignore
*/
- (void)resignKeyWindow
{
    [self setNeedsDisplay:YES];
}

- (BOOL)_isFirstResponder
{
   return [[self window] firstResponder] === self;
}

- (BOOL)_isFocused
{
   return [[self window] isKeyWindow] && [self _isFirstResponder];
}


// MARK: -
// MARK: Accessors

- (CPString)stringValue
{
    return [_textStorage string];
}

- (CPString)objectValue
{
    if (_placeholderString)
        return nil;

    /*
        2026-11-25: a value that a rich text view stored through its binding changed when the
        view later showed another value. For rich text this method returned the text storage
        itself, so the bound model kept the view's text storage, and the next -setString:
        replaced the characters of the stored value too. As AppKit's attributedString binding
        does, the method now returns a copy.
    */
    return [self isRichText] ? [[CPAttributedString alloc] initWithAttributedString:_textStorage] : [_textStorage string];
}
- (void)setObjectValue:(id)aValue
{
    if (_placeholderString)
        return;

    if (!aValue)
        aValue = @"";

    if (![aValue isKindOfClass:[CPAttributedString class]] && ![aValue isKindOfClass:[CPString class]] && [aValue respondsToSelector:@selector(description)])
        aValue = [aValue description];

    [self setString:aValue];
}

- (void)setString:(CPString)aString
{
    if ([aString isKindOfClass:[CPAttributedString class]])
    {
        [_textStorage replaceCharactersInRange:CPMakeRange(0, [_layoutManager numberOfCharacters]) withAttributedString:aString];
    }
    else
    {
        [_textStorage replaceCharactersInRange:CPMakeRange(0, [_layoutManager numberOfCharacters]) withString:aString];
    }

    if (CPMaxRange(_selectionRange) > [_layoutManager numberOfCharacters])
        [self setSelectedRange:CPMakeRange([_layoutManager numberOfCharacters], 0)];

    [self didChangeText];
    [self sizeToFit];
    [self setNeedsDisplay:YES];
}

- (CPString)string
{
    return [_textStorage string];
}

/*!
    Sets the text container whose text the text view shows. A text container sends this message when it is
    given a text view. To connect the two, use \c -[CPTextContainer setTextView:]. To exchange the text
    container of a text view, use \c -replaceTextContainer:.
    @param aContainer the text container, or \c nil
*/
- (void)setTextContainer:(CPTextContainer)aContainer
{
    _textContainer = aContainer;

    [self _textObjectsDidChange];
    [self invalidateTextContainerOrigin];
}

/*!
    Replaces the text container of the text view. The new text container takes the place of the old one in
    the layout manager, so the text view keeps its layout manager, its text and its selection.

    The old text container has no layout manager and no text view afterwards.
    @param newContainer the text container that takes the place of the present one. The method raises
           \c CPInvalidArgumentException if it is \c nil.
*/
- (void)replaceTextContainer:(CPTextContainer)newContainer
{
    if (!newContainer)
        [CPException raise:CPInvalidArgumentException reason:@"-[CPTextView replaceTextContainer:] needs a text container"];

    if (newContainer === _textContainer)
        return;

    if (_layoutManager)
        [_layoutManager _replaceTextContainer:_textContainer withTextContainer:newContainer];
    else
        [newContainer setTextView:self];
}

/* @ignore
    Looks up the layout manager and the text storage of the text container. The text container sends
    this message when it is given another layout manager, and the layout manager when it is given
    another text storage. The text view has neither while they are not connected.
*/
- (void)_textObjectsDidChange
{
    _layoutManager = [_textContainer layoutManager];
    _textStorage = [_layoutManager textStorage];
    [_textStorage setFont:[self font]];
    [_textStorage setForegroundColor:_textColor];

    // The selection stays inside the text, as in -setString:.
    var length = [_textStorage length] || 0;

    if (CPMaxRange(_selectionRange) > length)
        [self setSelectedRange:CPMakeRange(length, 0)];

    // The new text can have another paragraph style, and the new text container another width.
    [self _updateRulerIfClient];
    [self setNeedsDisplay:YES];
}

- (void)doCommandBySelector:(SEL)aSelector
{
    if (![self _sendDelegateDoCommandBySelector:aSelector])
        [super doCommandBySelector:aSelector];
}

// MARK: -
// MARK: Keyboard events

- (void)keyDown:(CPEvent)event
{
    // The text view receives Command-V as a key event only if no menu item has it as a key equivalent.
    if ([CPPlatformPasteboard _isPasteKeyEvent:event])
    {
        [self paste:self];
        return;
    }

    [[_window platformWindow] _propagateCurrentDOMEvent:YES];

    if ([event _isActionOrCommandEvent])
    {
        // This is a navigation key, action key, or command shortcut.
        // Let the Cappuccino framework's key binding system handle it.
        [self interpretKeyEvents:[event]];
    }

    // This is a normal printable character ('a', '1', '$', 'é').
    // We do nothing, preventing the double-insertion bug. The _CPNativeInputManager
    // will capture it from the hidden input field and insert it correctly.

    [_caret setPermanentlyVisible:YES];
}

- (void)keyUp:(CPEvent)event
{
    [super keyUp:event];

    setTimeout(function() {
                              [_caret setPermanentlyVisible:NO];
                          }, 1000);
}

- (BOOL)needsPanelToBecomeKey
{
    return YES;
}

- (void)cancelOperation:(id)sender
{
    [_CPNativeInputManager cancelCurrentInputSessionIfNeeded];  // handle ESC during native input
}

// MARK: -
// MARK: Whether the text can be selected and edited

- (BOOL)isSelectable
{
    return [super isSelectable] && !_placeholderString;
}

- (BOOL)isEditable
{
    return [super isEditable] && !_placeholderString;
}

@end
