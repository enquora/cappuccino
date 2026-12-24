/*
 * CPTextStorage.j
 * AppKit
 *
 * Created by Emmanuel Maillard on 27/02/2010.
 * Copyright Emmanuel Maillard 2010.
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


@import <Foundation/CPNotificationCenter.j>
@import <Foundation/CPAttributedString.j>

@import "CPText.j"
@import "CPFont.j"
@import "CPTextAttachment.j"

@class CPLayoutManager;

CPTextStorageEditedAttributes = 1;
CPTextStorageEditedCharacters = 2;

CPTextStorageWillProcessEditingNotification = @"CPTextStorageWillProcessEditingNotification";
CPTextStorageDidProcessEditingNotification = @"CPTextStorageDidProcessEditingNotification";

@protocol CPTextStorageDelegate <CPObject>

- (void)textStorageWillProcessEditing:(CPNotification)aNotification;
- (void)textStorageDidProcessEditing:(CPNotification)aNotification;

@end

CPAttachmentCharacter = 65532; // "\ufffc";
_CPAttachmentCharacterAsString = String.fromCharCode(CPAttachmentCharacter);

_CPAttachmentView      = "_CPAttachmentView";
_CPAttachmentInvisible = "_CPAttachmentInvisible";

var CPTextStorageDelegate_textStorageWillProcessEditing_ = 1 << 1,
    CPTextStorageDelegate_textStorageDidProcessEditing_ = 1 << 2;

/*!
    @ingroup appkit
    @class CPTextStorage
*/
@implementation CPTextStorage : CPMutableAttributedString
{
    CPColor                         _foregroundColor @accessors(property=foregroundColor);
    CPFont                          _font            @accessors(property=font);
    CPMutableArray                  _layoutManagers  @accessors(getter=layoutManagers);
    CPRange                         _editedRange     @accessors(getter=editedRange);
    id <CPTextStorageDelegate>      _delegate        @accessors(property=delegate);
    int                             _changeInLength  @accessors(property=changeInLength);
    unsigned                        _editedMask      @accessors(property=editedMask);

    int                             _editCount; // {begin,end}Editing counter
    unsigned                        _implementedDelegateMethods;
}


// MARK: -
// MARK: Init methods

- (id)initWithString:(CPString)aString attributes:(CPDictionary)attributes
{
    self = [super initWithString:aString attributes:attributes];

    if (self)
    {
        _layoutManagers = [[CPMutableArray alloc] init];
        _editedRange = CPMakeRange(CPNotFound, 0);
        _changeInLength = 0;
        _editedMask = 0;
        _editCount = 0;
    }

    return self;
}

- (id)initWithString:(CPString)aString
{
    return [self initWithString:aString attributes:nil];
}

- (id)init
{
    return [self initWithString:@"" attributes:nil];
}


// MARK: -
// MARK: Delegate methods

- (void)setDelegate:(id <CPTextStorageDelegate>)aDelegate
{
    if (_delegate === aDelegate)
        return;

    _implementedDelegateMethods = 0;
    _delegate = aDelegate;

    if (_delegate)
    {
        if ([_delegate respondsToSelector:@selector(textStorageWillProcessEditing:)])
            _implementedDelegateMethods |= CPTextStorageDelegate_textStorageWillProcessEditing_;

        if ([_delegate respondsToSelector:@selector(textStorageDidProcessEditing:)])
            _implementedDelegateMethods |= CPTextStorageDelegate_textStorageDidProcessEditing_;
    }
}


// MARK: -
// MARK: Layout manager methods

- (void)addLayoutManager:(CPLayoutManager)aManager
{
    if ([_layoutManagers containsObject:aManager])
        return;

    [aManager setTextStorage:self];
    [_layoutManagers addObject:aManager];
}

- (void)removeLayoutManager:(CPLayoutManager)aManager
{
    if (![_layoutManagers containsObject:aManager])
        return;

    [aManager setTextStorage:nil];
    [_layoutManagers removeObject:aManager];
}

- (void)invalidateAttributesInRange:(CPRange)aRange
{
    /* FIXME: stub */
}


// MARK: -
// MARK: Editing methods

- (void)processEditing
{
    [self _sendDelegateWillProcessEditingNotification];
    [self invalidateAttributesInRange:[self editedRange]];
    [self _sendDelegateDidProcessEditingNotification];

    var c = [_layoutManagers count];

    for (var i = 0; i < c; i++)
    {
        [[_layoutManagers objectAtIndex:i] textStorage:self
                                                edited:_editedMask
                                                 range:_editedRange
                                        changeInLength:_changeInLength
                                      invalidatedRange:_editedRange];
    }

    _editedRange.location = CPNotFound;
    _editedMask = 0;
    _changeInLength = 0;
}

- (void)beginEditing
{
    if (_editCount == 0)
        _editedRange = CPMakeRange(CPNotFound, 0);

    _editCount++;
}

- (void)endEditing
{
    _editCount--;

    if (_editCount == 0)
        [self processEditing];
}

/*!
    Records a change of the text or its attributes. A method that changes the characters or the
    attributes sends this message after each change. Between \c -beginEditing and \c -endEditing the
    changes are collected. Outside such a group each change is processed at once.
    @param editedMask what has changed: \c CPTextStorageEditedCharacters,
    \c CPTextStorageEditedAttributes or both
    @param aRange the range of the changed characters, as it was before the change
    @param lengthChange the number of characters added, or the negative number of characters removed
*/
- (void)edited:(unsigned)editedMask range:(CPRange)aRange changeInLength:(int)lengthChange
{
    /*
        Both ranges describe the text before this change. The range that covers them therefore
        becomes longer or shorter by this change, wherever in the range it stands.

        2026-12-24: Problem: if text was inserted above an earlier change of the same group, the
        range ended before the end of that change, and the text view could go on showing the old
        line. Cause: the length of the new change was added before the ranges were joined, so the
        earlier change did not move.
    */
    var changedRange = _editedRange.location === CPNotFound ? CPMakeRangeCopy(aRange) : CPUnionRange(_editedRange, aRange);

    changedRange.length += lengthChange;

    _editedRange = changedRange;
    _editedMask |= editedMask;
    _changeInLength += lengthChange;

    if (_editCount === 0)
        [self processEditing];
}

/*
    Each change is reported once, by the method that makes it, and only after it is made. An insertion
    that is refused with an exception is therefore not reported.

    -addAttribute:value:range:, -appendAttributedString: and -deleteCharactersInRange: are inherited.
    They send one of the messages below, which reports the change.

    2026-12-24: Problem: text added with -appendAttributedString: or -insertAttributedString:atIndex:,
    text set with -setAttributedString:, and attributes set with -setAttributes:range: did not appear
    in the text view. Cause: these methods were inherited and reported nothing. The deletion of n
    characters was reported as a change of -2n, because -deleteCharactersInRange: and the method it
    sends both reported it.
*/

- (void)setAttributes:(CPDictionary)aDictionary range:(CPRange)aRange
{
    [super setAttributes:aDictionary range:aRange];
    [self edited:CPTextStorageEditedAttributes range:aRange changeInLength:0];
}

- (void)addAttributes:(CPDictionary)aDictionary range:(CPRange)aRange
{
    [super addAttributes:aDictionary range:aRange];
    [self edited:CPTextStorageEditedAttributes range:aRange changeInLength:0];
}

- (void)removeAttribute:(CPString)anAttribute range:(CPRange)aRange
{
    [super removeAttribute:anAttribute range:aRange];
    [self edited:CPTextStorageEditedAttributes range:aRange changeInLength:0];
}

- (void)replaceCharactersInRange:(CPRange)aRange withString:(CPString)aString
{
    [super replaceCharactersInRange:aRange withString:aString];
    [self edited:CPTextStorageEditedCharacters range:aRange changeInLength:([aString length] - aRange.length)];
}

- (void)insertAttributedString:(CPAttributedString)aString atIndex:(CPUInteger)anIndex
{
    [super insertAttributedString:aString atIndex:anIndex];
    [self edited:(CPTextStorageEditedAttributes | CPTextStorageEditedCharacters) range:CPMakeRange(anIndex, 0) changeInLength:[aString length]];
}

- (void)setAttributedString:(CPAttributedString)aString
{
    var previousLength = [self length];

    [super setAttributedString:aString];
    [self edited:(CPTextStorageEditedAttributes | CPTextStorageEditedCharacters) range:CPMakeRange(0, previousLength) changeInLength:([self length] - previousLength)];
}

/*
    The inherited method deletes the range, then inserts aString. The group makes one report of both.
*/
- (void)replaceCharactersInRange:(CPRange)aRange withAttributedString:(CPAttributedString)aString
{
    [self beginEditing];
    [super replaceCharactersInRange:aRange withAttributedString:aString];
    [self endEditing];
}

- (CPAttributedString)attributedSubstringFromRange:(CPRange)aRange
{
    if (!aRange.length)
        return [CPAttributedString new];

    return [super attributedSubstringFromRange:aRange];
}

/*!
    Returns an instance of CPTextStorage that contains one attachment character for anAttachment.
    The attachment is treated as an individual character during editing.

    anAttachment is either a CPTextAttachment, as in Cocoa, or a view. A CPTextAttachment is
    stored as the character's CPAttachmentAttributeName attribute, and its view is laid out as
    the character. A view is inserted into the text directly; this works only with views that
    conform to the CPCoding protocol.
*/

+ (id)attributedStringWithAttachment:(id)anAttachment
{
    var result = [[self alloc] initWithString:_CPAttachmentCharacterAsString];

    if ([anAttachment isKindOfClass:[CPTextAttachment class]])
        [result setAttributes:@{CPAttachmentAttributeName:anAttachment, _CPAttachmentView:[anAttachment _attachmentView]} range:CPMakeRange(0, 1)];
    else
        [result setAttributes:@{_CPAttachmentView:anAttachment} range:CPMakeRange(0, 1)];

    return result;
}

@end


@implementation CPTextStorage (CPTextStorageDelegate)

- (void)_sendDelegateWillProcessEditingNotification
{
    if (_implementedDelegateMethods & CPTextStorageDelegate_textStorageWillProcessEditing_)
        [_delegate textStorageWillProcessEditing:[[CPNotification alloc] initWithName:CPTextStorageWillProcessEditingNotification object:self userInfo:nil]];

    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextStorageWillProcessEditingNotification object:self];
}

- (void)_sendDelegateDidProcessEditingNotification
{
    if (_implementedDelegateMethods & CPTextStorageDelegate_textStorageDidProcessEditing_)
        [_delegate textStorageWillProcessEditing:[[CPNotification alloc] initWithName:CPTextStorageDidProcessEditingNotification object:self userInfo:nil]];

    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextStorageDidProcessEditingNotification object:self];
}

@end
