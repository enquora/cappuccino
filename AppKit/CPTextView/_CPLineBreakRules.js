/*
 *  _CPLineBreakRules.js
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

/*
    Determines where a line of text can end, by the Unicode Line Breaking
    Algorithm (UAX #14) for Unicode 18.0.

    In English text, a line ends after a space or a hyphen. This rule fails for
    scripts that are written without spaces:

        Chinese, Japanese   A line can end between almost any two characters,
                            but not before a closing bracket or a full stop,
                            nor after an opening bracket.
        Thai, Khmer         A line can end between two words. Nothing in the
                            text marks where a word begins; finding it requires
                            a dictionary.

    In ASCII, a character is one number and occupies one index of a string.
    Beyond ASCII, the index, the number, and the character differ:

        Code unit           The content of one index of a string: 16 bits.
        Code point          The number that Unicode assigns to a letter, sign,
                            or mark, such as U+0065 for "e". A number above
                            U+FFFF occupies two code units, such as U+1F600, an
                            emoji.
        Character           What a reader sees as one. "é" can consist of two
                            code points, "e" and an accent. A national flag
                            consists of two code points, which stand for the
                            letters of a country code, and of four code units.

    A line that ended at any index could therefore separate an accent from its
    letter, or divide an emoji into halves that no font can display.

    The algorithm assigns each code point a class, such as opening punctuation,
    digit, or ideograph (a Chinese character). A code point and the accents
    after it form one unit. An ordered list of rules decides from the classes
    of the units around an index whether a line can end there. Only words in
    scripts such as Thai have to be determined by other means.

    Depends on _CPLineBreakClasses.js, which Objective-J callers must import
    before this file.
*/

/*
    The rules in order of precedence, with their names in the standard. The
    first rule that matches the units around an index determines whether a line
    can end there: "÷" permits a break, and "×" prohibits it.

    Each term matches one unit by its properties:

        A|B         A or B
        A&B         A and B
        !A          Not A
        (A|B)*      Any number of units that match A|B

    "start" and "end" are the boundaries of the text. A repeated term and the
    term on its far side from the index must exclude each other: matching does
    not backtrack.

    LB1 is applied in _CPLineBreakClasses.js, and LB9 and LB10 in
    unitsOfString().
*/
var Rules = [
    // LB2, LB3
    "start ×",
    "÷ end",

    // LB4, LB5, LB6
    "BK ÷",
    "CR × LF",
    "CR|LF|NL ÷",
    "× BK|CR|LF|NL",

    // LB7, LB8, LB8a
    "× SP|ZW",
    "ZW SP* ÷",
    "ZWJ ×",

    // LB11, LB12, LB12a
    "× WJ",
    "WJ ×",
    "GL ×",
    "!SP&!HY&!HH × GL",

    // LB13, LB14
    "× CL|CP|EX|SY",
    "OP SP* ×",

    // LB15a, LB15b, LB15c, LB15d
    "start|BK|CR|LF|NL|OP|QU|GL|SP|ZW QU&Initial SP* ×",
    "× QU&Final SP|GL|WJ|CL|QU|CP|EX|IS|SY|BK|CR|LF|NL|ZW|end",
    "SP ÷ IS NU",
    "× IS",

    // LB16, LB17, LB18
    "CL|CP SP* × NS",
    "B2 SP* × B2",
    "SP ÷",

    // LB19, LB19a
    "× QU&!Initial",
    "QU&!Final ×",
    "!EastAsian × QU",
    "× QU !EastAsian",
    "QU × !EastAsian",
    "!EastAsian QU ×",

    // LB20, LB20a
    "÷ CB",
    "CB ÷",
    "start|BK|CR|LF|NL|SP|ZW|CB|GL HY|HH × AL|HL",

    // LB21, LB21a, LB21b, LB22
    "× BA|HH|HY|NS",
    "BB ×",
    "HL HY|HH × !HL",
    "SY × HL",
    "× IN",

    // LB23, LB23a, LB24
    "AL|HL × NU",
    "NU × AL|HL",
    "PR × ID|EB|EM",
    "ID|EB|EM × PO",
    "PR|PO × AL|HL",
    "AL|HL × PR|PO",

    // LB25
    "NU (SY|IS)* CL|CP × PO|PR",
    "NU (SY|IS)* × PO|PR|NU",
    "PO|PR × OP NU",
    "PO|PR × OP IS NU",
    "PO|PR × NU",
    "HY|IS × NU",

    // LB26, LB27
    "JL × JL|JV|H2|H3",
    "JV|H2 × JV|JT",
    "JT|H3 × JT",
    "JL|JV|JT|H2|H3 × PO",
    "PR × JL|JV|JT|H2|H3",

    // Tailoring of LB28 for scripts written without spaces between words
    "SA ÷ SA&WordStart",

    // LB28, LB28a, LB29
    "AL|HL × AL|HL",
    "AP × AK|DottedCircle|AS",
    "AK|DottedCircle|AS × VF|VI",
    "AK|DottedCircle|AS VI × AK|DottedCircle",
    "AK|DottedCircle|AS × AK|DottedCircle|AS VF",
    "IS × AL|HL",

    // LB30, LB30a, LB30b
    "AL|HL|NU × OP&!EastAsian",
    "CP&!EastAsian × AL|HL|NU",
    "RI&FirstOfPair × RI",
    "EB|UnassignedPictograph × EM",

    // LB31
    "÷"
].map(ruleFromString);

function ruleFromString(aString)
{
    var permitsBreak = aString.indexOf("÷") !== -1,
        sides = aString.split(permitsBreak ? "÷" : "×").map(termsFromString);

    return { before: sides[0].reverse(), after: sides[1], permitsBreak: permitsBreak };
}

function termsFromString(aString)
{
    return aString.split(" ").filter(Boolean).map(function(aTerm)
    {
        return {
            isRepeated: aTerm.slice(-1) === "*",
            alternatives: aTerm.replace(/[()*]/g, "").split("|").map(conditionsFromString)
        };
    });
}

function conditionsFromString(aString)
{
    return aString.split("&").map(function(aCondition)
    {
        var isNegated = aCondition.charAt(0) === "!";

        return { property: isNegated ? aCondition.slice(1) : aCondition, isPresent: !isNegated };
    });
}

// MARK: - Character properties

var Ranges = [];

Object.keys(_CPLineBreakClasses).forEach(function(aName)
{
    var properties = aName.split(" ");

    _CPLineBreakClasses[aName].split(" ").forEach(function(aRange)
    {
        var bounds = aRange.split("-").map(function(aNumber) { return parseInt(aNumber, 16); });

        Ranges.push({ first: bounds[0], last: bounds[bounds.length - 1], properties: properties });
    });
});

Ranges.sort(function(aRange, anotherRange) { return aRange.first - anotherRange.first; });

function propertiesOfCodePoint(aCodePoint)
{
    var low = 0,
        high = Ranges.length - 1;

    while (low <= high)
    {
        var middle = (low + high) >> 1,
            range = Ranges[middle];

        if (aCodePoint < range.first)
            high = middle - 1;
        else if (aCodePoint > range.last)
            low = middle + 1;
        else
            return range.properties;
    }

    return ["AL"];
}

// MARK: - Units

/*
    A unit consists of a code point and the code points after it that modify it:
    combining marks, such as accents, and zero width joiners, which are
    invisible and connect emoji into one. The first code point determines the
    properties of the unit (LB9). A mark at the start of the text, or after a
    space, zero width space, or line end, forms a unit of its own and counts as
    a letter (LB10). The first and the last unit represent the boundaries of the
    text.

    Three properties depend on the surrounding text:

        ZWJ             A zero width joiner prohibits a break after the unit
                        (LB8a).
        FirstOfPair     The next regional indicator completes a flag, which is
                        never divided (LB30a). Regional indicators are the code
                        points that stand for the letters of a country code.
        WordStart       A line can end before the unit in a script written
                        without spaces between words.
*/
function unitsOfString(aString, wordStarts)
{
    var units = [{ location: 0, properties: new Set(["start"]) }],
        location = 0;

    while (location < aString.length)
    {
        var codePoint = aString.codePointAt(location),
            properties = new Set(propertiesOfCodePoint(codePoint)),
            previous = units[units.length - 1].properties,
            isMark = properties.has("CM") || properties.has("ZWJ");

        if (isMark && canCarryMarks(previous))
        {
            if (properties.has("ZWJ"))
                previous.add("ZWJ");
            else
                previous.delete("ZWJ");
        }
        else
        {
            if (isMark)
            {
                properties.delete("CM");
                properties.add("AL");
            }

            if (properties.has("RI") && !previous.has("FirstOfPair"))
                properties.add("FirstOfPair");

            if (wordStarts.has(location))
                properties.add("WordStart");

            units.push({ location: location, properties: properties });
        }

        location += codePoint > 0xFFFF ? 2 : 1;
    }

    units.push({ location: aString.length, properties: new Set(["end"]) });

    return units;
}

function canCarryMarks(properties)
{
    return !["start", "BK", "CR", "LF", "NL", "SP", "ZW"].some(function(aName) { return properties.has(aName); });
}

// MARK: - Matching

function canBreakBeforeUnit(units, anIndex)
{
    return Rules.find(function(aRule)
    {
        return termsMatch(aRule.before, units, anIndex - 1, -1) && termsMatch(aRule.after, units, anIndex, 1);
    }).permitsBreak;
}

function termsMatch(terms, units, anIndex, aStep)
{
    return terms.every(function(aTerm)
    {
        if (!aTerm.isRepeated)
        {
            anIndex += aStep;

            return termMatches(aTerm, units[anIndex - aStep]);
        }

        while (termMatches(aTerm, units[anIndex]))
            anIndex += aStep;

        return true;
    });
}

function termMatches(aTerm, aUnit)
{
    return aTerm.alternatives.some(function(conditions)
    {
        return conditions.every(function(aCondition)
        {
            return aUnit.properties.has(aCondition.property) === aCondition.isPresent;
        });
    });
}

// MARK: - Interface

/*
    Returns the indexes at which a line of aString can end, in ascending order.
    "one two" yields 4 and 7: a line can end after the space and at the end of
    the string.

    The set wordStarts contains the indexes at which words begin in scripts such
    as Thai (see _CPLineBreakWordStarts), and has no effect on other scripts.
    With an empty set, a line never ends between two Thai letters, which is the
    default of the standard.
*/
_CPLineBreakOpportunities = function(aString, wordStarts)
{
    var units = unitsOfString(aString, wordStarts);

    return units
        .filter(function(aUnit, anIndex) { return anIndex > 0 && canBreakBeforeUnit(units, anIndex); })
        .map(function(aUnit) { return aUnit.location; });
};

var WordSegmenter = Intl.Segmenter ? new Intl.Segmenter(undefined, { granularity: "word" }) : null;

/*
    Intl.Segmenter finds words by the dictionaries of the browser. The result
    is empty if every script in aString is written with spaces between words,
    or if the browser does not implement Intl.Segmenter.
*/
_CPLineBreakWordStarts = function(aString)
{
    var needsWordStarts = Array.from(aString).some(function(aCharacter)
    {
        return propertiesOfCodePoint(aCharacter.codePointAt(0)).indexOf("SA") !== -1;
    });

    if (!WordSegmenter || !needsWordStarts)
        return new Set();

    return new Set(Array.from(WordSegmenter.segment(aString), function(aSegment) { return aSegment.index; }));
};
