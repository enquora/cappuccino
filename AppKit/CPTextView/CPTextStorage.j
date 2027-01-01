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
@import "CPParagraphStyle.j"
@import "CPTextAttachment.j"
@import "CPTextList.j"
@import "_CPControlCharacters.j"

@class CPLayoutManager;

@typedef CPTextStorageEditActions
CPTextStorageEditedAttributes = 1;
CPTextStorageEditedCharacters = 2;

CPTextStorageWillProcessEditingNotification = @"CPTextStorageWillProcessEditingNotification";
CPTextStorageDidProcessEditingNotification = @"CPTextStorageDidProcessEditingNotification";

/*
    The delegate is told of each change, or of each group of changes, from -processEditing. The first
    method is sent before the attributes are fixed. There the delegate may change characters and
    attributes. The second is sent before the layout managers are told. There the delegate may change
    attributes only.

    -textStorageWillProcessEditing: and -textStorageDidProcessEditing: are deprecated in AppKit. New
    code uses the first two methods.
*/
@protocol CPTextStorageDelegate <CPObject>

@optional
- (void)textStorage:(CPTextStorage)aTextStorage willProcessEditing:(CPTextStorageEditActions)editedMask range:(CPRange)editedRange changeInLength:(CPInteger)lengthChange;
- (void)textStorage:(CPTextStorage)aTextStorage didProcessEditing:(CPTextStorageEditActions)editedMask range:(CPRange)editedRange changeInLength:(CPInteger)lengthChange;

- (void)textStorageWillProcessEditing:(CPNotification)aNotification;
- (void)textStorageDidProcessEditing:(CPNotification)aNotification;

@end

CPAttachmentCharacter = 65532; // "\ufffc";
_CPAttachmentCharacterAsString = String.fromCharCode(CPAttachmentCharacter);

_CPAttachmentView      = "_CPAttachmentView";
_CPAttachmentInvisible = "_CPAttachmentInvisible";

var CPTextStorageDelegate_textStorageWillProcessEditing_                            = 1 << 1,
    CPTextStorageDelegate_textStorageDidProcessEditing_                             = 1 << 2,
    CPTextStorageDelegate_textStorage_willProcessEditing_range_changeInLength_      = 1 << 3,
    CPTextStorageDelegate_textStorage_didProcessEditing_range_changeInLength_       = 1 << 4;

/*!
    @ingroup appkit
    @class CPTextStorage
*/
@implementation CPTextStorage : CPMutableAttributedString
{
    CPColor                         _foregroundColor @accessors(property=foregroundColor);
    CPFont                          _font            @accessors(property=font);
    CPMutableArray                  _layoutManagers;
    CPRange                         _editedRange;
    CPRange                         _editedCharacterRange;
    id <CPTextStorageDelegate>      _delegate        @accessors(property=delegate);
    int                             _changeInLength;
    unsigned                        _editedMask;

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
        _editedCharacterRange = CPMakeRange(CPNotFound, 0);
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

        if ([_delegate respondsToSelector:@selector(textStorage:willProcessEditing:range:changeInLength:)])
            _implementedDelegateMethods |= CPTextStorageDelegate_textStorage_willProcessEditing_range_changeInLength_;

        if ([_delegate respondsToSelector:@selector(textStorage:didProcessEditing:range:changeInLength:)])
            _implementedDelegateMethods |= CPTextStorageDelegate_textStorage_didProcessEditing_range_changeInLength_;
    }
}


// MARK: -
// MARK: Layout manager methods

/*!
    Returns a new array with the layout managers of the text storage. Changes to the array do not change
    the text storage. Use \c -addLayoutManager: and \c -removeLayoutManager: for that.
*/
- (CPArray)layoutManagers
{
    return [_layoutManagers copy];
}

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

/* @ignore
    Gives all layout managers to aTextStorage. Each goes from one text storage to the other in a single
    step, so its text views always have a text, and keep their selections as far as the new text allows.
*/
- (void)_transferLayoutManagersToTextStorage:(CPTextStorage)aTextStorage
{
    var layoutManagers = _layoutManagers;

    _layoutManagers = [[CPMutableArray alloc] init];

    for (var i = 0, count = [layoutManagers count]; i < count; i++)
        [aTextStorage addLayoutManager:layoutManagers[i]];
}


// MARK: -
// MARK: Editing methods

/*
    The three methods below describe the change that the layout managers have not been told of yet. The
    delegate can use them while it is told of a change. They only return values. The change itself is
    recorded by -edited:range:changeInLength:.

    2026-12-24: Problem: if a delegate extended the range from -editedRange, for example to whole
    paragraphs, the layout managers were told of that range instead of the changed one. Cause: the
    method returned the object in which the text storage records the range. A range is an object in
    JavaScript, where it is a value in C.
*/

/*!
    Returns what has changed: \c CPTextStorageEditedCharacters, \c CPTextStorageEditedAttributes or
    both, or 0 if nothing has.
*/
- (CPTextStorageEditActions)editedMask
{
    return _editedMask;
}

/*!
    Returns the range of the changed characters, as it is after the change, or {CPNotFound, 0} if
    nothing has changed.
*/
- (CPRange)editedRange
{
    return CPMakeRangeCopy(_editedRange);
}

/*!
    Returns the number of characters that the change has added to the text, or the negative number of
    characters that it has removed.
*/
- (CPInteger)changeInLength
{
    return _changeInLength;
}

/* @ignore
    Returns the part of \c -editedRange from the first to the last character that is new. Outside of it, only
    attributes have changed.
*/
- (CPRange)_rangeOfEditedCharacters
{
    return CPMakeRangeCopy(_editedCharacterRange);
}

/*!
    Fixes the attributes of the characters in \c aRange, see \c -fixAttributesInRange:.
    \c -processEditing sends this message after each change or group of changes.
*/
- (void)invalidateAttributesInRange:(CPRange)aRange
{
    /*
        2026-12-24: Problem: a centered line became left aligned when text without a paragraph style
        was added after it, and that text began with the line break that ends the line. Cause: this
        method did nothing, so the line break kept no style while the rest of its line had one. A line
        is aligned by the style of its last character.
    */
    [self fixAttributesInRange:aRange];
}

/*!
    Returns NO: a text storage fixes its attributes with each change, or when a group of changes ends, and
    does not wait until they are read.
*/
- (BOOL)fixesAttributesLazily
{
    return NO;
}

/*!
    Does nothing, because a text storage does not wait until its attributes are read, see
    \c -fixesAttributesLazily. In AppKit a subclass that does wait sends this message before it returns
    attributes. Such a subclass can send it here as well.
*/
- (void)ensureAttributesAreFixedInRange:(CPRange)aRange
{
}

/*!
    Completes a change or a group of changes. The delegate is told first, then the attributes are
    fixed, then the delegate is told again, and last the layout managers are told.
    \c -edited:range:changeInLength: and \c -endEditing send this message.

    The layout managers are told of two ranges: the one that was edited, and one that also covers the
    characters whose attributes were fixed.
*/
- (void)processEditing
{
    /*
        The changes that the delegate makes here are collected as in a group. They belong to the
        change that it is told of, and the layout managers are told of all of them together.

        2026-12-24: Problem: a delegate that changed the text or its attributes when it was told of a
        change, for example to color a word, was told again without end. Cause: its own change was
        processed at once, and the delegate was told of that change too.
    */
    _editCount++;

    var editedRange = _editedRange;

    try
    {
        [self _sendDelegateWillProcessEditingNotification];

        editedRange = _editedRange;

        // A group can end without a change.
        if (editedRange.location !== CPNotFound)
            [self invalidateAttributesInRange:CPMakeRangeCopy(editedRange)];

        var fixedRange = _editedRange;

        [self _sendDelegateDidProcessEditingNotification];

        // Every change makes a new range. A change that the delegate makes here is an edit as well.
        if (_editedRange !== fixedRange)
            editedRange = _editedRange;
    }
    finally
    {
        // Also after an exception in the delegate. The change is then reported with the next one.
        _editCount--;
    }

    var c = [_layoutManagers count];

    for (var i = 0; i < c; i++)
    {
        [[_layoutManagers objectAtIndex:i] textStorage:self
                                                edited:_editedMask
                                                 range:editedRange
                                        changeInLength:_changeInLength
                                      invalidatedRange:_editedRange];
    }

    _editedRange = CPMakeRange(CPNotFound, 0);
    _editedCharacterRange = CPMakeRange(CPNotFound, 0);
    _editedMask = 0;
    _changeInLength = 0;
}

- (void)beginEditing
{
    _editCount++;
}

- (void)endEditing
{
    _editCount--;

    if (_editCount == 0)
        [self processEditing];
}

/* @ignore
    Returns whether a group of changes is open. The layout managers do not know of these changes yet.
*/
- (BOOL)_isEditing
{
    return _editCount > 0;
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
    var rangeAfterChange = function(aFormerRange)
    {
        var changedRange = aFormerRange.location === CPNotFound ? CPMakeRangeCopy(aRange) : CPUnionRange(aFormerRange, aRange);

        changedRange.length += lengthChange;

        return changedRange;
    };

    _editedRange = rangeAfterChange(_editedRange);

    if (editedMask & CPTextStorageEditedCharacters)
        _editedCharacterRange = rangeAfterChange(_editedCharacterRange);

    _editedMask |= editedMask;
    _changeInLength += lengthChange;

    if (_editCount === 0)
        [self processEditing];
}

/*
    Every change of the text goes through the two methods below, and each of them reports the change
    after it is made. The other methods are inherited. They send these two messages, and make a group of
    a change in several steps, so it is reported once.

    A subclass that keeps its text in an object of its own overrides -string,
    -attributesAtIndex:effectiveRange: and the two methods below. Its versions of the two methods send
    -edited:range:changeInLength: after each change, as these do.

    2026-12-24: Problem: text added with -appendAttributedString: or -insertAttributedString:atIndex:,
    text set with -setAttributedString:, and attributes set with -setAttributes:range: did not appear
    in the text view. Cause: these methods were inherited, changed the text directly and reported
    nothing.
*/

- (void)setAttributes:(CPDictionary)aDictionary range:(CPRange)aRange
{
    [super setAttributes:aDictionary range:aRange];
    [self edited:CPTextStorageEditedAttributes range:aRange changeInLength:0];
}

- (void)replaceCharactersInRange:(CPRange)aRange withString:(CPString)aString
{
    [super replaceCharactersInRange:aRange withString:aString];
    [self edited:CPTextStorageEditedCharacters range:aRange changeInLength:([aString length] - aRange.length)];
}

/*!
    Does what the method of CPAttributedString does, and also accepts a view instead of an attachment.
    The view is laid out as the attachment character, and is edited, copied and undone with it. It has to
    conform to the CPCoding protocol.

    The tables that come from RTF and Markdown are such views.
    @param anAttachment a CPTextAttachment, or a view
    @return a text storage with one attachment character
*/
+ (CPAttributedString)attributedStringWithAttachment:(id)anAttachment
{
    if ([anAttachment isKindOfClass:[CPTextAttachment class]])
        return [super attributedStringWithAttachment:anAttachment];

    var result = [[self alloc] initWithString:_CPAttachmentCharacterAsString];

    [result setAttributes:@{_CPAttachmentView:anAttachment} range:CPMakeRange(0, 1)];

    return result;
}

@end


@implementation CPAttributedString (CPAttributedStringAttachmentConveniences)

/*!
    Returns an attributed string with one character, \c CPAttachmentCharacter, that stands for an
    attachment. The attachment is the character's \c CPAttachmentAttributeName attribute. Insert the
    string into a text to place the attachment there.
    @param anAttachment the attachment
    @return an attributed string of the class that receives the message
*/
+ (CPAttributedString)attributedStringWithAttachment:(CPTextAttachment)anAttachment
{
    /*
        2026-12-24: Problem: [CPAttributedString attributedStringWithAttachment:] raised an exception.
        Cause: only CPTextStorage had this method.
    */
    var result = [[self alloc] initWithString:_CPAttachmentCharacterAsString];

    // The text is laid out with the view of the attachment.
    [result setAttributes:@{CPAttachmentAttributeName:anAttachment, _CPAttachmentView:[anAttachment _attachmentView]} range:CPMakeRange(0, 1)];

    return result;
}

/* @ignore
    Calls aFunction with each CPTextAttachment of the string and the index of its character, in the order of the text.
    The function may change the attributes of the string.
*/
- (void)_enumerateTextAttachmentsUsingFunction:(Function /*(CPTextAttachment anAttachment, unsigned anIndex)*/)aFunction
{
    var string = [self string],
        index = string.indexOf(_CPAttachmentCharacterAsString);

    while (index !== -1)
    {
        var attachment = [self attribute:CPAttachmentAttributeName atIndex:index effectiveRange:nil];

        if ([attachment isKindOfClass:[CPTextAttachment class]])
            aFunction(attachment, index);

        index = string.indexOf(_CPAttachmentCharacterAsString, index + 1);
    }
}

/* @ignore
    Returns the index of the first character that stands for anAttachment, or CPNotFound.
*/
- (unsigned)_indexOfTextAttachment:(CPTextAttachment)anAttachment
{
    var result = CPNotFound;

    [self _enumerateTextAttachmentsUsingFunction:function(aTextAttachment, anIndex)
    {
        if (result === CPNotFound && aTextAttachment === anAttachment)
            result = anIndex;
    }];

    return result;
}

/* @ignore
    Gives the character of each CPTextAttachment the view with which the text is laid out. A string from an archive,
    such as the pasteboard, holds the attachments without their views.
*/
- (void)_addTextAttachmentViews
{
    [self _enumerateTextAttachmentsUsingFunction:function(anAttachment, anIndex)
    {
        [self addAttribute:_CPAttachmentView value:[anAttachment _attachmentView] range:CPMakeRange(anIndex, 1)];
    }];
}

/* @ignore
    Returns a copy of the string for an archive, without the views of its CPTextAttachments. An attachment archives the
    data of its image, and makes a new view when it is needed, see -_addTextAttachmentViews. A view that is in the text
    without an attachment, such as a table, stays.
*/
- (CPAttributedString)_attributedStringForArchiving
{
    var result = [[CPAttributedString alloc] initWithAttributedString:self];

    [result _enumerateTextAttachmentsUsingFunction:function(anAttachment, anIndex)
    {
        [result removeAttribute:_CPAttachmentView range:CPMakeRange(anIndex, 1)];
    }];

    return result;
}

@end


@implementation CPTextStorage (CPTextStorageDelegate)

- (void)_sendDelegateWillProcessEditingNotification
{
    if (_implementedDelegateMethods & CPTextStorageDelegate_textStorage_willProcessEditing_range_changeInLength_)
        [_delegate textStorage:self willProcessEditing:_editedMask range:CPMakeRangeCopy(_editedRange) changeInLength:_changeInLength];

    if (_implementedDelegateMethods & CPTextStorageDelegate_textStorageWillProcessEditing_)
        [_delegate textStorageWillProcessEditing:[[CPNotification alloc] initWithName:CPTextStorageWillProcessEditingNotification object:self userInfo:nil]];

    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextStorageWillProcessEditingNotification object:self];
}

- (void)_sendDelegateDidProcessEditingNotification
{
    if (_implementedDelegateMethods & CPTextStorageDelegate_textStorage_didProcessEditing_range_changeInLength_)
        [_delegate textStorage:self didProcessEditing:_editedMask range:CPMakeRangeCopy(_editedRange) changeInLength:_changeInLength];

    /*
        2026-12-24: Problem: a delegate never received -textStorageDidProcessEditing:, and one that has
        only this method raised an exception at every change. Cause: -textStorageWillProcessEditing: was
        sent here.
    */
    if (_implementedDelegateMethods & CPTextStorageDelegate_textStorageDidProcessEditing_)
        [_delegate textStorageDidProcessEditing:[[CPNotification alloc] initWithName:CPTextStorageDidProcessEditingNotification object:self userInfo:nil]];

    [[CPNotificationCenter defaultCenter] postNotificationName:CPTextStorageDidProcessEditingNotification object:self];
}

@end


/*
    A change of the text or its attributes can leave attributes that contradict each other. These methods
    correct them. A text storage does this itself after each change. Any other attributed string does it
    when it receives one of these messages.
*/
@implementation CPAttributedString (CPAttributeFixing)

/*!
    Fixes the attributes in \c aRange that contradict each other after a change. Ordinary characters lose
    their attachment, and every paragraph gets one paragraph style. Each attribute has a method of its
    own: \c -fixAttachmentAttributeInRange:, \c -fixFontAttributeInRange: and
    \c -fixParagraphStyleAttributeInRange:.
    @param aRange the range of the characters that have changed. The paragraph styles are fixed in the
    whole paragraphs around it.
    @exception CPRangeException if the range lies outside the receiver's bounds.
*/
- (void)fixAttributesInRange:(CPRange)aRange
{
    [self fixAttachmentAttributeInRange:aRange];
    [self fixFontAttributeInRange:aRange];
    [self fixParagraphStyleAttributeInRange:aRange];
}

/*!
    Removes the attachment from every character in \c aRange that is not an attachment character.
    @param aRange a range of characters
    @exception CPRangeException if the range lies outside the receiver's bounds.
*/
- (void)fixAttachmentAttributeInRange:(CPRange)aRange
{
    /*
        2026-12-24: Problem: text that was typed directly after a table was missing when it was copied as
        RTF. Cause: new text takes the attributes of the character before it. The attachment was one of
        them and stayed on the text, so the table was written in place of the text.
    */
    raiseUnlessRangeIsInText(self, aRange);

    var string = [self string],
        location = aRange.location,
        end = CPMaxRange(aRange);

    while (location < end)
    {
        var effectiveRange = CPMakeRange(location, 0),
            attributes = [self attributesAtIndex:location effectiveRange:effectiveRange],
            runEnd = MIN(MAX(CPMaxRange(effectiveRange), location + 1), end);

        if ([attributes containsKey:CPAttachmentAttributeName] || [attributes containsKey:_CPAttachmentView])
        {
            // The pieces are the ordinary text between the attachment characters of this run.
            var pieces = string.substring(location, runEnd).split(_CPAttachmentCharacterAsString),
                pieceStart = location;

            for (var i = 0; i < pieces.length; i++)
            {
                var pieceRange = CPMakeRange(pieceStart, pieces[i].length);

                if (pieceRange.length)
                {
                    [self removeAttribute:CPAttachmentAttributeName range:pieceRange];
                    [self removeAttribute:_CPAttachmentView range:pieceRange];
                }

                pieceStart = CPMaxRange(pieceRange) + 1;
            }
        }

        location = runEnd;
    }
}

/*!
    Leaves the fonts in \c aRange as they are. In AppKit a character that its font does not have receives
    a font that has it. A browser chooses such a font itself when it draws the character, and does not
    tell a page which one. A subclass can override this method.
    @param aRange a range of characters
    @exception CPRangeException if the range lies outside the receiver's bounds.
*/
- (void)fixFontAttributeInRange:(CPRange)aRange
{
    raiseUnlessRangeIsInText(self, aRange);
}

/*!
    Gives all characters of a paragraph the paragraph style of its first character. If the first character
    has no paragraph style, the others lose theirs.
    @param aRange a range of characters. Every paragraph with a character in it is fixed as a whole. An
    empty range stands for the paragraph at that place.
    @exception CPRangeException if the range lies outside the receiver's bounds.
*/
- (void)fixParagraphStyleAttributeInRange:(CPRange)aRange
{
    raiseUnlessRangeIsInText(self, aRange);

    var paragraphRanges = [self _paragraphRangesInRange:aRange];

    for (var i = 0; i < paragraphRanges.length; i++)
    {
        var paragraphRange = paragraphRanges[i];

        // The end of the text, after a line break or in an empty text, has no characters to fix.
        if (!paragraphRange.length)
            return;

        var styledRange = CPMakeRange(paragraphRange.location, 0),
            paragraphStyle = [self attribute:CPParagraphStyleAttributeName
                                     atIndex:paragraphRange.location
                       longestEffectiveRange:styledRange
                                     inRange:paragraphRange],
            restRange = CPMakeRange(CPMaxRange(styledRange), CPMaxRange(paragraphRange) - CPMaxRange(styledRange));

        if (restRange.length && paragraphStyle)
            [self addAttribute:CPParagraphStyleAttributeName value:paragraphStyle range:restRange];
        else if (restRange.length)
            [self removeAttribute:CPParagraphStyleAttributeName range:restRange];
    }
}

@end

/*
    The characters of a text with attributes, as the user sees them. The string says which of them belong together, see
    -rangeOfComposedCharacterSequenceAtIndex: in CPString.j.
*/
@implementation CPAttributedString (CPCharacters)

/* @ignore
    Returns the end of the character at aLocation if aDirection is 1, or the start of the character before it if
    aDirection is -1. At the end or start of the text, that is the end or start itself.

    2026-12-25: Problem: an emoji, or a letter with a separate accent, needed several presses of an arrow key to pass,
    and Delete left a broken character. Cause: each place in the text counted as a character, but such a character takes
    up several. This method keeps it whole.
*/
- (int)_locationOfCharacterFromLocation:(int)aLocation direction:(int)aDirection
{
    var string = [self string];

    if (aDirection > 0)
        return aLocation < string.length ? CPMaxRange([string rangeOfComposedCharacterSequenceAtIndex:aLocation]) : aLocation;

    return aLocation > 0 ? [string rangeOfComposedCharacterSequenceAtIndex:aLocation - 1].location : 0;
}

@end

/*
    Maps aLocation across the replacement of aRange by aLength characters so it
    stays adjacent to the same character; locations inside aRange map to the end
    of the replacement.
*/
function _CPLocationAfterReplacement(aLocation, aRange, aLength)
{
    if (aLocation >= CPMaxRange(aRange))
        return aLocation + aLength - aRange.length;

    return aLocation > aRange.location ? aRange.location + aLength : aLocation;
}

/*
    Finds the characters that decide in which direction a paragraph is written. Its four groups are:

    1. the beginning of an isolate, which is a part of the text with a direction of its own
    2. the end of an isolate
    3. a letter that is written from right to left, or a mark that stands for one
    4. a letter that is written from left to right, or the mark that stands for one

    Unicode calls the characters of the last two groups strong. A few digits and symbols are strong as well. They are
    not found here, because a regular expression cannot ask for the direction of a character. The ranges in the third
    group are those that Unicode reserves for scripts written from right to left.
*/
var _CPWritingDirectionExpression = new RegExp("([\\u2066-\\u2068])|(\\u2069)|" +
        "([\\u200F\\u061C]|(?=[\\u0590-\\u08FF\\uFB1D-\\uFDFF\\uFE70-\\uFEFF\\u{10800}-\\u{10FFF}\\u{1E800}-\\u{1EFFF}])\\p{L})|" +
        "(\\u200E|\\p{L})", "gu");

/*
    Returns the natural direction of a paragraph, which is that of its first strong character outside an isolate. A
    paragraph without such a character is written from left to right. These are the rules P2 and P3 of the Unicode
    Bidirectional Algorithm, see https://www.unicode.org/reports/tr9/.
    @param aString the text of the paragraph
*/
var _CPNaturalWritingDirection = function(aString)
{
    var depth = 0,
        match;

    _CPWritingDirectionExpression.lastIndex = 0;

    while (match = _CPWritingDirectionExpression.exec(aString))
    {
        if (match[1])
            depth++;
        else if (match[2])
            depth = MAX(0, depth - 1);
        else if (!depth)
            return match[3] ? CPWritingDirectionRightToLeft : CPWritingDirectionLeftToRight;
    }

    return CPWritingDirectionLeftToRight;
};

/*
    The paragraphs and line ends of a text with attributes. The string says where its paragraphs begin and end, see
    -paragraphRangeForRange: in CPString.j. That method raises an exception if a range reaches outside the text. The
    methods here limit the range to the text, and there is no line end outside it.
*/
@implementation CPAttributedString (CPParagraphs)

/* @ignore
    Returns the range of the paragraphs that contain the characters of a range, with the line end of the last one.
*/
- (CPRange)_paragraphRangeForRange:(CPRange)aRange
{
    var string = [self string],
        start = MIN(MAX(aRange.location, 0), string.length),
        end = MIN(MAX(CPMaxRange(aRange), start), string.length);

    return [string paragraphRangeForRange:CPMakeRange(start, end - start)];
}

/* @ignore
    Returns the range of the paragraph at an index, with its line end.
*/
- (CPRange)_paragraphRangeForIndex:(unsigned)anIndex
{
    return [self _paragraphRangeForRange:CPMakeRange(anIndex, 0)];
}

/* @ignore
    Returns the range of each paragraph that has a character in a range, in the order of the text. An empty range
    stands for the paragraph at that place. At the end of the text that can be an empty one.
*/
- (CPArray)_paragraphRangesInRange:(CPRange)aRange
{
    var paragraphRanges = [],
        location = aRange.location,
        end = MIN(CPMaxRange(aRange), [self length]);

    do
    {
        var paragraphRange = [self _paragraphRangeForIndex:location];

        paragraphRanges.push(paragraphRange);
        location = CPMaxRange(paragraphRange);
    }
    while (location < end);

    return paragraphRanges;
}

/* @ignore
    Returns the direction in which the paragraph at an index is written, from left to right or from right to left. If
    its style says that the direction is natural, or if it has no style, its text decides.
*/
- (CPWritingDirection)_writingDirectionOfParagraphAtIndex:(unsigned)anIndex
{
    var range = [self _paragraphRangeForIndex:anIndex];

    // The empty paragraph at the end of the text has no attributes.
    if (!range.length)
        return CPWritingDirectionLeftToRight;

    var style = [self attribute:CPParagraphStyleAttributeName atIndex:range.location effectiveRange:nil] || [CPParagraphStyle defaultParagraphStyle],
        direction = [style baseWritingDirection];

    return direction === CPWritingDirectionNatural ? _CPNaturalWritingDirection([[self string] substringWithRange:range]) : direction;
}

/*
    Returns the end of the paragraph at aLocation, excluding its separator.
*/
- (int)_endOfParagraphAtLocation:(int)aLocation
{
    return MAX(aLocation, [self _endOfTextInRange:[self _paragraphRangeForIndex:aLocation]]);
}

/*
    Returns the end of a line or paragraph range, excluding its line terminator.
*/
- (int)_endOfTextInRange:(CPRange)aRange
{
    var end = CPMaxRange(aRange),
        lineEndRange = aRange.length ? [self _rangeOfLineEndAtIndex:end - 1] : nil;

    return lineEndRange ? lineEndRange.location : end;
}

/* @ignore
    Returns the start of the next paragraph after aLocation if aDirection is 1, or the start of the paragraph before it
    if aDirection is -1. In the middle of a paragraph, the latter is the start of this paragraph. Behind the last
    paragraph it is the end of the text.

    2026-12-26: Problem: next to the last letter of a paragraph, the commands that move forward passed over the next
    paragraph. From an empty line, the commands that move backward passed over the paragraph above. Cause: they found
    the paragraph with a regular expression, which looked one character too far.
*/
- (int)_locationOfParagraphFromLocation:(int)aLocation direction:(int)aDirection
{
    if (aDirection > 0)
        return CPMaxRange([self _paragraphRangeForIndex:aLocation]);

    return aLocation > 0 ? [self _paragraphRangeForIndex:aLocation - 1].location : 0;
}

- (BOOL)_isLineEndAtIndex:(int)anIndex
{
    return _CPIsLineEndCharacter([self string].charCodeAt(anIndex));
}

- (BOOL)_isParagraphEndAtIndex:(int)anIndex
{
    return _CPIsParagraphEndCharacter([self string].charCodeAt(anIndex));
}

/*
    Returns the range of the line terminator at anIndex, treating CR LF as one
    terminator; any other character yields nil.
*/
- (CPRange)_rangeOfLineEndAtIndex:(int)anIndex
{
    var string = [self string];

    if (!_CPIsLineEndCharacter(string.charCodeAt(anIndex)))
        return nil;

    if (_CPIsIndexInsideLineEnd(string, anIndex))
        return CPMakeRange(anIndex - 1, 2);

    return CPMakeRange(anIndex, _CPIsIndexInsideLineEnd(string, anIndex + 1) ? 2 : 1);
}

/* @ignore
    Returns YES if the character at an index is a space or ends its line. Both stand between words.
*/
- (BOOL)_isSpaceOrLineEndAtIndex:(int)anIndex
{
    return [self string].charCodeAt(anIndex) === 32 || [self _isLineEndAtIndex:anIndex];
}

@end

// Any character except spaces, line ends and the punctuation marks in this list.
var _CPWordCharacterExpression = new RegExp("[^-\\.,+#'\"!§$%&/\\(<\\[\\]>\\)=?`´*\\s{}\\|¶]");

/*
    The words of a text with attributes. A double-click selects them, and commands move or delete by them. What belongs
    to a word is decided in -_isWordCharacterAtIndex: alone.
*/
@implementation CPAttributedString (CPWords)

/* @ignore
    Returns YES if the character at an index belongs to a word. A period or a comma does after a digit, as in "1,000.5".
*/
- (BOOL)_isWordCharacterAtIndex:(int)anIndex
{
    var string = [self string],
        character = string.charAt(anIndex);

    if (character === "." || character === ",")
        return /[0-9]/.test(string.charAt(anIndex - 1));

    return _CPWordCharacterExpression.test(character);
}

/* @ignore
    Returns YES if a double-click at aPressedIndex also selects the character at anIndex, provided that it selects all
    characters between them: spaces and tabs from a space, and the characters of a word from anywhere else.
*/
- (BOOL)_isCharacterAtIndex:(int)anIndex selectedFromIndex:(int)aPressedIndex
{
    if (![self _isSpaceOrLineEndAtIndex:aPressedIndex])
        return [self _isWordCharacterAtIndex:anIndex];

    var character = [self string].charAt(anIndex);

    return character === " " || character === "\t";
}

/* @ignore
    Returns the range of the words at both ends of a range and of all text between them. Spaces that follow each other
    count as a word, and so does each line end.

    2026-12-26: Problem: a double-click on the first word of a paragraph also selected a bracket, a quotation mark or a
    tab before it. Cause: the word was found with a regular expression on three characters at a time. At the first
    character of a paragraph it looked at the second one.
*/
- (CPRange)_rangeOfWordsInRange:(CPRange)aRange
{
    var length = [self length],
        start = aRange.location,
        lastIndex = CPMaxRange(aRange),
        end = MIN(lastIndex + 1, length);

    if (!aRange.length && [self _isLineEndAtIndex:start])
        return [self _rangeOfLineEndAtIndex:start];

    while (start > 0 && [self _isCharacterAtIndex:start - 1 selectedFromIndex:aRange.location])
        start--;

    while (end < length && [self _isCharacterAtIndex:end selectedFromIndex:lastIndex])
        end++;

    return CPMakeRange(start, end - start);
}

/* @ignore
    Returns the end of the next word after aLocation if aDirection is 1, or the start of the word before it if
    aDirection is -1. In the middle of a word, that is the end or start of this word.

    2026-12-23: Problem: with one letter of a word left, the commands that move or delete to the end of the word went to
    the end of the next word. Cause: they looked at the character after the next one.
*/
- (int)_locationOfWordFromLocation:(int)aLocation direction:(int)aDirection
{
    var length = [self length],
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

@end

/*
    Raises an exception if aRange reaches outside aText.
*/
var raiseUnlessRangeIsInText = function(/*CPAttributedString*/aText, /*CPRange*/aRange)
{
    if (aRange.location < 0 || CPMaxRange(aRange) > [aText length])
        [CPException raise:CPRangeException reason:"tried to fix the attributes of an invalid range: " + CPStringFromRange(aRange)];
};
