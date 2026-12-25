/*
 * KerningExample.j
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
    Supplies lines of text with different kerning and ligatures.

    Kerning is the change in the space between two letters, such as A and V,
    that fit together. A font says how much. CPKernAttributeName adds a
    number of points to that, or takes some away, and 0 turns the kerning of
    the font off.

    A ligature is one shape for two or more letters, such as f and i.
    CPLigatureAttributeName is 0 for none, 1 for the usual ones, and 2 for
    all that the font has. Without the attribute, text has the usual ones.

    Both change the width of the text. The words after each sample show that
    the text view knows the new width, because they start where it ends.
*/
@implementation KerningExample : CPObject

/*!
    Returns the samples. Each has a text, the attributes that the text shows,
    and the words that follow it.
*/
+ (CPArray)examples
{
    return [
        {
            text: @"AVATAR",
            attributes: @{},
            description: @"has the kerning of its font."
        },
        {
            text: @"AVATAR",
            attributes: @{CPKernAttributeName: 0.0},
            description: @"has no kerning."
        },
        {
            text: @"AVATAR",
            attributes: @{CPKernAttributeName: 5.0},
            description: @"has 5 points more between its letters."
        },
        {
            text: @"AVATAR",
            attributes: @{CPKernAttributeName: -2.0},
            description: @"has 2 points less between its letters."
        },
        {
            text: @"office act",
            attributes: @{},
            description: @"has the usual ligatures."
        },
        {
            text: @"office act",
            attributes: @{CPLigatureAttributeName: 0},
            description: @"has no ligatures."
        },
        {
            text: @"office act",
            attributes: @{CPLigatureAttributeName: 2},
            description: @"has all ligatures of its font."
        }
    ];
}

/*!
    Returns the samples as an attributed string that ends with a newline, ready
    to insert into a rich text view. The words after each sample take aFont,
    and all of the text takes aColor.

    The samples are in Hoefler Text, a font of macOS that has many ligatures.
    On a system without it, the browser takes another font, which can have
    fewer.
*/
+ (CPAttributedString)attributedStringWithFont:(CPFont)aFont color:(CPColor)aColor
{
    var result = [[CPMutableAttributedString alloc] initWithString:@""],
        attributes = [CPDictionary dictionaryWithObjectsAndKeys:aFont, CPFontAttributeName, aColor, CPForegroundColorAttributeName],
        sampleFont = [CPFont fontWithName:@"Hoefler Text" size:28.0],
        examples = [self examples];

    for (var i = 0; i < examples.length; i++)
    {
        var example = examples[i],
            sampleRange = CPMakeRange(0, example.text.length),
            line = [[CPMutableAttributedString alloc] initWithString:example.text + " " + example.description + "\n" attributes:attributes];

        [line addAttribute:CPFontAttributeName value:sampleFont range:sampleRange];
        [line addAttributes:example.attributes range:sampleRange];
        [result appendAttributedString:line];
    }

    return result;
}

@end
