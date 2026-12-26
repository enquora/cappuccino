/*
 *  CPTextView.j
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
@import "CPFontManager.j"
@import "CPTextStorage.j"
@import "CPLayoutManager.j"
@import "CPParagraphStyle.j"
@import "CPTextList.j"
@import "CPTextContainer.j"
@import "CPRulerView.j"

@import "_CPRTFParser.j"
@import "_CPRTFProducer.j"

@class CPClipView;
@class CPMenu;
@class _CPTextBackgroundBox;
@class _CPCaret;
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

_MidRange = function(a1)
{
    return Math.floor((CPMaxRange(a1) + a1.location) / 2);
};

function _isWhitespaceCharacter(chr)
{
    return (chr === '\n' || chr === '\r' || chr === ' '); //  || chr === '\t'
}

_characterTripletFromStringAtIndex = function(string, index)
{
    if ([string isKindOfClass:CPAttributedString])
        string = string._string;

    var tripletRange = _MakeRangeFromAbs(MAX(0, index - 1), MIN(string.length, index + 2));

    return [string substringWithRange:tripletRange];
}

_regexMatchesStringAtIndex=function(regex, string, index)
{
    var triplet = _characterTripletFromStringAtIndex(string, index);

    return regex.exec(triplet)  !== null;
}


/*
    CPSelectionGranularity
*/
@typedef CPSelectionGranularity
CPSelectByCharacter = 0;
CPSelectByWord      = 1;
CPSelectByParagraph = 2;

var kDelegateRespondsTo_textShouldBeginEditing                                          = 1 << 0,
    kDelegateRespondsTo_textShouldEndEditing                                            = 1 << 1,
    kDelegateRespondsTo_textView_doCommandBySelector                                    = 1 << 2,
    kDelegateRespondsTo_textView_willChangeSelectionFromCharacterRange_toCharacterRange = 1 << 3,
    kDelegateRespondsTo_textView_shouldChangeTextInRange_replacementString              = 1 << 4,
    kDelegateRespondsTo_textView_shouldChangeTypingAttributes_toAttributes              = 1 << 5,
    kDelegateRespondsTo_textView_textDidChange                                          = 1 << 6,
    kDelegateRespondsTo_textView_didChangeSelection                                     = 1 << 7,
    kDelegateRespondsTo_textView_didChangeTypingAttributes                              = 1 << 8,
    kDelegateRespondsTo_textView_textDidBeginEditing                                    = 1 << 9,
    kDelegateRespondsTo_textView_textDidEndEditing                                      = 1 << 10;
    kDelegateRespondsTo_textView_menu_forEvent_atIndex                                  = 1 << 11;

@class _CPCaret;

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
    CGSize                      _textContainerInset           @accessors(property=textContainerInset);
    CPColor                     _insertionPointColor          @accessors(property=insertionPointColor);
    CPColor                     _textColor                    @accessors(property=textColor);
    CPDictionary                _selectedTextAttributes       @accessors(property=selectedTextAttributes);
    CPDictionary                _typingAttributes             @accessors(property=typingAttributes);
    CPFont                      _font;
    CPLayoutManager             _layoutManager                @accessors(getter=layoutManager);
    CPRange                     _selectionRange               @accessors(getter=selectedRange);
    CPSelectionGranularity      _selectionGranularity         @accessors(property=selectionGranularity);

    CPSelectionGranularity      _previousSelectionGranularity;  // private

    CPTextContainer             _textContainer                @accessors(property=textContainer);
    CPTextStorage               _textStorage                  @accessors(getter=textStorage);
    id <CPTextViewDelegate>     _delegate                     @accessors(property=delegate);

    unsigned                    _delegateRespondsToSelectorMask;

    /* The end of the selection that stays while the pointer is down. */
    int                         _startTrackingLocation;

    /* The end of the selection that Shift moves: 1 for its end, -1 for its start, 0 for neither yet. */
    int                         _selectionDirection;

    _CPCaret                    _caret;

    BOOL                        _scrollingDownward;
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

+ (Class)_binderClassForBinding:(CPString)aBinding
{
    if (aBinding === CPValueBinding || aBinding === CPAttributedStringBinding)
        return [_CPTextViewValueBinder class];

    return [super _binderClassForBinding:aBinding];
}

+ (CPMenu)defaultMenu
{
    var editMenu = [CPMenu new];

    // FIXME I8N
    [editMenu addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [editMenu addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [editMenu addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];

    return editMenu;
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

- (void)_addDelegateObservers
{
    if (!_delegate) return;

    var nc = [CPNotificationCenter defaultCenter];

    if (_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_textDidBeginEditing)
        [nc addObserver:_delegate selector:@selector(textDidBeginEditing:) name:CPTextDidBeginEditingNotification object:self];

    if (_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_textDidChange)
        [nc addObserver:_delegate selector:@selector(textDidChange:) name:CPTextDidChangeNotification object:self];

    if (_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_textDidEndEditing)
        [nc addObserver:_delegate selector:@selector(textDidEndEditing:) name:CPTextDidEndEditingNotification object:self];

    if (_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_didChangeSelection)
        [nc addObserver:_delegate selector:@selector(textViewDidChangeSelection:) name:CPTextViewDidChangeSelectionNotification object:self];

    if (_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_didChangeTypingAttributes)
        [nc addObserver:_delegate selector:@selector(textViewDidChangeTypingAttributes:) name:CPTextViewDidChangeTypingAttributesNotification object:self];
}

- (void)_removeDelegateObservers
{
    if (!_delegate) return;

    var nc = [CPNotificationCenter defaultCenter];

    if (_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_textDidBeginEditing)
        [nc removeObserver:_delegate name:CPTextDidBeginEditingNotification object:self];

    if (_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_textDidChange)
        [nc removeObserver:_delegate name:CPTextDidChangeNotification object:self];

    if (_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_textDidEndEditing)
        [nc removeObserver:_delegate name:CPTextDidEndEditingNotification object:self];

    if (_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_didChangeSelection)
        [nc removeObserver:_delegate name:CPTextViewDidChangeSelectionNotification object:self];

    if (_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_didChangeTypingAttributes)
        [nc removeObserver:_delegate name:CPTextViewDidChangeTypingAttributesNotification object:self];
}

- (void)_startObservingClipView
{
    if (!_observedClipView)
        return;

    var defaultCenter = [CPNotificationCenter defaultCenter];

    [_observedClipView setPostsFrameChangedNotifications:YES];
    [_observedClipView setPostsBoundsChangedNotifications:YES];

    [defaultCenter addObserver:self
                      selector:@selector(superviewFrameChanged:)
                          name:CPViewFrameDidChangeNotification
                        object:_observedClipView];

    [defaultCenter addObserver:self
                      selector:@selector(superviewBoundsChanged:)
                          name:CPViewBoundsDidChangeNotification
                        object:_observedClipView];
}
- (CGRect)exposedRect
{
    if (!_exposedRect)
    {
        var superview = [self superview];

        if ([superview isKindOfClass:[CPClipView class]])
            _exposedRect = [superview bounds];
        else
            _exposedRect = [self bounds];
    }

    return _exposedRect;
}

/*!
    @ignore
*/
- (void)superviewBoundsChanged:(CPNotification)aNotification
{
    _exposedRect = nil;
    [self setNeedsDisplay:YES];
}

/*!
    @ignore
*/
- (void)superviewFrameChanged:(CPNotification)aNotification
{
    _exposedRect = nil;
    [self sizeToFit];
}

- (void)viewWillMoveToSuperview:(CPView)aView
{
    if ([aView isKindOfClass:[CPClipView class]])
        _observedClipView = aView;
    else
        [self _stopObservingClipView];

    [super viewWillMoveToSuperview:aView];
}

- (void)_stopObservingClipView
{
    if (!_observedClipView)
        return;

    var defaultCenter = [CPNotificationCenter defaultCenter];

    [defaultCenter removeObserver:self
                             name:CPViewFrameDidChangeNotification
                           object:_observedClipView];

    [defaultCenter removeObserver:self
                             name:CPViewBoundsDidChangeNotification
                           object:_observedClipView];

    _observedClipView = nil;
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

- (void)_pasteString:(id)stringForPasting
{
    if (!stringForPasting)
        return;

    if (![stringForPasting isKindOfClass:[CPAttributedString class]])
        stringForPasting = [[CPAttributedString alloc] initWithString:stringForPasting attributes:nil];

    var shouldUseSmartPasting = [self _shouldUseSmartPasting];

    if (shouldUseSmartPasting)
    {
        if (_isWhitespaceCharacter([[stringForPasting string] characterAtIndex:0]))
        {
            if (_selectionRange.location == 0 ||
                _isWhitespaceCharacter([[_textStorage string] characterAtIndex:_selectionRange.location - 1]) &&
                _selectionRange.location != [_layoutManager numberOfCharacters])
                [stringForPasting deleteCharactersInRange:CPMakeRange(0, 1)];
        }
        else
        {
            if (_selectionRange.location > 0 &
                !_isWhitespaceCharacter([[_textStorage string] characterAtIndex:_selectionRange.location - 1]))
                [self insertText:" "];
        }
    }

    [self insertText:stringForPasting];

    if (shouldUseSmartPasting)
    {
        if (!_isWhitespaceCharacter([[_textStorage string] characterAtIndex:CPMaxRange(_selectionRange)]) &&
            !_isNewlineCharacter([[_textStorage string] characterAtIndex:MAX(0, _selectionRange.location - 1)]) &&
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
// MARK: Delegate methods

/*!
    TODO : documentation
*/
- (void)setDelegate:(id <CPTextViewDelegate>)aDelegate
{
    if (aDelegate === _delegate)
        return;

    [self _removeDelegateObservers];

    _delegateRespondsToSelectorMask = 0;
    _delegate = aDelegate;

    if (_delegate)
    {
        if ([_delegate respondsToSelector:@selector(textDidChange:)])
            _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textView_textDidChange;

        if ([_delegate respondsToSelector:@selector(textViewDidChangeSelection:)])
            _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textView_didChangeSelection;

        if ([_delegate respondsToSelector:@selector(textViewDidChangeTypingAttributes:)])
            _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textView_didChangeTypingAttributes;

        if ([_delegate respondsToSelector:@selector(textDidBeginEditing:)])
            _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textView_textDidBeginEditing;

        if ([_delegate respondsToSelector:@selector(textDidEndEditing:)])
            _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textView_textDidEndEditing;

        if ([_delegate respondsToSelector:@selector(textView:doCommandBySelector:)])
            _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textView_doCommandBySelector;

        if ([_delegate respondsToSelector:@selector(textShouldBeginEditing:)])
            _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textShouldBeginEditing;

        if ([_delegate respondsToSelector:@selector(textShouldEndEditing:)])
            _delegateRespondsToSelectorMask |= kDelegateRespondsTo_textShouldEndEditing;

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
// MARK: Undo redo methods

- (void)undo:(id)sender
{
    if (_allowsUndo)
        [[[self window] undoManager] undo];
}

- (void)redo:(id)sender
{
    if (_allowsUndo)
        [[[self window] undoManager] redo];
}

/*
    @ignore
    Returns the undo manager that records the text view's changes, or nil when allowsUndo is NO,
    so that a text view that does not allow undo registers nothing.
*/
- (CPUndoManager)_registeringUndoManager
{
    return _allowsUndo ? [[self window] undoManager] : nil;
}

/*!
    A text view that does not allow undo does not respond to \c -undo: or \c -redo:, so those
    actions continue along the responder chain to the window, as in Cocoa.
*/
- (BOOL)respondsToSelector:(SEL)aSelector
{
    if (!_allowsUndo && (aSelector === @selector(undo:) || aSelector === @selector(redo:)))
        return NO;

    return [super respondsToSelector:aSelector];
}

/*!
    Validates the Undo and Redo items as the window does: they are enabled only when the undo
    manager has a change to undo or redo, and a menu item's title names the change.
    \c -copy: is enabled when text is selected, and \c -cut: and \c -delete: when text is selected
    and editable. The paste, alignment and underline actions and \c -changeFont: are enabled in
    editable text.
    For \c -toggleRuler:, the item's title becomes "Hide Ruler" or "Show Ruler" to reflect the
    ruler's visibility, and the item is enabled only when the text view uses a ruler and lies
    in a scroll view. \c -copyRuler: is enabled in rich text, and \c -pasteRuler: in editable
    rich text when the ruler pasteboard holds a ruler. \c -changeTextList: is enabled in editable
    rich text, and its item is checked when it shows the list style at the selection.
    \c -insertImage: is enabled in editable rich text.
    \c -copyFont: is enabled in rich text, and
    \c -pasteFont: in editable rich text when the font pasteboard holds a style. The superscript,
    subscript and baseline actions are enabled in editable rich text. Every other item is enabled.
    @param anItem the item to validate
    @return \c YES if the item should be enabled
*/
- (BOOL)validateUserInterfaceItem:(id /*<CPValidatedUserInterfaceItem>*/)anItem
{
    var action = [anItem action];

    /*
        2026-11-25: The window validates the Undo and Redo items, so their titles name the
        change here too. This method enabled them but left the titles "Undo" and "Redo".
    */
    if (action === @selector(undo:) || action === @selector(redo:))
        return [[self window] validateUserInterfaceItem:anItem];

    /*
        2026-12-23: Cut, Paste, Delete, the alignments and Underline were enabled in text that
        cannot be edited, and Cut, Copy and Delete without a selection. The method did not name
        these actions, and it enables every action that it does not name. The font manager asks
        about -changeFont: to validate the Font menu's items.

        AppKit also disables Paste when the pasteboard holds nothing that the text view can read.
        A web page cannot look at the system clipboard while a menu opens, so Paste is enabled in
        all editable text.
    */
    if (action === @selector(copy:))
        return _selectionRange.length > 0;

    if (action === @selector(cut:) || action === @selector(delete:))
        return [self isEditable] && _selectionRange.length > 0;

    if (action === @selector(paste:) || action === @selector(pasteAsPlainText:) || action === @selector(changeFont:) ||
        action === @selector(alignLeft:) || action === @selector(alignCenter:) || action === @selector(alignRight:) ||
        action === @selector(alignJustified:))
        return [self isEditable];

    /*
        2026-12-26: Problem: the Underline item was not checked for underlined text. Cause: this method
        enabled the item without setting its state.
    */
    if (action === @selector(underline:))
    {
        if ([anItem respondsToSelector:@selector(setState:)])
            [anItem setState:[self _isUnderlinedAtSelectionStart] ? CPOnState : CPOffState];

        return [self isEditable];
    }

    // Baseline changes apply only to editable rich text.
    if (action === @selector(superscript:) || action === @selector(subscript:) || action === @selector(unscript:) ||
        action === @selector(raiseBaseline:) || action === @selector(lowerBaseline:))
        return [self isEditable] && [self isRichText];

    // As in Cocoa, rulers can be copied and pasted only in rich text.
    if (action === @selector(copyRuler:))
        return [self isRichText];

    if (action === @selector(pasteRuler:))
        return [self isRichText] && [self isEditable] && !![[CPPasteboard pasteboardWithName:CPRulerPboard] availableTypeFromArray:[CPRulerPboardType]];

    // Images can be inserted only in editable rich text.
    if (action === @selector(insertImage:))
        return [self isEditable] && [self isRichText];

    // Lists apply only to editable rich text. The item for the list style at the selection is checked.
    if (action === @selector(changeTextList:))
    {
        if ([anItem respondsToSelector:@selector(setState:)])
            [anItem setState:[self _textListStyleMatchesItem:anItem] ? CPOnState : CPOffState];

        return [self isEditable] && [self isRichText];
    }

    /*
        Bold and italic apply only to editable rich text. As in AppKit's Font menu, the item is
        checked when the text at the start of the selection has the trait.
    */
    if (action === @selector(bold:) || action === @selector(italic:))
    {
        if ([anItem respondsToSelector:@selector(setState:)])
        {
            var font = [self _fontAtSelectionStart],
                hasTrait = action === @selector(bold:) ? [font isBold] : [font isItalic];

            [anItem setState:hasTrait ? CPOnState : CPOffState];
        }

        return [self isEditable] && [self isRichText];
    }

    // As in Cocoa, styles can be copied and pasted only in rich text.
    if (action === @selector(copyFont:))
        return [self isRichText];

    if (action === @selector(pasteFont:))
        return [self isRichText] && [self isEditable] && !![[CPPasteboard pasteboardWithName:CPFontPboard] availableTypeFromArray:[CPFontPboardType]];

    if (action === @selector(toggleRuler:))
    {
        if ([anItem respondsToSelector:@selector(setTitle:)])
            [anItem setTitle:[self isRulerVisible] ? @"Hide Ruler" : @"Show Ruler"];

        return _usesRuler && !![self enclosingScrollView];
    }

    return YES;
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

/* @ignore
    Updates the ruler, which shows where the lines begin and end. The layout manager sends this message when the size
    or the shape of the text container has changed, and the text is laid out again.

    2026-12-24: Problem: after a change of width, the ruler showed the end of the lines where it had been before.
    Cause: the markers were placed only after a change of the selection, the text or the paragraph style.
*/
- (void)_textContainerGeometryDidChange
{
    [self _updateRulerIfClient];
}

- (void)setTextContainerInset:(CGSize)aSize
{
    _textContainerInset = aSize;
    [self invalidateTextContainerOrigin];

    // A container that tracks the text view's size must shrink or grow with the new inset.
    [_textContainer _fitToTextView];

    // The lines start at another place, also in a container that keeps its size.
    [self _updateRulerIfClient];
}

- (void)invalidateTextContainerOrigin
{
    _textContainerOrigin.x = _bounds.origin.x;
    _textContainerOrigin.x += _textContainerInset.width;

    _textContainerOrigin.y = _bounds.origin.y;
    _textContainerOrigin.y += _textContainerInset.height;
}

- (void)doCommandBySelector:(SEL)aSelector
{
    if (![self _sendDelegateDoCommandBySelector:aSelector])
        [super doCommandBySelector:aSelector];
}

- (void)didChangeText
{
    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextDidChangeNotification object:self];
}

- (BOOL)_didBeginEditing
{
    if (_firstResponderButNotEditingYet)
    {
        if ([self _sendDelegateTextShouldBeginEditing])
        {
            [[CPNotificationCenter defaultCenter] postNotificationName:CPTextDidBeginEditingNotification object:self];
            _firstResponderButNotEditingYet = NO;
        } else
            return NO;
    }

    return YES;
}

- (BOOL)shouldChangeTextInRange:(CPRange)aRange replacementString:(CPString)aString
{
    // Without a text storage there is no text to change.
    if (![self isEditable] || !_textStorage)
        return NO;

    return [self _sendDelegateShouldChangeTextInRange:aRange replacementString:aString];
}


// MARK: -
// MARK: Insert characters methods

- (void)_fixupReplaceForRange:(CPRange)aRange
{
    var previousSelectionRange = CPMakeRangeCopy(_selectionRange);

    [self setSelectedRange:aRange];
    [self sizeToFit];
    [self scrollRangeToVisible:_selectionRange];
    [self setNeedsDisplay:YES];

    /*
        An undone or redone change may alter the attributes even when the selection stays the same.

        2026-12-23: Problem: the text typed after Undo had the undone alignment. Cause: the typing
        attributes follow the selection only when it changes.
    */
    if (_placeholderString == nil && CPEqualRanges(previousSelectionRange, _selectionRange))
        [self setTypingAttributes:[self _typingAttributesForSelectionRange:_selectionRange]];

    [self updateRuler];
}

/* @ignore
    Replaces text and registers the reverse, so that undoing it registers redo. The markers of the
    lists around the text are a step of their own, see -_replaceTextListMarkers:.
*/
- (void)_replaceCharactersInRange:(CPRange)aRange withAttributedString:(CPAttributedString)aString selectionRange:(CPRange)selectionRange
{
    [self _registerUndoOfReplacingRange:aRange withAttributedString:aString selectionRange:_selectionRange];

    [_textStorage replaceCharactersInRange:aRange withAttributedString:aString];
    [self _fixupReplaceForRange:selectionRange];
}

/* @ignore
    Registers the reverse of a change that is about to replace the characters in aRange with aString.
    Undo selects aSelectionRange.

    All characters of a paragraph have the paragraph style of the first one. A change that joins the end
    of a paragraph to another paragraph can therefore change the style of that end, although it is not
    in aRange. Undo then replaces the end of the paragraph too, and so gives it its style back.
*/
- (void)_registerUndoOfReplacingRange:(CPRange)aRange withAttributedString:(CPAttributedString)aString selectionRange:(CPRange)aSelectionRange
{
    var restyledLength = [self _restyledLengthAfterReplacingRange:aRange withAttributedString:aString];

    [[[self _registeringUndoManager] prepareWithInvocationTarget:self]
                _replaceCharactersInRange:CPMakeRange(aRange.location, [aString length] + restyledLength)
                     withAttributedString:[_textStorage attributedSubstringFromRange:CPMakeRange(aRange.location, aRange.length + restyledLength)]
                           selectionRange:CPMakeRangeCopy(aSelectionRange)];
}

/* @ignore
    Returns how many characters after aRange get another paragraph style if aString replaces the
    characters in aRange: all of them up to the end of their paragraph, or 0.
*/
- (unsigned)_restyledLengthAfterReplacingRange:(CPRange)aRange withAttributedString:(CPAttributedString)aString
{
    var end = CPMaxRange(aRange);

    if (end >= [_textStorage length])
        return 0;

    // Find the first character of the paragraph that the characters after aRange will belong to.
    var text = aString,
        start = [aString _paragraphRangeForIndex:[aString length]].location;

    if (start === 0)
    {
        var paragraphStart = [_textStorage _paragraphRangeForIndex:aRange.location].location;

        if (paragraphStart < aRange.location)
        {
            text = _textStorage;
            start = paragraphStart;
        }
    }

    // They begin a paragraph themselves, and keep their style.
    if (text === aString && start === [aString length])
        return 0;

    var newStyle = [text attribute:CPParagraphStyleAttributeName atIndex:start effectiveRange:nil],
        oldStyle = [_textStorage attribute:CPParagraphStyleAttributeName atIndex:end effectiveRange:nil];

    if (newStyle == oldStyle || [newStyle isEqual:oldStyle])
        return 0;

    return CPMaxRange([_textStorage _paragraphRangeForIndex:end]) - end;
}

- (void)insertText:(CPString)aString
{
    var isAttributed = [aString isKindOfClass:CPAttributedString],
        string = isAttributed ? [aString string]:aString;

    if (![self _didBeginEditing] || ![self shouldChangeTextInRange:CPMakeRangeCopy(_selectionRange) replacementString:string])
        return;

    if (!isAttributed)
        aString = [[CPAttributedString alloc] initWithString:aString attributes:_typingAttributes];
    else if (![self isRichText])
        aString = [[CPAttributedString alloc] initWithString:string attributes:_typingAttributes];
    else
        [self _prepareTextAttachmentsInAttributedString:aString];

    [self _insertAttributedString:aString inRange:CPMakeRangeCopy(_selectionRange) insertionPoint:_selectionRange.location + [aString length]];
}

/* @ignore
    Replaces aRange with aString, after the delegate has allowed the change, and moves the insertion
    point to aLocation, a place in the changed text. Then the markers of the lists around the change
    are filled in, and the insertion point keeps its place among the letters.
*/
- (void)_insertAttributedString:(CPAttributedString)aString inRange:(CPRange)aRange insertionPoint:(unsigned)aLocation
{
    [[self _registeringUndoManager] setActionName:@"Replace/insert text"];
    [self _registerUndoOfReplacingRange:aRange withAttributedString:aString selectionRange:_selectionRange];

    [self willChangeValueForKey:@"objectValue"];
    [_textStorage replaceCharactersInRange:CPMakeRangeCopy(aRange) withAttributedString:aString];
    [self didChangeValueForKey:@"objectValue"];
    [self _continuouslyReverseSetBinding];

    [self _setSelectedRange:CPMakeRange(aLocation, 0) affinity:0 stillSelecting:NO overwriteTypingAttributes:NO];
    [self _updateTextListMarkersAroundRange:CPMakeRange(aRange.location, [aString length])];
    [self didChangeText];
    [self sizeToFit];
    [self scrollRangeToVisible:_selectionRange];
}

// MARK: -
// MARK: Drawing methods

/* @ignore
    Views are laid out before any view is drawn. Text whose layout has been invalidated gets its new layout
    here at the latest. It can change the height of the text view, and marks all of the text view for drawing.
    Both would come too late in -drawRect:.
*/
- (void)layoutSubviews
{
    [super layoutSubviews];

    [_layoutManager ensureLayoutForTextContainer:_textContainer];
}

- (void)drawInsertionPointInRect:(CGRect)aRect color:(CPColor)aColor turnedOn:(BOOL)flag
{
    [_caret setRect:aRect];

    if (CPDOMAvailable)
    {
        _caret._caretDOM.style.backgroundColor = [_insertionPointColor cssString] || "black";
    }

    [_caret setVisibility:flag stop:NO];
}

- (void)displayRectIgnoringOpacity:(CGRect)aRect inContext:(CPGraphicsContext)aGraphicsContext
{
    /*
        A text view draws with elements, and needs no canvas. A canvas has a maximum size, and a text view can be
        taller. Only a layout manager that draws something itself needs one. The canvas stays, so it is also used if
        the text view gets another layout manager.

        The rectangle is cleared and drawn again. Its edges lie on whole points, because a pixel that is only partly
        in it would become paler each time the insertion point blinks.
    */
    if (_graphicsContext || [_layoutManager _hasCustomDrawing])
        [super displayRectIgnoringOpacity:CGRectIntegral(aRect) inContext:aGraphicsContext];
    else if (![self isHidden])
        [self drawRect:aRect];
}

/* @ignore
    Returns whether the current graphics context is that of the text view. A text view that needs no canvas has none, and
    there is no current one while it draws. If the context belongs to another view, that view draws the text for itself.
*/
- (BOOL)_ownsCurrentGraphicsContext
{
    return [CPGraphicsContext currentContext] === _graphicsContext;
}

/* @ignore
    Has the layout manager draw the text in a rectangle: first the background and the selection, then the glyphs. It
    always draws whole lines, because a subclass can draw where a line has no glyph, for example at its end.
*/
- (void)_drawTextInRect:(CGRect)aRect
{
    _usedBackgroundBoxCount = 0;

    if (_layoutManager)
    {
        var context = [CPGraphicsContext currentContext],
            exposedRect = [self exposedRect],
            offsetX = -_textContainerOrigin.x,
            offsetY = -_textContainerOrigin.y,

            // Every pass draws all boxes in view. In a graphics context, what is outside of the rectangle stays.
            backgroundRect = context ? CGRectIntersection(aRect, exposedRect) : exposedRect,
            backgroundRange = [_layoutManager _rangeOfLinesInRect:CGRectOffset(backgroundRect, offsetX, offsetY) inTextContainer:_textContainer],
            glyphRange = [_layoutManager _rangeOfLinesInRect:CGRectOffset(aRect, offsetX, offsetY) inTextContainer:_textContainer];

        // A line can be higher than the rectangle. A translucent color would be drawn there a second time.
        if (context)
            CGContextClipToRect([context graphicsPort], aRect);

        if (backgroundRange.length)
            [_layoutManager drawBackgroundForGlyphRange:backgroundRange atPoint:_textContainerOrigin];

        if (glyphRange.length)
        {
            [_layoutManager _beginDrawingLinesInGlyphRange:glyphRange];
            [_layoutManager drawGlyphsForGlyphRange:glyphRange atPoint:_textContainerOrigin];
            [_layoutManager _endDrawingLinesInGlyphRange:glyphRange];
        }
    }

    // The boxes that are left over from the last pass.
    for (var i = _usedBackgroundBoxCount; i < _backgroundBoxes.length; i++)
        [_backgroundBoxes[i] removeFromTextView];

    _backgroundBoxes.length = _usedBackgroundBoxCount;
}

/* @ignore
    Fills rectangles behind the text without a graphics context. The boxes of the last pass are used again.
*/
- (void)_fillBackgroundRectArray:(CPArray)rectArray count:(unsigned)rectCount color:(CPColor)aColor
{
    for (var i = 0; i < rectCount; i++, _usedBackgroundBoxCount++)
    {
        if (_usedBackgroundBoxCount === _backgroundBoxes.length)
            _backgroundBoxes.push([[_CPTextBackgroundBox alloc] initWithTextView:self]);

        [_backgroundBoxes[_usedBackgroundBoxCount] setRect:rectArray[i] color:aColor];
    }
}

/* @ignore
    Returns the color behind the selected text. It is another one while the text view does not have the focus.
*/
- (CPColor)_selectionHighlightColor
{
    return [self _isFocused] ? [_selectedTextAttributes objectForKey:CPBackgroundColorAttributeName] : [CPColor _selectedTextBackgroundColorUnfocussed];
}

- (void)drawRect:(CGRect)aRect
{
    if (!CPDOMAvailable)
        return;

    [self _drawTextInRect:aRect];

    if ([self shouldDrawInsertionPoint])
    {
        [self updateInsertionPointStateAndRestartTimer:NO];
        [self drawInsertionPointInRect:_caret._rect color:_insertionPointColor turnedOn:_caret._drawCaret];
    }
    else
        [_caret setVisibility:NO];
}


// MARK: -
// MARK: Select methods

- (void)selectAll:(id)sender
{
    if ([self isSelectable])
    {
        [_caret stopBlinking];
        [self setSelectedRange:CPMakeRange(0, [_layoutManager numberOfCharacters])];
    }
}

/*!
Sets the selection to a range of characters in response to user action.
@param range The range of characters to select. This range must begin and end on glyph boundaries and not split base glyphs and their nonspacing marks.
*/
- (void)setSelectedRange:(CPRange)range
{
    [_CPNativeInputManager cancelCurrentInputSessionIfNeeded];
    [self setSelectedRange:range affinity:0 stillSelecting:NO];
}

/*!
Sets the selection to a range of characters in response to user action.
@param range The range of characters to select. This range must begin and end on glyph boundaries and not split base glyphs and their nonspacing marks.
@param affinity The selection affinity for the selection. See selectionAffinity for more information about how affinities work.
@param selecting YES to behave appropriately for a continuing selection where the user is still dragging the mouse, NO otherwise. If YES, the receiver doesn’t send notifications or remove the marking from its marked text. If NO, the receiver posts an NSTextViewDidChangeSelectionNotification to the default notification center and removes the marking from marked text if the new selection is greater than the marked region.
*/
- (void)setSelectedRange:(CPRange)range affinity:(CPSelectionAffinity)affinity stillSelecting:(BOOL)selecting
{
    [self _setSelectedRange:range affinity:affinity stillSelecting:selecting overwriteTypingAttributes:YES];
}


/*!
Sets the selection to a range of characters in response to user action.
@param range The range of characters to select. This range must begin and end on glyph boundaries and not split base glyphs and their nonspacing marks.
@param affinity The selection affinity for the selection. See selectionAffinity for more information about how affinities work.
@param selecting YES to behave appropriately for a continuing selection where the user is still dragging the mouse, NO otherwise. If YES, the receiver doesn’t send notifications or remove the marking from its marked text. If NO, the receiver posts an NSTextViewDidChangeSelectionNotification to the default notification center and removes the marking from marked text if the new selection is greater than the marked region.
@param doOverwrite YES to override typing attributes. NO to not override.
*/
/* @ignore
    Returns the typing attributes for a selection, as in Cocoa: those of the first character of
    a selection, or of the character before an insertion point. At the start of a paragraph the
    insertion point takes the attributes of the paragraph's first character, so that it keeps
    the paragraph's own style. At the end of the text it takes those of the last character.
*/
- (CPDictionary)_typingAttributesForSelectionRange:(CPRange)aRange
{
    var string = [_textStorage string],
        length = [_textStorage length],
        index = aRange.location;

    if (!length)
        return [_typingAttributes copy];

    if (!aRange.length && index > 0)
    {
        var previousCharCode = string.charCodeAt(index - 1),
            isParagraphStart = previousCharCode === 10 || previousCharCode === 13 || previousCharCode === 0x2029;

        if (!isParagraphStart || index >= length)
            index--;
    }

    return [_textStorage attributesAtIndex:MIN(index, length - 1) effectiveRange:nil];
}

- (void)_setSelectedRange:(CPRange)range affinity:(CPSelectionAffinity)affinity stillSelecting:(BOOL)selecting overwriteTypingAttributes:(BOOL)doOverwrite
{
    var maxRange = CPMakeRange(0, [_layoutManager numberOfCharacters]),
        newSelectionRange;

    range = CPIntersectionRange(maxRange, range);

    if (!selecting && [self _delegateRespondsToWillChangeSelectionFromCharacterRangeToCharacterRange])
    {
        newSelectionRange = [self _sendDelegateWillChangeSelectionFromCharacterRange:_selectionRange
                                                                    toCharacterRange:[self _rangeOfWholeCharactersInRange:range]];
    }
    else
    {
        newSelectionRange = [self selectionRangeForProposedRange:range granularity:[self selectionGranularity]];
    }

    var isNewSelection = !CPEqualRanges(newSelectionRange, _selectionRange),
        formerSelectionRange = _selectionRange;

    if (isNewSelection)
        _selectionRange = newSelectionRange;

    // Whoever extends the selection says afterwards which end moved.
    _selectionDirection = 0;

    /*
        2026-12-25: Problem: after a selection set in code, Up and Down went to the column of an earlier selection.
        Cause: each command that moves the insertion point stored the column itself, and a selection made in
        another way did not. Now every selection clears it, and only Up and Down put it back. WebKit does the same,
        see FrameSelection::setSelectionWithoutUpdatingAppearance and FrameSelection::modify.
    */
    _stickyXLocation = nil;

    if (newSelectionRange.length)
    {
        if (isNewSelection)
        {
            // In a graphics context, the old highlight stays where nothing is drawn again.
            [_layoutManager invalidateDisplayForGlyphRange:formerSelectionRange];
            [_layoutManager invalidateDisplayForGlyphRange:newSelectionRange];
        }
    }
    else
        [self setNeedsDisplay:YES];

    if (!selecting)
    {
        if ([self _isFirstResponder])
            [self updateInsertionPointStateAndRestartTimer:((newSelectionRange.length === 0) && ![_caret isBlinking])];

        // If there is no new selection but the pervious mouseDown has saved a selection we check against the saved selection instead
        if (!isNewSelection && _mouseDownOldSelection)
            isNewSelection = !CPEqualRanges(newSelectionRange, _mouseDownOldSelection);

        if (doOverwrite && _placeholderString == nil && isNewSelection)
            [self setTypingAttributes:[self _typingAttributesForSelectionRange:newSelectionRange]];

        // The ruler shows the paragraph style at the selection, and the Font menu shows the font there.
        if (isNewSelection)
        {
            [self updateRuler];
            [self updateFontPanel];
        }

        // Update the shared CPColorPanel with the active selection color
        if ([self _isFirstResponder] && [_textStorage length] > 0)
        {
            var currentTextColor = [self textColor] || [CPColor blackColor];

            if ([self isRichText])
            {
                var charIndex = _selectionRange.location;
                if (charIndex >= [_textStorage length])
                    charIndex = MAX(0, charIndex - 1);

                var attributes = [_textStorage attributesAtIndex:charIndex effectiveRange:nil];
                if ([attributes objectForKey:CPForegroundColorAttributeName])
                    currentTextColor = [attributes objectForKey:CPForegroundColorAttributeName];
            }

            [[CPColorPanel sharedColorPanel] setColor:currentTextColor];
        }

        [[CPNotificationCenter defaultCenter] postNotificationName:CPTextViewDidChangeSelectionNotification object:self];
    }

    /*
        2026-12-22: Every selection took the browser's keyboard focus, so
        selecting text in code stopped the user's typing in another view. In
        canonical AppKit a selection leaves the first responder as it is.
    */
    if (!selecting && newSelectionRange.length > 0)
        [self _takeKeyboardFocus];
}

- (CGPoint)_cumulativeOffset
{
    if (!CPDOMAvailable) return CGPointMake(0, 0);

    var top = 0,
        left = 0,
        element = self._DOMElement;

    do
    {
        top += element.offsetTop  || 0;
        left += element.offsetLeft || 0;
        element = element.offsetParent;
    }
    while(element);

    return CGPointMake(left, top);
}

- (CPArray)selectedRanges
{
    return [_selectionRange];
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

- (int)_characterIndexFromRawPoint:(CGPoint)point
{
    var fraction = [],
        point = [self convertPoint:point fromView:nil];

    // convert to container coordinate
    point.x -= _textContainerOrigin.x;
    point.y -= _textContainerOrigin.y;

    var index = [_layoutManager glyphIndexForPoint:point inTextContainer:_textContainer fractionOfDistanceThroughGlyph:fraction];

    if (index === CPNotFound)
        index = [_layoutManager numberOfCharacters];
    else if (fraction[0] > 0.5)
        index = [self _locationAfterCharacterAtLocation:index];

    return index;
}

- (int)_characterIndexFromEvent:(CPEvent)event
{
    return [self _characterIndexFromRawPoint:[event locationInWindow]];
}

- (BOOL)needsPanelToBecomeKey
{
    return YES;
}

/* @ignore
    Makes the characters in rangeToHide invisible in placeholderString. The string holds the characters
    of the text in placeholderRange, and both ranges are ranges of the text.
*/
- (void)_hideRange:(CPRange)rangeToHide inDragPlaceholderString:(CPAttributedString)placeholderString ofRange:(CPRange)placeholderRange
{
    /*
        2026-12-24: Problem: if a dragged selection began above the part of the text in view, the image
        under the pointer hid selected letters and showed letters that were not selected. Cause: the
        image holds only the lines in view, but the letters to hide were counted from the first line of
        the selection.
    */
    var hiddenRange = CPIntersectionRange(rangeToHide, placeholderRange);

    if (!hiddenRange.length)
        return;

    hiddenRange.location -= placeholderRange.location;

    [placeholderString addAttribute:CPForegroundColorAttributeName
                              value:[CPColor colorWithRed:1 green:1 blue:1 alpha:0] // invisibleInk
                              range:hiddenRange];
    [placeholderString addAttribute:_CPAttachmentInvisible value:YES range:hiddenRange];
}

// MARK: -
// MARK: Mouse Events

- (void)mouseDown:(CPEvent)event
{
    if (![self isSelectable])
        return;

    /*
        A tablet shows its keyboard only when the focus moves during the press.

        2026-12-22: The focus moved even if the press had not made the text view
        first responder, because a field refused to end editing.
    */
    if ([self _isFocused])
        [_CPNativeInputManager focusForClipboardOfTextView:self];

    [_CPNativeInputManager cancelCurrentInputSessionIfNeeded];
    [_caret setVisibility:NO];

    var pressedLocation = [self _characterIndexFromEvent:event],
        extendsSelection = [event modifierFlags] & CPShiftKeyMask,
        granularities = [CPNotFound, CPSelectByCharacter, CPSelectByWord, CPSelectByParagraph];

    [self setSelectionGranularity:granularities[[event clickCount]]];

    /*
        Dragging the selection. A press below the last line is not on selected text, even if text that is
        not laid out is selected.
    */
    if (!extendsSelection && [self selectionGranularity] == CPSelectByCharacter && CPLocationInRange(pressedLocation, _selectionRange) &&
        pressedLocation < [self _endOfLaidOutText])
    {
        var visibleRange = [_layoutManager glyphRangeForBoundingRect:[self exposedRect] inTextContainer:_textContainer],
            firstFragment = [_layoutManager _lineFragmentForLocation:_selectionRange.location],
            lastFragment = [_layoutManager _lineFragmentForLocation:CPMaxRange(_selectionRange)],
            lineBeginningIndex = [firstFragment range].location,
            lineEndIndex = CPMaxRange([lastFragment range]),
            placeholderRange = CPIntersectionRange(_MakeRangeFromAbs(lineBeginningIndex, lineEndIndex), visibleRange),
            placeholderString = [_textStorage attributedSubstringFromRange:placeholderRange],
            placeholderFrame = CGRectIntersection([_layoutManager boundingRectForGlyphRange:placeholderRange inTextContainer:_textContainer], _frame),
            rangeToHideLHS = _MakeRangeFromAbs(lineBeginningIndex, _selectionRange.location),
            rangeToHideRHS = _MakeRangeFromAbs(CPMaxRange(_selectionRange), lineEndIndex),
            dragPlaceholder;

        // hide the left/right parts of the first/last lines of the selection that are not included
        [self _hideRange:rangeToHideLHS inDragPlaceholderString:placeholderString ofRange:placeholderRange];
        [self _hideRange:rangeToHideRHS inDragPlaceholderString:placeholderString ofRange:placeholderRange];

        _movingSelection = CPMakeRange(pressedLocation, 0);

        dragPlaceholder = [[CPTextView alloc] initWithFrame:_frame];
        [dragPlaceholder._textStorage replaceCharactersInRange:CPMakeRange(0, 0) withAttributedString:placeholderString];

        [dragPlaceholder setBackgroundColor:[CPColor colorWithRed:1 green:1 blue:1 alpha:0]];
        [dragPlaceholder setAlphaValue:0.5];

        var stringForPasting = [_textStorage attributedSubstringFromRange:CPMakeRangeCopy(_selectionRange)],
            draggingPasteboard = [CPPasteboard pasteboardWithName:CPDragPboard];
        [draggingPasteboard declareTypes:[_CPASPboardType, CPStringPboardType] owner:nil];
        [draggingPasteboard setString:[[CPKeyedArchiver archivedDataWithRootObject:stringForPasting] rawString] forType:_CPASPboardType];
        // this is necessary because the drag will not work without data of kind CPStringPboardType
        [draggingPasteboard setString:stringForPasting._string forType:CPStringPboardType];

        [self dragView:dragPlaceholder
                    at:placeholderFrame.origin
                offset:nil
                 event:event
            pasteboard:draggingPasteboard
                source:self
             slideBack:YES];

        return;
    }

    if (extendsSelection)
    {
        /*
            A Shift-press moves the end of the selection that is nearer to it, or the start if
            both are equally near, as WebKit bug 36542 describes for NSTextView.

            2026-12-23: Problem: the selection collapsed when the pointer moved after a Shift-press,
            and a Shift-press inside the selection started to drag the text. Cause: the place
            pressed became the end that stays, instead of the other end of the selection.
        */
        _startTrackingLocation = pressedLocation <= _MidRange(_selectionRange) ? CPMaxRange(_selectionRange) : _selectionRange.location;
    }
    else
    {
        _startTrackingLocation = pressedLocation;
        _scrollingTimer = [CPTimer scheduledTimerWithTimeInterval:0.1 target:self selector:@selector(_supportScrolling:) userInfo:nil repeats:YES];  // fixme: only start if we are in the scrolling areas
    }

    // Save old selection so we can only send textViewDidChangeTypingAttribute notification when selection is changed on mouse up.
    _mouseDownOldSelection = _selectionRange;
    [self setSelectedRange:_MakeRangeFromAbs(pressedLocation, _startTrackingLocation) affinity:0 stillSelecting:YES];
}

/*
    A right click in a selectable text view makes it the first responder before the contextual
    menu opens, as in AppKit, so the menu's commands act on this text view.

    2026-11-26: the first responder stayed where it was. The contextual menu's items, which
    have no target, went to that responder: Cut, Copy and Paste acted on another view, or did
    nothing.
*/
- (void)rightMouseDown:(CPEvent)anEvent
{
    if ([self isSelectable] && [[self window] firstResponder] !== self)
        [[self window] makeFirstResponder:self];

    [super rightMouseDown:anEvent];
}

/*
    2026-12-23: The context menu offered Cut and Paste in text that cannot be edited. The default
    menu did not validate its items. This method disabled the first two items instead when nothing
    was selected, also in a menu set by the application, where they stayed disabled. The default
    menu now validates its items as it opens, like any other menu.
*/
- (CPMenu)menuForEvent:(CPEvent)anEvent
 {
     var myMenu = [super menuForEvent:anEvent];

     if (_delegateRespondsToSelectorMask & kDelegateRespondsTo_textView_menu_forEvent_atIndex)
        myMenu = [_delegate textView:self menu:myMenu forEvent:anEvent atIndex:_selectionRange.location];

     return myMenu;
 }

- (void)_supportScrolling:(CPTimer)aTimer
{
    [self mouseDragged:[CPApp currentEvent]];
}

- (void)mouseDragged:(CPEvent)event
{
    if (![self isSelectable])
        return;

    if (_movingSelection)
        return;

    var oldRange = [self selectedRange],
        index = [self _characterIndexFromEvent:event];

    if (index > oldRange.location)
        _scrollingDownward = YES;

    if (index < CPMaxRange(oldRange))
        _scrollingDownward = NO;

    [self setSelectedRange:_MakeRangeFromAbs(index, _startTrackingLocation)
                  affinity:0
            stillSelecting:YES];

    [self scrollRangeToVisible:CPMakeRange(index, 0)];
}

// handle all the other methods from CPKeyBinding.j

- (void)mouseUp:(CPEvent)event
{
    _movingSelection = nil;

    // will post CPTextViewDidChangeSelectionNotification
    _previousSelectionGranularity = [self selectionGranularity];
    [self setSelectionGranularity:CPSelectByCharacter];
    [self setSelectedRange:[self selectedRange] affinity:0 stillSelecting:NO];
    _mouseDownOldSelection = nil;

    if (_scrollingTimer)
    {
        [_scrollingTimer invalidate];
        _scrollingTimer = nil;
    }
}

/* @ignore
    Returns the index of the character whose position on screen stands for aLocation. That is the character
    at aLocation. At the end of the text, and anywhere in text that is not laid out, it is the last character
    that is laid out, and the insertion point stands after it.

    2026-12-24: Problem: in text after the maximum number of lines of the text container, the insertion point
    stood in the upper left corner of the text view, and the last line was not scrolled into view. Down went
    to the end of the whole text, and Up did nothing. Cause: a character that is not laid out has an empty
    rectangle at the origin, which was used as its position.
*/
- (int)_indexOfLaidOutCharacterAtLocation:(int)aLocation
{
    return MAX(0, MIN(aLocation, [self _endOfLaidOutText] - 1));
}

/* @ignore
    Returns the location after the last character that has a line. Text without a line comes after the maximum
    number of lines of the last text container. Text whose layout is invalid is laid out first, which the
    method of the layout manager does not do.
*/
- (int)_endOfLaidOutText
{
    [_layoutManager ensureLayoutForTextContainer:_textContainer];

    return [_layoutManager firstUnlaidCharacterIndex];
}

/* @ignore
    Returns the column that Up or Down goes to. Successive commands keep the column of the first one, also with
    Shift. The first one takes the column of aLocation.
*/
- (float)_columnForMovingFromLocation:(int)aLocation
{
    return _stickyXLocation === nil ? [self _columnOfLocation:aLocation] : _stickyXLocation;
}

/* @ignore
    Returns the column of aLocation: the distance of the insertion point from the left edge of the text
    container.

    2026-12-25: Problem: from the start of a line that was indented and centered or right-aligned, Up and Down
    went to another column. From the end of the text they went one letter too far to the left, and from the empty
    last line Up went to the end of the line above. After typing in a text view with a text container inset, they
    went too far to the right. Cause: the column was the location of a character, which is relative to its line
    for some characters and to the text container for others, or it was taken from the insertion point, which
    includes the inset. At the end of the text the insertion point stands after the character that was used.
*/
- (float)_columnOfLocation:(int)aLocation
{
    if (![_layoutManager numberOfCharacters])
        return 0.0;

    if ([self _isOnEmptyLastLineAtLocation:aLocation])
        return CGRectGetMinX([self _insertionPointRectOnEmptyLastLine]);

    var range = CPMakeRange([self _indexOfLaidOutCharacterAtLocation:aLocation], 1),
        rect = [_layoutManager boundingRectForGlyphRange:range inTextContainer:_textContainer];

    return aLocation >= [self _endOfLaidOutText] ? CGRectGetMaxX(rect) : CGRectGetMinX(rect);
}

/* @ignore
    Returns the rectangle of the insertion point on the empty line after a final line break, in the coordinate
    system of the text container. Like text, the insertion point stands after the line fragment padding.
*/
- (CGRect)_insertionPointRectOnEmptyLastLine
{
    // Reading the rectangle of the empty line does not lay the text out.
    [_layoutManager ensureLayoutForTextContainer:_textContainer];

    var rect = [_layoutManager extraLineFragmentUsedRect];

    rect.origin.x += [_textContainer lineFragmentPadding];
    rect.size.width = 1.0;

    return rect;
}

/* @ignore
    Returns YES if aLocation is on the empty line after a final line break. This line has no characters. It
    does not exist if the last text container already has its maximum number of lines.
*/
- (BOOL)_isOnEmptyLastLineAtLocation:(int)aLocation
{
    var length = [_layoutManager numberOfCharacters];

    if (!length || aLocation < length || !_isNewlineCharacter([[_textStorage string] characterAtIndex:length - 1]))
        return NO;

    var lastContainer = [[_layoutManager textContainers] lastObject],
        maximumNumberOfLines = [lastContainer maximumNumberOfLines];

    return !maximumNumberOfLines || [_layoutManager _numberOfLinesInTextContainer:lastContainer] < maximumNumberOfLines;
}

/* @ignore
    Returns the location after the character at aLocation, or aLocation at the end of the text.

    2026-12-25: Problem: an emoji, or a letter with a separate accent, needed several presses of an arrow key to
    pass, and Delete left a broken character. Cause: each place in the text counted as a character, but such a
    character takes up several. This method and those below keep it whole.
*/
- (int)_locationAfterCharacterAtLocation:(int)aLocation
{
    if (aLocation >= [_layoutManager numberOfCharacters])
        return aLocation;

    return CPMaxRange([[_textStorage string] rangeOfComposedCharacterSequenceAtIndex:aLocation]);
}

/* @ignore
    Returns the location before the character that ends at aLocation, or 0 at the start of the text.
*/
- (int)_locationBeforeCharacterEndingAtLocation:(int)aLocation
{
    if (aLocation < 1)
        return 0;

    return [[_textStorage string] rangeOfComposedCharacterSequenceAtIndex:aLocation - 1].location;
}

/* @ignore
    Returns where the Delete key begins to delete from aLocation. That is the start of the character before it.
    In the scripts from Armenian to Limbu, among them Hebrew, Arabic, Hindi and Thai, a character is typed mark
    by mark, and Delete removes only the last mark. Korean letters are in this range, but make up one syllable.
    Apple has these rules in CFString.c, under kCFStringBackwardDeletionCluster, and WebKit uses them.
*/
- (int)_startOfDeletionBeforeLocation:(int)aLocation
{
    var string = [_textStorage string],
        characterStart = [self _locationBeforeCharacterEndingAtLocation:aLocation];

    for (var location = aLocation - 1; location > characterStart; location--)
    {
        var code = string.charCodeAt(location);

        if (code >= 0x0530 && code < 0x1950 && !(code >= 0x1100 && code < 0x1200))
            return location;
    }

    return characterStart;
}

/* @ignore
    Returns aRange extended to whole characters. An insertion point inside a character moves to its start.
*/
- (CPRange)_rangeOfWholeCharactersInRange:(CPRange)aRange
{
    // At the end of the text, or without a text, there is no character to look at.
    if (aRange.location >= [_layoutManager numberOfCharacters])
        return CPMakeRange(aRange.location, 0);

    var range = [[_textStorage string] rangeOfComposedCharacterSequencesForRange:aRange];

    return aRange.length ? range : CPMakeRange(range.location, 0);
}

/* @ignore
    Returns the location on the line below aLocation that is nearest to aColumn, or the end of the
    text that is laid out if there is no line below.
*/
- (int)_locationBelowLocation:(int)aLocation atColumn:(float)aColumn
{
    var textEnd = [self _endOfLaidOutText];

    if (aLocation >= textEnd)
        return aLocation;

    var nextLine = CPMaxRange([[_layoutManager _lineFragmentForLocation:aLocation] range]);

    return nextLine < textEnd ? [self _locationAtColumn:aColumn onLineOfCharacterAtIndex:nextLine] : textEnd;
}

/* @ignore
    Returns the location on the line of the character at anIndex that is nearest to aColumn.

    2026-12-25: Problem: in text with line spacing, the Down arrow key went to the end of the text. Cause: the
    next line was expected 2 points below the line. The layout manager knows where each line is.

    2026-12-25: Problem: if the line above was wrapped and shorter, the Up arrow key went to the start of the
    line that it came from, and stayed there. Down passed over such a line. Cause: the place after a wrapped
    line is shown at the start of the next line. The insertion point now stays before the last character of the
    line, as it does with the command for the right end of the line.

    2026-12-25: Problem: Up and Down did not return to the left edge of a text container without line fragment
    padding. Cause: column 0 counted as no column.
*/
- (int)_locationAtColumn:(float)aColumn onLineOfCharacterAtIndex:(int)anIndex
{
    var fraction = [],
        lineRect = [_layoutManager lineFragmentRectForGlyphAtIndex:anIndex effectiveRange:nil],
        point = CGPointMake(aColumn, CGRectGetMinY(lineRect)),
        container = [_layoutManager textContainerForGlyphAtIndex:anIndex effectiveRange:nil],
        location = [_layoutManager glyphIndexForPoint:point inTextContainer:container fractionOfDistanceThroughGlyph:fraction];

    if (fraction[0] <= 0.5)
        return location;

    var locationAfter = [self _locationAfterCharacterAtLocation:location],
        lineEnd = CPMaxRange([[_layoutManager _lineFragmentForLocation:anIndex] range]);

    return locationAfter === lineEnd && lineEnd < [self _endOfLaidOutText] ? location : locationAfter;
}

- (void)moveDown:(id)sender
{
    if (![self isSelectable])
        return;

    var column = [self _columnForMovingFromLocation:_selectionRange.location],
        location = [self _locationBelowLocation:CPMaxRange(_selectionRange) atColumn:column];

    [self _performSelectionFixupForRange:CPMakeRange(location, 0)];
    _stickyXLocation = column;
    [self scrollRangeToVisible:CPMakeRange(location, 0)];
}

- (void)moveDownAndModifySelection:(id)sender
{
    if (![self isSelectable])
        return;

    var fixedEnd = [self _fixedSelectionEndForDirection:1],
        movingEnd = [self _movingSelectionEndForDirection:1],
        column = [self _columnForMovingFromLocation:movingEnd],
        location = [self _locationBelowLocation:movingEnd atColumn:column];

    [self _selectFromFixedEnd:fixedEnd toMovingEnd:location];
    _stickyXLocation = column;
    [self scrollRangeToVisible:CPMakeRange(location, 0)];
}

/* @ignore
    Returns the location on the line above aLocation that is nearest to aColumn, or
    \c CPNotFound if there is no line above.
*/
- (int)_locationAboveLocation:(int)aLocation atColumn:(float)aColumn
{
    var lineStart = [self _startOfLineAtLocation:aLocation];

    return lineStart > 0 ? [self _locationAtColumn:aColumn onLineOfCharacterAtIndex:lineStart - 1] : CPNotFound;
}

- (void)moveUp:(id)sender
{
    if (![self isSelectable])
        return;

    var column = [self _columnForMovingFromLocation:_selectionRange.location],
        location = [self _locationAboveLocation:_selectionRange.location atColumn:column];

    if (location === CPNotFound)
        return;

    [self _performSelectionFixupForRange:CPMakeRange(location, 0)];
    _stickyXLocation = column;
    [self scrollRangeToVisible:CPMakeRange(location, 0)];
}

- (void)moveUpAndModifySelection:(id)sender
{
    if (![self isSelectable])
        return;

    var fixedEnd = [self _fixedSelectionEndForDirection:-1],
        movingEnd = [self _movingSelectionEndForDirection:-1],
        column = [self _columnForMovingFromLocation:movingEnd],
        location = [self _locationAboveLocation:movingEnd atColumn:column];

    if (location === CPNotFound)
        return;

    [self _selectFromFixedEnd:fixedEnd toMovingEnd:location];
    _stickyXLocation = column;
    [self scrollRangeToVisible:CPMakeRange(location, 0)];
}

- (void)_performSelectionFixupForRange:(CPRange)aSel
{
    aSel.location = MAX(0, aSel.location);

    if (CPMaxRange(aSel) > [_layoutManager numberOfCharacters])
        aSel = CPMakeRange([_layoutManager numberOfCharacters], 0);

    [self setSelectedRange:aSel];
}

/* @ignore
    Returns the end of the selection that stays while a Shift command moves the other end.

    A selection made with the pointer, with Select All or in code has no such end yet. The first
    command then keeps the end away from aDirection, which is 1 for forward and -1 for backward.
    WebKit has the same rule for the Mac, see FrameSelection::willBeModified and bug 25451.

    2026-12-23: Problem: Shift commands extended the selection from an unrelated place, and after
    Undo the command that deletes a word deleted other text. Cause: the end that stays was stored
    as a place in the text, and only some of the methods that change the selection updated it.
    Now each new selection starts without a direction.
*/
- (int)_fixedSelectionEndForDirection:(int)aDirection
{
    return (_selectionDirection || aDirection) > 0 ? _selectionRange.location : CPMaxRange(_selectionRange);
}

/* @ignore
    Returns the end of the selection that a Shift command moves, see
    -_fixedSelectionEndForDirection:.
*/
- (int)_movingSelectionEndForDirection:(int)aDirection
{
    return (_selectionDirection || aDirection) > 0 ? CPMaxRange(_selectionRange) : _selectionRange.location;
}

/* @ignore
    Selects the text between two locations. Shift commands then move the second one.
*/
- (void)_selectFromFixedEnd:(int)aFixedEnd toMovingEnd:(int)aMovingEnd
{
    var movingEnd = MIN(MAX(0, aMovingEnd), [_layoutManager numberOfCharacters]);

    [self _performSelectionFixupForRange:_MakeRangeFromAbs(aFixedEnd, movingEnd)];

    if (movingEnd !== aFixedEnd)
        _selectionDirection = movingEnd > aFixedEnd ? 1 : -1;
}

/* @ignore
    Extends the selection to aLocation, the start or end of a line, of a paragraph or of the
    text. As in NSTextView, the selection only grows, whichever end stayed before. Shift commands
    then move the end in aDirection.
*/
- (void)_growSelectionToLocation:(int)aLocation direction:(int)aDirection
{
    [self _performSelectionFixupForRange:CPUnionRange(CPMakeRange(aLocation, 0), _selectionRange)];
    _selectionDirection = aDirection;
}

/* @ignore
    Returns the start of the line at aLocation. In text that is not laid out, that is the start of the last
    line, where the insertion point is shown.
*/
- (int)_startOfLineAtLocation:(int)aLocation
{
    if ([self _isOnEmptyLastLineAtLocation:aLocation])
        return [_layoutManager numberOfCharacters];

    var fragment = [_layoutManager _lineFragmentForLocation:[self _indexOfLaidOutCharacterAtLocation:aLocation]];

    return fragment ? [fragment range].location : aLocation;
}

/* @ignore
    Returns the end of the line at aLocation, before its line break if it has one. In text that is not laid
    out, that is aLocation.

    2026-12-24: Problem: in text after the maximum number of lines, the command that deletes to the end of the
    line deleted the text before the insertion point. Cause: the end of the last line was returned, which is
    before aLocation.
*/
- (int)_endOfLineAtLocation:(int)aLocation
{
    if (aLocation >= [self _endOfLaidOutText])
        return MIN(aLocation, [_layoutManager numberOfCharacters]);

    var fragment = [_layoutManager _lineFragmentForLocation:aLocation],
        end = fragment ? CPMaxRange([fragment range]) : aLocation;

    return end > aLocation && _isNewlineCharacter([[_textStorage string] characterAtIndex:end - 1]) ? end - 1 : end;
}

/* @ignore
    Returns the end of the paragraph at aLocation, before its line break if it has one.
*/
- (int)_endOfParagraphAtLocation:(int)aLocation
{
    var end = CPMaxRange([_textStorage _paragraphRangeForIndex:aLocation]);

    return end > aLocation && _isNewlineCharacter([[_textStorage string] characterAtIndex:end - 1]) ? end - 1 : end;
}

/* @ignore
    Returns YES if the character at anIndex belongs to a word.
*/
- (BOOL)_isWordCharacterAtIndex:(int)anIndex
{
    var string = [_textStorage string],
        previousCharacter = anIndex > 0 ? string.charAt(anIndex - 1) : " ";

    // The expression looks at the second of two characters, and the first can't be a line break.
    if (_isNewlineCharacter(previousCharacter))
        previousCharacter = " ";

    return [[self class] _wordBoundaryRegex].test(previousCharacter + string.charAt(anIndex));
}

/* @ignore
    Returns the end of the next word after aLocation if aDirection is 1, or the start of the word
    before it if aDirection is -1. In the middle of a word, that is the end or start of this word.

    2026-12-23: Problem: with one letter of a word left, the commands that move or delete to the
    end of the word went to the end of the next word. Cause: they looked at the character after the
    next one.
*/
- (int)_locationOfWordFromLocation:(int)aLocation direction:(int)aDirection
{
    var length = [_layoutManager numberOfCharacters],
        location = aLocation;

    if (aDirection > 0)
    {
        while (location < length && ![self _isWordCharacterAtIndex:location])
            location++;

        while (location < length && [self _isWordCharacterAtIndex:location])
            location++;
    }
    else
    {
        while (location > 0 && ![self _isWordCharacterAtIndex:location - 1])
            location--;

        while (location > 0 && [self _isWordCharacterAtIndex:location - 1])
            location--;
    }

    return location;
}

- (unsigned)_calculateMoveSelectionFromRange:(CPRange)aRange intoDirection:(int)move granularity:(CPSelectionGranularity)granularity
{
    if (granularity === CPSelectByWord)
        return [self _locationOfWordFromLocation:(move > 0 ? CPMaxRange(aRange) : aRange.location) direction:move];

    var inWord = [self _isCharacterAtIndex:(move > 0 ? CPMaxRange(aRange) : aRange.location) + move granularity:granularity],
        aSel = [self selectionRangeForProposedRange:CPMakeRange((move > 0 ? CPMaxRange(aRange) : aRange.location) + move, 0) granularity:granularity],
        bSel = [self selectionRangeForProposedRange:CPMakeRange((move > 0 ? CPMaxRange(aSel) : aSel.location) + move, 0) granularity:granularity];

    return move > 0 ? CPMaxRange(inWord? aSel:bSel) : (inWord? aSel:bSel).location;
}

- (void)_moveSelectionIntoDirection:(int)move granularity:(CPSelectionGranularity)granularity
{
    var pos = [self _calculateMoveSelectionFromRange:_selectionRange intoDirection:move granularity:granularity];

    [self _performSelectionFixupForRange:CPMakeRange(pos, 0)];
}

- (void)_extendSelectionIntoDirection:(int)move granularity:(CPSelectionGranularity)granularity
{
    var fixedEnd = [self _fixedSelectionEndForDirection:move],
        movingEnd = [self _movingSelectionEndForDirection:move],
        newEnd;

    if (granularity === CPSelectByCharacter)
        newEnd = move > 0 ? [self _locationAfterCharacterAtLocation:movingEnd] : [self _locationBeforeCharacterEndingAtLocation:movingEnd];
    else
    {
        newEnd = [self _calculateMoveSelectionFromRange:CPMakeRange(movingEnd, 0) intoDirection:move granularity:granularity];

        // As on the Mac, a word or paragraph that reaches past the fixed end stops there, see FrameSelection::modify in WebKit.
        if ((movingEnd < fixedEnd && newEnd > fixedEnd) || (movingEnd > fixedEnd && newEnd < fixedEnd))
            newEnd = fixedEnd;
    }

    [self _selectFromFixedEnd:fixedEnd toMovingEnd:newEnd];
}

- (void)moveLeftAndModifySelection:(id)sender
{
    if ([self isSelectable])
    {
       [self _extendSelectionIntoDirection:-1 granularity:CPSelectByCharacter];
       [self scrollRangeToVisible:_selectionRange];
    }
}

- (void)moveBackward:(id)sender
{
    [self moveLeft:sender];
}

- (void)moveBackwardAndModifySelection:(id)sender
{
    [self moveLeftAndModifySelection:sender];
}

- (void)moveRightAndModifySelection:(id)sender
{
    if ([self isSelectable])
       [self _extendSelectionIntoDirection:1 granularity:CPSelectByCharacter];
}

- (void)moveLeft:(id)sender
{
    if ([self isSelectable])
    {
        var location = _selectionRange.length ? _selectionRange.location : [self _locationBeforeCharacterEndingAtLocation:_selectionRange.location];

        [self _performSelectionFixupForRange:CPMakeRange(location, 0)];
        [self scrollRangeToVisible:_selectionRange];
    }
}

- (void)moveToEndOfParagraph:(id)sender
{
    if (![self isSelectable])
        return;

    if (!_isNewlineCharacter([[_textStorage string] characterAtIndex:_selectionRange.location]))
       [self _moveSelectionIntoDirection:1 granularity:CPSelectByParagraph];

    if (_isNewlineCharacter([[_textStorage string] characterAtIndex:MAX(0, _selectionRange.location - 1)]))
       [self moveLeft:sender];
}

- (void)moveToEndOfParagraphAndModifySelection:(id)sender
{
    if ([self isSelectable])
        [self _growSelectionToLocation:[self _endOfParagraphAtLocation:CPMaxRange(_selectionRange)] direction:1];
}

- (void)moveParagraphForwardAndModifySelection:(id)sender
{
    if ([self isSelectable])
       [self _extendSelectionIntoDirection:1 granularity:CPSelectByParagraph];
}

- (void)moveParagraphForward:(id)sender
{
    if ([self isSelectable])
       [self _moveSelectionIntoDirection:1 granularity:CPSelectByParagraph];
}

- (void)moveWordBackwardAndModifySelection:(id)sender
{
    [self moveWordLeftAndModifySelection:sender];
}

- (void)moveWordBackward:(id)sender
{
    [self moveWordLeft:sender];
}

- (void)moveWordForwardAndModifySelection:(id)sender
{
    [self moveWordRightAndModifySelection:sender];
}

- (void)moveWordForward:(id)sender
{
    [self moveWordRight:sender];
}

- (void)moveToBeginningOfDocument:(id)sender
{
    if ([self isSelectable])
        [self _performSelectionFixupForRange:CPMakeRange(0, 0)];
}

- (void)moveToBeginningOfDocumentAndModifySelection:(id)sender
{
    if ([self isSelectable])
        [self _growSelectionToLocation:0 direction:-1];
}

- (void)moveToEndOfDocument:(id)sender
{
    if ([self isSelectable])
        [self _performSelectionFixupForRange:CPMakeRange([_layoutManager numberOfCharacters], 0)];
}

- (void)moveToEndOfDocumentAndModifySelection:(id)sender
{
    if ([self isSelectable])
        [self _growSelectionToLocation:[_layoutManager numberOfCharacters] direction:1];
}

- (void)moveWordRight:(id)sender
{
    if ([self isSelectable])
        [self _moveSelectionIntoDirection:1 granularity:CPSelectByWord];
}

- (void)moveToBeginningOfParagraph:(id)sender
{
    if (![self isSelectable])
        return;

    if (!_isNewlineCharacter([[_textStorage string] characterAtIndex:MAX(0, _selectionRange.location - 1)]))
        [self _moveSelectionIntoDirection:-1 granularity:CPSelectByParagraph];
}

- (void)moveToBeginningOfParagraphAndModifySelection:(id)sender
{
    if ([self isSelectable])
        [self _growSelectionToLocation:[_textStorage _paragraphRangeForIndex:_selectionRange.location].location direction:-1];
}

- (void)moveParagraphBackward:(id)sender
{
    if ([self isSelectable])
        [self _moveSelectionIntoDirection:-1 granularity:CPSelectByParagraph];
}

- (void)moveParagraphBackwardAndModifySelection:(id)sender
{
    if ([self isSelectable])
       [self _extendSelectionIntoDirection:-1 granularity:CPSelectByParagraph];
}

- (void)moveWordRightAndModifySelection:(id)sender
{
    if ([self isSelectable])
         [self _extendSelectionIntoDirection:+1 granularity:CPSelectByWord];
}

/* @ignore
    Deletes the text between the insertion point and aLocation. If text is selected, only that is
    deleted, as NSTextSelectionNavigation.h describes for deletions.

    2026-12-23: Problem: the commands that delete a word, or up to the end of a line or paragraph,
    deleted other text than they should: the character before the insertion point at the end of
    the text, or the space next to a selected word. Cause: they extended the selection and then
    sent Backspace, which deletes one character when nothing is selected. The delegate was also
    told of that selection, and it stayed if the delegate refused the deletion.
*/
- (void)_deleteToLocation:(int)aLocation
{
    if (![self isSelectable] || ![self isEditable])
        return;

    if (_selectionRange.length)
    {
        [self deleteBackward:self];
        return;
    }

    var range = [self _rangeOfWholeCharactersInRange:_MakeRangeFromAbs(_selectionRange.location, aLocation)];

    // Undo selects the text that it brings back.
    [self _deleteForRange:range selectionRangeAfterUndo:range];
}

/* @ignore
    Deletes the text up to anEnd, the end of the line or paragraph, or the line break if the
    insertion point is already there. WebKit describes this in EditorCommand.cpp.
*/
- (void)_deleteToEnd:(int)anEnd
{
    var isAtEnd = anEnd === _selectionRange.location && anEnd < [_layoutManager numberOfCharacters];

    [self _deleteToLocation:isAtEnd ? anEnd + 1 : anEnd];
}

- (void)deleteToEndOfParagraph:(id)sender
{
    [self _deleteToEnd:[self _endOfParagraphAtLocation:_selectionRange.location]];
}

- (void)deleteToBeginningOfParagraph:(id)sender
{
    [self _deleteToLocation:[_textStorage _paragraphRangeForIndex:_selectionRange.location].location];
}

- (void)deleteToBeginningOfLine:(id)sender
{
    [self _deleteToLocation:[self _startOfLineAtLocation:_selectionRange.location]];
}

- (void)deleteToEndOfLine:(id)sender
{
    [self _deleteToEnd:[self _endOfLineAtLocation:_selectionRange.location]];
}

- (void)deleteWordBackward:(id)sender
{
    [self _deleteToLocation:[self _locationOfWordFromLocation:_selectionRange.location direction:-1]];
}

- (void)deleteWordForward:(id)sender
{
    [self _deleteToLocation:[self _locationOfWordFromLocation:_selectionRange.location direction:1]];
}

- (void)moveToLeftEndOfLine:(id)sender byExtending:(BOOL)flag
{
    if (![self isSelectable])
        return;

    var location = [self _startOfLineAtLocation:_selectionRange.location];

    if (flag)
        [self _growSelectionToLocation:location direction:_selectionDirection || -1];
    else
        [self _performSelectionFixupForRange:CPMakeRange(location, 0)];
}

- (void)moveToLeftEndOfLine:(id)sender
{
    [self moveToLeftEndOfLine:sender byExtending:NO];
}

- (void)moveToLeftEndOfLineAndModifySelection:(id)sender
{
    [self moveToLeftEndOfLine:sender byExtending:YES];
}

- (void)moveToRightEndOfLine:(id)sender byExtending:(BOOL)flag
{
    if (![self isSelectable])
        return;

    var start = flag ? CPMaxRange(_selectionRange) : _selectionRange.location,
        location = [self _endOfLineAtLocation:start];

    // FIXME: The place after a line that is wrapped is shown at the start of the next line, so stay before its last character.
    if ([self _startOfLineAtLocation:location] > start)
        location--;

    if (flag)
        [self _growSelectionToLocation:location direction:_selectionDirection || 1];
    else
        [self _performSelectionFixupForRange:CPMakeRange(location, 0)];
}

- (void)moveToRightEndOfLine:(id)sender
{
    [self moveToRightEndOfLine:sender byExtending:NO];
}

- (void)moveToRightEndOfLineAndModifySelection:(id)sender
{
    [self moveToRightEndOfLine:sender byExtending:YES];
}

- (void)moveWordLeftAndModifySelection:(id)sender
{
    if ([self isSelectable])
        [self _extendSelectionIntoDirection:-1 granularity:CPSelectByWord];
}

- (void)moveWordLeft:(id)sender
{
    if ([self isSelectable])
        [self _moveSelectionIntoDirection:-1 granularity:CPSelectByWord];
}

- (void)moveRight:(id)sender
{
    if ([self isSelectable])
    {
        var location = _selectionRange.length ? CPMaxRange(_selectionRange) : [self _locationAfterCharacterAtLocation:_selectionRange.location];

        [self _performSelectionFixupForRange:CPMakeRange(location, 0)];
        [self scrollRangeToVisible:_selectionRange];
    }
}

- (void)_deleteForRange:(CPRange)changedRange
{
    [self _deleteForRange:changedRange selectionRangeAfterUndo:_selectionRange];
}

- (void)_deleteForRange:(CPRange)changedRange selectionRangeAfterUndo:(CPRange)aSelectionRange
{
    /*
        2026-12-23: Problem: Backspace at the start of the text, or forward delete at its end,
        cleared what could be redone. Cause: a deletion of nothing was registered for undo and
        announced as a change.
    */
    if (!changedRange.length)
        return;

    if (![self _didBeginEditing] || ![self shouldChangeTextInRange:changedRange replacementString:@""])
        return;

    changedRange = CPIntersectionRange(CPMakeRange(0, [_layoutManager numberOfCharacters]), changedRange);

    [self _registerUndoOfReplacingRange:changedRange
                   withAttributedString:[[CPAttributedString alloc] initWithString:@""]
                         selectionRange:aSelectionRange];

    [self willChangeValueForKey:@"objectValue"];
    [_textStorage deleteCharactersInRange:CPMakeRangeCopy(changedRange)];
    [self didChangeValueForKey:@"objectValue"];
    [self _continuouslyReverseSetBinding];

    [self setSelectedRange:CPMakeRange(changedRange.location, 0)];
    [self _updateTextListMarkersAroundRange:CPMakeRange(changedRange.location, 0)];
    [self didChangeText];
    [self sizeToFit];
    [self scrollRangeToVisible:CPMakeRange(changedRange.location, 0)];
}

- (void)cancelOperation:(id)sender
{
    [_CPNativeInputManager cancelCurrentInputSessionIfNeeded];  // handle ESC during native input
}

- (void)deleteBackward:(id)sender handleSmart:(BOOL)handleSmart
{
    var changedRange;

    if (CPEmptyRange(_selectionRange) && _selectionRange.location > 0)
        changedRange = _MakeRangeFromAbs([self _startOfDeletionBeforeLocation:_selectionRange.location], _selectionRange.location);
    else
        changedRange = _selectionRange;

    // smart delete
    if (handleSmart &&
        changedRange.location > 0 && _isWhitespaceCharacter([[_textStorage string] characterAtIndex:_selectionRange.location - 1]) &&
        changedRange.location < [[self string] length] && _isWhitespaceCharacter([[_textStorage string] characterAtIndex:CPMaxRange(changedRange)]))
        changedRange.length++;

    [self _deleteForRange:changedRange];
}

- (void)deleteBackward:(id)sender
{
    if ([self _deleteBackwardInTextList])
        return;

    [self deleteBackward:self handleSmart:[self _shouldUseSmartPasting] && _selectionRange.length > 0];
}

- (void)deleteForward:(id)sender
{
    var changedRange;

    if (CPEmptyRange(_selectionRange) && _selectionRange.location < [_layoutManager numberOfCharacters])
        changedRange = _MakeRangeFromAbs(_selectionRange.location, [self _locationAfterCharacterAtLocation:_selectionRange.location]);
    else
        changedRange = _selectionRange;

    [self _deleteForRange:changedRange];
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

- (void)insertLineBreak:(id)sender
{
    [self insertText:@"\n"];
    // make sure that the return key is "swallowed" and the default button not triggered as is the case in cocoa
    [[self window] _temporarilyDisableKeyEquivalentForDefaultButton];
}

- (void)insertTab:(id)sender
{
    if ([self _insertTabInTextList])
        return;

    [self insertText:@"\t"];
}

/*!
    Shift-Tab in a list item returns the item to the enclosing list. Elsewhere it moves to the
    previous key view.
    @param sender the object requesting this
*/
- (void)insertBacktab:(id)sender
{
    if ([self _insertBacktabInTextList])
        return;

    [[self window] selectPreviousKeyView:self];
}

/*
    @ignore
    As in Cocoa, an editable text view takes the Tab key and inserts a tab character.
    Control-Tab still moves to the next key view.
*/
- (BOOL)_wantsTabKey
{
    return [self isEditable];
}

- (void)insertTabIgnoringFieldEditor:(id)sender
{
    [self insertTab:sender];
}

- (void)insertNewlineIgnoringFieldEditor:(id)sender
{
    [self insertLineBreak:sender];
}

- (void)insertNewline:(id)sender
{
    if ([self _insertNewlineInTextList])
    {
        [[self window] _temporarilyDisableKeyEquivalentForDefaultButton];
        return;
    }

    [self insertLineBreak:sender];
}

- (void)_enrichEssentialTypingAttributes:(CPDictionary)attributes
{
    if (![attributes containsKey:CPFontAttributeName])
        [attributes setObject:[self font] forKey:CPFontAttributeName];

    if (![attributes containsKey:CPForegroundColorAttributeName])
        [attributes setObject:[self textColor] forKey:CPForegroundColorAttributeName];
}

- (void)setTypingAttributes:(CPDictionary)attributes
{
    if (!attributes)
        attributes = [CPDictionary dictionary];

    if ([self _delegateRespondsToShouldChangeTypingAttributesToAttributes])
    {
        /*
            2026-12-23: Problem: with a delegate that returns the attributes it is given, changing
            the typing attributes could change text elsewhere. Cause: the attributes at the
            selection are the text's own dictionary, and it was kept. In canonical AppKit the
            typing attributes are a copy, see NSTextView.h.
        */
        _typingAttributes = [[self _sendDelegateShouldChangeTypingAttributes:_typingAttributes toAttributes:[attributes copy]] copy];
    }
    else
    {
        _typingAttributes = [attributes copy];

        [self _enrichEssentialTypingAttributes:_typingAttributes];
    }

    // SYNCHRONIZE ACTIVE PARAGRAPH MARKERS ON TYPING ATTRIBUTES CHANGE
    [self updateRuler];
    [self updateFontPanel];

    // Synchronize CPColorPanel if text view is active
    if ([self _isFirstResponder])
    {
        var currentTextColor = [_typingAttributes objectForKey:CPForegroundColorAttributeName] || [self textColor] || [CPColor blackColor];
        [[CPColorPanel sharedColorPanel] setColor:currentTextColor];
    }

    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextViewDidChangeTypingAttributesNotification object:self];

    // We always clear the saved selection range from the last mouse down event here.
    // This is normally done in mouseUp: but this is if that event was never sent.
    _mouseDownOldSelection = nil;
}

- (CPDictionary)_attributesForFontPanel
{
    // The font panel shows the font that typing would use: that of the first selected character,
    // or of the character before the insertion point.
    var attributes = [[self _typingAttributesForSelectionRange:_selectionRange] mutableCopy];

    [self _enrichEssentialTypingAttributes:attributes];

    return attributes;
}

- (void)delete:(id)sender
{
    [self deleteBackward:sender];
}


// MARK: -
// MARK: Font methods

- (CPFont)font
{
    return _font || [CPFont systemFontOfSize:12.0];
}

- (void)setFont:(CPFont)font
{
    _font = font;

    var length = [_layoutManager numberOfCharacters];

    if (length)
    {
        [_textStorage addAttribute:CPFontAttributeName value:_font range:CPMakeRange(0, length)];
        [_textStorage setFont:_font];
        [self scrollRangeToVisible:CPMakeRange(length, 0)];
    }

    [self updateFontPanel];
}

- (void)setFont:(CPFont)font range:(CPRange)range
{
    [self _setFont:font range:range];
    [self updateFontPanel];
}

/*
    Sets the font without reporting it to the font manager. -changeFont: uses this method, because the font
    manager records the new font itself, see -setSelectedFont:isMultiple: in Apple's documentation.
*/
- (void)_setFont:(CPFont)font range:(CPRange)range
{
    if (![self isRichText])
    {
        _font = font;
        [_textStorage setFont:_font];
    }

    var currentAttributes = [_textStorage attributesAtIndex:range.location effectiveRange:nil] || _typingAttributes;

    [[[self _registeringUndoManager] prepareWithInvocationTarget:self]
                                                      setFont:[currentAttributes objectForKey:CPFontAttributeName] || [self font]
                                                        range:CPMakeRangeCopy(range)];

    [_textStorage addAttribute:CPFontAttributeName value:font range:CPMakeRangeCopy(range)];
}

/*!
    Reports the font of the selected text, or of the text typed next when nothing is selected, to the font
    manager. The Font menu shows it. The text view sends itself this message when it becomes the first
    responder and when its selection or the font there changes. The method does nothing if the text view is
    not the first responder, or if it does not use the font panel.

    2026-12-26: Problem: the Font menu did not know the font of the selected text. Cause: the text view
    reported its font only when it became the first responder, and then the font of the view, not that of the
    selection.
*/
- (void)updateFontPanel
{
    if (!_usesFontPanel || ![self _isFirstResponder])
        return;

    var fontRange = CPMakeRange(0, 0);

    if (_selectionRange.length)
        [_textStorage attribute:CPFontAttributeName
                        atIndex:_selectionRange.location
          longestEffectiveRange:fontRange
                        inRange:_selectionRange];

    [[CPFontManager sharedFontManager] setSelectedFont:[self _fontAtSelectionStart] isMultiple:fontRange.length < _selectionRange.length];
}

- (void)changeFont:(id)sender
{
    // The user's choice does not change text that cannot be edited. See -changeColor:.
    if (![self isEditable])
        return;

    var currRange = CPMakeRange(_selectionRange.location, 0),
        oldFont,
        attributes,
        scrollRange = CPMakeRange(CPMaxRange(_selectionRange), 0),
        undoManager = [self _registeringUndoManager];

    [undoManager beginUndoGrouping];

    if ([self isRichText])
    {
        if (!CPEmptyRange(_selectionRange))
        {
            while (CPMaxRange(currRange) < CPMaxRange(_selectionRange))  // iterate all "runs"
            {
                attributes = [_textStorage attributesAtIndex:CPMaxRange(currRange)
                                       longestEffectiveRange:currRange
                                                     inRange:_selectionRange];
                oldFont = [attributes objectForKey:CPFontAttributeName] || [self font];

                [self _setFont:[sender convertFont:oldFont] range:currRange];
            }
        }
        else
        {
            // As in Cocoa, without a selection the change applies to the typing attributes, so
            // repeated changes, such as Bigger, build on each other.
            oldFont = [_typingAttributes objectForKey:CPFontAttributeName] || [self font];
            [_typingAttributes setObject:[sender convertFont:oldFont] forKey:CPFontAttributeName];
            [[CPNotificationCenter defaultCenter] postNotificationName:CPTextViewDidChangeTypingAttributesNotification object:self];
        }
    }
    else
    {
        var length = [_textStorage length];

        oldFont = [self font];
        [self _setFont:[sender convertFont:oldFont] range:CPMakeRange(0, length)];
        scrollRange = CPMakeRange(length, 0);
    }

    [undoManager endUndoGrouping];

    [self sizeToFit];
    [self setNeedsDisplay:YES];
    [self scrollRangeToVisible:scrollRange];
}


// MARK: -
// MARK: Color methods

/*!
    Gives the selected text the sender's color, or the text typed next when nothing is selected. The
    color panel sends this message when the user chooses a color. Text that cannot be edited keeps
    its color.
    @param sender the object with the color, usually the color panel
*/
- (void)changeColor:(id)sender
{
    /*
        2026-12-23: The color and font panels, and a color dropped on the text, changed text that
        cannot be edited. The methods that receive the user's choice did not check. The check is not
        in -setTextColor:range: and -setFont:range:, because an application may change such text.
    */
    if (![self isEditable])
        return;

    [self setTextColor:[sender color] range:_selectionRange];
}

- (void)setTextColor:(CPColor)aColor
{
    _textColor = [aColor copy];
    [self setTextColor:aColor range:CPMakeRange(0, [_layoutManager numberOfCharacters])];
    [_typingAttributes setObject:_textColor forKey:CPForegroundColorAttributeName];
}

- (void)setTextColor:(CPColor)aColor range:(CPRange)range
{
    var currentAttributes = [_textStorage attributesAtIndex:range.location effectiveRange:nil] || _typingAttributes;

    [[[self _registeringUndoManager] prepareWithInvocationTarget:self]
                                                 setTextColor:[currentAttributes objectForKey:CPForegroundColorAttributeName] || _textColor
                                                        range:CPMakeRangeCopy(range)];

    if (!CPEmptyRange(range))
    {
        if (aColor)
            [_textStorage addAttribute:CPForegroundColorAttributeName value:aColor range:CPMakeRangeCopy(range)];
        else
            [_textStorage removeAttribute:CPForegroundColorAttributeName range:CPMakeRangeCopy(range)];
    }
    else
        [_typingAttributes setObject:aColor forKey:CPForegroundColorAttributeName];

    [_layoutManager textStorage:_textStorage edited:0 range:CPMakeRangeCopy(range) changeInLength:0 invalidatedRange:CPMakeRangeCopy(range)];
}

// MARK: -
// MARK: Style & Alignment methods

/*
    Makes the selected text bold, or the text typed next when nothing is selected. When the
    text at the start of the selection is already bold, the bold is removed instead, as the
    Bold item of AppKit's Font menu does. The font manager sends -changeFont: to the first
    responder.

    2026-11-26: the method only added the trait, so bold text could not be made plain again.
*/
- (void)bold:(id)sender
{
    [[CPFontManager sharedFontManager] addFontTrait:[[self _fontAtSelectionStart] isBold] ? CPUnboldFontMask : CPBoldFontMask];
}

/*
    Makes the selected text italic, or removes the italic, as -bold: does for bold.

    2026-11-26: the method only added the trait, so italic text could not be made plain again.
*/
- (void)italic:(id)sender
{
    [[CPFontManager sharedFontManager] addFontTrait:[[self _fontAtSelectionStart] isItalic] ? CPUnitalicFontMask : CPItalicFontMask];
}

/*
    Returns the attributes of the text at the start of the selection, or of the text typed next when
    nothing is selected.
*/
- (CPDictionary)_attributesAtSelectionStart
{
    return _selectionRange.length ? [_textStorage attributesAtIndex:_selectionRange.location effectiveRange:nil] : _typingAttributes;
}

/*
    Returns the font of the text at the start of the selection, or of the text typed next when
    nothing is selected. Plain text has one font.
*/
- (CPFont)_fontAtSelectionStart
{
    if (![self isRichText])
        return [self font];

    return [[self _attributesAtSelectionStart] objectForKey:CPFontAttributeName] || [self font];
}

/*
    Returns whether the text at the start of the selection is underlined, or the text typed next when nothing
    is selected. It decides whether -underline: adds the underline or removes it, and whether the Underline
    item is checked.
*/
- (BOOL)_isUnderlinedAtSelectionStart
{
    return !![[[self _attributesAtSelectionStart] objectForKey:CPUnderlineStyleAttributeName] intValue];
}

// MARK: -
// MARK: Style methods

/*!
    Copies the character attributes at the start of the selection, or the typing attributes
    when nothing is selected, to the font pasteboard, so that Paste Style can apply them to
    other text. The attributes include the font, colours, underline and baseline. As in Cocoa,
    the paragraph style is not included: Copy Ruler copies it.
    @param aSender the object requesting this
*/
- (@action)copyFont:(id)aSender
{
    var attributes = _selectionRange.length ? [_textStorage attributesAtIndex:_selectionRange.location effectiveRange:nil] : _typingAttributes,
        pasteboard = [CPPasteboard pasteboardWithName:CPFontPboard];

    [pasteboard declareTypes:[CPFontPboardType] owner:nil];
    [pasteboard setData:[CPKeyedArchiver archivedDataWithRootObject:[self _characterStyleFromAttributes:attributes]] forType:CPFontPboardType];
}

/*!
    Applies the character attributes on the font pasteboard to the selected text, or to the
    text typed next when nothing is selected. They replace the text's own character
    attributes. Each paragraph keeps its paragraph style.
    @param aSender the object requesting this
*/
- (@action)pasteFont:(id)aSender
{
    var data = [[CPPasteboard pasteboardWithName:CPFontPboard] dataForType:CPFontPboardType];

    if (!data)
        return;

    var characterStyle = [CPKeyedUnarchiver unarchiveObjectWithData:data],
        range = CPMakeRangeCopy(_selectionRange);

    if (!range.length)
    {
        var typingAttributes = [characterStyle mutableCopy],
            paragraphStyle = [_typingAttributes objectForKey:CPParagraphStyleAttributeName];

        if (paragraphStyle)
            [typingAttributes setObject:paragraphStyle forKey:CPParagraphStyleAttributeName];

        [self setTypingAttributes:typingAttributes];
        return;
    }

    if (![self _beginCharacterAttributeChangeInRange:range])
        return;

    // Each run keeps the attributes that are not part of a style: its paragraph style and, for an
    // attachment character, the attachment. The runs are one group, so that the text is not laid out
    // again for each of them.
    var location = range.location,
        end = CPMaxRange(range);

    [_textStorage beginEditing];

    while (location < end)
    {
        var effectiveRange = CPMakeRange(0, 0),
            runAttributes = [_textStorage attributesAtIndex:location effectiveRange:effectiveRange],
            runRange = CPIntersectionRange(effectiveRange, range),
            newAttributes = [characterStyle mutableCopy],
            keptKeys = [CPParagraphStyleAttributeName, CPAttachmentAttributeName, _CPAttachmentView, _CPAttachmentInvisible];

        if (!runRange.length)
            runRange = CPMakeRange(location, end - location);

        for (var i = 0; i < keptKeys.length; i++)
        {
            var value = [runAttributes objectForKey:keptKeys[i]];

            if (value)
                [newAttributes setObject:value forKey:keptKeys[i]];
        }

        [_textStorage setAttributes:newAttributes range:runRange];

        location = CPMaxRange(runRange);
    }

    [_textStorage endEditing];

    [self _endCharacterAttributeChangeInRange:range];
    [self updateFontPanel];
}

/* @ignore
    Returns a copy of someAttributes without the attributes that are not part of a character
    style: the paragraph style and the attachment.
*/
- (CPDictionary)_characterStyleFromAttributes:(CPDictionary)someAttributes
{
    var characterStyle = [someAttributes mutableCopy] || [CPDictionary dictionary];

    [characterStyle removeObjectForKey:CPParagraphStyleAttributeName];
    [characterStyle removeObjectForKey:CPAttachmentAttributeName];
    [characterStyle removeObjectForKey:_CPAttachmentView];
    [characterStyle removeObjectForKey:_CPAttachmentInvisible];

    return characterStyle;
}

// MARK: -
// MARK: Baseline methods

/*!
    Raises the superscript level of the selected text by one, or of the text typed next when
    nothing is selected. Each run of the selection keeps its own level, raised by one.
    @param aSender the object requesting this
*/
- (@action)superscript:(id)aSender
{
    [self _changeCharacterAttribute:CPSuperscriptAttributeName byAmount:1];
}

/*!
    Lowers the superscript level of the selected text by one, or of the text typed next when
    nothing is selected. A negative level is a subscript.
    @param aSender the object requesting this
*/
- (@action)subscript:(id)aSender
{
    [self _changeCharacterAttribute:CPSuperscriptAttributeName byAmount:-1];
}

/*!
    Removes the superscript level and the baseline offset of the selected text, or of the text
    typed next when nothing is selected.
    @param aSender the object requesting this
*/
- (@action)unscript:(id)aSender
{
    [self _removeCharacterAttributes:[CPSuperscriptAttributeName, CPBaselineOffsetAttributeName]];
}

/*!
    Raises the baseline of the selected text by one point, or of the text typed next when
    nothing is selected.
    @param aSender the object requesting this
*/
- (@action)raiseBaseline:(id)aSender
{
    [self _changeCharacterAttribute:CPBaselineOffsetAttributeName byAmount:1.0];
}

/*!
    Lowers the baseline of the selected text by one point, or of the text typed next when
    nothing is selected.
    @param aSender the object requesting this
*/
- (@action)lowerBaseline:(id)aSender
{
    [self _changeCharacterAttribute:CPBaselineOffsetAttributeName byAmount:-1.0];
}

/* @ignore
    Adds anAmount to a numeric character attribute, run by run across the selection, or in the
    typing attributes when nothing is selected. A value that reaches zero removes the attribute.
*/
- (void)_changeCharacterAttribute:(CPString)anAttributeName byAmount:(float)anAmount
{
    var range = CPMakeRangeCopy(_selectionRange);

    if (!range.length)
    {
        var newValue = ([_typingAttributes objectForKey:anAttributeName] || 0) + anAmount;

        if (newValue)
            [_typingAttributes setObject:newValue forKey:anAttributeName];
        else
            [_typingAttributes removeObjectForKey:anAttributeName];

        [[CPNotificationCenter defaultCenter] postNotificationName:CPTextViewDidChangeTypingAttributesNotification object:self];
        return;
    }

    if (![self _beginCharacterAttributeChangeInRange:range])
        return;

    var location = range.location,
        end = CPMaxRange(range);

    while (location < end)
    {
        var effectiveRange = CPMakeRange(0, 0),
            value = [_textStorage attribute:anAttributeName atIndex:location effectiveRange:effectiveRange] || 0,
            runRange = CPIntersectionRange(effectiveRange, range),
            newValue = value + anAmount;

        if (!runRange.length)
            runRange = CPMakeRange(location, end - location);

        if (newValue)
            [_textStorage addAttribute:anAttributeName value:newValue range:runRange];
        else
            [_textStorage removeAttribute:anAttributeName range:runRange];

        location = CPMaxRange(runRange);
    }

    [self _endCharacterAttributeChangeInRange:range];
}

/* @ignore
    Removes character attributes from the selection, or from the typing attributes when nothing
    is selected.
*/
- (void)_removeCharacterAttributes:(CPArray)attributeNames
{
    var range = CPMakeRangeCopy(_selectionRange);

    if (!range.length)
    {
        for (var i = 0; i < attributeNames.length; i++)
            [_typingAttributes removeObjectForKey:attributeNames[i]];

        [[CPNotificationCenter defaultCenter] postNotificationName:CPTextViewDidChangeTypingAttributesNotification object:self];
        return;
    }

    if (![self _beginCharacterAttributeChangeInRange:range])
        return;

    for (var i = 0; i < attributeNames.length; i++)
        [_textStorage removeAttribute:attributeNames[i] range:CPMakeRangeCopy(range)];

    [self _endCharacterAttributeChangeInRange:range];
}

/* @ignore
    Asks whether the change may happen, and registers undo for the attributes in aRange.
*/
- (BOOL)_beginCharacterAttributeChangeInRange:(CPRange)aRange
{
    if (![self isEditable] || ![self isRichText] || ![self shouldChangeTextInRange:aRange replacementString:nil])
        return NO;

    // Undo restores the text's previous attributes, and registers the reverse for redo.
    [[[self _registeringUndoManager] prepareWithInvocationTarget:self]
                _replaceCharactersInRange:CPMakeRangeCopy(aRange)
                     withAttributedString:[_textStorage attributedSubstringFromRange:CPMakeRangeCopy(aRange)]
                           selectionRange:CPMakeRangeCopy(_selectionRange)];

    return YES;
}

/* @ignore
    Lays the changed text out again and shows it.
*/
- (void)_endCharacterAttributeChangeInRange:(CPRange)aRange
{
    [_layoutManager textStorage:_textStorage edited:0 range:CPMakeRangeCopy(aRange) changeInLength:0 invalidatedRange:CPMakeRangeCopy(aRange)];
    [self sizeToFit];
    [self setNeedsDisplay:YES];
    [self didChangeText];
}

- (void)alignLeft:(id)sender
{
    [self _setAlignment:CPLeftTextAlignment];
}

- (void)alignCenter:(id)sender
{
    [self _setAlignment:CPCenterTextAlignment];
}

- (void)alignRight:(id)sender
{
    [self _setAlignment:CPRightTextAlignment];
}

- (void)alignJustified:(id)sender
{
    [self _setAlignment:CPJustifiedTextAlignment];
}

/* @ignore
    Aligns every paragraph that the selection touches, or the paragraph at the insertion point,
    and the text typed there next. Each paragraph keeps the rest of its own style.

    2026-12-23: Problem: with part of a paragraph selected, the command seemed to do nothing, and
    Undo could align other text. Cause: only the selected characters took the alignment, but a
    line is aligned by the last paragraph style in it. Undo aligned whatever was selected at that
    time. With only an insertion point, no existing text was aligned. In canonical AppKit the
    command changes whole paragraphs, see -rangeForUserParagraphAttributeChange.
*/
- (void)_setAlignment:(CPTextAlignment)anAlignment
{
    var paragraphsRange = [self _textListParagraphsRangeForRange:_selectionRange];

    if (![self _didBeginEditing] || ![self shouldChangeTextInRange:CPMakeRangeCopy(paragraphsRange) replacementString:nil])
        return;

    var typingStyle;

    if (paragraphsRange.length)
    {
        // Undo restores the paragraphs' previous attributes, and registers the reverse for redo.
        [[[self _registeringUndoManager] prepareWithInvocationTarget:self]
                    _replaceCharactersInRange:CPMakeRangeCopy(paragraphsRange)
                         withAttributedString:[_textStorage attributedSubstringFromRange:CPMakeRangeCopy(paragraphsRange)]
                               selectionRange:CPMakeRangeCopy(_selectionRange)];

        var location = paragraphsRange.location;

        // One edit for all paragraphs, so that the changes are not laid out one by one.
        [_textStorage beginEditing];

        while (location < CPMaxRange(paragraphsRange))
        {
            var paragraphRange = [_textStorage _paragraphRangeForIndex:location],
                oldStyle = [_textStorage attribute:CPParagraphStyleAttributeName atIndex:location effectiveRange:nil];

            [_textStorage addAttribute:CPParagraphStyleAttributeName value:[self _paragraphStyle:oldStyle withAlignment:anAlignment] range:CPMakeRangeCopy(paragraphRange)];

            location = CPMaxRange(paragraphRange);
        }

        [_textStorage endEditing];

        // Text typed next goes where the selection starts, in the first paragraph.
        typingStyle = [_textStorage attribute:CPParagraphStyleAttributeName atIndex:paragraphsRange.location effectiveRange:nil];
    }
    else
        // An empty last paragraph has no characters that could hold its style.
        typingStyle = [self _paragraphStyle:[_typingAttributes objectForKey:CPParagraphStyleAttributeName] withAlignment:anAlignment];

    [_typingAttributes setObject:typingStyle forKey:CPParagraphStyleAttributeName];
    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextViewDidChangeTypingAttributesNotification object:self];

    if (paragraphsRange.length)
        [self _endCharacterAttributeChangeInRange:paragraphsRange];
}

/* @ignore
    Returns a copy of aParagraphStyle, or of the default style for \c nil, with anAlignment.
*/
- (CPParagraphStyle)_paragraphStyle:(CPParagraphStyle)aParagraphStyle withAlignment:(CPTextAlignment)anAlignment
{
    var paragraphStyle = [(aParagraphStyle || [CPParagraphStyle defaultParagraphStyle]) mutableCopy];

    [paragraphStyle setAlignment:anAlignment];

    return paragraphStyle;
}

- (void)underline:(id)sender
{
    if (![self _didBeginEditing] || ![self shouldChangeTextInRange:_selectionRange replacementString:nil])
        return;

    var isUnderlined = [self _isUnderlinedAtSelectionStart];

    if (!CPEmptyRange(_selectionRange))
    {
        if (isUnderlined)
            [_textStorage removeAttribute:CPUnderlineStyleAttributeName range:_selectionRange];
        else
            [_textStorage addAttribute:CPUnderlineStyleAttributeName value:CPUnderlineStyleSingle range:CPMakeRangeCopy(_selectionRange)];
    }
    else
        [_typingAttributes setObject:isUnderlined ? CPUnderlineStyleNone : CPUnderlineStyleSingle forKey:CPUnderlineStyleAttributeName];

    [_layoutManager textStorage:_textStorage edited:0 range:CPMakeRangeCopy(_selectionRange) changeInLength:0 invalidatedRange:CPMakeRangeCopy(_selectionRange)];
}

- (CPSelectionAffinity)selectionAffinity
{
    return 0;
}


- (void)replaceCharactersInRange:(CPRange)aRange withString:(CPString)aString
{
    [_textStorage replaceCharactersInRange:aRange withString:aString];
}

- (void)setConstrainedFrameSize:(CGSize)desiredSize
{
    [self setFrameSize:desiredSize];
}

- (void)sizeToFit
{
    [self setFrameSize:[self frameSize]];
}

- (void)setBoundsSize:(CGSize)aSize
{
    _exposedRect = nil; // Clear the cached visible rect when bounds change
    [super setBoundsSize:aSize];
}

- (void)setFrameSize:(CGSize)aSize
{
    _exposedRect = nil; // Clear the cached visible rect so it gets recalculated at the new size

    var desiredSize = CGSizeCreateCopy(aSize);

    // Without a layout manager there is no text to fit, and the text view takes the size it is given.
    if (_layoutManager && (_isHorizontallyResizable || _isVerticallyResizable))
    {
        /*
            2026-12-25: Problem: a text view that shares its text with others took the wrong height, and one that
            is resized horizontally was too narrow for its text. Cause: the text was measured by the first and the
            last characters of the whole text, which can be in another text container. The width left out the last
            character and the line fragment padding. The used rectangle of a text container holds all its lines.
        */
        // Reading the used rectangle does not lay the text out.
        [_layoutManager ensureLayoutForTextContainer:_textContainer];

        // An empty text has no line. The layout manager gives a small rectangle for it.
        var minSize = [self minSize],
            maxSize = [self maxSize],
            rect = [_layoutManager numberOfCharacters] ? [_layoutManager usedRectForTextContainer:_textContainer]
                                                       : [_layoutManager boundingRectForGlyphRange:CPMakeRange(0, 0) inTextContainer:_textContainer];

        if ([_layoutManager extraLineFragmentTextContainer] === _textContainer)
            rect = CGRectUnion(rect, [_layoutManager extraLineFragmentUsedRect]);

        if (_isHorizontallyResizable)
        {
            // The width of text is a fraction, and Apple's NSString documentation raises the size of text to whole
            // points for a view.
            desiredSize.width = CEIL(CGRectGetMaxX(rect) + 2 * _textContainerInset.width);

            if (desiredSize.width < minSize.width)
                desiredSize.width = minSize.width;
            else if (desiredSize.width > maxSize.width)
                desiredSize.width = maxSize.width;
        }

        if (_isVerticallyResizable)
        {
            /*
                2026-12-23: The end of a text that began with a tall image could not be scrolled to.
                The height was the distance from the first character to the last, as if the first
                character stood at the top of the text. On a line with a tall image, a list item's
                marker stands at the bottom of the line, so the view was too short by the height
                above the marker. The height is now measured from the top of the text container.
            */
            desiredSize.height = CGRectGetMaxY(rect) + 2 * _textContainerInset.height;

            if (desiredSize.height < minSize.height)
                desiredSize.height = minSize.height;
            else if (desiredSize.height > maxSize.height)
                desiredSize.height = maxSize.height;
        }
    }

    /*
        2026-12-25: Problem: zoomed text did not wrap at the edge of the window. Its lines ran past it when
        zoomed in, and a press below the text missed the text view when zoomed out. Cause: the text view was
        made at least as large as the frame of the clip view. The visible part of the text view is the clip
        view's bounds, which are smaller than its frame when zoomed in, and larger when zoomed out.
    */
    if ([[self superview] isKindOfClass:[CPClipView class]])
    {
        var visibleSize = [[self superview] boundsSize];

        desiredSize.width = MAX(desiredSize.width, visibleSize.width);
        desiredSize.height = MAX(desiredSize.height, visibleSize.height);
    }

    [super setFrameSize:desiredSize];
}

/* @ignore
    Fits a text container that tracks the size of the text view, before observers learn of the new size.
*/
- (void)_frameSizeDidChange
{
    [_textContainer _fitToTextView];
}

- (void)scrollRangeToVisible:(CPRange)aRange
{
    var rect,
        textEnd = [self _endOfLaidOutText];

    // Text that is not laid out has no place of its own. The end of the last line is shown for it.
    if (CPEmptyRange(aRange) || aRange.location >= textEnd)
    {
        if (aRange.location >= [_layoutManager numberOfCharacters] && [_layoutManager extraLineFragmentTextContainer])
            rect = [self _insertionPointRectOnEmptyLastLine];
        else
        {
            rect = [_layoutManager boundingRectForGlyphRange:CPMakeRange([self _indexOfLaidOutCharacterAtLocation:aRange.location], 1) inTextContainer:_textContainer];

            if (aRange.location >= textEnd)
                rect.origin.x = CGRectGetMaxX(rect);
        }

        rect.size.width = 1.0;
    }
    else
    {
        rect = [_layoutManager boundingRectForGlyphRange:aRange inTextContainer:_textContainer];
    }

    rect.origin.x += _textContainerOrigin.x;
    rect.origin.y += _textContainerOrigin.y;

    [self scrollRectToVisible:rect];
}

- (BOOL)_isCharacterAtIndex:(unsigned)index granularity:(CPSelectionGranularity)granularity
{
    var characterSet;

    switch (granularity)
    {
        case CPSelectByWord:
            characterSet = [[self class] _wordBoundaryRegex];
            break;

        case CPSelectByParagraph:
            characterSet = [[self class] _paragraphBoundaryRegex];
            break;
        default:
            // FIXME if (!characterSet) croak!
    }

    return _regexMatchesStringAtIndex(characterSet, [_textStorage string], index);
}

+ (JSObject)_wordBoundaryRegex
{
    return new RegExp("(^[0-9][\\.,])|(^.[^-\\.,+#'\"!§$%&/\\(<\\[\\]>\\)=?`´*\\s{}\\|¶])", "m");
}

+ (JSObject)_paragraphBoundaryRegex
{
    return new RegExp("^.[^\\n\\r]", "m");
}

+ (JSObject)_whitespaceRegex
{
    // do not include \n here or we will get cross paragraph selections
    return new RegExp("^.[ \\t]+", "m");
}

- (CPRange)_characterRangeForIndex:(unsigned)index asDefinedByRegex:(JSObject)regex
{
    return [self _characterRangeForIndex:index asDefinedByLRegex:regex andRRegex:regex]
}

- (CPRange)_characterRangeForIndex:(unsigned)index asDefinedByLRegex:(JSObject)lregex andRRegex:(JSObject)rregex
{
    var wordRange = CPMakeRange(index, 0),
        numberOfCharacters = [_layoutManager numberOfCharacters],
        string = [_textStorage string];

    // extend to the left
    for (var searchIndex = index - 1; searchIndex >= 0 && _regexMatchesStringAtIndex(lregex, string, searchIndex); searchIndex--)
        wordRange.location = searchIndex;

    // extend to the right
    searchIndex = index + 1;

    while (searchIndex < numberOfCharacters && _regexMatchesStringAtIndex(rregex, string, searchIndex))
        searchIndex++;

    return _MakeRangeFromAbs(wordRange.location, MIN(MAX(0, numberOfCharacters), searchIndex));
}

- (CPRange)selectionRangeForProposedRange:(CPRange)proposedRange granularity:(CPSelectionGranularity)granularity
{
    var textStorageLength = [_layoutManager numberOfCharacters];

    // The text is empty, or there is none.
    if (!textStorageLength)
        return CPMakeRange(0, 0);

    if (proposedRange.location >= textStorageLength)
        proposedRange = CPMakeRange(textStorageLength, 0);

    if (CPMaxRange(proposedRange) > textStorageLength)
        proposedRange.length = textStorageLength - proposedRange.location;

    var string = [_textStorage string],
        lregex,
        rregex,
        lloc = proposedRange.location,
        rloc = CPMaxRange(proposedRange);

    switch (granularity)
    {
        case CPSelectByWord:
            lregex = _isWhitespaceCharacter([string characterAtIndex:lloc])? [[self class] _whitespaceRegex] : [[self class] _wordBoundaryRegex];
            rregex = _isWhitespaceCharacter([string characterAtIndex:CPMaxRange(proposedRange)])? [[self class] _whitespaceRegex] : [[self class] _wordBoundaryRegex];
            break;
        case CPSelectByParagraph:
            lregex = rregex = [[self class] _paragraphBoundaryRegex];

            // triple click right in last line of a paragraph-> select this paragraph completely
            if (lloc > 0 && _isNewlineCharacter([string characterAtIndex:lloc]) &&
                !_isNewlineCharacter([string characterAtIndex:lloc - 1]))
                lloc--;

            if (rloc > 0 && _isNewlineCharacter([string characterAtIndex:rloc]))
                rloc--;

            break;
        default:
            return [self _rangeOfWholeCharactersInRange:proposedRange];
    }

    var granularRange = [self _characterRangeForIndex:lloc
                                    asDefinedByLRegex:lregex
                                            andRRegex:rregex];

    if (proposedRange.length == 0 && _isNewlineCharacter([string characterAtIndex:proposedRange.location]))
        return _MakeRangeFromAbs(_isNewlineCharacter([string characterAtIndex:lloc])? proposedRange.location : granularRange.location, proposedRange.location + 1);

    if (proposedRange.length)
        granularRange = CPUnionRange(granularRange, [self _characterRangeForIndex:rloc
                                                                asDefinedByLRegex:lregex
                                                                        andRRegex:rregex]);

    // include the newline character in case of triple click selecting as is done by apple
    if (granularity == CPSelectByParagraph && _isNewlineCharacter([string characterAtIndex:CPMaxRange(granularRange)]))
        granularRange.length++;

    return granularRange;
}

- (BOOL)shouldDrawInsertionPoint
{
    if (![self isEditable])
        return NO;

    return (_selectionRange.length === 0 && [self _isFocused] && !_placeholderString);
}

- (CPRect)_getCaretRect
{
    var numberOfGlyphs = [_layoutManager numberOfCharacters];

    if (!numberOfGlyphs)
    {
        var font = [_typingAttributes objectForKey:CPFontAttributeName] || [self font];
        // Like the empty line after text, the caret starts inside the line fragment padding.
        return CGRectMake(MAX(1.0, [_textContainer lineFragmentPadding]), ([font ascender] - [font descender]) * 0.5 + _textContainerOrigin.y, 1, [font size]);
    }

    // cursor is at a newline character -> jump to next line
    if ([self _isOnEmptyLastLineAtLocation:_selectionRange.location])
    {
        var rect = [self _insertionPointRectOnEmptyLastLine];

        // At least 1 point in, so that the insertion point can be seen without padding.
        rect.origin.x = MAX(1.0, rect.origin.x);

        return rect;
    }

    var loc = [self _indexOfLaidOutCharacterAtLocation:_selectionRange.location],
        caretRect = [_layoutManager boundingRectForGlyphRange:CPMakeRange(loc, 1) inTextContainer:_textContainer],
        caretOffset = [_layoutManager _characterOffsetAtLocation:loc],
        font = [_textStorage attribute:CPFontAttributeName atIndex:loc effectiveRange:nil] || [self font];

    if (caretOffset > 0)
    {
        caretRect.origin.y += caretOffset;
    }

    // Set the caret height to match the size of the active font
    caretRect.size.height = [font size];

    // After the last character that is laid out, the insertion point stands at the right side of that character.
    if (_selectionRange.location >= [self _endOfLaidOutText])
        caretRect.origin.x += caretRect.size.width;

    caretRect.origin.x += _textContainerOrigin.x;
    caretRect.origin.y += _textContainerOrigin.y;

    caretRect.size.width = MAX(1.0, caretRect.size.width);
    caretRect.size.height = MAX(1.0, caretRect.size.height) + 2;

    return caretRect;
}
- (void)updateInsertionPointStateAndRestartTimer:(BOOL)flag
{
    if (_selectionRange.length)
        [_caret setVisibility:NO];

    [_caret setRect:[self _getCaretRect]];

    if (flag)
        [_caret startBlinking];
}

- (void)draggingUpdated:(CPDraggingInfo)info
{
    var point = [info draggingLocation],
        location = [self _characterIndexFromRawPoint:CGPointCreateCopy(point)];

    _movingSelection = CPMakeRange(location, 0);

    if (CPLocationInRange(location, _selectionRange))
        return;

    [_caret _drawCaretAtLocation:_movingSelection.location];
    [_caret setVisibility:YES];
}

// MARK: -
// MARK: Dragging operation

- (void)performDragOperation:(CPDraggingInfo)aSender
{
    var location = [self convertPoint:[aSender draggingLocation] fromView:nil],
        pasteboard = [aSender draggingPasteboard];

    if ([pasteboard availableTypeFromArray:[_CPASPboardType]])
    {
        [_caret setVisibility:NO];

        if (CPLocationInRange(_movingSelection.location, _selectionRange))
        {
            [self setSelectedRange:_movingSelection];
            _movingSelection = nil;
            return;
        }

        if (_movingSelection.location > CPMaxRange(_selectionRange))
            _movingSelection.location -= _selectionRange.length;

        [self _deleteForRange:_selectionRange];
        [self setSelectedRange:_movingSelection];

        var stringForPasting = [CPKeyedUnarchiver unarchiveObjectWithData:[CPData dataWithRawString:[pasteboard stringForType:_CPASPboardType]]];
        //  setTimeout is to a work around a transaction issue with the undomanager
        setTimeout(function(){
            [self insertText:stringForPasting];
        }, 0);
    }

    // A dropped color does not change text that cannot be edited. See -changeColor:.
    if ([self isEditable] && [pasteboard availableTypeFromArray:[CPColorDragType]])
        [self setTextColor:[CPKeyedUnarchiver unarchiveObjectWithData:[pasteboard dataForType:CPColorDragType]] range:_selectionRange];
}

- (BOOL)isSelectable
{
    return [super isSelectable] && !_placeholderString;
}
- (BOOL)isEditable
{
    return [super isEditable] && !_placeholderString;
}

- (void)_setPlaceholderString:(CPString)aString
{
    if (_placeholderString === aString)
        return;

    _placeholderString = aString;

    [self setString:[[CPAttributedString alloc] initWithString:_placeholderString attributes:@{CPForegroundColorAttributeName:[CPColor colorWithRed:0.66 green:0.66 blue:0.66 alpha:1]}]];
}

- (void)_continuouslyReverseSetBinding
{
    var binderClass = [[self class] _binderClassForBinding:CPAttributedStringBinding] ||
                      [[self class] _binderClassForBinding:CPValueBinding],
        theBinding = [binderClass getBinding:CPAttributedStringBinding forObject:self] || [binderClass getBinding:CPValueBinding forObject:self];

    if ([theBinding continuouslyUpdatesValue])
        [theBinding reverseSetValueFor:@"objectValue"];
}

- (void)_reverseSetBinding
{
    var binderClass = [[self class] _binderClassForBinding:CPAttributedStringBinding] ||
                      [[self class] _binderClassForBinding:CPValueBinding],
        theBinding = [binderClass getBinding:CPAttributedStringBinding forObject:self] || [binderClass getBinding:CPValueBinding forObject:self];

    if (theBinding && [self isEditable])
        [theBinding reverseSetValueFor:@"objectValue"];
}

@end

/*
    The represented objects of the paragraph indent markers. Tab stop markers represent
    their CPTextTab.
*/
var CPTextViewFirstLineIndentMarker = @"CPTextViewFirstLineIndentMarker",
    CPTextViewHeadIndentMarker      = @"CPTextViewHeadIndentMarker",
    CPTextViewTailIndentMarker      = @"CPTextViewTailIndentMarker";

/*
    The thickness the text view reserves for its markers above the ruler's baseline.
*/
var CPTextViewRulerMarkerThickness = 9.0;

/*
    The marker images, created on first use: { image, origin } by name.
*/
var CPTextViewRulerMarkerImages = nil;

var compareTabStops = function(obj1, obj2, context)
{
    if ([obj1 location] < [obj2 location])
        return CPOrderedAscending;

    if ([obj1 location] > [obj2 location])
        return CPOrderedDescending;

    return CPOrderedSame;
};

/*
    Returns an SVG image of the given size. SVG images stay sharp at any display resolution.
*/
var _CPTextViewRulerSVGImage = function(aWidth, aHeight, aBody)
{
    var svg = '<svg xmlns="http://www.w3.org/2000/svg" width="' + aWidth + '" height="' + aHeight + '" viewBox="0 0 ' + aWidth + ' ' + aHeight + '">' + aBody + '</svg>';

    return [[CPImage alloc] initWithContentsOfFile:@"data:image/svg+xml;charset=utf-8," + encodeURIComponent(svg) size:CGSizeMake(aWidth, aHeight)];
};

/*
    Returns the image and image origin for a marker. Tab stop images are triangles above
    the ruler's baseline: a left tab's flat side and a right tab's flat side lie at the
    stop, and a centre or decimal tab points down at it. The first line indent marker
    points down at the baseline from above, and the head and tail indent markers point up
    at it from below.
*/
var _CPTextViewRulerMarkerImage = function(aName)
{
    if (!CPTextViewRulerMarkerImages)
    {
        // Tab stops keep the triangles that the ruler has always shown: pointing right for a left tab, left for a
        // right tab and down for a centre or decimal tab, with the flat side or the point at the stop.
        var tab = 'fill="#505050" stroke="#303030" stroke-width="1" stroke-linejoin="round"',
            triangle = 'fill="#606060" stroke="#303030" stroke-width="1"';

        CPTextViewRulerMarkerImages = {
            leftTab:    { image: _CPTextViewRulerSVGImage(8, 8, '<path d="M0.5 0.5 L7.5 4 L0.5 7.5 Z" ' + tab + '/>'), origin: CGPointMake(0.0, 8.0) },
            rightTab:   { image: _CPTextViewRulerSVGImage(8, 8, '<path d="M7.5 0.5 L0.5 4 L7.5 7.5 Z" ' + tab + '/>'), origin: CGPointMake(8.0, 8.0) },
            centerTab:  { image: _CPTextViewRulerSVGImage(9, 8, '<path d="M0.5 0.5 H8.5 L4.5 7.5 Z" ' + tab + '/>'), origin: CGPointMake(4.0, 8.0) },
            decimalTab: { image: _CPTextViewRulerSVGImage(9, 8, '<path d="M0.5 0.5 H8.5 L4.5 7.5 Z" ' + tab + '/><circle cx="4.5" cy="3" r="1.2" fill="#f4f4f4"/>'), origin: CGPointMake(4.0, 8.0) },
            downIndent: { image: _CPTextViewRulerSVGImage(9, 6, '<path d="M0.5 0.5 H8.5 L4.5 5.5 Z" ' + triangle + '/>'), origin: CGPointMake(4.0, 6.0) },
            upIndent:   { image: _CPTextViewRulerSVGImage(9, 6, '<path d="M4.5 0.5 L8.5 5.5 H0.5 Z" ' + triangle + '/>'), origin: CGPointMake(4.0, 0.0) }
        };
    }

    return CPTextViewRulerMarkerImages[aName];
};

/*
    Returns the name of the marker image for a tab stop of the given type.
*/
var _CPTextViewRulerImageNameForTab = function(aTab)
{
    switch ([aTab tabStopType])
    {
        case CPRightTabStopType:
            return "rightTab";

        case CPCenterTabStopType:
            return "centerTab";

        case CPDecimalTabStopType:
            return "decimalTab";

        default:
            return "leftTab";
    }
};

/*!
    Ruler support. A text view in a scroll view can show a horizontal ruler with the tab
    stops and indents of the paragraph at the selection. The user changes them by dragging
    the markers, adds a left tab stop by clicking the ruler, and removes a tab stop by
    dragging it off the ruler. Marker locations are in the text view's coordinate system,
    and the ruler's zero lines up with the start of the text.
*/
@implementation CPTextView (CPRulerSupport)

// MARK: Ruler Control

/*!
    Returns \c YES if the text view uses a ruler. The default is \c YES.
*/
- (BOOL)usesRuler
{
    return _usesRuler;
}

/*!
    Sets whether the text view uses a ruler. A text view that does not use a ruler hides it.
    @param shouldUseRuler \c YES to use a ruler
*/
- (void)setUsesRuler:(BOOL)shouldUseRuler
{
    if (_usesRuler === shouldUseRuler)
        return;

    _usesRuler = shouldUseRuler;

    if (_usesRuler)
        [self updateRuler];
    else
        [self setRulerVisible:NO];
}

/*!
    Returns \c YES if the enclosing scroll view shows its horizontal ruler.
*/
- (BOOL)isRulerVisible
{
    var scrollView = [self enclosingScrollView];

    return !!scrollView && [scrollView hasHorizontalRuler] && [scrollView rulersVisible];
}

/*!
    Shows or hides the enclosing scroll view's horizontal ruler. The ruler is shown only if
    the text view uses a ruler.
    @param shouldBeVisible \c YES to show the ruler
*/
- (void)setRulerVisible:(BOOL)shouldBeVisible
{
    var scrollView = [self enclosingScrollView];

    if (!scrollView || (shouldBeVisible && !_usesRuler))
        return;

    if (shouldBeVisible)
        [scrollView setHasHorizontalRuler:YES];

    [scrollView setRulersVisible:shouldBeVisible];

    if (shouldBeVisible)
        [self updateRuler];
}

/*!
    Shows the ruler if it is hidden, and hides it if it is shown.
    @param aSender the object requesting this
*/
- (@action)toggleRuler:(id)aSender
{
    [self setRulerVisible:![self isRulerVisible]];
}

/*!
    Copies the paragraph style at the selection, with its tab stops, indents and alignment,
    to the ruler pasteboard, so that Paste Ruler can apply it to other paragraphs.
    @param aSender the object requesting this
*/
- (@action)copyRuler:(id)aSender
{
    var pasteboard = [CPPasteboard pasteboardWithName:CPRulerPboard];

    [pasteboard declareTypes:[CPRulerPboardType] owner:nil];
    [pasteboard setData:[CPKeyedArchiver archivedDataWithRootObject:[self _rulerParagraphStyle]] forType:CPRulerPboardType];
}

/*!
    Applies the paragraph style on the ruler pasteboard to the selected paragraphs, or to
    the paragraph at the insertion point. When the style or the paragraphs belong to text
    lists, the whole paragraphs change, and their list markers are added, removed and
    numbered as for Format > List.
    @param aSender the object requesting this
*/
- (@action)pasteRuler:(id)aSender
{
    var data = [[CPPasteboard pasteboardWithName:CPRulerPboard] dataForType:CPRulerPboardType];

    if (!data)
        return;

    var paragraphStyle = [CPKeyedUnarchiver unarchiveObjectWithData:data];

    if ([[paragraphStyle textLists] count] || [self _selectionTouchesTextList])
        [self _pasteRulerParagraphStyleWithTextLists:paragraphStyle];
    else
        [self _applyRulerParagraphStyle:paragraphStyle];
}

/*!
    Shows the tab stops and indents of the paragraph at the selection on the ruler, and
    lines the ruler's zero up with the start of the text. Does nothing while the user drags
    a marker, or when the ruler is hidden.
*/
- (void)updateRuler
{
    if (!_usesRuler || ![self isRulerVisible])
        return;

    var scrollView = [self enclosingScrollView],
        ruler = [scrollView horizontalRulerView];

    if (!ruler || [self _rulerHasDraggedMarker:ruler])
        return;

    [ruler setClientView:self];
    [ruler setReservedThicknessForMarkers:CPTextViewRulerMarkerThickness];
    [ruler setOriginOffset:[self convertPoint:CGPointMake([self _rulerTextStart], 0.0) toView:[scrollView documentView]].x];

    var paragraphStyle = [self _rulerParagraphStyle],
        markers = [],
        tabStops = [paragraphStyle tabStops],
        count = [tabStops count];

    for (var i = 0; i < count; i++)
        markers.push([self _rulerMarkerForTab:tabStops[i] inRuler:ruler]);

    markers.push([self _rulerIndentMarker:CPTextViewFirstLineIndentMarker imageName:"downIndent" location:[self _rulerLocationForIndent:[paragraphStyle firstLineHeadIndent]] inRuler:ruler]);
    markers.push([self _rulerIndentMarker:CPTextViewHeadIndentMarker imageName:"upIndent" location:[self _rulerLocationForIndent:[paragraphStyle headIndent]] inRuler:ruler]);
    markers.push([self _rulerIndentMarker:CPTextViewTailIndentMarker imageName:"upIndent" location:[self _rulerLocationForTailIndent:[paragraphStyle tailIndent]] inRuler:ruler]);

    [ruler setMarkers:markers];
}

/* @ignore
    Updates the ruler after a change of the text container or of the text, if the ruler shows this text
    view. A cell of a table in the text has a text view of its own, which shares the ruler with the text
    around it. A change of its width does not take the ruler away from the text view that is in use.
*/
- (void)_updateRulerIfClient
{
    if ([[[self enclosingScrollView] horizontalRulerView] clientView] === self)
        [self updateRuler];
}

// MARK: Ruler Client Methods

/*!
    Adds a left tab stop where the user clicks the ruler, and lets the user drag it into
    place before releasing it.
*/
- (void)rulerView:(CPRulerView)aRulerView handleMouseDown:(CPEvent)anEvent
{
    if (![self isEditable])
        return;

    var point = [aRulerView convertPoint:[anEvent locationInWindow] fromView:nil],
        location = [aRulerView _locationForRulerPoint:point.x],
        tab = [[CPTextTab alloc] initWithType:CPLeftTabStopType location:location - [self _rulerTextStart]],
        marker = [self _rulerMarkerForTab:tab inRuler:aRulerView];

    [marker setMarkerLocation:location];
    [aRulerView trackMarker:marker withMouseEvent:anEvent];
}

- (BOOL)rulerView:(CPRulerView)aRulerView shouldAddMarker:(CPRulerMarker)aMarker
{
    return [self isEditable];
}

- (float)rulerView:(CPRulerView)aRulerView willAddMarker:(CPRulerMarker)aMarker atLocation:(float)aLocation
{
    return [self _constrainedRulerLocation:aLocation forMarker:aMarker];
}

- (void)rulerView:(CPRulerView)aRulerView didAddMarker:(CPRulerMarker)aMarker
{
    var paragraphStyle = [[self _rulerParagraphStyle] mutableCopy],
        tab = [[CPTextTab alloc] initWithType:[[aMarker representedObject] tabStopType] location:[aMarker markerLocation] - [self _rulerTextStart]],
        tabs = [[paragraphStyle tabStops] mutableCopy];

    [tabs addObject:tab];
    [tabs sortUsingFunction:compareTabStops context:nil];
    [paragraphStyle setTabStops:tabs];

    [aMarker setRepresentedObject:tab];
    [self _applyRulerParagraphStyle:paragraphStyle];
}

- (BOOL)rulerView:(CPRulerView)aRulerView shouldMoveMarker:(CPRulerMarker)aMarker
{
    return [self isEditable];
}

- (float)rulerView:(CPRulerView)aRulerView willMoveMarker:(CPRulerMarker)aMarker toLocation:(float)aLocation
{
    return [self _constrainedRulerLocation:aLocation forMarker:aMarker];
}

- (void)rulerView:(CPRulerView)aRulerView didMoveMarker:(CPRulerMarker)aMarker
{
    var paragraphStyle = [[self _rulerParagraphStyle] mutableCopy],
        representedObject = [aMarker representedObject],
        location = [aMarker markerLocation];

    if ([representedObject isKindOfClass:[CPTextTab class]])
    {
        var tab = [[CPTextTab alloc] initWithType:[representedObject tabStopType] location:location - [self _rulerTextStart]],
            tabs = [[paragraphStyle tabStops] mutableCopy];

        [tabs removeObjectAtIndex:[self _indexOfTab:representedObject inTabs:tabs]];
        [tabs addObject:tab];
        [tabs sortUsingFunction:compareTabStops context:nil];
        [paragraphStyle setTabStops:tabs];
        [aMarker setRepresentedObject:tab];
    }
    else if (representedObject === CPTextViewFirstLineIndentMarker)
        [paragraphStyle setFirstLineHeadIndent:location - [self _rulerTextStart]];

    else if (representedObject === CPTextViewHeadIndentMarker)
        [paragraphStyle setHeadIndent:location - [self _rulerTextStart]];

    else if (representedObject === CPTextViewTailIndentMarker)
        [paragraphStyle setTailIndent:[self _tailIndentForRulerLocation:location currentTailIndent:[paragraphStyle tailIndent]]];

    [self _applyRulerParagraphStyle:paragraphStyle];
}

- (BOOL)rulerView:(CPRulerView)aRulerView shouldRemoveMarker:(CPRulerMarker)aMarker
{
    return [self isEditable] && [[aMarker representedObject] isKindOfClass:[CPTextTab class]];
}

- (void)rulerView:(CPRulerView)aRulerView didRemoveMarker:(CPRulerMarker)aMarker
{
    [self _removeRulerTab:[aMarker representedObject]];
}

/* @ignore
    Returns the context menu for a marker: tab stop types and removal for a tab stop, and
    a reset for an indent.
*/
- (CPMenu)_rulerView:(CPRulerView)aRulerView menuForMarker:(CPRulerMarker)aMarker
{
    if (![self isEditable])
        return nil;

    var menu = [[CPMenu alloc] initWithTitle:@""],
        representedObject = [aMarker representedObject];

    if ([representedObject isKindOfClass:[CPTextTab class]])
    {
        var types = [[CPLeftTabStopType, @"Left Tab"], [CPCenterTabStopType, @"Center Tab"], [CPRightTabStopType, @"Right Tab"], [CPDecimalTabStopType, @"Decimal Tab"]];

        for (var i = 0; i < types.length; i++)
        {
            var item = [menu addItemWithTitle:types[i][1] action:@selector(_changeRulerTabType:) keyEquivalent:@""];

            [item setTarget:self];
            [item setTag:types[i][0]];
            [item setRepresentedObject:aMarker];
            [item setState:[representedObject tabStopType] === types[i][0] ? CPOnState : CPOffState];
        }

        [menu addItem:[CPMenuItem separatorItem]];

        var removeItem = [menu addItemWithTitle:@"Remove Tab" action:@selector(_removeRulerTabFromMenu:) keyEquivalent:@""];

        [removeItem setTarget:self];
        [removeItem setRepresentedObject:aMarker];
    }
    else
    {
        var resetItem = [menu addItemWithTitle:@"Reset Indent" action:@selector(_resetRulerIndent:) keyEquivalent:@""];

        [resetItem setTarget:self];
        [resetItem setRepresentedObject:aMarker];
    }

    return menu;
}

/* @ignore */
- (void)_changeRulerTabType:(id)aSender
{
    var marker = [aSender representedObject],
        oldTab = [marker representedObject],
        paragraphStyle = [[self _rulerParagraphStyle] mutableCopy],
        tabs = [[paragraphStyle tabStops] mutableCopy],
        index = [self _indexOfTab:oldTab inTabs:tabs];

    if (index === CPNotFound)
        return;

    [tabs replaceObjectAtIndex:index withObject:[[CPTextTab alloc] initWithType:[aSender tag] location:[oldTab location]]];
    [paragraphStyle setTabStops:tabs];
    [self _applyRulerParagraphStyle:paragraphStyle];
}

/* @ignore */
- (void)_removeRulerTabFromMenu:(id)aSender
{
    [self _removeRulerTab:[[aSender representedObject] representedObject]];
}

/* @ignore */
- (void)_resetRulerIndent:(id)aSender
{
    var representedObject = [[aSender representedObject] representedObject],
        paragraphStyle = [[self _rulerParagraphStyle] mutableCopy];

    if (representedObject === CPTextViewFirstLineIndentMarker)
        [paragraphStyle setFirstLineHeadIndent:0.0];

    else if (representedObject === CPTextViewHeadIndentMarker)
        [paragraphStyle setHeadIndent:0.0];

    else if (representedObject === CPTextViewTailIndentMarker)
        [paragraphStyle setTailIndent:0.0];

    [self _applyRulerParagraphStyle:paragraphStyle];
}

// MARK: Ruler Support

/* @ignore */
- (BOOL)_rulerHasDraggedMarker:(CPRulerView)aRulerView
{
    var markers = [aRulerView markers];

    for (var i = 0; i < markers.length; i++)
        if ([markers[i] isDragging])
            return YES;

    return NO;
}

/* @ignore */
- (void)_removeRulerTab:(CPTextTab)aTab
{
    var paragraphStyle = [[self _rulerParagraphStyle] mutableCopy],
        tabs = [[paragraphStyle tabStops] mutableCopy],
        index = [self _indexOfTab:aTab inTabs:tabs];

    if (index === CPNotFound)
        return;

    [tabs removeObjectAtIndex:index];
    [paragraphStyle setTabStops:tabs];
    [self _applyRulerParagraphStyle:paragraphStyle];
}

/* @ignore */
- (CPRulerMarker)_rulerMarkerForTab:(CPTextTab)aTab inRuler:(CPRulerView)aRulerView
{
    var imageInfo = _CPTextViewRulerMarkerImage(_CPTextViewRulerImageNameForTab(aTab)),
        marker = [[CPRulerMarker alloc] initWithRulerView:aRulerView
                                           markerLocation:[self _rulerLocationForIndent:[aTab location]]
                                                    image:imageInfo.image
                                              imageOrigin:imageInfo.origin];

    [marker setRemovable:YES];
    [marker setRepresentedObject:aTab];

    return marker;
}

/* @ignore */
- (CPRulerMarker)_rulerIndentMarker:(CPString)aRepresentedObject imageName:(CPString)anImageName location:(float)aLocation inRuler:(CPRulerView)aRulerView
{
    var imageInfo = _CPTextViewRulerMarkerImage(anImageName),
        marker = [[CPRulerMarker alloc] initWithRulerView:aRulerView markerLocation:aLocation image:imageInfo.image imageOrigin:imageInfo.origin];

    [marker setRepresentedObject:aRepresentedObject];

    return marker;
}

/* @ignore
    Returns the position, in the text view's coordinate system, where lines of text start.
*/
- (float)_rulerTextStart
{
    return _textContainerOrigin.x + [_textContainer lineFragmentPadding];
}

/* @ignore
    Returns the width available to lines of text.

    2026-12-24: Problem: a text view with a visible ruler raised an exception when it lost its text
    container. Cause: the ruler asked for the width of the text container, and there was none.
*/
- (float)_rulerTextWidth
{
    if (!_textContainer)
        return 0.0;

    return [_textContainer _layoutSize].width - 2.0 * [_textContainer lineFragmentPadding];
}

/* @ignore */
- (float)_rulerLocationForIndent:(float)anIndent
{
    return [self _rulerTextStart] + anIndent;
}

/* @ignore
    A positive tail indent is measured from the start of the text, and a zero or negative
    one from its end.
*/
- (float)_rulerLocationForTailIndent:(float)aTailIndent
{
    if (aTailIndent > 0.0)
        return [self _rulerTextStart] + aTailIndent;

    return [self _rulerTextStart] + [self _rulerTextWidth] + aTailIndent;
}

/* @ignore
    Converts a tail indent marker location back to a tail indent, keeping the way the
    current tail indent is measured.
*/
- (float)_tailIndentForRulerLocation:(float)aLocation currentTailIndent:(float)aTailIndent
{
    var fromStart = aLocation - [self _rulerTextStart];

    if (aTailIndent > 0.0)
        return fromStart;

    return MIN(0.0, fromStart - [self _rulerTextWidth]);
}

/* @ignore */
- (CPUInteger)_indexOfTab:(CPTextTab)aTab inTabs:(CPArray)tabs
{
    for (var i = 0; i < tabs.length; i++)
        if ([tabs[i] location] === [aTab location] && [tabs[i] tabStopType] === [aTab tabStopType])
            return i;

    return CPNotFound;
}

/* @ignore
    Returns the paragraph style at the selection, or the typing attributes' style in empty text.
*/
- (CPParagraphStyle)_rulerParagraphStyle
{
    var attributes = _typingAttributes,
        textLength = [_textStorage length];

    if (textLength > 0)
        attributes = [_textStorage attributesAtIndex:MAX(0, MIN(_selectionRange.location, textLength - 1)) effectiveRange:nil];

    return [attributes objectForKey:CPParagraphStyleAttributeName] || [CPParagraphStyle defaultParagraphStyle];
}

/* @ignore
    Returns the range that ruler changes apply to: the whole paragraphs that the selection
    touches, or the paragraph at the insertion point.

    2026-12-23: Problem: with part of a paragraph selected, a change on the ruler could seem to do
    nothing. Cause: only the selected characters took the new paragraph style.
*/
- (CPRange)_rulerTargetRange
{
    if (![_textStorage length])
        return CPMakeRangeCopy(_selectionRange);

    if (_selectionRange.length > 0)
        return [self _textListParagraphsRangeForRange:_selectionRange];

    return [self selectionRangeForProposedRange:CPMakeRange(_selectionRange.location, 0) granularity:CPSelectByParagraph];
}

/* @ignore
    Applies a paragraph style changed through the ruler to the target range and the typing
    attributes, lays the text out again and refreshes the ruler.
*/
- (void)_applyRulerParagraphStyle:(CPParagraphStyle)aParagraphStyle
{
    var targetRange = [self _rulerTargetRange];

    if (targetRange.length > 0)
    {
        // Undo restores the paragraphs' previous attributes, and registers the reverse for redo.
        [[[self _registeringUndoManager] prepareWithInvocationTarget:self]
                    _replaceCharactersInRange:CPMakeRangeCopy(targetRange)
                         withAttributedString:[_textStorage attributedSubstringFromRange:CPMakeRangeCopy(targetRange)]
                               selectionRange:CPMakeRangeCopy(_selectionRange)];

        [_textStorage addAttribute:CPParagraphStyleAttributeName value:aParagraphStyle range:CPMakeRangeCopy(targetRange)];
        [_layoutManager textStorage:_textStorage edited:0 range:CPMakeRangeCopy(targetRange) changeInLength:0 invalidatedRange:CPMakeRangeCopy(targetRange)];
    }

    [_typingAttributes setObject:aParagraphStyle forKey:CPParagraphStyleAttributeName];
    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextViewDidChangeTypingAttributesNotification object:self];

    [self sizeToFit];
    [self setNeedsDisplay:YES];
    [self updateRuler];
}

/* @ignore
    Constrains a marker location, in the text view's coordinate system. Indent markers stay
    within the text width. Tab stops stay between their neighbouring tab stops, within the
    right margin, and after the text that precedes them on the lines they affect.
*/
- (float)_constrainedRulerLocation:(float)aLocation forMarker:(CPRulerMarker)aMarker
{
    var textStart = [self _rulerTextStart],
        textWidth = [self _rulerTextWidth],
        proposed = aLocation - textStart,
        representedObject = [aMarker representedObject];

    if (![representedObject isKindOfClass:[CPTextTab class]])
        return textStart + MAX(0.0, MIN(textWidth, proposed));

    var paragraphStyle = [self _rulerParagraphStyle],
        tabStops = [paragraphStyle tabStops] || [],
        tabCount = [tabStops count],
        isMoving = [[[aMarker ruler] markers] containsObjectIdenticalTo:aMarker],
        targetTabIndex = isMoving ? [self _indexOfTab:representedObject inTabs:tabStops] : CPNotFound,
        safetySpacer = 2.0,
        minLocation = 0.0,
        maxLocation = textWidth,
        tailIndent = [paragraphStyle tailIndent];

    // Right boundary: the tail indent.
    if (tailIndent > 0.0)
        maxLocation = MIN(maxLocation, tailIndent);
    else if (tailIndent < 0.0)
        maxLocation = MIN(maxLocation, textWidth + tailIndent);

    // Neighbouring tab stops.
    if (targetTabIndex !== CPNotFound)
    {
        if (targetTabIndex > 0)
            minLocation = MAX(minLocation, [tabStops[targetTabIndex - 1] location] + safetySpacer);

        if (targetTabIndex + 1 < tabCount)
            maxLocation = MIN(maxLocation, [tabStops[targetTabIndex + 1] location] - safetySpacer);
    }
    else
    {
        for (var i = 0; i < tabCount; i++)
        {
            var tabLocation = [tabStops[i] location];

            if (tabLocation < proposed)
                minLocation = MAX(minLocation, tabLocation + safetySpacer);
            else if (tabLocation > proposed)
                maxLocation = MIN(maxLocation, tabLocation - safetySpacer);
        }
    }

    // Text before the tab characters that use this tab stop.
    var targetRange = [self _rulerTargetRange],
        theString = [_textStorage string],
        end = CPMaxRange(targetRange),
        tabCountInLine = 0,
        lineStart = targetRange.location;

    for (var i = targetRange.location; i < end; i++)
    {
        var charCode = theString.charCodeAt(i);

        if (charCode === 10 || charCode === 13)
        {
            tabCountInLine = 0;
            lineStart = i + 1;
            continue;
        }

        if (charCode !== 9)
            continue;

        if (tabCountInLine === targetTabIndex || targetTabIndex === CPNotFound)
        {
            var precedingX;

            if (i === lineStart)
            {
                var isFirstLine = lineStart === 0 || theString.charCodeAt(lineStart - 1) === 10 || theString.charCodeAt(lineStart - 1) === 13;
                precedingX = isFirstLine ? [paragraphStyle firstLineHeadIndent] : [paragraphStyle headIndent];
            }
            else
                precedingX = CGRectGetMaxX([_layoutManager boundingRectForGlyphRange:CPMakeRange(i - 1, 1) inTextContainer:_textContainer]);

            minLocation = MAX(minLocation, precedingX + safetySpacer);
        }

        tabCountInLine++;
    }

    if (minLocation > maxLocation)
        minLocation = maxLocation;

    return textStart + MIN(maxLocation, MAX(minLocation, proposed));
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
    var paragraphsRange = [self _textListParagraphsRangeForRange:_selectionRange],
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

    var paragraphsRange = [self _textListParagraphsRangeForRange:_selectionRange],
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
    if (![self _didBeginEditing] || ![self shouldChangeTextInRange:aParagraphsRange replacementString:nil])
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
        [[CPNotificationCenter defaultCenter] postNotificationName:CPTextViewDidChangeTypingAttributesNotification object:self];
    }

    [self updateRuler];
    [self didChangeText];
}

/* @ignore
    Returns YES if any paragraph that the selection touches is a list item.
*/
- (BOOL)_selectionTouchesTextList
{
    var paragraphsRange = [self _textListParagraphsRangeForRange:_selectionRange],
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
    var paragraphsRange = [self _textListParagraphsRangeForRange:_selectionRange],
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

    var string = [_textStorage string],
        startsInMarker = start < CPMaxRange(markerRange),
        textEnd = CPMaxRange(paragraphRange);

    if (textEnd > paragraphRange.location && string.charCodeAt(textEnd - 1) === 10)
        textEnd--;

    if (!_selectionRange.length && !startsInMarker && CPMaxRange(markerRange) === textEnd)
    {
        [self _outdentTextListItemAtIndex:start];
        return YES;
    }

    if (![self _didBeginEditing] || ![self shouldChangeTextInRange:CPMakeRangeCopy(_selectionRange) replacementString:@"\n"])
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
    {
        var charCode = string.charCodeAt(i);

        if (charCode === 9)
            return CPMakeRange(start, i - start + 1);

        if (charCode === 10 || charCode === 13 || charCode === 0x2029)
            break;
    }

    return CPMakeRange(CPNotFound, 0);
}

/* @ignore
    Returns the range of whole paragraphs that aRange touches. A selection that ends at the
    start of a paragraph does not include that paragraph.
*/
- (CPRange)_textListParagraphsRangeForRange:(CPRange)aRange
{
    var first = [_textStorage _paragraphRangeForIndex:aRange.location],
        lastIndex = aRange.length ? CPMaxRange(aRange) - 1 : aRange.location,
        last = [_textStorage _paragraphRangeForIndex:MAX(first.location, lastIndex)];

    return CPMakeRange(first.location, CPMaxRange(last) - first.location);
}

/* @ignore
    Returns the attributes for a list item's marker and paragraph style: those of the first
    character of its text, or of the paragraph, or the typing attributes for an empty paragraph.
*/
- (CPDictionary)_textListAttributesForParagraphRange:(CPRange)aParagraphRange textStart:(unsigned)aTextStart
{
    var length = [_textStorage length];

    if (aTextStart < CPMaxRange(aParagraphRange) && aTextStart < length && [_textStorage string].charCodeAt(aTextStart) !== 10)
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

@implementation CPTextView (CPTextViewDelegate)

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

@end


var CPTextViewAllowsUndoKey = @"CPTextViewAllowsUndoKey",
    CPTextViewUsesFontPanelKey = @"CPTextViewUsesFontPanelKey",
    CPTextViewUsesRulerKey = @"CPTextViewUsesRulerKey",
    CPTextViewContainerKey = @"CPTextViewContainerKey",
    CPTextViewLayoutManagerKey = @"CPTextViewLayoutManagerKey",
    CPTextViewTextStorageKey = @"CPTextViewTextStorageKey",
    CPTextViewInsertionPointColorKey = @"CPTextViewInsertionPointColorKey",
    CPTextViewSelectedTextAttributesKey = @"CPTextViewSelectedTextAttributesKey",
    CPTextViewDelegateKey = @"CPTextViewDelegateKey",
    CPTextViewHorizontallyResizableKey = @"CPTextViewHorizontallyResizableKey",
    CPTextViewVerticallyResizableKey = @"CPTextViewVerticallyResizableKey",
    CPMaxSize = @"CPMaxSize";


@implementation CPTextView (CPCoding)

- (id)initWithCoder:(CPCoder)aCoder
{
    self = [super initWithCoder:aCoder];

    if (self)
    {
        [self _init];

        [self setInsertionPointColor:[aCoder decodeObjectForKey:CPTextViewInsertionPointColorKey]];

        var selectedTextAttributes = [aCoder decodeObjectForKey:CPTextViewSelectedTextAttributesKey],
            enumerator = [selectedTextAttributes keyEnumerator],
            key;

        while (key = [enumerator nextObject])
            [_selectedTextAttributes setObject:[selectedTextAttributes valueForKey:key] forKey:key];

        if (![_selectedTextAttributes valueForKey:CPBackgroundColorAttributeName])
            [_selectedTextAttributes setObject:[CPColor selectedTextBackgroundColor] forKey:CPBackgroundColorAttributeName];

        [self setAllowsUndo:[aCoder decodeBoolForKey:CPTextViewAllowsUndoKey]];
        [self setUsesFontPanel:[aCoder decodeBoolForKey:CPTextViewUsesFontPanelKey]];

        // Archives made before usesRuler was archived keep the default from _init.
        if ([aCoder containsValueForKey:CPTextViewUsesRulerKey])
            _usesRuler = [aCoder decodeBoolForKey:CPTextViewUsesRulerKey];

        [self setDelegate:[aCoder decodeObjectForKey:CPTextViewDelegateKey]];

        var container = [aCoder decodeObjectForKey:CPTextViewContainerKey];
        [container setTextView:self];

        _typingAttributes = [[_textStorage attributesAtIndex:0 effectiveRange:nil] copy];

        if (!_typingAttributes)
            _typingAttributes = [CPMutableDictionary dictionary];

        if (![_typingAttributes valueForKey:CPForegroundColorAttributeName])
            [_typingAttributes setObject:[CPColor blackColor] forKey:CPForegroundColorAttributeName];

        _textColor = [_typingAttributes valueForKey:CPForegroundColorAttributeName];

        var decodedFont = [_typingAttributes valueForKey:CPFontAttributeName] || [CPFont systemFontOfSize:12.0];
        [self setFont:decodedFont];

        [self setString:[_textStorage string]];

        [self setMaxSize:[aCoder decodeSizeForKey:CPMaxSize]];
        [self setHorizontallyResizable:[aCoder decodeBoolForKey:CPTextViewHorizontallyResizableKey]];
        [self setVerticallyResizable:[aCoder decodeBoolForKey:CPTextViewVerticallyResizableKey]]
    }

    return self;
}

- (void)encodeWithCoder:(CPCoder)aCoder
{
    [super encodeWithCoder:aCoder];

    [aCoder encodeObject:_delegate forKey:CPTextViewDelegateKey];
    [aCoder encodeObject:_textContainer forKey:CPTextViewContainerKey];
    [aCoder encodeObject:_insertionPointColor forKey:CPTextViewInsertionPointColorKey];
    [aCoder encodeObject:_selectedTextAttributes forKey:CPTextViewSelectedTextAttributesKey];
    [aCoder encodeBool:_allowsUndo forKey:CPTextViewAllowsUndoKey];
    [aCoder encodeBool:_usesFontPanel forKey:CPTextViewUsesFontPanelKey];
    [aCoder encodeBool:_usesRuler forKey:CPTextViewUsesRulerKey];
    [aCoder encodeBool:_isHorizontallyResizable forKey:CPTextViewHorizontallyResizableKey];
    [aCoder encodeBool:_isVerticallyResizable forKey:CPTextViewVerticallyResizableKey];
    [aCoder encodeSize:_maxSize forKey:CPMaxSize];
}

@end


/* @ignore
    A filled rectangle behind the text of a text view: a part of a background color or of the selection. A box that
    was added later is in front of the earlier ones.
*/
@implementation _CPTextBackgroundBox : CPObject
{
    DOMElement  _boxDOM;
    CGRect      _rect;
    CPString    _colorString;
}

- (id)initWithTextView:(CPTextView)aTextView
{
    if ((self = [super init]) && CPDOMAvailable)
    {
        _boxDOM = document.createElement("span");
        _boxDOM.style.position = "absolute";
        _boxDOM.style.visibility = "visible";
        _boxDOM.style.padding = "0px";
        _boxDOM.style.margin = "0px";
        _boxDOM.style.whiteSpace = "pre";
        _boxDOM.style.zIndex = -1000;
        _boxDOM.oncontextmenu = _boxDOM.onmousedown = _boxDOM.onselectstart = function () { return false; };

        aTextView._DOMElement.appendChild(_boxDOM);
    }

    return self;
}

- (void)removeFromTextView
{
    if (CPDOMAvailable)
        _boxDOM.parentNode.removeChild(_boxDOM);
}

- (void)setRect:(CGRect)aRect color:(CPColor)aColor
{
    var colorString = [aColor cssString];

    // A text view is drawn each time the insertion point blinks. The boxes are the same then.
    if (_rect && CGRectEqualToRect(_rect, aRect) && _colorString === colorString)
        return;

    _rect = CGRectMakeCopy(aRect);
    _colorString = colorString;

    if (!CPDOMAvailable)
        return;

    _boxDOM.style.backgroundColor = colorString;
    _boxDOM.style.left = _rect.origin.x + "px";
    _boxDOM.style.top = _rect.origin.y + "px";
    _boxDOM.style.width = _rect.size.width + "px";
    _boxDOM.style.height = _rect.size.height + "px";
}

@end


@implementation _CPCaret : CPObject
{
    BOOL        _drawCaret;
    BOOL        _permanentlyVisible @accessors(property=permanentlyVisible);
    CGRect      _rect;
    CPTextView  _textView;
    CPTimer     _caretTimer;
    DOMElement  _caretDOM;
}

- (void)setRect:(CGRect)aRect
{
    _rect = CGRectCreateCopy(aRect);

    if (CPDOMAvailable)
    {
        _caretDOM.style.left = (aRect.origin.x) + "px";
        _caretDOM.style.top = (aRect.origin.y) + "px";
        _caretDOM.style.height = (aRect.size.height) + "px";
    }
}

- (id)initWithTextView:(CPTextView)aView
{
    if (self = [super init])
    {
        _textView = aView;

        if (CPDOMAvailable)
        {
            var style;

            if (!_caretDOM)
            {
                _caretDOM = document.createElement("span");
                style = _caretDOM.style;
                style.position = "absolute";
                style.visibility = "visible";
                style.padding = "0px";
                style.margin = "0px";
                style.whiteSpace = "pre";
                style.backgroundColor = "black";
                _caretDOM.style.width = "1px";
                _caretDOM.style.zIndex = 10001;
                _textView._DOMElement.appendChild(_caretDOM);
            }
        }
    }

    return self;
}

- (void)setVisibility:(BOOL)visibilityFlag stop:(BOOL)stopFlag
{
    if (CPDOMAvailable)
    {
        _caretDOM.style.visibility = visibilityFlag ? "visible" : "hidden";
    }

    if (!visibilityFlag && stopFlag)
        [self stopBlinking];
}

- (void)setVisibility:(BOOL)visibilityFlag
{
    [self setVisibility:visibilityFlag stop:YES];
}

- (void)_blinkCaret:(CPTimer)aTimer
{
    _drawCaret = (!_drawCaret) || _permanentlyVisible;
    [_textView setNeedsDisplayInRect:_rect];
}

- (void)startBlinking
{
    _drawCaret = YES;

    if ([self isBlinking])
        return;

    _caretTimer = [CPTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(_blinkCaret:) userInfo:nil repeats:YES];
}

- (BOOL)isBlinking
{
    return [_caretTimer isValid];
}

- (void)stopBlinking
{
    _drawCaret = NO;

    if (_caretTimer)
    {
        [_caretTimer invalidate];
        _caretTimer = nil;
    }
}

- (void)_drawCaretAtLocation:(int)aLoc
{
    var layoutManager = _textView._layoutManager,
        index = [_textView _indexOfLaidOutCharacterAtLocation:aLoc],
        rect = [layoutManager boundingRectForGlyphRange:CPMakeRange(index, 1) inTextContainer:_textView._textContainer];

    if (aLoc >= [_textView _endOfLaidOutText])
        rect.origin.x = CGRectGetMaxX(rect);

    [self setRect:rect];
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


@class _CPTextFieldValueBinder;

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
