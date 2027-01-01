/*
 *  _CPTextChangeTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2027-01-01.
 *  Copyright David Richardson 2027.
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

@import <AppKit/CPApplication.j>
@import <AppKit/CPParagraphStyle.j>
@import <AppKit/CPTextList.j>
@import <AppKit/CPTextStorage.j>
@import <AppKit/_CPTextChange.j>

/*
    Keeps tabs and line ends visible in failure messages, denoting a tab by > and a
    line end by / (e.g., ">1.>one/").
*/
var visibleString = function(aString)
{
    return aString.replace(/\t/g, ">").replace(/\n/g, "/");
};

var stringFromVisibleString = function(aString)
{
    return aString.replace(/>/g, "\t").replace(/\//g, "\n");
};

var descriptionOfReplacements = function(someReplacements)
{
    return someReplacements.map(function(aReplacement)
    {
        return CPStringFromRange(aReplacement.range) + " " + visibleString([aReplacement.text string]);
    }).join(" | ");
};

/*
    Enables tests of a text storage's reports, recording the edited mask of each.
*/
@implementation _CPTextChangeTestTextStorageDelegate : CPObject <CPTextStorageDelegate>
{
    CPArray _editedMasks @accessors(readonly, property=editedMasks);
}

- (id)init
{
    if (self = [super init])
        _editedMasks = [];

    return self;
}

- (void)textStorage:(CPTextStorage)aTextStorage didProcessEditing:(CPTextStorageEditActions)aMask range:(CPRange)aRange changeInLength:(CPInteger)aChange
{
    _editedMasks.push(aMask);
}

@end

@implementation _CPTextChangeTest : OJTestCase
{
    CPTextList          list;
    CPParagraphStyle    listStyle;
    CPParagraphStyle    plainStyle;
}

- (void)setUp
{
    list = [[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:0];
    listStyle = [self styleWithTextLists:[list]];
    plainStyle = [CPParagraphStyle defaultParagraphStyle];
}

- (CPParagraphStyle)styleWithTextLists:(CPArray)someLists
{
    var style = [[CPParagraphStyle defaultParagraphStyle] mutableCopy];

    [style setTextLists:someLists];

    return style;
}

- (CPAttributedString)text:(CPString)aVisibleString style:(CPParagraphStyle)aStyle
{
    return [[CPAttributedString alloc] initWithString:stringFromVisibleString(aVisibleString)
                                           attributes:@{ CPParagraphStyleAttributeName: aStyle }];
}

/*
    Concatenates the given parts, each an array of a visible string and its
    paragraph style.
*/
- (CPAttributedString)textWithParts:(CPArray)someParts
{
    var text = [[CPAttributedString alloc] initWithString:@""];

    for (var i = 0; i < someParts.length; i++)
        [text appendAttributedString:[self text:someParts[i][0] style:someParts[i][1]]];

    return text;
}

- (_CPTextChange)changeOfText:(CPAttributedString)aText replacements:(CPArray)someReplacements insertionPoint:(unsigned)aLocation
{
    return [[_CPTextChange alloc] initWithText:aText
                                selectionRange:CPMakeRange(0, 0)
                                  replacements:someReplacements
                             newSelectionRange:CPMakeRange(aLocation, 0)
                              numbersTextLists:YES];
}

- (CPAttributedString)textAfterChange:(_CPTextChange)aChange ofText:(CPAttributedString)aText
{
    var text = [aText copy];

    [aChange makeInText:text];

    return text;
}

// MARK: Lists

/*
    Verifies that Return in a list item numbers the new item and those after it,
    and that the inverse restores the original markers and selection.
*/
- (void)testReturnInAListItemNumbersTheItemsAfterIt
{
    var text = [self text:@">1.>one/>2.>two" style:listStyle],
        change = [[_CPTextChange alloc] initWithText:text
                                      selectionRange:CPMakeRange(7, 0)
                                        replacements:[
                                                {range: CPMakeRange(7, 0), text: [self text:@"/" style:listStyle]},
                                                {range: CPMakeRange(7, 0), text: [self text:@">>" style:listStyle]}
                                            ]
                                   newSelectionRange:CPMakeRange(10, 0)
                                    numbersTextLists:YES],
        reverseChange = [change reverseChange];

    [self assert:@"{7, 0} / | {7, 0} >2.> | {8, 4} >3.>" equals:descriptionOfReplacements([change replacements])];
    [self assert:@"{12, 0}" equals:CPStringFromRange([change selectionRange])];
    [self assert:@">1.>one/>2.>/>3.>two" equals:visibleString([[self textAfterChange:change ofText:text] string])];

    [self assert:@"{7, 1}  | {8, 4}  | {13, 4} >2.>" equals:descriptionOfReplacements([reverseChange replacements])];
    [self assert:@"{7, 0}" equals:CPStringFromRange([reverseChange selectionRange])];
    [self assert:change same:[reverseChange reverseChange]];
}

- (void)testListsThatADeletionJoinsAreNumberedAsOne
{
    var text = [self textWithParts:[[@">1.>a/", listStyle], [@"x/", plainStyle], [@">1.>b/>2.>c", listStyle]]],
        change = [self changeOfText:text replacements:[{range: CPMakeRange(6, 2), text: [self text:@"" style:plainStyle]}] insertionPoint:6];

    [self assert:@">1.>a/>2.>b/>3.>c" equals:visibleString([[self textAfterChange:change ofText:text] string])];
}

/*
    Verifies that a nested marker repeating its enclosing item's number, as in
    "2.1.", is replaced when that item is renumbered.
*/
- (void)testAMarkerChangesWithItsEnclosingItem
{
    var nestedList = [[CPTextList alloc] initWithMarkerFormat:@"{decimal}." options:CPTextListPrependEnclosingMarker],
        nestedStyle = [self styleWithTextLists:[list, nestedList]],
        text = [self textWithParts:[[@">1.>a/", listStyle], [@">1.1.>b/", nestedStyle], [@">2.>c", listStyle]]],
        change = [self changeOfText:text replacements:[{range: CPMakeRange(0, 0), text: [self text:@">>x/" style:listStyle]}] insertionPoint:4];

    [self assert:@">1.>x/>2.>a/>2.1.>b/>3.>c" equals:visibleString([[self textAfterChange:change ofText:text] string])];
}

/*
    Verifies that the selection encloses the same letter after a preceding marker
    becomes longer, as the ninth item of the list becomes the tenth.
*/
- (void)testTheSelectionKeepsItsCharactersWhenAMarkerBecomesLonger
{
    var text = [self text:@">1.>a/>2.>b/>3.>c/>4.>d/>5.>e/>6.>f/>7.>g/>8.>h/>9.>i" style:listStyle],
        change = [[_CPTextChange alloc] initWithText:text
                                      selectionRange:CPMakeRange(0, 0)
                                        replacements:[{range: CPMakeRange(0, 0), text: [self text:@">>x/" style:listStyle]}]
                                   newSelectionRange:CPMakeRange([text length] + 3, 1)
                                    numbersTextLists:YES],
        newText = [self textAfterChange:change ofText:text];

    [self assert:@">10.>i" equals:visibleString([newText string]).split("/")[9]];
    [self assert:@"i" equals:[[newText string] substringWithRange:[change selectionRange]]];
}

/*
    Verifies that a marker with a letter typed into it remains as ordinary text,
    even after its item is renumbered.
*/
- (void)testAnAlteredMarkerIsOrdinaryText
{
    var text = [self text:@">1.>a/>2.>b" style:listStyle],
        typing = [self changeOfText:text replacements:[{range: CPMakeRange(8, 0), text: [self text:@"x" style:listStyle]}] insertionPoint:9],
        alteredText = [self textAfterChange:typing ofText:text],
        deletion = [self changeOfText:alteredText replacements:[{range: CPMakeRange(0, 6), text: [self text:@"" style:listStyle]}] insertionPoint:0];

    [self assert:@">1.>a/>2x.>b" equals:visibleString([alteredText string])];
    [self assert:@">2x.>b" equals:visibleString([[self textAfterChange:deletion ofText:alteredText] string])];
}

/*
    Verifies that a word between two tabs is not replaced by a number: after a
    deletion moves it to the start of an item, after this item is renumbered, and
    after a plain paragraph that begins with it joins a list without a marker.
*/
- (void)testTextInTheFormOfAMarkerRemains
{
    var text = [self text:@">1.>a/>2.>b>c>d" style:listStyle],
        deletion = [self changeOfText:text replacements:[{range: CPMakeRange(0, 11), text: [self text:@"" style:listStyle]}] insertionPoint:0],
        remainingText = [self textAfterChange:deletion ofText:text],
        insertion = [self changeOfText:remainingText replacements:[{range: CPMakeRange(0, 0), text: [self text:@">>x/" style:listStyle]}] insertionPoint:4],
        plainText = [self text:@">c>d" style:plainStyle],
        formatting = [self changeOfText:plainText replacements:[{range: CPMakeRange(0, 4), text: [self text:@">c>d" style:listStyle]}] insertionPoint:0];

    [self assert:@">c>d" equals:visibleString([remainingText string])];
    [self assert:@">1.>x/>c>d" equals:visibleString([[self textAfterChange:insertion ofText:remainingText] string])];
    [self assert:@">c>d" equals:visibleString([[self textAfterChange:formatting ofText:plainText] string])];
}

- (void)testPlainTextIsNotNumbered
{
    var text = [self text:@">1.>a/>2.>b" style:listStyle],
        change = [[_CPTextChange alloc] initWithText:text
                                      selectionRange:CPMakeRange(0, 0)
                                        replacements:[{range: CPMakeRange(0, 6), text: [self text:@"" style:listStyle]}]
                                   newSelectionRange:CPMakeRange(0, 0)
                                    numbersTextLists:NO];

    [self assert:@">2.>b" equals:visibleString([[self textAfterChange:change ofText:text] string])];
}

// MARK: Paragraph Styles

/*
    Verifies that the text of an item leaves its list on joining a plain paragraph,
    and that the inverse returns it to the list.
*/
- (void)testCharactersThatJoinAParagraphTakeItsStyle
{
    var text = [self textWithParts:[[@"ab/", plainStyle], [@">1.>one", listStyle]]],
        change = [self changeOfText:text replacements:[{range: CPMakeRange(2, 5), text: [self text:@"" style:plainStyle]}] insertionPoint:2],
        newText = [self textAfterChange:change ofText:text];

    [self assert:@"{2, 5}  | {7, 3} one" equals:descriptionOfReplacements([change replacements])];
    [self assertFalse:[change replacements][1].changesCharacters];
    [self assertTrue:[newText isEqualToAttributedString:[self text:@"abone" style:plainStyle]]];
    [self assertTrue:[[self textAfterChange:[change reverseChange] ofText:newText] isEqualToAttributedString:text]];
}

// MARK: The Value

- (void)testAChangeWithoutCharactersHasNoReplacements
{
    var text = [self text:@"ab" style:plainStyle],
        change = [self changeOfText:text replacements:[{range: CPMakeRange(1, 0), text: [self text:@"" style:plainStyle]}] insertionPoint:1];

    [self assert:0 equals:[change replacements].length];
    [self assert:0 equals:[[change reverseChange] replacements].length];
    [self assert:@"{1, 0}" equals:CPStringFromRange([change selectionRange])];
}

/*
    Checks the given ranges against a text of four characters.
*/
- (BOOL)acceptsRanges:(CPArray)someRanges
{
    var replacements = someRanges.map(function(aRange)
        {
            return {range: aRange, text: [self text:@"x" style:plainStyle]};
        });

    try
    {
        [self changeOfText:[self text:@"abcd" style:plainStyle] replacements:replacements insertionPoint:0];
    }
    catch (anException)
    {
        return NO;
    }

    return YES;
}

- (void)testReplacementsMustBeDisjointAndInTheOrderOfTheText
{
    [self assertTrue:[self acceptsRanges:[CPMakeRange(0, 2), CPMakeRange(2, 2)]] message:@"adjacent ranges"];
    [self assertTrue:[self acceptsRanges:[CPMakeRange(1, 0), CPMakeRange(1, 0)]] message:@"two insertions at one location"];

    [self assertFalse:[self acceptsRanges:[CPMakeRange(0, 2), CPMakeRange(1, 2)]] message:@"overlapping ranges"];
    [self assertFalse:[self acceptsRanges:[CPMakeRange(2, 1), CPMakeRange(0, 1)]] message:@"ranges in reverse order"];
    [self assertFalse:[self acceptsRanges:[CPMakeRange(0, 1), CPMakeRange(0, 0)]] message:@"an insertion before the preceding range"];
    [self assertFalse:[self acceptsRanges:[CPMakeRange(3, 2)]] message:@"a range beyond the end of the text"];
}

- (void)testATextOfAnotherLengthRemainsUnchanged
{
    var text = [self text:@"abcd" style:plainStyle],
        change = [self changeOfText:text
                       replacements:[
                               {range: CPMakeRange(0, 1), text: [self text:@"x" style:plainStyle]},
                               {range: CPMakeRange(3, 1), text: [self text:@"y" style:plainStyle]}
                           ]
                     insertionPoint:0],
        shorterText = [self text:@"abc" style:plainStyle];

    [self assertThrows:function() { [change makeInText:shorterText]; }];
    [self assert:@"abc" equals:[shorterText string]];
}

// MARK: The Text Storage

- (CPArray)editedMasksAfterReplacements:(CPArray)someReplacements inText:(CPAttributedString)aText
{
    var textStorage = [[CPTextStorage alloc] initWithAttributedString:aText],
        delegate = [_CPTextChangeTestTextStorageDelegate new];

    [textStorage setDelegate:delegate];
    [[self changeOfText:textStorage replacements:someReplacements insertionPoint:0] makeInText:textStorage];

    return [delegate editedMasks];
}

/*
    Verifies that a text storage reports several replacements once, and a new
    paragraph style as an edit of attributes only; an edit of characters would
    discard their temporary attributes.
*/
- (void)testATextStorageReportsAChangeOnce
{
    var text = [self text:@">1.>a/>2.>b/>3.>c" style:listStyle],
        deletion = [{range: CPMakeRange(0, 6), text: [self text:@"" style:listStyle]}],
        formatting = [
                {range: CPMakeRange(0, 6), text: [self text:@">1.>a/" style:plainStyle]},
                {range: CPMakeRange(12, 5), text: [self text:@">3.>c" style:plainStyle]}
            ];

    [self assert:[CPTextStorageEditedCharacters] equals:[self editedMasksAfterReplacements:deletion inText:text].map(function(aMask)
    {
        return aMask & CPTextStorageEditedCharacters;
    })];
    [self assert:[CPTextStorageEditedAttributes] equals:[self editedMasksAfterReplacements:[formatting[1]] inText:text]];
    [self assert:1 equals:[self editedMasksAfterReplacements:formatting inText:text].length];
}

// MARK: Laws

/*
    Returns every text of one to three paragraphs, each of which is the letter a,
    either plain or as an item of the list with its marker.
*/
- (CPArray)textsOfUpToThreeParagraphs
{
    var texts = [],
        combinations = [[NO], [YES]];

    while (combinations.length)
    {
        var itemFlags = combinations.shift(),
            number = 0;

        texts.push([self textWithParts:itemFlags.map(function(isItem, index)
        {
            number = isItem ? number + 1 : 0;

            return [(isItem ? ">" + number + ".>" : "") + "a" + (index < itemFlags.length - 1 ? "/" : ""), isItem ? listStyle : plainStyle];
        })]);

        if (itemFlags.length < 3)
            combinations.push(itemFlags.concat(NO), itemFlags.concat(YES));
    }

    return texts;
}

/*
    Enables detection of unrequested replacements, removing the contents of markers:
    the only characters that completion may replace on its own.
*/
- (CPString)stringWithoutNumbers:(CPString)aString
{
    return aString.replace(/(^|\n)\t[^\t\n]*\t/g, "$1\t\t");
}

/*
    Reports whether each marker of aText has the number that results from
    counting the items before it, up to the nearest plain paragraph.
*/
- (BOOL)isNumbered:(CPAttributedString)aText
{
    var paragraphs = [aText string].split("\n"),
        location = 0,
        number = 0;

    for (var i = 0; i < paragraphs.length; i++)
    {
        var style = location < [aText length] ? [aText attribute:CPParagraphStyleAttributeName atIndex:location effectiveRange:nil] : plainStyle,
            marker = paragraphs[i].match(/^\t([^\t]*)\t/);

        number = [[style textLists] count] ? number + 1 : 0;

        if (number && marker && marker[1] !== number + ".")
            return NO;

        location += paragraphs[i].length + 1;
    }

    return YES;
}

/*
    Reports whether a marker is replaced only in part and thereby becomes ordinary
    text, exempt from the numbering check.
*/
- (BOOL)anyReplacement:(CPArray)someReplacements dividesAMarkerOfText:(CPAttributedString)aText
{
    var string = [aText string],
        markerExpression = /\t\d+\.\t/g,
        match;

    while (match = markerExpression.exec(string))
    {
        var start = match.index,
            end = start + match[0].length,
            isInside = function(aLocation) { return aLocation > start && aLocation < end; };

        for (var i = 0; i < someReplacements.length; i++)
            if (isInside(someReplacements[i].range.location) || isInside(CPMaxRange(someReplacements[i].range)))
                return YES;
    }

    return NO;
}

- (void)assertLawsForReplacements:(CPArray)someReplacements ofText:(CPAttributedString)aText
{
    var message = visibleString([aText string]) + ": " + descriptionOfReplacements(someReplacements),
        formerText = [aText copy],
        change = [self changeOfText:aText replacements:someReplacements insertionPoint:0],
        newText = [self textAfterChange:change ofText:aText],
        fixedText = [newText copy],
        string = [aText string];

    [self assertTrue:[aText isEqualToAttributedString:formerText] message:@"the text itself remains: " + message];

    [fixedText fixParagraphStyleAttributeInRange:CPMakeRange(0, [fixedText length])];
    [self assertTrue:[fixedText isEqualToAttributedString:newText] message:@"each paragraph has one style: " + message];

    for (var i = someReplacements.length - 1; i >= 0; i--)
        string = string.substring(0, someReplacements[i].range.location) + [someReplacements[i].text string] + string.substring(CPMaxRange(someReplacements[i].range));

    [self assert:visibleString([self stringWithoutNumbers:string])
          equals:visibleString([self stringWithoutNumbers:[newText string]])
         message:@"only markers are added to the replacements: " + message];

    if (![self anyReplacement:someReplacements dividesAMarkerOfText:aText])
        [self assertTrue:[self isNumbered:newText] message:@"the lists are numbered: " + message + " yields " + visibleString([newText string])];

    var reversedText = [self textAfterChange:[change reverseChange] ofText:newText];

    [self assertTrue:[reversedText isEqualToAttributedString:aText] message:@"the reverse restores the text: " + message];
    [self assertTrue:[[self textAfterChange:change ofText:reversedText] isEqualToAttributedString:newText] message:@"the change can be repeated: " + message];
}

/*
    Verifies the laws of a change (reversal, uniform paragraphs, numbered lists,
    and an unmodified original) across every range of every text of up to three
    paragraphs, replaced by nothing, a letter, a line end, or a line end with an
    empty marker.
*/
- (void)testEveryReplacementOfOneRangeObeysTheLaws
{
    var texts = [self textsOfUpToThreeParagraphs],
        newTexts = [[self text:@"" style:plainStyle], [self text:@"x" style:plainStyle], [self text:@"/" style:listStyle], [self text:@"/>>" style:listStyle]];

    for (var i = 0; i < texts.length; i++)
        for (var start = 0; start <= [texts[i] length]; start++)
            for (var end = start; end <= [texts[i] length]; end++)
                for (var j = 0; j < newTexts.length; j++)
                    [self assertLawsForReplacements:[{range: CPMakeRange(start, end - start), text: newTexts[j]}] ofText:texts[i]];
}

/*
    Verifies the same laws across every pair of disjoint ranges in a list of two
    items, including two insertions at one location.
*/
- (void)testEveryPairOfReplacementsObeysTheLaws
{
    var text = [self text:@">1.>a/>2.>" style:listStyle],
        length = [text length],
        newTexts = [[self text:@"" style:listStyle], [self text:@"/>>" style:listStyle]];

    for (var start = 0; start <= length; start++)
        for (var end = start; end <= length; end++)
            for (var nextStart = end; nextStart <= length; nextStart++)
                for (var nextEnd = nextStart; nextEnd <= length; nextEnd++)
                    for (var i = 0; i < 4; i++)
                        [self assertLawsForReplacements:[
                                {range: CPMakeRange(start, end - start), text: newTexts[i % 2]},
                                {range: CPMakeRange(nextStart, nextEnd - nextStart), text: newTexts[i >> 1]}
                            ]
                                                 ofText:text];
}

@end
