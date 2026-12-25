/*
 * UnderlineExample.j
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


/*!
    Supplies lines of text with underlines and strikethrough.

    Both are attributes of the text, like its font and its colour, and both
    have the same styles. A style is a line, which can be combined with a
    pattern and with CPUnderlineStyleByWord. A pattern without a line draws
    nothing, so each style here starts with one.

    A line takes the colour of the text, unless the text has an attribute for
    the colour of the line as well. If the text has a shadow, a line that the
    browser draws has it too.
*/
@implementation UnderlineExample : CPObject

/*!
    Returns the samples. Each has a text and the attributes that the text
    describes.
*/
+ (CPArray)examples
{
    var red = [CPColor systemRedColor];

    return [
        {
            text: @"A single line",
            attributes: @{CPUnderlineStyleAttributeName: CPUnderlineStyleSingle}
        },
        {
            text: @"A thick line",
            attributes: @{CPUnderlineStyleAttributeName: CPUnderlineStyleThick}
        },
        {
            text: @"A double line",
            attributes: @{CPUnderlineStyleAttributeName: CPUnderlineStyleDouble}
        },
        {
            text: @"A line of dots",
            attributes: @{CPUnderlineStyleAttributeName: CPUnderlineStyleSingle | CPUnderlineStylePatternDot}
        },
        {
            text: @"A line of dashes",
            attributes: @{CPUnderlineStyleAttributeName: CPUnderlineStyleSingle | CPUnderlineStylePatternDash}
        },
        {
            text: @"A line of dashes and dots",
            attributes: @{CPUnderlineStyleAttributeName: CPUnderlineStyleSingle | CPUnderlineStylePatternDashDot}
        },
        {
            text: @"A line of dashes and two dots",
            attributes: @{CPUnderlineStyleAttributeName: CPUnderlineStyleSingle | CPUnderlineStylePatternDashDotDot}
        },
        {
            text: @"A thick line of dashes and dots",
            attributes: @{CPUnderlineStyleAttributeName: CPUnderlineStyleThick | CPUnderlineStylePatternDashDot}
        },
        {
            text: @"A double line of dashes",
            attributes: @{CPUnderlineStyleAttributeName: CPUnderlineStyleDouble | CPUnderlineStylePatternDash}
        },
        {
            text: @"A single line below the words only",
            attributes: @{CPUnderlineStyleAttributeName: CPUnderlineStyleSingle | CPUnderlineStyleByWord}
        },
        {
            text: @"A red line below black or white text",
            attributes: @{CPUnderlineStyleAttributeName: CPUnderlineStyleSingle, CPUnderlineColorAttributeName: red}
        },
        {
            text: @"A line through the text",
            attributes: @{CPStrikethroughStyleAttributeName: CPUnderlineStyleSingle}
        },
        {
            text: @"A double line through the text",
            attributes: @{CPStrikethroughStyleAttributeName: CPUnderlineStyleDouble}
        },
        {
            text: @"A line of dashes and dots through the text",
            attributes: @{CPStrikethroughStyleAttributeName: CPUnderlineStyleSingle | CPUnderlineStylePatternDashDot}
        },
        {
            text: @"A thick red line through each word, and a single line below them all",
            attributes: @{
                CPUnderlineStyleAttributeName: CPUnderlineStyleSingle,
                CPStrikethroughStyleAttributeName: CPUnderlineStyleThick | CPUnderlineStyleByWord,
                CPStrikethroughColorAttributeName: red
            }
        },
        {
            text: @"A single line below text with a sharp grey shadow",
            attributes: @{
                CPUnderlineStyleAttributeName: CPUnderlineStyleSingle,
                CPShadowAttributeName: [CPShadow shadowWithOffset:CGSizeMake(2.0, 2.0) blurRadius:0.0 color:[CPColor secondaryLabelColor]]
            }
        },
        {
            text: @"A line through text with a blurred red shadow",
            attributes: @{
                CPStrikethroughStyleAttributeName: CPUnderlineStyleSingle,
                CPShadowAttributeName: [CPShadow shadowWithOffset:CGSizeMake(0.0, 4.0) blurRadius:3.0 color:red]
            }
        }
    ];
}

/*!
    Returns the samples as an attributed string that ends with a newline, ready
    to insert into a rich text view. The text takes aFont and aColor.

    The newlines have no lines. Text that is typed after the sample takes the
    attributes of the last character, so it has none either.
*/
+ (CPAttributedString)attributedStringWithFont:(CPFont)aFont color:(CPColor)aColor
{
    var result = [[CPMutableAttributedString alloc] initWithString:@""],
        attributes = [CPDictionary dictionaryWithObjectsAndKeys:aFont, CPFontAttributeName, aColor, CPForegroundColorAttributeName],
        examples = [self examples];

    for (var i = 0; i < examples.length; i++)
    {
        var example = examples[i],
            line = [[CPMutableAttributedString alloc] initWithString:example.text + "\n" attributes:attributes];

        [line addAttributes:example.attributes range:CPMakeRange(0, example.text.length)];
        [result appendAttributedString:line];
    }

    return result;
}

@end
