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
