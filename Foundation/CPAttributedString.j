/*
 * CPAttributedString.j
 * Foundation
 *
 * Created by Ross Boucher.
 * Copyright 2008, 280 North, Inc.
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

@import "CPArray.j"
@import "CPDictionary.j"
@import "CPException.j"
@import "CPObject.j"
@import "CPRange.j"
@import "CPString.j"

/*!
    @class CPAttributedString
    @ingroup foundation
    @brief A mutable character string with attributes.

    A character string with sets of attributes that apply to single or ranges of
    characters. The attributes are contained within a CPDictionary class.
    Attributes can be any name/value pair. The data type of the value is not
    restricted.
    This class is mutable.

    @note Cocoa developers: in Cappuccino CPAttributedString is mutable. It
    implements functionality from both NSAttributedString and
    NSMutableAttributedString. However, to ease converting of existing
    Objective-C code a CPMutableAttributedString alias to this class exists.

    A subclass can keep its text in an object of its own. It then overrides
    \c -string, \c -attributesAtIndex:effectiveRange:,
    \c -replaceCharactersInRange:withString: and \c -setAttributes:range:. The
    other methods read and change the text through these four only.
*/
@implementation CPAttributedString : CPObject
{
    CPString    _string;
    CPArray     _rangeEntries;
}

// Creating a CPAttributedString Object
/*!
    Creates an empty attributed string.
    @return a new empty CPAttributedString.
*/
- (id)init
{
    return [self initWithString:@"" attributes:nil];
}

/*!
    Creates a new attributed string from a character string.
    @param aString is the string to initialise from.
    @return a new CPAttributedString containing the string \c aString.
*/
- (id)initWithString:(CPString)aString
{
    return [self initWithString:aString attributes:nil];
}

/*!
    Creates a new attributed string from an existing attributed string.
    @param aString is the attributed string to initialise from.
    @return a new CPAttributedString containing the string \c aString.
*/
- (id)initWithAttributedString:(CPAttributedString)aString
{
    var string = [self initWithString:@"" attributes:nil];

    [string setAttributedString:aString];

    return string;
}

/*!
    Creates a new attributed string from a character string and the specified
    dictionary of attributes.
    @param aString is the attributed string to initialise from.
    @param attributes is a dictionary of string attributes.
    @return a new CPAttributedString containing the string \c aString
    with associated attributes, \c attributes.
*/
- (id)initWithString:(CPString)aString attributes:(CPDictionary)attributes
{
    self = [super init];

    if (self)
    {
        if (!attributes)
            attributes = @{};

        _string = "" + aString;
        _rangeEntries = [makeRangeEntry(CPMakeRange(0, _string.length), attributes)];
    }

    return self;
}

//Retrieving Character Information
/*!
    Returns a string containing the receiver's character data without
    attributes.
    @return a string of type CPString.
*/
- (CPString)string
{
    return _string;
}

/*!
    Returns a string containing the receiver's character data without
    attributes.
    @return a string of type CPString.
*/
- (CPString)mutableString
{
    return [self string];
}

/*!
    Get the length of the string.
    @return an unsigned integer equivalent to the number of characters in the
    string.
*/
- (unsigned)length
{
    return [self string].length;
}

// private method
- (unsigned)_indexOfEntryWithIndex:(unsigned)anIndex
{
    if (anIndex < 0 || anIndex > _string.length || anIndex == nil)
        return CPNotFound;

    // find the range entry that contains anIndex.
    var sortFunction = function(index, entry)
    {
        // index is the character index we're searching for,
        // while range is the actual range entry we're comparing against
        if (CPLocationInRange(index, entry.range) || (!index && !CPMaxRange(entry.range)))
            return CPOrderedSame;
        else if (CPMaxRange(entry.range) <= index)
            return CPOrderedDescending;
        else
            return CPOrderedAscending;
    };

    return [_rangeEntries indexOfObject:anIndex inSortedRange:nil options:0 usingComparator:sortFunction];
}

//Retrieving Attribute Information
/*!
    Returns a dictionary of attributes for the character at a given index. The
    range in which this character resides in which the attributes are the
    same, can be returned if desired.
    @note there is no guarantee that the range returned is in fact the complete
    range of the particular attributes. To ensure this use
    \c attributesAtIndex:longestEffectiveRange:inRange: instead. Note
    however that it may take significantly longer to execute.
    @param anIndex is an unsigned integer index. It must lie within the bounds
    of the string.
    @param aRange is a reference to a CPRange object
    that is set (upon return) to the range over which the attributes are the
    same as those at index, \c anIndex. If not required pass
    \c nil.
    @return a CPDictionary containing the attributes associated with the
    character at index \c anIndex. Returns an empty dictionary if index
    is out of bounds.
*/
- (CPDictionary)attributesAtIndex:(CPUInteger)anIndex effectiveRange:(CPRangePointer)aRange
{
    // find the range entry that contains anIndex.
    var entryIndex = [self _indexOfEntryWithIndex:anIndex];

    if (entryIndex === CPNotFound)
        return @{};

    var matchingRange = _rangeEntries[entryIndex];

    if (aRange)
    {
        aRange.location = matchingRange.range.location;
        aRange.length = matchingRange.range.length;
    }

    return matchingRange.attributes;
}

/*!
    Returns a dictionary of all attributes for the character at a given index
    and, by reference, the range over which the attributes apply. This is the
    maximum range both forwards and backwards in the string over which the
    attributes apply, bounded in both directions by the range limit parameter,
    \c rangeLimit.
    @note this method performs a search to find this range which may be
    computationally intensive. Use the \c rangeLimit to limit the
    search space or use \c -attributesAtIndex:effectiveRange: but
    note that it is not guaranteed to return the full range of the current
    character's attributes.
    @param anIndex is the unsigned integer index. It must lie within the bounds
    of the string.
    @param aRange is a reference to a CPRange object that is set (upon return)
    to the range over which the attributes apply.
    @param rangeLimit a range limiting the search for the attributes' applicable
    range.
    @return a CPDictionary containing the attributes associated with the
    character at index \c anIndex. Returns an empty dictionary if index
    is out of bounds.
*/
- (CPDictionary)attributesAtIndex:(CPUInteger)anIndex longestEffectiveRange:(CPRangePointer)aRange inRange:(CPRange)rangeLimit
{
    var attributes = [self attributesAtIndex:anIndex effectiveRange:nil];

    if (aRange)
        setLongestEffectiveRange(aRange, self, anIndex, rangeLimit, function(otherAttributes)
        {
            return [otherAttributes isEqualToDictionary:attributes];
        });

    return attributes;
}

/*!
    Returns the specified named attribute for the given character index and, if
    required, the range over which the attribute applies.
    @note there is no guarantee that the range returned is in fact the complete
    range of a particular attribute. To ensure this use
    \c -attribute:atIndex:longestEffectiveRange:inRange: instead but
    note that it may take significantly longer to execute.
    @param attribute the name of the desired attribute.
    @param anIndex is an unsigned integer character index from which to retrieve
    the attribute. It must lie within the bounds of the string.
    @param aRange is a reference to a CPRange object, that is set upon return
    to the range over which the named attribute applies.  If not required pass
    \c nil.
    @return the named attribute or \c nil is the attribute does not
    exist.
*/
- (id)attribute:(CPString)attribute atIndex:(CPUInteger)index effectiveRange:(CPRangePointer)aRange
{
    if (!attribute)
    {
        if (aRange)
        {
            aRange.location = 0;
            aRange.length = [self length];
        }

        return nil;
    }

    return [[self attributesAtIndex:index effectiveRange:aRange] valueForKey:attribute];
}

/*!
    Returns the specified named attribute for the given character index and the
    range over which the attribute applies. This is the maximum range both
    forwards and backwards in the string over which the attribute applies,
    bounded in both directions by the range limit parameter,
    \c rangeLimit.
    @note this method performs a search to find this range which may be
    computationally intensive. Use the \c rangeLimit to limit the
    search space or use \c -attribute:atIndex:effectiveRange: but
    note that it is not guaranteed to return the full range of the current
    character's named attribute.
    @param attribute the name of the desired attribute.
    @param anIndex is an unsigned integer character index from which to retrieve
    the attribute. It must lie within the bounds of the string.
    @param aRange  is a reference to a CPRange object, that is set upon return
    to the range over which the named attribute applies.
    @param rangeLimit a range limiting the search for the attribute's applicable
    range.
    @return the named attribute or \c nil is the attribute does not
    exist.
*/
- (id)attribute:(CPString)attribute atIndex:(CPUInteger)anIndex longestEffectiveRange:(CPRangePointer)aRange inRange:(CPRange)rangeLimit
{
    if (!attribute)
        return nil;

    var value = [[self attributesAtIndex:anIndex effectiveRange:nil] objectForKey:attribute];

    if (aRange)
        setLongestEffectiveRange(aRange, self, anIndex, rangeLimit, function(otherAttributes)
        {
            return isEqual(value, [otherAttributes objectForKey:attribute]);
        });

    return value;
}

//Comparing Attributed Strings
/*!
    Compares the receiver's characters and attributes to the specified
    attributed string, \c aString, and tests for equality.
    @param aString the CPAttributedString to compare.
    @return a boolean indicating equality.
*/
- (BOOL)isEqualToAttributedString:(CPAttributedString)aString
{
    if (!aString)
        return NO;

    if ([self string] !== [aString string])
        return NO;

    /*
        2026-12-24: Problem: two texts were equal although the attributes at
        their ends differed, for example if only the last word of one was bold.
        Cause: the comparison ended as soon as one of the two ranges reached
        the end of the text, before the attributes there were compared.
    */
    var myRange = CPMakeRange(0, 0),
        comparisonRange = CPMakeRange(0, 0),
        location = 0,
        length = [self length];

    while (location < length)
    {
        var myAttributes = [self attributesAtIndex:location effectiveRange:myRange],
            comparisonAttributes = [aString attributesAtIndex:location effectiveRange:comparisonRange];

        if (![myAttributes isEqualToDictionary:comparisonAttributes])
            return NO;

        // Nothing changes in either string before the nearer end of the two ranges.
        location = MAX(MIN(CPMaxRange(myRange), CPMaxRange(comparisonRange)), location + 1);
    }

    return YES;
}

/*!
    Determine whether the given object is the same as the receiver. If the
    specified object is an attributed string then an attributed string compare
    is performed. The two may be of different classes, for example a
    CPAttributedString and a CPMutableAttributedString.
    @param anObject an object to test for equality.
    @return a boolean indicating equality.
*/
- (BOOL)isEqual:(id)anObject
{
    if (anObject === self)
        return YES;

    /*
        2026-12-24: Problem: whether a CPAttributedString and a CPTextStorage
        with the same text were equal depended on which of them was asked.
        Cause: the other object had to be of the receiver's own class.
    */
    if ([anObject isKindOfClass:[CPAttributedString class]])
        return [self isEqualToAttributedString:anObject];

    return NO;
}

//Extracting a Substring
/*!
    Extracts a substring from the receiver, both characters and attributes,
    within the range given by \c aRange.
    @param aRange the range of the substring to extract. An empty range gives
    an empty string without attributes.
    @return a CPAttributedString containing the desired substring.
    @exception CPRangeException if the range lies outside the receiver's bounds.
*/
- (CPAttributedString)attributedSubstringFromRange:(CPRange)aRange
{
    if (!aRange || CPMaxRange(aRange) > [self length] || aRange.location < 0)
        [CPException raise:CPRangeException
                    reason:"tried to get attributedSubstring for an invalid range: "+(aRange?CPStringFromRange(aRange):"nil")];

    var newString = [[CPAttributedString alloc] initWithString:[[self string] substringWithRange:aRange]],
        entries = rangeEntriesInRange(self, aRange);

    for (var i = 0; i < entries.length; i++)
        entries[i].range.location -= aRange.location;

    if (entries.length)
        newString._rangeEntries = entries;

    return newString;
}

//Changing Characters
/*!
    Replaces the characters in the receiver with those of the specified string
    over the range, \c aRange. If the range has a length of 0 then
    the specified string is inserted at the range location. The new characters
    inherit the attributes of the first character in the range that they
    replace or, if the range has a length of 0, those of the character before
    the insert (after if the insert is at location 0).
    @note the replacement string need not be the same length as the range
    being replaced. The full \c aString is inserted and thus the
    receiver's length changes to match this
    @param aRange the range of characters to replace.
    @param aString the string to replace the specified characters in the
    receiver.
    @exception CPRangeException if any part of the range lies outside the
    receiver's bounds.
*/
- (void)replaceCharactersInRange:(CPRange)aRange withString:(CPString)aString
{
    raiseUnlessRangeIsInString(self, aRange);

    if (!aString)
        aString = @"";

    /*
        2026-12-23: Problem: after replacing text that crossed a change of
        attributes, all later attributes were out of place. Cause: the new text
        was counted in the entries on both sides of the change. Also, a
        replacement of all the characters of an entry, and an insertion between
        two entries, took the attributes of the characters that follow.

        The new text now belongs to one entry. The other entries lose the
        characters that were replaced, and move up to the entry before them.
    */
    var isInsertionAfterCharacter = !aRange.length && aRange.location > 0,
        index = [self _indexOfEntryWithIndex:isInsertionAfterCharacter ? aRange.location - 1 : aRange.location];

    _string = _string.substring(0, aRange.location) + aString + _string.substring(CPMaxRange(aRange));

    var inheritedEntry = _rangeEntries[index],
        newEntries = _rangeEntries.slice(0, index),
        location = inheritedEntry.range.location;

    for (var i = index, count = _rangeEntries.length; i < count; i++)
    {
        var entry = _rangeEntries[i],
            length = entry.range.length - CPIntersectionRange(entry.range, aRange).length;

        if (entry === inheritedEntry)
            length += aString.length;

        entry.range = CPMakeRange(location, length);
        location += length;

        // An entry without characters has nothing left to describe.
        if (length)
            newEntries.push(entry);
    }

    // An empty string keeps one entry, whose attributes go to the text that is inserted next.
    if (!newEntries.length)
        newEntries.push(inheritedEntry);

    _rangeEntries = newEntries;
}

/*!
    Deletes a range of characters and their associated attributes.
    @param aRange a CPRange indicating the range of characters to delete.
    @exception CPRangeException if any part of the range lies outside the
    receiver's bounds.
*/
- (void)deleteCharactersInRange:(CPRange)aRange
{
    [self replaceCharactersInRange:aRange withString:@""];
}

//Changing Attributes
/*!
    Sets the attributes of the specified character range.

    @note This process removes the attributes already associated with the
    character range. If you wish to retain the current attributes use
    \c -addAttributes:range:.
    @param aDictionary a CPDictionary of attributes (names and values) to set
    to, or \c nil to remove all attributes.
    @param aRange a CPRange indicating the range of characters to set their
    associated attributes to \c aDictionary.
    @exception CPRangeException if any part of the range lies outside the
    receiver's bounds.
*/
- (void)setAttributes:(CPDictionary)aDictionary range:(CPRange)aRange
{
    raiseUnlessRangeIsInString(self, aRange);

    /*
        2026-12-24: Problem: attributes set for an empty range at the end of the
        text went to the characters before it. Cause: no entry begins at the end
        of the text, and the last entry was changed instead.

        An empty range has no characters to change. Only an empty string keeps
        attributes without characters, see below.
    */
    if (!aRange.length && _string.length)
        return;

    var startingEntryIndex = [self _indexOfRangeEntryForIndex:aRange.location splitOnMaxIndex:YES],
        endingEntryIndex = [self _indexOfRangeEntryForIndex:CPMaxRange(aRange) splitOnMaxIndex:YES],
        current = startingEntryIndex;

    // An empty string keeps one entry, whose attributes go to the text that is inserted next.
    if (endingEntryIndex === CPNotFound || !_string.length)
        endingEntryIndex = _rangeEntries.length;

    /*
        2026-12-24: Problem: attributes added after -setAttributes:range: with
        nil were lost. Cause: the entry then had no dictionary to add them to.
    */
    while (current < endingEntryIndex)
        _rangeEntries[current++].attributes = aDictionary ? [aDictionary copy] : @{};

    //necessary?
    [self _coalesceRangeEntriesFromIndex:startingEntryIndex toIndex:endingEntryIndex];
}

/*!
    Add a collection of attributes to the specified character range.

    @note Attributes currently associated with the characters in the range are
    untouched. To remove all previous attributes when adding use
    \c -setAttributes:range:.
    @param aDictionary a CPDictionary of attributes (names and values) to add.
    @param aRange a CPRange indicating the range of characters to add the
    attributes to.
    @exception CPRangeException if any part of the range lies outside the
    receiver's bounds.
*/
- (void)addAttributes:(CPDictionary)aDictionary range:(CPRange)aRange
{
    changeAttributesInRange(self, aRange, function(attributes)
    {
        [attributes addEntriesFromDictionary:aDictionary];
    });
}

/*!
    Add an attribute with the given name and value to the specified character
    range.

    @note Attributes currently associated with the characters in the range are
    untouched. To remove all previous attributes when adding use
    \c -setAttributes:range:.
    @param anAttribute a CPString of the attribute name.
    @param aValue a value to assign to the attribute. Can be of any type.
    @param aRange a CPRange indicating the range of characters to add the
    attribute too.
    @exception CPRangeException if any part of the range lies outside the
    receiver's bounds.
*/
- (void)addAttribute:(CPString)anAttribute value:(id)aValue range:(CPRange)aRange
{
    [self addAttributes:@{ anAttribute: aValue } range:aRange];
}

/*!
    Remove a named attribute from a character range.
    @param anAttribute a CPString specifying the name of the attribute.
    @param aRange a CPRange indicating the range of character from which the
    attribute will be removed.
    @exception CPRangeException if any part of the range lies outside the
    receiver's bounds.
*/
- (void)removeAttribute:(CPString)anAttribute range:(CPRange)aRange
{
    changeAttributesInRange(self, aRange, function(attributes)
    {
        [attributes removeObjectForKey:anAttribute];
    });
}

//Changing Characters and Attributes
/*!
    Append an attributed string (characters and attributes) on to the end of
    the receiver.
    @param aString a CPAttributedString to append.
*/
- (void)appendAttributedString:(CPAttributedString)aString
{
    [self insertAttributedString:aString atIndex:[self length]];
}

/*!
    Inserts an attributed string (characters and attributes) at index,
    \c anIndex, into the receiver. The portion of the
    receiver's attributed string from the specified index to the end is shifted
    until after the inserted string.
    @param aString a CPAttributedString to insert.
    @param anIndex the index at which the insert is to occur.
    @exception CPRangeException If the index is out of bounds.
*/
- (void)insertAttributedString:(CPAttributedString)aString atIndex:(CPUInteger)anIndex
{
    replaceCharactersWithAttributedString(self, CPMakeRange(anIndex, 0), aString);
}

/*!
    Replaces characters and attributes in the range \c aRange with
    those of the given attributed string, \c aString.
    @param aRange a CPRange object specifying the range of characters and
    attributes in the object to replace.
    @param aString a CPAttributedString containing the data to be used for
    replacement.
    @exception CPRangeException if any part of the range lies outside the
    receiver's bounds.
*/
- (void)replaceCharactersInRange:(CPRange)aRange withAttributedString:(CPAttributedString)aString
{
    replaceCharactersWithAttributedString(self, aRange, aString);
}

/*!
    Sets the objects characters and attributes to those of \c aString.
    @param aString is a CPAttributedString from which the contents will be
    copied.
*/
- (void)setAttributedString:(CPAttributedString)aString
{
    [self beginEditing];
    replaceCharactersWithAttributedString(self, CPMakeRange(0, [self length]), aString);

    // The attributes of an empty string go to the text that is inserted next.
    if (![aString length])
        [self setAttributes:[aString attributesAtIndex:0 effectiveRange:nil] || [CPDictionary dictionary] range:CPMakeRange(0, 0)];

    [self endEditing];
}

//Private methods
- (Number)_indexOfRangeEntryForIndex:(unsigned)characterIndex splitOnMaxIndex:(BOOL)split
{
    var index = [self _indexOfEntryWithIndex:characterIndex];

    if (index === CPNotFound)
        return index;

    var rangeEntry = _rangeEntries[index];

    if (rangeEntry.range.location === characterIndex || (CPMaxRange(rangeEntry.range) - 1 === characterIndex && !split))
        return index;

    var newEntries = splitRangeEntryAtIndex(rangeEntry, characterIndex);
    _rangeEntries.splice(index, 1, newEntries[0], newEntries[1]);
    index++;

    return index;
}

- (void)_coalesceRangeEntriesFromIndex:(unsigned)start toIndex:(unsigned)end
{
    var current = start;

    if (end >= _rangeEntries.length)
        end = _rangeEntries.length - 1;

    while (current < end)
    {
        var a = _rangeEntries[current],
            b = _rangeEntries[current + 1];

        if (a && b && [a.attributes isEqualToDictionary:b.attributes])
        {
            a.range.length = CPMaxRange(b.range) - a.range.location;
            _rangeEntries.splice(current + 1, 1);
            end--;
        }
        else
            current++;
    }
}

//Grouping Changes
/*!
    Begins a group of changes. A method that makes a change in several steps
    sends this message before the first step and \c -endEditing after the last.
    The method does nothing here. A subclass overrides it to treat the changes
    of a group as one, as CPTextStorage does.
*/
- (void)beginEditing
{
}

/*!
    Ends a group of changes begun with \c -beginEditing. The method does nothing
    here.
*/
- (void)endEditing
{
}

@end

var CPAttributedStringStringKey     = "CPAttributedStringString",
    CPAttributedStringRangesKey     = "CPAttributedStringRanges",
    CPAttributedStringAttributesKey = "CPAttributedStringAttributes";

@implementation CPAttributedString (CPCoding)

- (id)initWithCoder:(CPCoder)aCoder
{
    self = [self init];

    if (self)
    {
        var decodedString = [[CPAttributedString alloc] initWithString:[aCoder decodeObjectForKey:CPAttributedStringStringKey] || @""],
            decodedRanges = [aCoder decodeObjectForKey:CPAttributedStringRangesKey],
            decodedAttributes = [aCoder decodeObjectForKey:CPAttributedStringAttributesKey],
            decodedEntries = [];

        // An older archive can hold ranges without characters next to the others. They describe nothing.
        for (var i = 0, l = decodedRanges.length; i < l; i++)
            if (decodedRanges[i].length || ![decodedString length])
                decodedEntries.push(makeRangeEntry(decodedRanges[i], decodedAttributes[i]));

        if (decodedEntries.length)
            decodedString._rangeEntries = decodedEntries;

        [self setAttributedString:decodedString];
    }

    return self;
}

- (void)encodeWithCoder:(CPCoder)aCoder
{
    [aCoder encodeObject:[self string] forKey:CPAttributedStringStringKey];

    var entries = rangeEntriesInRange(self, CPMakeRange(0, [self length])),
        rangesForEncoding = [],
        dictsForEncoding = [];

    // The attributes of an empty string go to the text that is inserted next.
    if (!entries.length)
        entries.push(makeRangeEntry(CPMakeRange(0, 0), [self attributesAtIndex:0 effectiveRange:nil]));

    for (var i = 0, l = entries.length; i < l; i++)
    {
        rangesForEncoding.push(entries[i].range);
        dictsForEncoding.push(entries[i].attributes);
    }

    [aCoder encodeObject:rangesForEncoding forKey:CPAttributedStringRangesKey];
    [aCoder encodeObject:dictsForEncoding forKey:CPAttributedStringAttributesKey];
}

@end

/*
    2026-12-24: Problem: a change to an attributed string also changed its copies, and a copy of a
    CPTextStorage was the text storage itself. Cause: the class had no methods for copying, and
    those of CPObject return the receiver.
*/
@implementation CPAttributedString (CPCopying)

/*!
    Returns a copy of the receiver. Later changes to either string leave the
    other as it is. The values of the attributes, such as fonts and colors, are
    not copied; both strings refer to the same objects.
    @return a new CPAttributedString, also when the receiver is of a subclass
    such as CPTextStorage.
*/
- (id)copy
{
    return [[CPAttributedString alloc] initWithAttributedString:self];
}

/*!
    Returns a mutable copy of the receiver, whether the receiver is mutable or
    not. The values of the attributes are not copied.
    @return a new CPMutableAttributedString, also when the receiver is of a
    subclass such as CPTextStorage.
*/
- (id)mutableCopy
{
    return [[CPMutableAttributedString alloc] initWithAttributedString:self];
}

@end

/*!
    @class CPMutableAttributedString
    @ingroup compatibility

    This class is just an empty subclass of CPAttributedString.
    CPAttributedString already implements mutable methods and
    this class only exists for source compatibility.
*/
@implementation CPMutableAttributedString : CPAttributedString

/*!
    Replaces all occurrences of the target string in a given range with a replacement string.
    The replacement string is not searched again, so it may contain the target string.
    @param target the string to replace.
    @param replacement the string to replace \c target with.
    @param options the options of the search. With \c CPBackwardsSearch the search starts at the
    end of the range. With \c CPAnchoredSearch only occurrences at the start of the range, or at its
    end in a backwards search, are replaced, with those that directly adjoin them.
    @param searchRange the range to search, or \c nil for the whole string.
    @return the number of replacements.
*/
- (CPUInteger)replaceOccurrencesOfString:(CPString)target
                              withString:(CPString)replacement
                                 options:(CPStringCompareOptions)options
                                   range:(CPRange)searchRange
{
    /*
        2026-12-23: Problem: a replacement string that contained the target string, as in "cat"
        and "cats", was replaced without end, and the browser stopped responding. Cause: each
        search started again at the beginning of the range, and so included the text just
        inserted. The search now covers only the part of the range that is still to be searched.
    */
    var remainingRange = searchRange ? CPMakeRangeCopy(searchRange) : CPMakeRange(0, [self length]),
        foundRange = [[self string] rangeOfString:target options:options range:remainingRange],
        numberOfReplacements = 0;

    while (foundRange.location !== CPNotFound)
    {
        if (options & CPBackwardsSearch)
            remainingRange.length = foundRange.location - remainingRange.location;
        else
            remainingRange = CPMakeRange(foundRange.location + [replacement length], CPMaxRange(remainingRange) - CPMaxRange(foundRange));

        [self replaceCharactersInRange:foundRange withString:replacement];
        numberOfReplacements++;

        foundRange = [[self string] rangeOfString:target options:options range:remainingRange];
    }

    return numberOfReplacements;
}

@end

var isEqual = function(a, b)
{
    if (a === b)
        return YES;

    if ([a respondsToSelector:@selector(isEqual:)] && [a isEqual:b])
        return YES;

    return NO;
};

var makeRangeEntry = function(/*CPRange*/aRange, /*CPDictionary*/attributes)
{
    return {range:aRange, attributes:[attributes copy]};
};

var copyRangeEntry = function(/*RangeEntry*/aRangeEntry)
{
    return makeRangeEntry(CPMakeRangeCopy(aRangeEntry.range), [aRangeEntry.attributes copy]);
};

var splitRangeEntryAtIndex = function(/*RangeEntry*/aRangeEntry, /*unsigned*/anIndex)
{
    var newRangeEntry = copyRangeEntry(aRangeEntry),
        cachedIndex = CPMaxRange(aRangeEntry.range);

    aRangeEntry.range.length = anIndex - aRangeEntry.range.location;
    newRangeEntry.range.location = anIndex;
    newRangeEntry.range.length = cachedIndex - anIndex;
    newRangeEntry.attributes = [newRangeEntry.attributes copy];

    return [aRangeEntry, newRangeEntry];
};

/*
    The functions below read and change a string only with the four methods that a subclass has to
    provide, never through the variables of the class.

    2026-12-24: Problem: a subclass that keeps its text in an object of its own, as AppKit describes
    for subclasses of CPTextStorage, had no characters according to -length, and text added with
    -appendAttributedString: did not reach that object. Cause: most methods used the variables _string
    and _rangeEntries, which such a subclass leaves empty.
*/

/*
    Raises an exception if any part of aRange lies outside aString. A method calls this before it changes
    anything and before it begins a group of changes. The string is then as it was, and no group is left
    open.

    2026-12-24: Problem: after attributes were set for a range that reached past the end of a text storage,
    the text view showed neither this change nor any later one. Cause: the range was accepted and recorded.
    Fixing the attributes in it then raised an exception, at this change and at each one after it.
*/
var raiseUnlessRangeIsInString = function(/*CPAttributedString*/aString, /*CPRange*/aRange)
{
    if (!aRange || aRange.location < 0 || aRange.length < 0 || CPMaxRange(aRange) > [aString length])
        [CPException raise:CPRangeException
                    reason:"the range " + (aRange ? CPStringFromRange(aRange) : "nil") + " is not within a string of " + [aString length] + " characters"];
};

/*
    Returns the characters of aString in aRange as range entries, each with a copy of its attributes.
    Places outside the string are left out, so an empty string has no entries.
*/
var rangeEntriesInRange = function(/*CPAttributedString*/aString, /*CPRange*/aRange)
{
    var entries = [],
        location = MAX(aRange.location, 0),
        end = MIN(CPMaxRange(aRange), [aString length]);

    while (location < end)
    {
        var effectiveRange = CPMakeRange(location, 0),
            attributes = [aString attributesAtIndex:location effectiveRange:effectiveRange],
            nextLocation = MIN(MAX(CPMaxRange(effectiveRange), location + 1), end);

        entries.push(makeRangeEntry(CPMakeRange(location, nextLocation - location), attributes));
        location = nextLocation;
    }

    return entries;
};

/*
    Sets aRange to the longest range around anIndex, within rangeLimit, for whose attributes matches
    returns YES. An index outside the string leaves aRange as it is.
*/
var setLongestEffectiveRange = function(/*CPRange*/aRange, /*CPAttributedString*/aString, /*unsigned*/anIndex, /*CPRange*/rangeLimit, /*Function*/matches)
{
    var length = [aString length];

    if (anIndex == nil || anIndex < 0 || anIndex >= MAX(length, 1))
        return;

    var effectiveRange = CPMakeRange(anIndex, 0),
        firstLocation = MAX(rangeLimit.location, 0),
        lastLocation = MIN(CPMaxRange(rangeLimit), length);

    [aString attributesAtIndex:anIndex effectiveRange:effectiveRange];

    var start = MIN(effectiveRange.location, anIndex),
        end = MAX(CPMaxRange(effectiveRange), anIndex + 1);

    while (start > firstLocation && matches([aString attributesAtIndex:start - 1 effectiveRange:effectiveRange]))
        start = MIN(effectiveRange.location, start - 1);

    while (end < lastLocation && matches([aString attributesAtIndex:end effectiveRange:effectiveRange]))
        end = MAX(CPMaxRange(effectiveRange), end + 1);

    aRange.location = MAX(start, firstLocation);
    aRange.length = MIN(end, lastLocation) - aRange.location;
};

/*
    Changes the attributes of the characters in aRange with aFunction, which receives a dictionary for
    each range entry. Neighbors with the same attributes afterwards become one.
*/
var changeAttributesInRange = function(/*CPAttributedString*/aString, /*CPRange*/aRange, /*Function*/aFunction)
{
    raiseUnlessRangeIsInString(aString, aRange);

    var entries = rangeEntriesInRange(aString, aRange),
        changedEntries = [];

    for (var i = 0; i < entries.length; i++)
    {
        var entry = entries[i],
            previousEntry = changedEntries[changedEntries.length - 1];

        aFunction(entry.attributes);

        if (previousEntry && [previousEntry.attributes isEqualToDictionary:entry.attributes])
            previousEntry.range.length += entry.range.length;
        else
            changedEntries.push(entry);
    }

    if (!changedEntries.length)
        return;

    [aString beginEditing];

    for (var i = 0; i < changedEntries.length; i++)
        [aString setAttributes:changedEntries[i].attributes range:changedEntries[i].range];

    [aString endEditing];
};

/*
    Replaces the characters of aString in aRange with those of anotherString, and gives them the
    attributes they have there. The new characters first take the attributes of the text around them.
    Only those with other attributes are changed, so that text with the same attributes stays in one
    entry.
*/
var replaceCharactersWithAttributedString = function(/*CPAttributedString*/aString, /*CPRange*/aRange, /*CPAttributedString*/anotherString)
{
    raiseUnlessRangeIsInString(aString, aRange);

    // Read first, because anotherString can be aString itself.
    var location = aRange.location,
        entries = rangeEntriesInRange(anotherString, CPMakeRange(0, [anotherString length]));

    [aString beginEditing];
    [aString replaceCharactersInRange:aRange withString:[anotherString string]];

    var inheritedAttributes = entries.length ? [aString attributesAtIndex:location effectiveRange:nil] : nil;

    for (var i = 0; i < entries.length; i++)
    {
        var entry = entries[i];

        if (![entry.attributes isEqualToDictionary:inheritedAttributes])
            [aString setAttributes:entry.attributes range:CPMakeRange(location + entry.range.location, entry.range.length)];
    }

    [aString endEditing];
};
