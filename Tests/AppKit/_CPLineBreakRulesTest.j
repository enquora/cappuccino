/*
 *  _CPLineBreakRulesTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-31.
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

@import <Foundation/Foundation.j>
@import <AppKit/_CPLineBreakClasses.js>
@import <AppKit/_CPLineBreakRules.js>

var fs = require("fs"),
    path = require("path");

@implementation _CPLineBreakRulesTest : OJTestCase
{
}

/*
    Computes the break opportunities for the code points of aCase, and returns
    them in the notation of LineBreakTest.txt, such as "× 0061 × 0020 ÷ 0062 ÷".
*/
- (CPString)caseWithComputedOpportunities:(CPString)aCase
{
    var codePoints = aCase.match(/[0-9A-F]+/g),
        characters = codePoints.map(function(aCodePoint) { return String.fromCodePoint(parseInt(aCodePoint, 16)); }),
        opportunities = _CPLineBreakOpportunities(characters.join(""), new Set()),
        location = 0,
        result = "×";

    codePoints.forEach(function(aCodePoint, anIndex)
    {
        location += characters[anIndex].length;
        result += " " + aCodePoint + (opportunities.indexOf(location) !== -1 ? " ÷" : " ×");
    });

    return result;
}

// MARK: - The default algorithm

- (void)testConformanceToTheUnicodeLineBreakingAlgorithm
{
    var testPath = path.join(path.dirname(__filename), "Resources", "LineBreakTest.txt"),
        lines = fs.readFileSync(testPath, { encoding: "utf8" }).split("\n"),
        cases = lines.map(function(aLine) { return aLine.split("#")[0].trim(); }).filter(Boolean),
        failures = cases.filter(function(aCase) { return [self caseWithComputedOpportunities:aCase] !== aCase; });

    [self assertTrue:cases.length > 0];
    [self assert:[] equals:failures];
}

- (void)testEmptyTextHasNoOpportunities
{
    [self assert:[] equals:_CPLineBreakOpportunities(@"", new Set())];
}

// MARK: - Scripts without spaces between words

/*
    The text consists of two Thai words with four and three characters.
*/
- (void)testThaiTextBreaksOnlyAtTheGivenWordStarts
{
    var text = @"ภาษาไทย";

    [self assert:[7] equals:_CPLineBreakOpportunities(text, new Set())];
    [self assert:[4, 7] equals:_CPLineBreakOpportunities(text, new Set([0, 4]))];
}

- (void)testWordStartsDoNotAffectLatinText
{
    [self assert:[6] equals:_CPLineBreakOpportunities(@"onetwo", new Set([0, 3]))];
}

- (void)testTheBrowserFindsWordStartsInThaiText
{
    [self assertTrue:_CPLineBreakWordStarts(@"ฉันรักภาษาไทย").size > 1];
}

- (void)testLatinTextNeedsNoWordStarts
{
    [self assert:0 equals:_CPLineBreakWordStarts(@"one two").size];
}

@end
