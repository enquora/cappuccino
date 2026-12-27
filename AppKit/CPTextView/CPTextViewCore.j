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

@import <Foundation/CPItemProvider.j>

@import "CPText.j"
@import "CPOpenPanel.j"
@import "CPPasteboard.j"
@import "CPColorPanel.j"
@import "CPTextStorage.j"
@import "CPLayoutManager.j"
@import "CPParagraphStyle.j"
@import "CPTextList.j"
@import "CPTextContainer.j"

@import "_CPCaret.j"
@import "_CPRTFParser.j"
@import "_CPRTFProducer.j"

@class CPMenu;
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

@global document

/*
    The system clipboard. A key equivalent such as Command-C, Command-X or Command-V lets the
    browser send its own clipboard event, which _CPNativeInputManager handles with the
    clipboard data of that event. A menu item chosen with the mouse, or a button, has no such
    event, so the text view uses the asynchronous Clipboard API instead. That API carries only
    plain text in current browsers. Rich text copied in the application stays on the internal
    pasteboard, and is pasted from there when the system clipboard still holds the same plain
    text.
*/

/*
    Returns YES if two clipboard strings hold the same text, ignoring the line ending
    conventions that the system clipboard may apply.
*/
var _CPTextViewClipboardStringsMatch = function(aString, anotherString)
{
    if (!aString || !anotherString)
        return NO;

    return aString.replace(/\r\n?/g, "\n") === anotherString.replace(/\r\n?/g, "\n");
};

/*
    Returns YES if the browser provides the asynchronous Clipboard API.
*/
var _CPTextViewHasAsyncClipboard = function()
{
    return CPDOMAvailable && typeof navigator !== "undefined" && !!navigator.clipboard && !!navigator.clipboard.readText && !!navigator.clipboard.writeText;
};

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
// MARK: Class methods

/* <!> FIXME
    just a testing characterSet
    all of this depend of the current language.
    Need some CPLocale support and maybe even a FSM...
 */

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
// MARK: Copy and paste methods

/* @ignore
    Returns YES if a clipboard action comes from the browser's clipboard event or from a key
    equivalent. The browser then sends its own clipboard event, which carries the clipboard data.
*/
- (BOOL)_isKeyboardClipboardAction:(id)sender
{
    return sender === _CPNativeInputManager || [sender isKindOfClass:_CPNativeInputManager] || [[CPApp currentEvent] type] === CPKeyDown;
}

- (void)copy:(id)sender
{
    [super copy:sender];

    var selectedRange = [self selectedRange],
        pasteboard = [CPPasteboard generalPasteboard],
        stringForPasting = [[self textStorage] attributedSubstringFromRange:CPMakeRangeCopy(selectedRange)],
        richData = [_CPRTFProducer produceRTF:stringForPasting documentAttributes:@{}];

    if ([self isRichText])
    {
        [pasteboard declareTypes:[CPStringPboardType, CPRTFPboardType, _CPSmartPboardType, _CPASPboardType] owner:nil];
        [pasteboard setString:[stringForPasting._string stringByReplacingOccurrencesOfString:_CPAttachmentCharacterAsString withString:''] forType:CPStringPboardType];
        [pasteboard setString:richData forType:CPRTFPboardType];
        [pasteboard setString:_previousSelectionGranularity + '' forType:_CPSmartPboardType];
        [pasteboard setString:[[CPKeyedArchiver archivedDataWithRootObject:[self _attributedStringForArchiving:stringForPasting]] rawString] forType:_CPASPboardType];
    }
    else
    {
        [pasteboard declareTypes:[CPStringPboardType, _CPSmartPboardType] owner:nil];
        [pasteboard setString:stringForPasting._string forType:CPStringPboardType];
        [pasteboard setString:_previousSelectionGranularity + '' forType:_CPSmartPboardType];
    }

    // Without a browser clipboard event, the plain text goes to the system clipboard through the
    // asynchronous Clipboard API.
    if (selectedRange.length && ![self _isKeyboardClipboardAction:sender] && _CPTextViewHasAsyncClipboard())
        _CPPasteboardWriteStringToSystemClipboard([pasteboard stringForType:CPStringPboardType], "CPTextView");
}

- (void)cut:(id)sender
{
    // From a key equivalent, the browser's cut event copies and deletes the selection.
    if ([self _isKeyboardClipboardAction:sender])
        return;

    var selectedRange = [self selectedRange];

    if (selectedRange.length < 1)
        return;

    [self copy:sender];
    [self deleteBackward:sender handleSmart:_previousSelectionGranularity];
}

- (void)_pasteString:(id)stringForPasting
{
    if (!stringForPasting)
        return;

    if (![stringForPasting isKindOfClass:[CPAttributedString class]])
        stringForPasting = [[CPAttributedString alloc] initWithString:stringForPasting attributes:nil];

    var shouldUseSmartPasting = [self _shouldUseSmartPasting];

    if (shouldUseSmartPasting)
    {
        if ([stringForPasting _isSpaceOrLineEndAtIndex:0])
        {
            if (_selectionRange.location == 0 ||
                [_textStorage _isSpaceOrLineEndAtIndex:_selectionRange.location - 1] &&
                _selectionRange.location != [_layoutManager numberOfCharacters])
                [stringForPasting deleteCharactersInRange:CPMakeRange(0, 1)];
        }
        else
        {
            if (_selectionRange.location > 0 &
                ![_textStorage _isSpaceOrLineEndAtIndex:_selectionRange.location - 1])
                [self insertText:" "];
        }
    }

    [self insertText:stringForPasting];

    if (shouldUseSmartPasting)
    {
        if (![_textStorage _isSpaceOrLineEndAtIndex:CPMaxRange(_selectionRange)] &&
            ![_textStorage _isLineEndAtIndex:MAX(0, _selectionRange.location - 1)] &&
            _selectionRange.location != [_layoutManager numberOfCharacters])
        {
            [self insertText:" "];
        }
    }
}
- (void)pasteAsPlainText:(id)sender
{
    if (sender === _CPNativeInputManager || [sender isKindOfClass:_CPNativeInputManager])
        [self _pasteString:[self _plainStringForPasting]];
    else if (![self _isKeyboardClipboardAction:sender])
        [self _pasteFromSystemClipboardAsPlainText:YES];
}

/*!
    Pastes the contents of the clipboard at the insertion point or over the selection. Rich text
    is pasted as rich text in a rich text view. From a key equivalent, the browser's paste event
    supplies the clipboard. From a menu item or a button, the text view reads the system
    clipboard through the asynchronous Clipboard API.
    @param sender the object requesting this
*/
- (void)paste:(id)sender
{
    if (![self _isKeyboardClipboardAction:sender])
        [self _pasteFromSystemClipboardAsPlainText:NO];
}

/* @ignore
    Reads the system clipboard asynchronously and pastes it. Without the Clipboard API, the
    internal pasteboard is pasted, as before. If the browser refuses access, for example because
    the user declines, nothing is pasted.
*/
- (void)_pasteFromSystemClipboardAsPlainText:(BOOL)asPlainText
{
    if (!_CPTextViewHasAsyncClipboard())
    {
        [self _pasteString:asPlainText ? [self _plainStringForPasting] : [self _stringForPasting]];
        return;
    }

    var textView = self;

    navigator.clipboard.readText().then(function(aString)
    {
        [textView _pasteSystemClipboardString:aString asPlainText:asPlainText];

        // The paste happens outside the run loop, so the run loop is run here to close the
        // undo group and to display the change.
        [[CPRunLoop currentRunLoop] limitDateForMode:CPDefaultRunLoopMode];
    },
    function(anError)
    {
        CPLog.warn("CPTextView: the browser refused to read the clipboard: " + anError);
    });
}

/* @ignore
    Pastes aString, read from the system clipboard. When it is the plain text of the internal
    pasteboard, the clipboard holds what the application copied last, so the internal pasteboard
    is pasted, with its rich text. Otherwise the clipboard holds text from elsewhere: it replaces
    the internal pasteboard, so that later pastes agree with it, and is pasted as plain text.
*/
- (void)_pasteSystemClipboardString:(CPString)aString asPlainText:(BOOL)asPlainText
{
    var pasteboard = [CPPasteboard generalPasteboard];

    if (!_CPTextViewClipboardStringsMatch(aString, [pasteboard stringForType:CPStringPboardType]))
    {
        if (!aString)
            return;

        [pasteboard declareTypes:[CPStringPboardType] owner:nil];
        [pasteboard setString:aString forType:CPStringPboardType];
    }

    [self _pasteString:asPlainText ? [self _plainStringForPasting] : [self _stringForPasting]];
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

/*
    The indent of each list level, and the distance from the start of a level to its markers,
    in points. As in TextEdit, the first level's markers start 11 points in, and its text starts
    36 points in.
*/
var CPTextViewTextListLevelIndent = 36.0,
    CPTextViewTextListMarkerIndent = 11.0;

/*
    The list styles that -changeTextList: applies, by the tag of the sender. Tag 0, or any tag
    not listed, removes the list.
*/
var CPTextViewTextListStyles = {
        1:  {format: @"{disc}",          options: 0},
        2:  {format: @"{circle}",        options: 0},
        3:  {format: @"{square}",        options: 0},
        4:  {format: @"{hyphen}",        options: 0},
        10: {format: @"{decimal}.",      options: 0},
        11: {format: @"{lower-alpha}.",  options: 0},
        12: {format: @"{upper-alpha}.",  options: 0},
        13: {format: @"{lower-roman}.",  options: 0},
        14: {format: @"{upper-roman}.",  options: 0},
        20: {format: @"{decimal}.",      options: CPTextListPrependEnclosingMarker}
    };

/*!
    Text list support. As in Cocoa, the markers of a list are ordinary text at the start of each
    item: a tab, the marker and another tab. The paragraph style of an item lists its text lists,
    outermost first, and sets the indents and tab stops that place the marker and the text.
    Return in an item starts the next item, and Return in an empty item ends the list. Tab at the
    start of an item makes it an item of a nested list, and Shift-Tab returns it to the enclosing
    list. Delete at the start of an item's text removes the item from its list. After every change,
    the markers of the lists around the change are numbered again.
*/
@implementation CPTextView (CPTextListSupport)

// MARK: Changing Lists

/*!
    Applies the list style that the sender's tag selects to the selected paragraphs, or to the
    paragraph at the insertion point. The tags are: 0 for no list; 1 bullet, 2 circle, 3 square
    and 4 hyphen; 10 for 1. 2. 3., 11 for a. b. c., 12 for A. B. C., 13 for i. ii. iii. and 14
    for I. II. III.; 20 for 1. with nested items numbered 1.1. A paragraph next to a list of the
    same style at the same level joins that list, so that its numbering continues.
    @param aSender the menu item or control that requests the change
*/
- (@action)changeTextList:(id)aSender
{
    var style = CPTextViewTextListStyles[[aSender tag]];

    [self setTextList:style ? [self _textListWithMarkerFormat:style.format options:style.options] : nil];
}

/* @ignore
    Returns the list of the paragraph just before or after the selected paragraphs when it has
    the marker format and options at the selection's level, or a new list.
*/
- (CPTextList)_textListWithMarkerFormat:(CPString)aFormat options:(unsigned)anOptions
{
    var paragraphsRange = [_textStorage _paragraphRangeForRange:_selectionRange],
        level = MAX(1, [[_textStorage _textListsOfParagraphAtIndex:paragraphsRange.location] count]),
        neighbours = [];

    if (paragraphsRange.location > 0)
        neighbours.push([_textStorage _paragraphRangeForIndex:paragraphsRange.location - 1].location);

    if (CPMaxRange(paragraphsRange) < [_textStorage length])
        neighbours.push(CPMaxRange(paragraphsRange));

    for (var i = 0; i < neighbours.length; i++)
    {
        var lists = [_textStorage _textListsOfParagraphAtIndex:neighbours[i]],
            list = [lists lastObject];

        if ([lists count] === level && [list markerFormat] === aFormat && [list listOptions] === anOptions)
            return list;
    }

    return [[CPTextList alloc] initWithMarkerFormat:aFormat options:anOptions];
}

/* @ignore
    Returns YES if the menu item's tag selects the style of the innermost list at the
    selection, or no list when the selection is not in a list.
*/
- (BOOL)_textListStyleMatchesItem:(id)anItem
{
    var paragraphStart = [_textStorage _paragraphRangeForIndex:_selectionRange.location].location,
        list = [[_textStorage _textListsOfParagraphAtIndex:paragraphStart] lastObject],
        style = CPTextViewTextListStyles[[anItem tag]];

    if (!list)
        return !style;

    return !!style && [list markerFormat] === style.format && [list listOptions] === style.options;
}

/*!
    Makes the selected paragraphs, or the paragraph at the insertion point, items of aList. A
    paragraph that is already an item of a list changes to aList at the same level. With \c nil,
    the paragraphs are removed from their lists, at every level.
    @param aList the list, or \c nil
*/
- (void)setTextList:(CPTextList)aList
{
    if (![self isRichText])
        return;

    var paragraphsRange = [_textStorage _paragraphRangeForRange:_selectionRange],
        listsForParagraphs = [],
        location = paragraphsRange.location;

    do
    {
        var paragraphRange = [_textStorage _paragraphRangeForIndex:location],
            lists = [[_textStorage _textListsOfParagraphAtIndex:paragraphRange.location] copy];

        if (!aList)
            lists = [];
        else if ([lists count])
            lists[[lists count] - 1] = aList;
        else
            lists = [aList];

        listsForParagraphs.push(lists);
        location = CPMaxRange(paragraphRange);
    }
    while (location < CPMaxRange(paragraphsRange));

    [self _setTextLists:listsForParagraphs forParagraphsInRange:paragraphsRange];
}

/* @ignore
    Makes the item at the insertion point an item of a list nested in its list. The item joins
    the nested list of the item before it, when there is one, so that its numbering continues.
    Otherwise a new nested list takes the marker format and options of the enclosing list.
*/
- (void)_indentTextListItemAtIndex:(unsigned)anIndex
{
    var paragraphRange = [_textStorage _paragraphRangeForIndex:anIndex],
        lists = [_textStorage _textListsOfParagraphAtIndex:paragraphRange.location],
        level = [lists count],
        nestedList = nil;

    if (paragraphRange.location > 0)
    {
        var previousRange = [_textStorage _paragraphRangeForIndex:paragraphRange.location - 1],
            previousLists = [_textStorage _textListsOfParagraphAtIndex:previousRange.location];

        if ([previousLists count] > level && [[previousLists subarrayWithRange:CPMakeRange(0, level)] isEqualToArray:lists])
            nestedList = previousLists[level];
    }

    if (!nestedList)
    {
        var enclosingList = [lists lastObject];

        nestedList = [[CPTextList alloc] initWithMarkerFormat:[enclosingList markerFormat] options:[enclosingList listOptions]];
    }

    [self _setTextLists:[[lists arrayByAddingObject:nestedList]] forParagraphsInRange:paragraphRange];
}

/* @ignore
    Returns the item at anIndex to the enclosing list, or removes it from its list when the list
    is not nested.
*/
- (void)_outdentTextListItemAtIndex:(unsigned)anIndex
{
    var paragraphRange = [_textStorage _paragraphRangeForIndex:anIndex],
        lists = [_textStorage _textListsOfParagraphAtIndex:paragraphRange.location];

    [self _setTextLists:[[lists subarrayWithRange:CPMakeRange(0, MAX(0, [lists count] - 1))]] forParagraphsInRange:paragraphRange];
}

/* @ignore
    Gives each paragraph in aParagraphsRange the text lists at the same position in
    listsForParagraphs, with a matching paragraph style and marker. The change can be undone.
    The insertion point or selection keeps its place in the text after the markers.
*/
- (void)_setTextLists:(CPArray)listsForParagraphs forParagraphsInRange:(CPRange)aParagraphsRange
{
    [self _setTextLists:listsForParagraphs forParagraphsInRange:aParagraphsRange paragraphStyle:nil];
}

/* @ignore
    As -_setTextLists:forParagraphsInRange:, but every paragraph takes a copy of aParagraphStyle,
    with its text lists, in place of the indents and tab stops that the lists would set. With
    \c nil, each paragraph keeps its own style and takes the indents and tab stops of its lists.
*/
- (void)_setTextLists:(CPArray)listsForParagraphs forParagraphsInRange:(CPRange)aParagraphsRange paragraphStyle:(CPParagraphStyle)aParagraphStyle
{
    if (![self _shouldBeginChangingTextInRange:aParagraphsRange replacementString:nil])
        return;

    var result = [[CPAttributedString alloc] initWithString:@""],
        selectionStart = _selectionRange.location,
        selectionEnd = CPMaxRange(_selectionRange),
        newSelectionStart = selectionStart,
        newSelectionEnd = selectionEnd,
        location = aParagraphsRange.location,
        caretParagraphStyle = nil,
        index = 0;

    do
    {
        var paragraphRange = [_textStorage _paragraphRangeForIndex:location],
            markerRange = [self _textListMarkerRangeInParagraphRange:paragraphRange],
            oldMarkerLength = markerRange.location === CPNotFound ? 0 : markerRange.length,
            paragraph = [[CPAttributedString alloc] initWithAttributedString:[_textStorage attributedSubstringFromRange:paragraphRange]],
            textStart = paragraphRange.location + oldMarkerLength,
            lists = listsForParagraphs[index++],
            attributes = [self _textListAttributesForParagraphRange:paragraphRange textStart:textStart],
            paragraphStyle = aParagraphStyle ? [aParagraphStyle mutableCopy] : [self _paragraphStyle:[attributes objectForKey:CPParagraphStyleAttributeName] withTextLists:lists],
            newMarkerLength = [lists count] ? 2 : 0,
            newParagraphStart = aParagraphsRange.location + [result length];

        if (oldMarkerLength)
            [paragraph deleteCharactersInRange:CPMakeRange(0, oldMarkerLength)];

        if ([paragraph length])
            [paragraph addAttribute:CPParagraphStyleAttributeName value:paragraphStyle range:CPMakeRange(0, [paragraph length])];

        // The marker is filled in when the list is numbered, after the change.
        if (newMarkerLength)
        {
            var markerAttributes = [attributes mutableCopy];

            [markerAttributes setObject:paragraphStyle forKey:CPParagraphStyleAttributeName];
            [paragraph insertAttributedString:[[CPAttributedString alloc] initWithString:@"\t\t" attributes:markerAttributes] atIndex:0];
        }

        // Positions in the text keep their place after the marker; positions in the old marker
        // move to the start of the text.
        if (CPLocationInRange(selectionStart, paragraphRange) || (selectionStart === CPMaxRange(paragraphRange) && selectionStart === CPMaxRange(aParagraphsRange)))
        {
            newSelectionStart = newParagraphStart + newMarkerLength + MAX(0, selectionStart - textStart);
            caretParagraphStyle = paragraphStyle;
        }

        if (CPLocationInRange(selectionEnd, paragraphRange) || (selectionEnd === CPMaxRange(paragraphRange) && selectionEnd === CPMaxRange(aParagraphsRange)))
            newSelectionEnd = newParagraphStart + newMarkerLength + MAX(0, selectionEnd - textStart);

        [result appendAttributedString:paragraph];
        location = CPMaxRange(paragraphRange);
    }
    while (location < CPMaxRange(aParagraphsRange));

    [self _replaceCharactersInRange:CPMakeRangeCopy(aParagraphsRange)
               withAttributedString:result
                     selectionRange:CPMakeRange(newSelectionStart, MAX(0, newSelectionEnd - newSelectionStart))];
    [self _updateTextListMarkersAroundRange:CPMakeRange(aParagraphsRange.location, [result length])];

    if (caretParagraphStyle)
    {
        [_typingAttributes setObject:caretParagraphStyle forKey:CPParagraphStyleAttributeName];
        [self _didChangeTypingAttributes];
    }

    [self updateRuler];
    [self didChangeText];
}

/* @ignore
    Returns YES if any paragraph that the selection touches is a list item.
*/
- (BOOL)_selectionTouchesTextList
{
    var paragraphsRange = [_textStorage _paragraphRangeForRange:_selectionRange],
        location = paragraphsRange.location;

    do
    {
        var paragraphRange = [_textStorage _paragraphRangeForIndex:location];

        if ([[_textStorage _textListsOfParagraphAtIndex:paragraphRange.location] count])
            return YES;

        location = CPMaxRange(paragraphRange);
    }
    while (location < CPMaxRange(paragraphsRange));

    return NO;
}

/* @ignore
    Applies a pasted paragraph style that has text lists, or replaces the lists of the selected
    paragraphs, through the list path, so that markers follow. The pasted lists are new objects,
    decoded from the pasteboard. At each level, the list of the paragraph just before or after
    the selection takes the place of a pasted list with the same marker format and options, so
    that the pasted paragraphs join a neighbouring list and continue its numbering.
*/
- (void)_pasteRulerParagraphStyleWithTextLists:(CPParagraphStyle)aParagraphStyle
{
    var paragraphsRange = [_textStorage _paragraphRangeForRange:_selectionRange],
        pastedLists = [aParagraphStyle textLists],
        neighbourLists = [],
        lists = [];

    if (paragraphsRange.location > 0)
        neighbourLists = [_textStorage _textListsOfParagraphAtIndex:[_textStorage _paragraphRangeForIndex:paragraphsRange.location - 1].location];

    if (![neighbourLists count] && CPMaxRange(paragraphsRange) < [_textStorage length])
        neighbourLists = [_textStorage _textListsOfParagraphAtIndex:CPMaxRange(paragraphsRange)];

    for (var level = 0; level < [pastedLists count]; level++)
    {
        var pastedList = pastedLists[level],
            neighbourList = level < [neighbourLists count] ? neighbourLists[level] : nil,
            enclosingMatches = level === 0 || lists[level - 1] === neighbourLists[level - 1];

        if (enclosingMatches && neighbourList && [neighbourList markerFormat] === [pastedList markerFormat] && [neighbourList listOptions] === [pastedList listOptions])
            lists.push(neighbourList);
        else
            lists.push(pastedList);
    }

    var paragraphStyle = [aParagraphStyle mutableCopy],
        listsForParagraphs = [],
        location = paragraphsRange.location;

    [paragraphStyle setTextLists:lists];

    do
    {
        var paragraphRange = [_textStorage _paragraphRangeForIndex:location];

        listsForParagraphs.push(lists);
        location = CPMaxRange(paragraphRange);
    }
    while (location < CPMaxRange(paragraphsRange));

    [self _setTextLists:listsForParagraphs forParagraphsInRange:paragraphsRange paragraphStyle:paragraphStyle];
}

// MARK: Editing in Lists

/* @ignore
    Return in a list item starts the next item, with the same paragraph style. Return in an
    empty item ends the list there, or returns a nested item to the enclosing list. Returns
    \c NO if the selection does not start in a list item that has a marker.

    2026-12-23: Problem: Return before a marker added a line without a marker, and the first number
    shown was 2. With a whole item selected, up to the start of the next, Return left a second
    marker in the next item. Cause: the insertion point was expected after the marker, and every
    line break got a new marker after it. In canonical AppKit, Return before a marker does the same
    as Return at the start of the item's text. Inside a marker it splits the marker, and what
    remains of it is text.
*/
- (BOOL)_insertNewlineInTextList
{
    var start = _selectionRange.location,
        end = CPMaxRange(_selectionRange),
        paragraphRange = [self _textListItemRangeAtIndex:start],
        markerRange = paragraphRange ? [self _textListMarkerRangeInParagraphRange:paragraphRange] : nil;

    if (!markerRange || markerRange.location === CPNotFound)
        return NO;

    var startsInMarker = start < CPMaxRange(markerRange),
        textEnd = [_textStorage _endOfParagraphAtLocation:paragraphRange.location];

    if (!_selectionRange.length && !startsInMarker && CPMaxRange(markerRange) === textEnd)
    {
        [self _outdentTextListItemAtIndex:start];
        return YES;
    }

    if (![self _shouldBeginChangingTextInRange:_selectionRange replacementString:@"\n"])
        return YES;

    var attributes = [_typingAttributes mutableCopy];

    [attributes setObject:[_textStorage attribute:CPParagraphStyleAttributeName atIndex:paragraphRange.location effectiveRange:nil] forKey:CPParagraphStyleAttributeName];

    // Two tabs stand for a new marker. It is filled in when the list is numbered, after the change.
    var newText = [[CPAttributedString alloc] initWithString:@"\n" attributes:attributes],
        newMarker = [[CPAttributedString alloc] initWithString:@"\t\t" attributes:attributes];

    // The line before the break has lost its marker, or the end of it.
    if (startsInMarker)
    {
        if (start > paragraphRange.location + 1)
            [newText insertAttributedString:[_textStorage attributedSubstringFromRange:CPMakeRange(paragraphRange.location + 1, start - paragraphRange.location - 1)] atIndex:0];

        [newText insertAttributedString:newMarker atIndex:0];
        start = paragraphRange.location;
    }

    var nextParagraphRange = [_textStorage _paragraphRangeForIndex:end],
        nextMarkerRange = [self _textListMarkerRangeInParagraphRange:nextParagraphRange],
        nextHasMarker = nextMarkerRange.location !== CPNotFound,
        keepsNextParagraph = end === nextParagraphRange.location && end < [_textStorage length];

    // A selection that ends where a paragraph starts leaves that paragraph and its marker alone.
    if (!keepsNextParagraph)
    {
        // The last tab of a split marker becomes part of the new one.
        if (nextHasMarker && end === CPMaxRange(nextMarkerRange) - 1)
            end++;

        [newText appendAttributedString:newMarker];
    }

    var insertionPoint = start + [newText length];

    if (keepsNextParagraph && nextHasMarker)
        insertionPoint += nextMarkerRange.length;

    [self _insertAttributedString:newText inRange:CPMakeRange(start, end - start) insertionPoint:insertionPoint];

    // The next paragraph may have another style than the item, or be no list item at all.
    if (keepsNextParagraph)
        [self setTypingAttributes:[self _typingAttributesForSelectionRange:_selectionRange]];

    return YES;
}

/* @ignore
    Tab at the start of a list item makes it an item of a nested list. Returns \c NO if the
    insertion point is not at the start of a list item.
*/
- (BOOL)_insertTabInTextList
{
    var paragraphRange = [self _textListItemRangeAtIndex:_selectionRange.location],
        markerRange = paragraphRange ? [self _textListMarkerRangeInParagraphRange:paragraphRange] : nil;

    if (_selectionRange.length || !markerRange || markerRange.location === CPNotFound || _selectionRange.location > CPMaxRange(markerRange))
        return NO;

    [self _indentTextListItemAtIndex:_selectionRange.location];
    return YES;
}

/* @ignore
    Shift-Tab in an item of a nested list returns it to the enclosing list. In an item of a list
    that is not nested, it does nothing. Returns \c NO if the insertion point is not in a list item.
*/
- (BOOL)_insertBacktabInTextList
{
    var paragraphRange = [self _textListItemRangeAtIndex:_selectionRange.location];

    if (!paragraphRange)
        return NO;

    if ([[_textStorage _textListsOfParagraphAtIndex:paragraphRange.location] count] > 1)
        [self _outdentTextListItemAtIndex:_selectionRange.location];

    return YES;
}

/* @ignore
    Delete at the start of a list item's text, or anywhere before it in the item, returns a nested
    item to the enclosing list, or removes the item from its list, with its marker. Returns \c NO
    if the insertion point is not in a list item, or is after the start of its text.

    2026-12-23: Problem: Delete before a marker joined the item to the line above, with the marker
    left between them. Inside a marker, it deleted one character of the marker. Cause: only the
    start of the text counted as the start of the item. In canonical AppKit, Delete removes the
    whole marker from all of these places, and the lines stay apart.
*/
- (BOOL)_deleteBackwardInTextList
{
    var paragraphRange = [self _textListItemRangeAtIndex:_selectionRange.location],
        markerRange = paragraphRange ? [self _textListMarkerRangeInParagraphRange:paragraphRange] : nil;

    if (_selectionRange.length || !markerRange || markerRange.location === CPNotFound || _selectionRange.location > CPMaxRange(markerRange))
        return NO;

    [self _outdentTextListItemAtIndex:_selectionRange.location];
    return YES;
}

// MARK: Numbering

/* @ignore
    Numbers again the markers of the lists in and next to aRange, which a change has just
    affected. Only marker text changes. The selection keeps its place in the text.
*/
- (void)_updateTextListMarkersAroundRange:(CPRange)aRange
{
    var length = [_textStorage length];

    if (!length || ![self isRichText])
        return;

    // The paragraphs from the one before the change to the one after it.
    var scanStart = [_textStorage _paragraphRangeForIndex:MAX(0, aRange.location - 1)].location,
        scanEnd = CPMaxRange([_textStorage _paragraphRangeForIndex:MIN(length, CPMaxRange(aRange))]),
        listRanges = [],
        location = scanStart;

    if (scanEnd < length)
        scanEnd = CPMaxRange([_textStorage _paragraphRangeForIndex:scanEnd]);

    while (location < scanEnd)
    {
        var paragraphRange = [_textStorage _paragraphRangeForIndex:location],
            lists = [_textStorage _textListsOfParagraphAtIndex:location];

        if ([lists count])
        {
            var listRange = [_textStorage rangeOfTextList:lists[0] atIndex:location];

            listRanges.push(listRange);
            location = MAX(CPMaxRange(listRange), CPMaxRange(paragraphRange));
        }
        else
            location = CPMaxRange(paragraphRange);

        if (!paragraphRange.length)
            break;
    }

    if (!listRanges.length)
        return;

    var replacements = [];

    for (var i = 0; i < listRanges.length; i++)
        [self _collectTextListMarkerReplacements:replacements inRange:listRanges[i]];

    if (replacements.length)
        [self _replaceTextListMarkers:replacements];
}

/* @ignore
    Replaces markers and registers the reverse, so that undoing it registers redo. Each replacement
    has the range of a marker before any of them is replaced, and the new marker as an attributed
    string. They are in the order of the text. The selection keeps its place in the text.

    2026-12-23: Problem: Undo in a list left stray characters in the text. Cause: a change was
    registered for undo with its length before the markers were filled in. Filling them in is now
    a step of its own, which Undo reverses first.
*/
- (void)_replaceTextListMarkers:(CPArray)someReplacements
{
    var selectionStart = _selectionRange.location,
        selectionEnd = CPMaxRange(_selectionRange),
        reverseReplacements = [],
        lengthChange = 0;

    for (var i = 0; i < someReplacements.length; i++)
    {
        var oldRange = someReplacements[i].range,
            markerLength = [someReplacements[i].marker length];

        reverseReplacements.push({
                range: CPMakeRange(oldRange.location + lengthChange, markerLength),
                marker: [_textStorage attributedSubstringFromRange:CPMakeRangeCopy(oldRange)]
            });

        lengthChange += markerLength - oldRange.length;
    }

    [[[self _registeringUndoManager] prepareWithInvocationTarget:self] _replaceTextListMarkers:reverseReplacements];

    // Replace from the end, so that the earlier ranges stay valid.
    [_textStorage beginEditing];

    for (var i = someReplacements.length - 1; i >= 0; i--)
    {
        var range = someReplacements[i].range,
            marker = someReplacements[i].marker,
            newLength = [marker length];

        [_textStorage replaceCharactersInRange:CPMakeRangeCopy(range) withAttributedString:marker];

        if (selectionStart >= CPMaxRange(range))
            selectionStart += newLength - range.length;
        else if (selectionStart > range.location)
            selectionStart = range.location + newLength;

        if (selectionEnd >= CPMaxRange(range))
            selectionEnd += newLength - range.length;
        else if (selectionEnd > range.location)
            selectionEnd = range.location + newLength;
    }

    [_textStorage endEditing];

    [self _setSelectedRange:CPMakeRange(selectionStart, selectionEnd - selectionStart) affinity:0 stillSelecting:NO overwriteTypingAttributes:NO];
    [self sizeToFit];
    [self setNeedsDisplay:YES];
}

/* @ignore
    Adds to someReplacements the marker of each item in aListRange whose text differs from its
    number. The items are counted in one pass, with a counter for each list. As in Cocoa, a list
    with the CPTextListPrependEnclosingMarker option puts the enclosing item's marker before its
    own.
*/
- (void)_collectTextListMarkerReplacements:(CPArray)someReplacements inRange:(CPRange)aListRange
{
    var string = [_textStorage string],
        counters = {},
        location = aListRange.location;

    while (location < CPMaxRange(aListRange))
    {
        var paragraphRange = [_textStorage _paragraphRangeForIndex:location],
            lists = [_textStorage _textListsOfParagraphAtIndex:location],
            count = [lists count],
            innermostUID = [lists[count - 1] UID],
            marker = @"";

        counters[innermostUID] = (counters.hasOwnProperty(innermostUID) ? counters[innermostUID] : [lists[count - 1] startingItemNumber] - 1) + 1;

        for (var level = 0; level < count; level++)
        {
            var list = lists[level],
                uid = [list UID],
                itemNumber = counters.hasOwnProperty(uid) ? counters[uid] : [list startingItemNumber],
                levelMarker = [list markerForItemNumber:itemNumber];

            marker = ([list listOptions] & CPTextListPrependEnclosingMarker) ? marker + levelMarker : levelMarker;
        }

        var markerRange = [self _textListMarkerRangeInParagraphRange:paragraphRange],
            newMarker = "\t" + marker + "\t";

        if (markerRange.location !== CPNotFound && string.substr(markerRange.location, markerRange.length) !== newMarker)
        {
            var attributes = [_textStorage attributesAtIndex:markerRange.location effectiveRange:nil];

            someReplacements.push({
                    range: markerRange,
                    marker: [[CPAttributedString alloc] initWithString:newMarker attributes:attributes]
                });
        }

        if (!paragraphRange.length)
            break;

        location = CPMaxRange(paragraphRange);
    }
}

// MARK: Helpers

/* @ignore
    Returns the range of the list item paragraph at anIndex, or \c nil if the paragraph is not
    a list item or the text is not rich.
*/
- (CPRange)_textListItemRangeAtIndex:(unsigned)anIndex
{
    if (![self isRichText])
        return nil;

    var paragraphRange = [_textStorage _paragraphRangeForIndex:anIndex];

    // At the end of the text after a paragraph separator, the insertion point is in an empty
    // paragraph that has no attributes of its own.
    if (![[_textStorage _textListsOfParagraphAtIndex:paragraphRange.location] count])
        return nil;

    return paragraphRange;
}

/* @ignore
    Returns the range of the marker at the start of a list item: a tab, the marker and another
    tab. Returns a range with the location CPNotFound if the paragraph is not a list item, or
    its text does not start with a marker.
*/
- (CPRange)_textListMarkerRangeInParagraphRange:(CPRange)aParagraphRange
{
    var string = [_textStorage string],
        start = aParagraphRange.location,
        end = CPMaxRange(aParagraphRange);

    if (![[_textStorage _textListsOfParagraphAtIndex:start] count] || string.charCodeAt(start) !== 9)
        return CPMakeRange(CPNotFound, 0);

    for (var i = start + 1; i < end; i++)
        if (string.charCodeAt(i) === 9)
            return CPMakeRange(start, i - start + 1);

    return CPMakeRange(CPNotFound, 0);
}

/* @ignore
    Returns the attributes for a list item's marker and paragraph style: those of the first
    character of its text, or of the paragraph, or the typing attributes for an empty paragraph.
*/
- (CPDictionary)_textListAttributesForParagraphRange:(CPRange)aParagraphRange textStart:(unsigned)aTextStart
{
    var length = [_textStorage length];

    if (aTextStart < CPMaxRange(aParagraphRange) && aTextStart < length && ![_textStorage _isLineEndAtIndex:aTextStart])
        return [_textStorage attributesAtIndex:aTextStart effectiveRange:nil];

    if (aParagraphRange.location < length)
        return [_textStorage attributesAtIndex:aParagraphRange.location effectiveRange:nil];

    return [_typingAttributes mutableCopy];
}

/* @ignore
    Returns a copy of aParagraphStyle for the text lists someLists. The indents and tab stops of
    a list item place its marker CPTextViewTextListMarkerIndent points into its level, and its
    text, including later lines, at the start of the next level. A paragraph without lists gets
    no indents and the default tab stops.
*/
- (CPParagraphStyle)_paragraphStyle:(CPParagraphStyle)aParagraphStyle withTextLists:(CPArray)someLists
{
    var paragraphStyle = [(aParagraphStyle || [CPParagraphStyle defaultParagraphStyle]) mutableCopy],
        level = [someLists count];

    [paragraphStyle setTextLists:someLists];

    if (level)
    {
        var levelStart = (level - 1) * CPTextViewTextListLevelIndent,
            textStart = level * CPTextViewTextListLevelIndent;

        [paragraphStyle setFirstLineHeadIndent:levelStart];
        [paragraphStyle setHeadIndent:textStart];
        [paragraphStyle setTabStops:[[[CPTextTab alloc] initWithType:CPLeftTabStopType location:levelStart + CPTextViewTextListMarkerIndent],
                                     [[CPTextTab alloc] initWithType:CPLeftTabStopType location:textStart]]];
    }
    else
    {
        [paragraphStyle setFirstLineHeadIndent:0.0];
        [paragraphStyle setHeadIndent:0.0];
        [paragraphStyle setTabStops:[[CPParagraphStyle defaultParagraphStyle] tabStops]];
    }

    return paragraphStyle;
}

@end

/*!
    Text attachment support. An image in rich text is a CPTextAttachment, held by one attachment
    character. Its view is laid out as that character, at most as wide as the room between the
    indents of its paragraph. The user inserts images with -insertImage:, or by pasting them.
*/
@implementation CPTextView (CPTextAttachmentSupport)

// MARK: Inserting Images

/*!
    Lets the user choose image files with an open panel, and inserts them as attachments at the
    insertion point, or in place of the selection, in the order chosen.
    @param aSender the object requesting this
*/
- (@action)insertImage:(id)aSender
{
    if (![self isRichText] || ![self isEditable])
        return;

    var textView = self,
        openPanel = [CPOpenPanel openPanel];

    [openPanel setAllowedFileTypes:[@"image/*"]];
    [openPanel setAllowsMultipleSelection:YES];
    [openPanel beginWithCompletionHandler:function(aResponse)
    {
        if (aResponse === CPOKButton)
            [textView _insertImagesFromItemProviders:[openPanel itemProviders]];
    }];
}

/* @ignore
    Loads images from item providers, and inserts them as attachments in their original order
    once all of them have loaded. Items that are not images are skipped.
*/
- (void)_insertImagesFromItemProviders:(CPArray)someItemProviders
{
    var itemProviders = [];

    for (var i = 0, count = [someItemProviders count]; i < count; i++)
        if ([someItemProviders[i] hasItemConformingToTypeIdentifier:@"image/*"])
            itemProviders.push(someItemProviders[i]);

    if (!itemProviders.length)
        return;

    var attachments = new Array(itemProviders.length);

    for (var i = 0; i < itemProviders.length; i++)
        [self _loadImageFromItemProvider:itemProviders[i] intoAttachments:attachments atIndex:i];
}

/* @ignore
    Loads one image from an item provider, and makes an attachment from it. When the last image
    has loaded, the attachments are inserted. An image that cannot be loaded is reported and
    skipped.
*/
- (void)_loadImageFromItemProvider:(CPItemProvider)anItemProvider intoAttachments:(CPArray)someAttachments atIndex:(unsigned)anIndex
{
    var textView = self,
        typeIdentifier = [anItemProvider _registeredTypeIdentifierConformingToTypeIdentifier:@"image/*"];

    [anItemProvider loadDataRepresentationForTypeIdentifier:typeIdentifier completionHandler:function(data, error)
    {
        if (data)
            someAttachments[anIndex] = [[CPTextAttachment alloc] initWithData:data ofType:typeIdentifier];
        else
        {
            CPLog.warn("CPTextView: the image " + [anItemProvider suggestedName] + " could not be loaded. " + [error localizedDescription]);
            someAttachments[anIndex] = [CPNull null];
        }

        [textView _insertAttachmentsIfComplete:someAttachments];
    }];
}

/* @ignore
    Inserts the attachments once every image has loaded. An item provider calls its completion
    handler inside a run loop pass, so the insertion closes its undo group and is displayed like
    any other edit.
*/
- (void)_insertAttachmentsIfComplete:(CPArray)someAttachments
{
    for (var i = 0; i < someAttachments.length; i++)
        if (!someAttachments[i])
            return;

    var result = [[CPAttributedString alloc] initWithString:@""];

    for (var i = 0; i < someAttachments.length; i++)
    {
        var attachment = someAttachments[i];

        if (attachment === [CPNull null])
            continue;

        var attachmentString = [CPAttributedString attributedStringWithAttachment:attachment],
            attributes = [_typingAttributes mutableCopy];

        [attributes addEntriesFromDictionary:[attachmentString attributesAtIndex:0 effectiveRange:nil]];
        [attachmentString setAttributes:attributes range:CPMakeRange(0, 1)];
        [result appendAttributedString:attachmentString];
    }

    if ([result length])
        [self insertText:result];
}

// MARK: Attachment Layout

/* @ignore
    Gives each CPTextAttachment in anAttributedString its view, which the text system lays out
    as the attachment character. Text decoded from an archive, such as the internal pasteboard,
    holds the attachments without their views.
*/
- (void)_prepareTextAttachmentsInAttributedString:(CPAttributedString)anAttributedString
{
    var string = [anAttributedString string],
        index = string.indexOf(_CPAttachmentCharacterAsString);

    while (index !== -1)
    {
        var attachment = [anAttributedString attribute:CPAttachmentAttributeName atIndex:index effectiveRange:nil];

        if ([attachment isKindOfClass:[CPTextAttachment class]])
            [anAttributedString addAttribute:_CPAttachmentView value:[attachment _attachmentView] range:CPMakeRange(index, 1)];

        index = string.indexOf(_CPAttachmentCharacterAsString, index + 1);
    }
}

/* @ignore
    Returns the index of anAttachment's character in the text, or CPNotFound.
*/
- (unsigned)_indexOfTextAttachment:(CPTextAttachment)anAttachment
{
    var string = [_textStorage string],
        index = string.indexOf(_CPAttachmentCharacterAsString);

    while (index !== -1)
    {
        if ([_textStorage attribute:CPAttachmentAttributeName atIndex:index effectiveRange:nil] === anAttachment)
            return index;

        index = string.indexOf(_CPAttachmentCharacterAsString, index + 1);
    }

    return CPNotFound;
}

/* @ignore
    An attachment's displayed size has changed, for example because its image has loaded. If
    the attachment is in this text view, the text is laid out again from it.
*/
- (void)_textAttachmentDidChangeSize:(CPNotification)aNotification
{
    var index = [self _indexOfTextAttachment:[aNotification object]];

    if (index === CPNotFound)
        return;

    [_layoutManager invalidateLayoutForCharacterRange:CPMakeRange(index, 1) actualCharacterRange:nil];
    [self sizeToFit];
    [self setNeedsDisplay:YES];
}

/* @ignore
    Returns a copy of anAttributedString for archiving, without the views of its
    CPTextAttachments. An attachment archives its image data, and gets a new view when the text
    is decoded and inserted.
*/
- (CPAttributedString)_attributedStringForArchiving:(CPAttributedString)anAttributedString
{
    var result = [[CPAttributedString alloc] initWithAttributedString:anAttributedString],
        string = [result string],
        index = string.indexOf(_CPAttachmentCharacterAsString);

    while (index !== -1)
    {
        if ([[result attribute:CPAttachmentAttributeName atIndex:index effectiveRange:nil] isKindOfClass:[CPTextAttachment class]])
            [result removeAttribute:_CPAttachmentView range:CPMakeRange(index, 1)];

        index = string.indexOf(_CPAttachmentCharacterAsString, index + 1);
    }

    return result;
}

@end

var _CPNativeInputField,
    _isComposing = NO; // Flag to track if an IME/dead key session is active.

var _CPCopyPlaceholder = '-';

@implementation _CPNativeInputManager : CPObject

+ (void)isDeadKey:(CPEvent)event
{
    if (CPDOMAvailable)
        return event._DOMEvent && (event._DOMEvent.key === 'Dead' || event._DOMEvent.key === 'Process');

    return NO;
}

+ (void)cancelCurrentInputSessionIfNeeded
{
    if (!CPDOMAvailable)
        return;

    if (_CPNativeInputField) {
        _CPNativeInputField.innerHTML = '';
    }
    _isComposing = NO;
}

+ (void)initialize
{
    if (!CPDOMAvailable)
        return;

    _CPNativeInputField = document.createElement("div");
    _CPNativeInputField.contentEditable = YES;

    // Style the input field to be invisible but focusable
    _CPNativeInputField.style.position = "absolute";
    _CPNativeInputField.style.top = "-1000px";
    _CPNativeInputField.style.left = "-1000px";
    _CPNativeInputField.style.width = "1px";
    _CPNativeInputField.style.height = "1px";
    _CPNativeInputField.style.opacity = "0";
    _CPNativeInputField.style.overflow = "hidden";
    _CPNativeInputField.style.whiteSpace = "pre";
    _CPNativeInputField.style.zIndex = -1; // Put it behind everything

    document.body.appendChild(_CPNativeInputField);

    // Central function to handle inserting text into the CPTextView
    var handleInput = function(textToInsert)
    {
        if (!textToInsert)
            return;

        var currentFirstResponder = [[CPApp keyWindow] firstResponder];

        if (currentFirstResponder && [currentFirstResponder respondsToSelector:@selector(insertText:)])
            var event = [CPApp currentEvent];

            if (!event._isKeyEquivalent)
                setTimeout(function(){
                    [currentFirstResponder insertText:textToInsert]
                }, 20);

        // Clear the field immediately after grabbing its content.
        _CPNativeInputField.innerHTML = '';
    };

    // Intercept problematic keys before the browser acts.
    _CPNativeInputField.addEventListener('keydown', function(e) {

        if (e.key === 'Tab' || e.key === 'Enter' || (e.key === 'Backspace' && _CPNativeInputField.innerHTML === ''))
        {
            // Prevent browser default action:
            // - 'Tab': Prevents browser focus navigation, allowing Cappuccino key bindings (like option-tab or tab) to work.
            // - 'Enter': Prevents inserting <div><br></div>.
            // - 'Backspace' on empty: Prevents inserting junk characters on iPadOS.
            e.preventDefault();
        }
    });

    // This listener handles all other character input.
    _CPNativeInputField.addEventListener('input', function(e)
    {
        // If we are in a composition (e.g., IME), do nothing yet.
        if (_isComposing)
            return;

        // Safety net: ignore deletion events, as they are handled by keydown.
        if (e.inputType && e.inputType.startsWith('delete'))
        {
            _CPNativeInputField.innerHTML = '';
            return;
        }

        // Prefer e.data to capture the exact inserted character(s) from key entry.
        // This avoids harvesting structural markup or stale carriage returns
        // introduced by the browser's selection layout.
        var textToInsert = (e.data !== undefined && e.data !== null) ? e.data : e.target.textContent;

        handleInput(textToInsert);
    });

    // Fires when a composition session starts (e.g., user presses a dead key or starts an IME).
    _CPNativeInputField.addEventListener('compositionstart', function(e) {
        _isComposing = YES;
    });

    // Fires when the composition is finished.
    _CPNativeInputField.addEventListener('compositionend', function(e) {
        // The composition is over. `e.data` has the final string (e.g., "é").
        handleInput(e.data);
        _isComposing = NO;
    });

    // PASTE handler
    _CPNativeInputField.onpaste = function(e)
    {
        e.preventDefault();
        var nativeClipboard = (e.originalEvent || e).clipboardData;
        var currentFirstResponder = [[CPApp keyWindow] firstResponder];
        var pasteboard = [CPPasteboard generalPasteboard];
        var nativePlainText = nativeClipboard.getData('text/plain');

        // An image on the clipboard, such as a screenshot, is inserted as an attachment when the
        // clipboard holds no text.
        if (!nativePlainText && nativeClipboard.files && nativeClipboard.files.length &&
            [currentFirstResponder respondsToSelector:@selector(_insertImagesFromItemProviders:)] && [currentFirstResponder isRichText])
        {
            [currentFirstResponder _insertImagesFromItemProviders:[CPItemProvider _itemProvidersWithFiles:nativeClipboard.files]];
            return;
        }

        // The internal pasteboard holds what the application copied last. When the system
        // clipboard holds other text, copied elsewhere, the internal pasteboard is out of date:
        // it is replaced with that text, so that its rich text is not pasted in its place.
        if (nativePlainText && !_CPTextViewClipboardStringsMatch(nativePlainText, [pasteboard stringForType:CPStringPboardType]))
        {
            [pasteboard declareTypes:[CPStringPboardType] owner:nil];
            [pasteboard setString:nativePlainText forType:CPStringPboardType];
        }

        // Can we accept richtext? Then this is our preference (fixme: shift key to force plain text paste)
        if ([currentFirstResponder respondsToSelector:@selector(isRichText)] && [currentFirstResponder isRichText])
        {
            var richtext = nativeClipboard.getData('text/rtf'),
                richData = [pasteboard stringForType:_CPASPboardType];

            // RTF that this application wrote itself, on copy, describes the text on the internal
            // pasteboard. The internal archive is pasted instead: it also keeps what RTF does not
            // yet carry, such as images.
            if (richtext && richData && richtext === [pasteboard stringForType:CPRTFPboardType])
                richtext = [CPKeyedUnarchiver unarchiveObjectWithData:[CPData dataWithRawString:richData]];
            // prefer RTF form the outside of cappuccino
            else if (richtext)
                richtext = [[_CPRTFParser new] parseRTF:richtext];
            else
            {
                // If no RTF is available, try to get the internal represatation of richtext from the pasteboard
                if (richData)
                    richtext = [CPKeyedUnarchiver unarchiveObjectWithData:[CPData dataWithRawString:richData]];
            }

            if (richtext)
            {
                var shouldPastePlainText = [[CPApp currentEvent] modifierFlags] & (CPShiftKeyMask | CPAlternateKeyMask);

                if (shouldPastePlainText && richtext._string)
                    richtext = richtext._string;

                [currentFirstResponder _pasteString:richtext];

                return;
            }
            // If no richtext is available, fall back to plain text
        }

        var nativeString = nativePlainText;

        // Use setTimeout to prevent flickering
        setTimeout(function()
        {
            [currentFirstResponder _pasteString:nativeString || [pasteboard stringForType:CPStringPboardType] || ''];
        }, 20);
    };

    // COPY handler
    _CPNativeInputField.oncopy = function(e)
    {
        e.preventDefault();
        var pasteboard = [CPPasteboard generalPasteboard];
        var nativeClipboard = (e.originalEvent || e).clipboardData;

        // First, copy the data to populate the CP clipboard
        [[[CPApp keyWindow] firstResponder] copy:self];

        // Now, copy the data over to the native clipboard
        var stringForPasting = [pasteboard stringForType:CPStringPboardType] || '';
        nativeClipboard.setData('text/plain', stringForPasting);

        var rtfForPasting = [pasteboard stringForType:CPRTFPboardType];

        if (rtfForPasting)
            nativeClipboard.setData('text/rtf', rtfForPasting);
    };

    // CUT handler
    _CPNativeInputField.oncut = function(e)
    {
        e.preventDefault();
        var pasteboard = [CPPasteboard generalPasteboard];
        var nativeClipboard = (e.originalEvent || e).clipboardData;
        var currentFirstResponder = [[CPApp keyWindow] firstResponder];

        // First, copy the data to populate the CP clipboard
        [currentFirstResponder copy:self];

        // Now, copy the data to the native clipboard
        var stringForPasting = [pasteboard stringForType:CPStringPboardType] || '';
        nativeClipboard.setData('text/plain', stringForPasting);
        var rtfForPasting = [pasteboard stringForType:CPRTFPboardType];

        if (rtfForPasting)
            nativeClipboard.setData('text/rtf', rtfForPasting);

        // Then, perform the delete part of the cut operation in the text view
        // Use setTimeout to prevent flickering
        setTimeout(function()
        {
            [currentFirstResponder deleteBackward:self];
        }, 20);
    };
}

+ (void)focusForTextView:(CPTextView)currentFirstResponder
{
    if (!CPDOMAvailable)
        return;

    if (_CPNativeInputField && document.activeElement !== _CPNativeInputField)
        _CPNativeInputField.focus();
}

/*
    Puts the selected text of aTextView in anElement, where the browser can
    copy it. If no text is selected, a placeholder is put there instead, so
    that the browser can paste.

    2026-12-22: Problem: selecting text could run a script. Cause: the text
    was given to the browser as HTML, so an image tag with an error handler,
    for example, became part of the page. The text can come from anyone, so it
    must stay text.
*/
+ (void)_putSelectionOfTextView:(CPTextView)aTextView inElement:(DOMElement)anElement
{
    var selectedRange = [aTextView selectedRange];

    if (selectedRange.length > 0)
        anElement.textContent = [[[aTextView textStorage] string] substringWithRange:selectedRange];
    else
        anElement.textContent = _CPCopyPlaceholder;
}

+ (void)focusForClipboardOfTextView:(CPTextView)textview
{
    if (!CPDOMAvailable)
        return;

    [self _putSelectionOfTextView:textview inElement:_CPNativeInputField];
    [self focusForTextView:textview];

    // Select the content of the hidden div so copy/cut works.
    if (window.getSelection && document.createRange) {
        var selection = window.getSelection();
        var range = document.createRange();
        range.selectNodeContents(_CPNativeInputField);
        selection.removeAllRanges();
        selection.addRange(range);
    }
}

@end
