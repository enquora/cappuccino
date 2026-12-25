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


/*
    The underline styles, each with a text that names it.

    A style is a line, which can be combined with a pattern and with
    CPUnderlineStyleByWord. A pattern without a line draws nothing, so each
    style here starts with one.
*/
var UnderlineExamples = [
        {text: @"A single line", style: CPUnderlineStyleSingle},
        {text: @"A thick line", style: CPUnderlineStyleThick},
        {text: @"A double line", style: CPUnderlineStyleDouble},
        {text: @"A line of dots", style: CPUnderlineStyleSingle | CPUnderlineStylePatternDot},
        {text: @"A line of dashes", style: CPUnderlineStyleSingle | CPUnderlineStylePatternDash},
        {text: @"A line of dashes and dots", style: CPUnderlineStyleSingle | CPUnderlineStylePatternDashDot},
        {text: @"A line of dashes and two dots", style: CPUnderlineStyleSingle | CPUnderlineStylePatternDashDotDot},
        {text: @"A thick line of dashes and dots", style: CPUnderlineStyleThick | CPUnderlineStylePatternDashDot},
        {text: @"A double line of dashes", style: CPUnderlineStyleDouble | CPUnderlineStylePatternDash},
        {text: @"A single line below the words only", style: CPUnderlineStyleSingle | CPUnderlineStyleByWord}
    ];


/*!
    Supplies a line of text for each of the underline styles.

    An underline is an attribute of the text, like its font and its colour.
    The value of CPUnderlineStyleAttributeName says how the line looks. The
    line takes the colour of the text.
*/
@implementation UnderlineExample : CPObject

/*!
    Returns the lines as an attributed string that ends with a newline, ready
    to insert into a rich text view. The text takes aFont and aColor.

    The newlines are not underlined. Text that is typed after the sample takes
    the attributes of the last character, so it is not underlined either.
*/
+ (CPAttributedString)attributedStringWithFont:(CPFont)aFont color:(CPColor)aColor
{
    var result = [[CPMutableAttributedString alloc] initWithString:@""],
        attributes = [CPDictionary dictionaryWithObjectsAndKeys:aFont, CPFontAttributeName, aColor, CPForegroundColorAttributeName];

    for (var i = 0; i < UnderlineExamples.length; i++)
    {
        var example = UnderlineExamples[i],
            line = [[CPMutableAttributedString alloc] initWithString:example.text + "\n" attributes:attributes];

        [line addAttribute:CPUnderlineStyleAttributeName value:example.style range:CPMakeRange(0, example.text.length)];
        [result appendAttributedString:line];
    }

    return result;
}

@end
