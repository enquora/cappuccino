/*
 * ListExample.j
 * TextEditor
 *
 * Copyright (c) 2026 David Richardson
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 */

@import <Foundation/Foundation.j>
@import <AppKit/AppKit.j>


/*
    The indent of each list level, and the distance from the start of a level
    to its markers, in points. These are the distances that the text view uses
    for Format > List, so a sample list and a list made there line up.
*/
var ListExampleLevelIndent  = 36.0,
    ListExampleMarkerIndent = 11.0;

/*
    The sample lists, by the tag of the menu item that inserts them. Each has
    a marker format, list options, and its items in order. An item's level is
    1 for the outermost list, 2 for a list nested in it, and so on.

    The text of the items says what to try in the list. One item is long
    enough to wrap, to show where the second line of an item starts.
*/
var ListExamples = {
        // Edit > Insert > Bulleted List
        1: {
            format: @"{disc}",
            options: 0,
            items: [
                {level: 1, text: @"A bullet marks each item of this list."},
                {level: 1, text: @"This item is long enough to wrap in a narrow window. Its second line starts below the text of the first line, not below the bullet."},
                {level: 1, text: @"To change the bullets, select the list and choose another style in Format > List."}
            ]
        },

        // Edit > Insert > Numbered List
        2: {
            format: @"{decimal}.",
            options: 0,
            items: [
                {level: 1, text: @"Press Return at the end of an item to add an item below it. The items that follow are numbered again."},
                {level: 1, text: @"Press Return in an empty item to end the list."},
                {level: 1, text: @"Press Delete at the start of an item to take it out of the list."}
            ]
        },

        // Edit > Insert > Nested List
        3: {
            format: @"{decimal}.",
            options: CPTextListPrependEnclosingMarker,
            items: [
                {level: 1, text: @"Press Tab at the start of an item to nest it."},
                {level: 2, text: @"A nested item is indented further. Its number starts with the number of the item that contains it."},
                {level: 2, text: @"Press Shift-Tab to move it back out."},
                {level: 1, text: @"The numbers of each nested list start again."},
                {level: 2, text: @"This is the first item of the second nested list."}
            ]
        }
    };


/*!
    Supplies short sample lists.

    A list in a text view is ordinary text with a paragraph style. The marker
    is part of the text: each item starts with a tab, the marker and another
    tab. The paragraph style does the rest. Its indents and tab stops place
    the marker and the text, and its textLists name the lists that the
    paragraph belongs to, outermost first. Paragraphs belong to the same list
    when they share the same CPTextList object.

    The samples are built from these public parts alone, as an application
    would build a list of its own. The text view recognizes the result, so
    Return, Tab and Delete work in it as they do in a list made with
    Format > List.

    The text is kept in the application itself, so inserting it needs no
    network access and no resource file.
*/
@implementation ListExample : CPObject

/*!
    Returns a sample list as an attributed string that ends with a newline,
    ready to insert into a rich text view.

    aStyle is 1 for a bulleted list, 2 for a numbered list and 3 for a
    numbered list with nested lists. The text takes aFont and aColor.

    The markers are written in full here. Inserting an attributed string
    inserts its characters as they are, so an item without its marker would
    not get one.
*/
+ (CPAttributedString)attributedStringForStyle:(int)aStyle font:(CPFont)aFont color:(CPColor)aColor
{
    var example = ListExamples[aStyle],
        result = [[CPMutableAttributedString alloc] initWithString:@""],
        textLists = [],
        itemNumbers = [];

    for (var i = 0; i < example.items.length; i++)
    {
        var item = example.items[i];

        /*
            textLists holds the lists that this item belongs to, and
            itemNumbers holds the number reached in each of them. Lists nested
            deeper than this item have ended. A deeper item starts a list of
            its own, so the numbers of each nested list start again at 1.
        */
        while (textLists.length > item.level)
        {
            textLists.pop();
            itemNumbers.pop();
        }

        while (textLists.length < item.level)
        {
            textLists.push([[CPTextList alloc] initWithMarkerFormat:example.format options:example.options]);
            itemNumbers.push(0);
        }

        itemNumbers[item.level - 1]++;

        var string = "\t" + [self markerForTextLists:textLists itemNumbers:itemNumbers] + "\t" + item.text + "\n",
            attributes = [CPDictionary dictionaryWithObjectsAndKeys:
                aFont, CPFontAttributeName,
                aColor, CPForegroundColorAttributeName,
                [self paragraphStyleWithTextLists:textLists], CPParagraphStyleAttributeName];

        [result appendAttributedString:[[CPAttributedString alloc] initWithString:string attributes:attributes]];
    }

    return result;
}

/*!
    Returns the marker of an item, without the tabs around it.

    Each list makes the marker for its own item number. The marker of the
    innermost list is the item's marker. A list with the option
    CPTextListPrependEnclosingMarker puts the marker of the enclosing list
    before its own, which gives 1.1. for the first item nested in item 1.
*/
+ (CPString)markerForTextLists:(CPArray)someTextLists itemNumbers:(CPArray)someItemNumbers
{
    var marker = @"";

    for (var i = 0; i < someTextLists.length; i++)
    {
        var textList = someTextLists[i],
            levelMarker = [textList markerForItemNumber:someItemNumbers[i]];

        marker = ([textList listOptions] & CPTextListPrependEnclosingMarker) ? marker + levelMarker : levelMarker;
    }

    return marker;
}

/*!
    Returns the paragraph style of an item that belongs to someTextLists.

    The first line starts where the item's level starts. The first tab stop
    places the marker, and the second places the text. The head indent starts
    the later lines of the item at the same place as its text.
*/
+ (CPParagraphStyle)paragraphStyleWithTextLists:(CPArray)someTextLists
{
    var paragraphStyle = [[CPParagraphStyle defaultParagraphStyle] mutableCopy],
        level = someTextLists.length,
        levelStart = (level - 1) * ListExampleLevelIndent,
        textStart = level * ListExampleLevelIndent;

    [paragraphStyle setTextLists:someTextLists];
    [paragraphStyle setFirstLineHeadIndent:levelStart];
    [paragraphStyle setHeadIndent:textStart];
    [paragraphStyle setTabStops:[
        [[CPTextTab alloc] initWithType:CPLeftTabStopType location:levelStart + ListExampleMarkerIndent],
        [[CPTextTab alloc] initWithType:CPLeftTabStopType location:textStart]
    ]];

    return paragraphStyle;
}

@end
