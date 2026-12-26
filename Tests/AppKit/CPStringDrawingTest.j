/*
 *  CPStringDrawingTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-25.
 *  Copyright David Richardson 2026.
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

@import <AppKit/AppKit.j>

/*
    The width of each letter in the elements below. AppKit makes the elements that measure text once and keeps them,
    so they all read the width from here.
*/
var CPStringDrawingTestLetterWidth = 0.0,
    CPStringDrawingTestMeasurementCount = 0;

/*
    Measures strings with elements that stand in for those of a browser. As in a browser, clientWidth is rounded to a
    whole pixel, and getBoundingClientRect() is exact.
*/
@implementation CPStringDrawingTest : OJTestCase
{
    BOOL        savedDOMAvailable;
    BOOL        savedInnerTextFeature;
    BOOL        hadDocument;
    JSObject    savedDocument;
    JSObject    mainBodyElementMethod;
}

- (void)setUp
{
    [[CPApplication alloc] init];

    savedDOMAvailable = CPDOMAvailable;
    savedInnerTextFeature = CPFeatureIsCompatible(CPJavaScriptInnerTextFeature);
    hadDocument = global.hasOwnProperty("document");
    savedDocument = global.document;

    CPStringDrawingTestMeasurementCount = 0;

    mainBodyElementMethod = class_replaceMethod(objj_getMetaClass("CPPlatform"), @selector(mainBodyElement), function(aReceiver, aSelector)
    {
        return { appendChild: function(anElement) { } };
    });

    global.document = { createElement: function(aName) { return [self measuringElement]; } };
    CPDOMAvailable = YES;
    CPSetPlatformFeature(CPJavaScriptInnerTextFeature, YES);

    [CPPlatformString createDOMElements];
}

- (void)tearDown
{
    CPDOMAvailable = savedDOMAvailable;
    CPSetPlatformFeature(CPJavaScriptInnerTextFeature, savedInnerTextFeature);
    class_replaceMethod(objj_getMetaClass("CPPlatform"), @selector(mainBodyElement), mainBodyElementMethod);

    if (hadDocument)
        global.document = savedDocument;
    else
        delete global.document;
}

// MARK: Helpers

- (JSObject)measuringElement
{
    var element = { style: {}, innerText: "", clientHeight: 12 },
        exactWidth = function()
        {
            CPStringDrawingTestMeasurementCount++;

            return (CPStringDrawingTestLetterWidth + (parseFloat(element.style.letterSpacing) || 0.0)) * element.innerText.length;
        };

    element.getBoundingClientRect = function() { return { width: exactWidth(), height: 12.4 }; };
    Object.defineProperty(element, "clientWidth", { get: function() { return Math.round(exactWidth()); } });

    return element;
}

/*
    Measured widths are kept, so each test has a font of its own.
*/
- (CPFont)fontWithSize:(float)aSize
{
    return [CPFont fontWithName:@"CPStringDrawingTest" size:aSize];
}

// MARK: The width of text in the text system

- (void)testTheWidthOfTextIsExact
{
    CPStringDrawingTestLetterWidth = 10.25;

    [self assert:30.75 equals:[@"abc" _widthWithFont:[self fontWithSize:11.0] spacing:nil]];
    [self assert:10.25 equals:[@" " _widthWithFont:[self fontWithSize:11.0] spacing:nil]];
}

/*
    Three letters are 30.3 points wide here. A binary number cannot hold that, and the sum of such widths can be a
    little more than the width of the line that has room for them.
*/
- (void)testTheWidthOfTextIsAMultipleOfTheUnitOfTheBrowser
{
    CPStringDrawingTestLetterWidth = 10.1;

    [self assert:1939.0 / 64.0 equals:[@"abc" _widthWithFont:[self fontWithSize:12.0] spacing:nil]];
}

- (void)testTheWidthOfTextHasItsKerning
{
    var font = [self fontWithSize:13.0],
        wider = [CPPlatformString _spacingForAttributes:@{CPKernAttributeName: 2.0}];

    CPStringDrawingTestLetterWidth = 10.25;

    [self assert:36.75 equals:[@"abc" _widthWithFont:font spacing:wider]];

    // The same element measures the next text, which has no kerning.
    [self assert:30.75 equals:[@"abc" _widthWithFont:font spacing:nil]];
    [self assert:41.0 equals:[@"abcd" _widthWithFont:font spacing:nil]];
}

- (void)testAWidthIsMeasuredOnce
{
    var font = [self fontWithSize:14.0];

    CPStringDrawingTestLetterWidth = 10.25;

    [@"abc" _widthWithFont:font spacing:nil];
    [@"abc" _widthWithFont:font spacing:nil];
    [self assert:1 equals:CPStringDrawingTestMeasurementCount];

    [@"abc" _widthWithFont:[self fontWithSize:15.0] spacing:nil];
    [self assert:2 equals:CPStringDrawingTestMeasurementCount];
}

// MARK: The size of a string in a control

/*
    A control takes the size of its text as the size of a view, in whole pixels.
*/
- (void)testTheSizeOfAStringIsInWholePixels
{
    CPStringDrawingTestLetterWidth = 10.25;

    [self assert:@"{31, 12}" equals:CPStringFromSize([@"abc" sizeWithFont:[self fontWithSize:16.0]])];
}

@end
