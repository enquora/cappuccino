/*
 *  LineBreakClassesGenerator.js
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
    Generates AppKit/CPTextView/_CPLineBreakClasses.js from the following files
    of the Unicode Character Database, which must have the same version:

        LineBreak.txt
        EastAsianWidth.txt
        emoji-data.txt

    Run it from the root of the source tree with the folder of these files:

        node Tools/unicode/LineBreakClassesGenerator.js <folder>

    Unicode assigns a number to each letter, sign, and mark: its code point. "e"
    has the code point U+0065, the same number as in ASCII. Code points extend
    to U+10FFFF, and the files state the properties of each.

    For a new version of Unicode, first compare the rules of UAX #14 with those
    in _CPLineBreakRules.js, and replace Tests/AppKit/Resources/LineBreakTest.txt.
*/
var fs = require("fs"),
    path = require("path"),
    folder = process.argv[2],
    productPath = path.join("AppKit", "CPTextView", "_CPLineBreakClasses.js"),
    numberOfCodePoints = 0x110000;

/*
    Returns the entries of a data file. A line states a property of a range of
    code points:

        0E34..0E3A     ; SA # Mn     [7] THAI CHARACTER SARA I..THAI CHARACTER PHINTHU

    In LineBreak.txt, the word after "#" is the general category, which
    distinguishes letters, digits, spaces, and marks, among others. "Mn" denotes
    a mark drawn above or below a letter, such as an accent.
*/
function entriesOfFile(aName)
{
    var expression = /^([0-9A-F]+)(?:\.\.([0-9A-F]+))?\s*;\s*(\w+)\s*#\s*(\S+)/;

    return fs.readFileSync(path.join(folder, aName), { encoding: "utf8" }).split("\n")
        .map(function(aLine) { return expression.exec(aLine); })
        .filter(Boolean)
        .map(function(aMatch)
        {
            return {
                first: parseInt(aMatch[1], 16),
                last: parseInt(aMatch[2] || aMatch[1], 16),
                value: aMatch[3],
                category: aMatch[4]
            };
        });
}

/*
    Expands the ranges of a data file into an array indexed by code point, so
    that the properties from several files can be combined. A code point that
    the file omits has defaultValue.
*/
function valuesOfCodePoints(entries, defaultValue, aFunction)
{
    var values = new Array(numberOfCodePoints).fill(defaultValue);

    entries.forEach(function(anEntry) { values.fill(aFunction(anEntry), anEntry.first, anEntry.last + 1); });

    return values;
}

/*
    Returns the version in the first line of a data file, such as "18.0.0" in
    "# LineBreak-18.0.0.txt".
*/
function versionOfFile(aName)
{
    return /-([0-9.]+)\.txt/.exec(fs.readFileSync(path.join(folder, aName), { encoding: "utf8" }))[1];
}

var version = versionOfFile("LineBreak.txt");

if (versionOfFile("EastAsianWidth.txt") !== version)
    throw new Error("LineBreak.txt and EastAsianWidth.txt have different versions.");

var lineBreakEntries = entriesOfFile("LineBreak.txt"),
    pictographEntries = entriesOfFile("emoji-data.txt")
        .filter(function(anEntry) { return anEntry.value === "Extended_Pictographic"; }),
    classes = valuesOfCodePoints(lineBreakEntries, "XX", function(anEntry) { return anEntry.value; }),
    categories = valuesOfCodePoints(lineBreakEntries, "Cn", function(anEntry) { return anEntry.category; }),
    widths = valuesOfCodePoints(entriesOfFile("EastAsianWidth.txt"), "N", function(anEntry) { return anEntry.value; }),
    arePictographs = valuesOfCodePoints(pictographEntries, false, function() { return true; });

/*
    Resolves a line break class by rule LB1 of UAX #14.
*/
function resolvedClassOfCodePoint(aCodePoint)
{
    switch (classes[aCodePoint])
    {
        case "AI":
        case "SG":
        case "XX":
            return "AL";

        case "CJ":
            return "NS";

        case "SA":
            return ["Mn", "Mc"].includes(categories[aCodePoint]) ? "CM" : "AL SA";

        default:
            return classes[aCodePoint];
    }
}

function propertiesOfCodePoint(aCodePoint)
{
    var properties = resolvedClassOfCodePoint(aCodePoint),
        category = categories[aCodePoint];

    // The rules never examine the width of a combining mark.
    if (properties === "CM" || properties === "ZWJ")
        return properties;

    if (["F", "H", "W"].includes(widths[aCodePoint]))
        properties += " EastAsian";

    if (properties.startsWith("QU") && category === "Pi")
        properties += " Initial";

    if (properties.startsWith("QU") && category === "Pf")
        properties += " Final";

    if (aCodePoint === 0x25CC)
        properties += " DottedCircle";

    if (arePictographs[aCodePoint] && category === "Cn")
        properties += " UnassignedPictograph";

    return properties;
}

// MARK: - Ranges

var ranges = {},
    first = 0;

for (var codePoint = 1; codePoint <= numberOfCodePoints; codePoint++)
{
    var properties = propertiesOfCodePoint(first);

    if (codePoint < numberOfCodePoints && propertiesOfCodePoint(codePoint) === properties)
        continue;

    var last = codePoint - 1,
        range = first.toString(16).toUpperCase() + (last > first ? "-" + last.toString(16).toUpperCase() : "");

    (ranges[properties] = ranges[properties] || []).push(range);
    first = codePoint;
}

delete ranges["AL"];

// MARK: - Output

/*
    Returns a string literal divided into lines of at most 100 characters.
*/
function literalOfRanges(someRanges)
{
    var lines = someRanges.join(" ").match(/.{1,100}(?: |$)/g);

    return lines.map(function(aLine) { return "        \"" + aLine + "\""; }).join(" +\n");
}

var source = fs.readFileSync(__filename, { encoding: "utf8" }),
    license = source.match(/ \* This library is free software[\s\S]*?\*\//)[0],
    entries = Object.keys(ranges).sort().map(function(aName)
    {
        return "    \"" + aName + "\":\n" + literalOfRanges(ranges[aName]);
    }),
    product = [
        "/*",
        " *  _CPLineBreakClasses.js",
        " *  AppKit",
        " *",
        " *  Created by David Richardson on 2026-12-31.",
        " *  Copyright David Richardson 2026.",
        " *",
        " *  Derived from data files of the Unicode Character Database, version " + version + ".",
        " *  © 2026 Unicode®, Inc. For terms of use and license, see",
        " *  https://www.unicode.org/terms_of_use.html",
        " *",
        license,
        "",
        "/*",
        "    Generated by Tools/unicode/LineBreakClassesGenerator.js. Do not edit.",
        "",
        "    Maps character properties to ranges of code points in hexadecimal notation.",
        "    The first property is the line break class of UAX #14, resolved by rule LB1.",
        "    Any other code point has the class AL and no other property.",
        "",
        "        SA                      A script written without spaces between words",
        "        EastAsian               East Asian width F, H, or W",
        "        Initial, Final          General category Pi or Pf",
        "        DottedCircle            U+25CC",
        "        UnassignedPictograph    Extended_Pictographic and unassigned",
        "*/",
        "_CPLineBreakClasses = {",
        entries.join(",\n"),
        "};",
        ""
    ].join("\n");

fs.writeFileSync(productPath, product, { encoding: "utf8" });
console.log("Wrote " + productPath + " for Unicode " + version);
