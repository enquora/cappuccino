
@import <Foundation/CPAttributedString.j>

var sharedObject = [CPObject new];

@implementation CPAttributedStringTest : OJTestCase

- (void)testAppendToEmptyString
{
    var string = [CPMutableAttributedString new];
    [string replaceCharactersInRange:CPMakeRange(0, 0) withString:@"hi there"];
    [self assert:[string string] equals:@"hi there"];
}

- (void)testAppendToEndOfString
{
    var string = [[CPMutableAttributedString alloc] initWithString:@"hi there"];
    [string replaceCharactersInRange:CPMakeRange(8, 0) withString:@" it is me"];
    [self assert:[string string] equals:@"hi there it is me"];
}

- (void)testWriteOverRangeBoundaries
{
    var string = [[CPMutableAttributedString alloc] initWithString:@"Fusce\n" attributes:@{"testkey": 1}];

    [string replaceCharactersInRange:CPMakeRange(6, 0)
                withAttributedString:[[CPAttributedString alloc] initWithString:@"this is boldface"
                          attributes:@{"testkey": 2}]];

    [string replaceCharactersInRange:CPMakeRange(5, 3) withString:@" "];

    var aRange = CPMakeRange(0, 0),
        attribs = [string attributesAtIndex:4 effectiveRange:aRange];

    [self assertTrue:([attribs objectForKey:@"testkey"] === 1)
             message:"testWriteOverRangeBoundaries: expected:" + @"1" + " actual:" + [attribs objectForKey:@"testkey"]];
}

- (void)testCoalesceOnInsert
{
    var string = [[CPMutableAttributedString alloc] initWithString:@"Fusce\n" attributes:@{"testkey": 1}],
        prevRangeEntriesLength = string._rangeEntries.length;

    [string insertAttributedString:[[CPAttributedString alloc]
                    initWithString:@"this is boldface"
                        attributes:@{"testkey": 1}] atIndex:2];

    [self assertTrue:(string._rangeEntries.length === prevRangeEntriesLength)
             message:"testCoalesceOnInsert: expected:" + prevRangeEntriesLength + " actual:" + string._rangeEntries.length];
}

- (CPAttributedString)stringForTesting
{
    var string = [[CPAttributedString alloc] initWithString:"The quick brown fox jumped over the lazy dog."];

    string._rangeEntries = [];

    string._rangeEntries.push({
        range:CPMakeRange(0, 9),
        attributes:[CPDictionary dictionaryWithObjects:[1, "bar", sharedObject, 20] forKeys:["a", "b", "c", "d"]]
    });
    string._rangeEntries.push({
        range:CPMakeRange(9, 11),
        attributes:[CPDictionary dictionaryWithObjects:[2, "baz", sharedObject] forKeys:["a", "b", "c"]]
    });
    string._rangeEntries.push({
        range:CPMakeRange(20, 12),
        attributes:[CPDictionary dictionaryWithObjects:[2, "baz", "astring", [CPNull null]] forKeys:["a", "b", "c", "d"]]
    });
    string._rangeEntries.push({
        range:CPMakeRange(32, 13),
        attributes:[CPDictionary dictionaryWithObjects:[37, "baz", 1, 20, 55, 43] forKeys:["a", "b", "c", "d", "e", "f"]]
    });

    return string;
}

- (void)testInitWithString
{
    var string = [[CPAttributedString alloc] initWithString:@"hi there"];

    [self assertTrue:([string string] === @"hi there")
             message:"testInitWithString: expected:" + @"hi there" + " actual:" + [string string]];
}
- (void)testInitWithAttributedString
{
    var string = [[CPAttributedString alloc] initWithString:@"hi there"],
        attributedString = [[CPAttributedString alloc] initWithAttributedString:string];

    [self assertTrue:([string isEqualToAttributedString:attributedString])
             message:"testInitWithAttributedString: expected:" + string + " actual:" + attributedString];

    //TODO add a case where we init with a string that actually adds attributes
    string = [[CPAttributedString alloc] initWithAttributedString:[self stringForTesting]];

    [self assertTrue:([string isEqualToAttributedString:[self stringForTesting]])
             message:"testInitWithAttributedString: expected:" + [self stringForTesting] + " actual:" + string];
}

- (void)testInitWithString_attributes
{
    var string = [[CPAttributedString alloc] initWithString:@"hi there" attributes:@{}];

    [self assertTrue:([string string] === @"hi there")
             message:"testIinitWithString_attributes: expected:" + @"hi there" + " actual:" + [string string]];

    var string = [[CPAttributedString alloc] initWithString:@"hi there" attributes:[CPDictionary dictionaryWithObjects:[1, "bar"] forKeys:["number", "foo"]]];

    [self assertTrue:([[string attributesAtIndex:0 effectiveRange:nil] objectForKey:@"number"] === 1)
             message:"testIinitWithString_attributes: value for key 'number' expected:" + 1 + " actual:" + [[string attributesAtIndex:0 effectiveRange:nil] objectForKey:@"number"]];

    [self assertTrue:([[string attributesAtIndex:0 effectiveRange:nil] objectForKey:@"foo"] === "bar")
             message:"testIinitWithString_attributes: value for key 'foo' expected:" + "bar" + " actual:" + [[string attributesAtIndex:0 effectiveRange:nil] objectForKey:@"foo"]];
}

//Retrieving Character Information
- (void)testString
{
    var string = [[CPAttributedString alloc] initWithString:@"hi there"];

    [self assertTrue:([string string] === string._string)
             message:"testString: expected:" + @"hi there" + " actual:" + [string string]];
}

- (void)testLength
{
    var string = [[CPAttributedString alloc] initWithString:@"hi there"];

    [self assertTrue:([string length] === 8)
             message:"testLength: expected:" + 8 + " actual:" + [string length]];

    [self assertTrue:([[self stringForTesting] length] === 45)
             message:"testLength: expected:" + 45 + " actual:" + [[self stringForTesting] length]];
}

- (void)test_indexOfEntryWithIndex
{
    var string = [self stringForTesting];

    [self assertTrue:[string _indexOfEntryWithIndex:0] === 0 message:@"expecting index 0, was:" + [string _indexOfEntryWithIndex:0]];
    [self assertTrue:[string _indexOfEntryWithIndex:10] === 1 message:@"expecting index 1, was:" + [string _indexOfEntryWithIndex:10]];
    [self assertTrue:[string _indexOfEntryWithIndex:30] === 2 message:@"expecting index 2, was:" + [string _indexOfEntryWithIndex:30]];
    [self assertTrue:[string _indexOfEntryWithIndex:35] === 3 message:@"expecting index 3, was:" + [string _indexOfEntryWithIndex:35]];
    [self assertTrue:[string _indexOfEntryWithIndex:8] === 0 message:@"expecting index 0, was:" + [string _indexOfEntryWithIndex:8]];
    [self assertTrue:[string _indexOfEntryWithIndex:9] === 1 message:@"expecting index 1, was:" + [string _indexOfEntryWithIndex:9]];
    [self assertTrue:[string _indexOfEntryWithIndex:20] === 2 message:@"expecting index 2, was:" + [string _indexOfEntryWithIndex:20]];
    [self assertTrue:[string _indexOfEntryWithIndex:32] === 3 message:@"expecting index 3, was:" + [string _indexOfEntryWithIndex:32]];
}

//Retrieving Attribute Information
- (void)testAttributesAtIndexEffectiveRange
{
    var string = [self stringForTesting],
        expectedValues = {a:1, b:"bar", c:sharedObject, d:20};

    testAttributesAtIndexWithValues(string, 1, expectedValues, self);

    expectedValues = {a:37, b:"baz", f:43}

    testAttributesAtIndexWithValues(string, 33, expectedValues, self);
}

//- (CPDictionary)attributesAtIndex:(CPUInteger)anIndex longestEffectiveRange:(CPRangePointer)aRange inRange:(CPRange)rangeLimit
- (void)testAttributesAtIndexLongestEffectiveRangeInRange
{
    var string = [self stringForTesting];

    string._rangeEntries[3].range.length = 10;
    string._rangeEntries.push({range:CPMakeRange(42, 3), attributes:[string._rangeEntries[3].attributes copy]});

    var range = CPMakeRange(0, 0),
        attributes = [string attributesAtIndex:35 longestEffectiveRange:range inRange:CPMakeRange(0, 43)];

    [self assertTrue:CPMaxRange(range) == 43 message:@"expecting attributes to be valuable at range 43, was: " + CPMaxRange(range)];
    [self assertTrue:range.location == 32 message:@"expecting attributes to be valuable at range 32, was: " + range.location];

    [self assertTrue:[attributes objectForKey:"a"] === 37 message:@"expecting 'a' to be '1', was: " + [attributes objectForKey:"a"]];
    [self assertTrue:[attributes objectForKey:"b"] === "baz" message:@"expecting 'b' to be 'baz', was: " + [attributes objectForKey:"b"]];
    [self assertTrue:[attributes objectForKey:"f"] === 43 message:@"expecting 'f' to be 43, was: " + [attributes objectForKey:"f"]];
}

//- (id)attribute:(CPString)attribute atIndex:(CPUInteger)index effectiveRange:(CPRangePointer)aRange
- (void)testAttributeAtIndexEffectiveRange
{
    var string = [self stringForTesting];

    testAttributeAtIndexWithValue(string, 1, "a", 1, self);
    testAttributeAtIndexWithValue(string, 20, "d", [CPNull null], self);
}

//- (id)attribute:(CPString)attribute atIndex:(CPUInteger)index longestEffectiveRange:(CPRangePointer)aRange inRange:(CPRange)rangeLimit
- (void)testAttributeAtIndexLongestEffectiveRangeInRange
{
    var string = [self stringForTesting];

    var range = CPMakeRange(0, 0),
        attribute = [string attribute:"b" atIndex:35 longestEffectiveRange:range inRange:CPMakeRange(0, 43)];

    [self assertTrue:CPMaxRange(range) == 43 message:@"expecting attributes to be valuable at range 43, was: " + CPMaxRange(range)];
    [self assertTrue:range.location == 9 message:@"expecting attributes to be valuable at range 9, was: " + range.location];

    [self assertTrue:attribute === "baz" message:@"expecting 'b' to be 'baz', was: " + attribute];
}

//Comparing Attributed Strings
- (void)testIsEqualToAttributedString
{
    [self assertTrue:[[self stringForTesting] isEqualToAttributedString:[self stringForTesting]] message:"expected stringForTesting to equal itself, but it didn't"];

    [self assertFalse:[[self stringForTesting] isEqualToAttributedString:[[CPAttributedString alloc] initWithString:@"HELLO!"]] message:"Expected stringForTesting to not equal 'HELLO!', but it did"];
}

- (void)testIsEqual
{
    [self assertTrue:[[self stringForTesting] isEqual:[self stringForTesting]] message:"expected stringForTesting to equal itself, but it didn't"];

    [self assertFalse:[[self stringForTesting] isEqual:[[CPAttributedString alloc] initWithString:@"HELLO!"]] message:"Expected stringForTesting to not equal 'HELLO!', but it did"];

    var a = [self stringForTesting];

    [self assertTrue:[a isEqual:a] message:"expected a to equal itself, but it didn't"];

    [self assertFalse:[a isEqual:@"HELLO!"] message:"Expected a to not equal 'HELLO!', but it did"];
}

- (void)testIsEqualEmpty
{
    var a = [[CPMutableAttributedString alloc] initWithString:@""],
        b = [[CPMutableAttributedString alloc] initWithString:@""];

    [self assertTrue:[a isEqual:b]];
}

- (void)testIsEqualWithSimpleAttribute
{
    var a = [[CPMutableAttributedString alloc] initWithString:@"GREETINGS!"],
        b = [[CPMutableAttributedString alloc] initWithString:@"GREETINGS!"];

    [a addAttribute:"color" value:[CPColor redColor] range:CPMakeRange(0, 5)];
    [self assertFalse:[a isEqual:b] message:"red string should not equal string without color attribute"];
    [b addAttribute:"color" value:[CPColor redColor] range:CPMakeRange(0, 5)];
    [self assertTrue:[a isEqual:b]];
}

- (void)testIsEqualWithTwoAttributes
{
    var a = [[CPMutableAttributedString alloc] initWithString:@"GREETINGS!"],
        b = [[CPMutableAttributedString alloc] initWithString:@"GREETINGS!"];

    [a addAttribute:"color" value:[CPColor redColor] range:CPMakeRange(0, 9)];
    [b addAttribute:"color" value:[CPColor redColor] range:CPMakeRange(0, 9)];
    [a addAttribute:"font" value:"Helvetica" range:CPMakeRange(1, 4)];
    [self assertFalse:[a isEqual:b] message:"font difference from index 1 should be found"];
    [b addAttribute:"font" value:"Helvetica" range:CPMakeRange(1, 4)];
    [self assertTrue:[a isEqual:b]];
}

/*
    Two texts with the same characters differ if the attributes of any character differ, wherever it
    stands. The first text has three formats, the second has one.
*/
- (void)testADifferenceInTheAttributesIsFoundEverywhere
{
    var texts = [
            [self stringWithParts:[@"ab", @"cd", @"ef"]],
            [self stringWithParts:[@"abcdef"]]
        ],
        ranges = [CPMakeRange(0, 1), CPMakeRange(2, 2), CPMakeRange(4, 2), CPMakeRange(5, 1)],
        changes = [
            [@"another value", function(aString, aRange) { [aString addAttribute:@"format" value:@"Z" range:aRange]; }],
            [@"one attribute more", function(aString, aRange) { [aString addAttribute:@"size" value:1 range:aRange]; }],
            [@"no attributes", function(aString, aRange) { [aString setAttributes:nil range:aRange]; }]
        ];

    for (var i = 0; i < texts.length; i++)
        for (var j = 0; j < ranges.length; j++)
            for (var k = 0; k < changes.length; k++)
            {
                var text = texts[i],
                    changedText = [[CPAttributedString alloc] initWithAttributedString:text],
                    message = [self descriptionOfString:text] + ", " + changes[k][0] + " in " + CPStringFromRange(ranges[j]);

                [self assertTrue:[text isEqualToAttributedString:changedText] message:message];

                changes[k][1](changedText, ranges[j]);

                [self assertFalse:[text isEqualToAttributedString:changedText] message:message];
                [self assertFalse:[changedText isEqualToAttributedString:text] message:message];
            }
}

/*
    Neighboring parts can have the same attributes and still be stored apart. That is no difference.
*/
- (void)testTextsAreEqualHoweverTheirPartsAreDivided
{
    var text = [self stringWithParts:[@"abcdef"]],
        dividedText = [self stringWithParts:[@"ab", @"cdef"]];

    [dividedText addAttribute:@"format" value:@"A" range:CPMakeRange(2, 4)];

    [self assert:@"abcdef A{0, 2} A{2, 4}" equals:[self descriptionOfString:dividedText]];
    [self assertTrue:[text isEqualToAttributedString:dividedText]];
    [self assertTrue:[dividedText isEqualToAttributedString:text]];
}

/*
    An attributed string, a mutable one and one of a subclass are equal if their texts and attributes
    are, whichever of them is asked.
*/
- (void)testIsEqualComparesStringsOfDifferentClasses
{
    var classes = [CPAttributedString, CPMutableAttributedString, _CPAttributedStringTestSubclass];

    for (var i = 0; i < classes.length; i++)
        for (var j = 0; j < classes.length; j++)
        {
            var string = [[classes[i] alloc] init],
                otherString = [[classes[j] alloc] init],
                message = CPStringFromClass(classes[i]) + " and " + CPStringFromClass(classes[j]);

            [string setAttributedString:[self stringWithParts:[@"ab", @"cd"]]];
            [otherString setAttributedString:string];
            [self assertTrue:[string isEqual:otherString] message:message];

            [otherString addAttribute:@"format" value:@"Z" range:CPMakeRange(2, 2)];
            [self assertFalse:[string isEqual:otherString] message:message];
        }
}

//Copying
/*
    A copy has the text and the attributes that the original had when the copy was made. A later change
    to either of them leaves the other as it is. The class of the copy depends on the method, and not
    on the class of the original.
*/
- (void)testACopyIsIndependentOfTheOriginal
{
    var classes = [CPAttributedString, CPMutableAttributedString, _CPAttributedStringTestSubclass],
        methods = [
            [@"copy", CPAttributedString, function(aString) { return [aString copy]; }],
            [@"mutableCopy", CPMutableAttributedString, function(aString) { return [aString mutableCopy]; }]
        ];

    for (var i = 0; i < classes.length; i++)
        for (var j = 0; j < methods.length; j++)
        {
            var original = [[classes[i] alloc] init],
                message = methods[j][0] + " of " + CPStringFromClass(classes[i]);

            [original setAttributedString:[self stringWithParts:[@"ab", @"cd"]]];

            var duplicate = methods[j][2](original);

            [self assert:methods[j][1] same:[duplicate class] message:message];

            [original replaceCharactersInRange:CPMakeRange(0, 1) withString:@"x"];
            [original addAttribute:@"format" value:@"Z" range:CPMakeRange(2, 2)];
            [self assert:@"abcd A{0, 2} B{2, 2}" equals:[self descriptionOfString:duplicate] message:message];

            [duplicate addAttribute:@"format" value:@"Y" range:CPMakeRange(0, 2)];
            [self assert:@"abcd Y{0, 2} B{2, 2}" equals:[self descriptionOfString:duplicate] message:message];
            [self assert:@"xbcd A{0, 2} Z{2, 2}" equals:[self descriptionOfString:original] message:message];
        }
}

/*
    An empty string has attributes for the text that is inserted next. Its copy has them too.
*/
- (void)testACopyOfAnEmptyStringKeepsItsAttributes
{
    var original = [[CPAttributedString alloc] initWithString:@"" attributes:@{ @"format": @"Z" }],
        duplicates = [[original copy], [original mutableCopy]];

    for (var i = 0; i < duplicates.length; i++)
    {
        [duplicates[i] replaceCharactersInRange:CPMakeRange(0, 0) withString:@"x"];
        [self assert:@"x Z{0, 1}" equals:[self descriptionOfString:duplicates[i]]];
    }

    [self assert:0 equals:[original length]];
}

//Extracting a Substring
//- (CPAttributedString)attributedSubstringFromRange:(CPRange)aRange
- (void)testAttributedSubstringFromRange
{
    var a = [[self stringForTesting] attributedSubstringFromRange:CPMakeRange(0, 9)],
        expectedValues = {a:1, b:"bar", c:sharedObject, d:20};

    testAttributesAtIndexWithValues(a, 0, expectedValues, self);

    var b = [[self stringForTesting] attributedSubstringFromRange:CPMakeRange(0, 10)],
        expectedValues = {a:1, b:"bar", c:sharedObject, d:20};

    testAttributesAtIndexWithValues(b, 0, expectedValues, self);

    var c = [[self stringForTesting] attributedSubstringFromRange:CPMakeRange(0, 45)];
    [self assertTrue:[c isEqual:[self stringForTesting]] message:"expected c to equal itself, but it didn't"];

    var d = [[self stringForTesting] attributedSubstringFromRange:CPMakeRange(9, 11)],
        expectedValues = {a:2, b:"baz", c:sharedObject};

    testAttributesAtIndexWithValues(d, 0, expectedValues, self);

    var e = [[self stringForTesting] attributedSubstringFromRange:CPMakeRange(8, 30)],
        expectedValues = {a:2, b:"baz", c:"astring", d:[CPNull null]};

    testAttributesAtIndexWithValues(e, 13, expectedValues, self);

    [self assertTrue:CPEqualRanges(e._rangeEntries[0].range, CPMakeRange(0, 1)) message:"expected range to be {0, 1}, was " + CPStringFromRange(e._rangeEntries[0].range)];
}

//Changing Characters
//- (void)replaceCharactersInRange:(CPRange)aRange withString:(CPString)aString
- (void)testReplaceCharactersInRangeWithString
{
    var string = [self stringForTesting];

    [string replaceCharactersInRange:CPMakeRange(10, 5) withString:"firetruck red"];

    [self assertTrue:[string string] === "The quick firetruck red fox jumped over the lazy dog." message:"replacing 'brown' with 'firetruck red' produced: " + [string string].substr(10, 5)];

    testAttributesAtIndexWithValues(string, 21, {a:2, b:"baz", c:sharedObject}, self);
    testAttributesAtIndexWithValues(string, 40, {a:37, b:"baz", c:1, d:20, e:55, f:43}, self);
    testAttributesAtIndexWithValues(string, [string length] - 1, {a:37, b:"baz", c:1, d:20, e:55, f:43}, self);
}

/*
    Returns a text in which each part has a format of its own: "A", "B", "C", and so on.
*/
- (CPAttributedString)stringWithParts:(CPArray)someParts
{
    var string = [CPMutableAttributedString new];

    for (var i = 0; i < someParts.length; i++)
        [string appendAttributedString:[[CPAttributedString alloc] initWithString:someParts[i] attributes:@{ @"format": String.fromCharCode(65 + i) }]];

    return string;
}

/*
    Returns the text, and each format with the range it reports.
*/
- (CPString)descriptionOfString:(CPAttributedString)aString
{
    var result = [aString string],
        range = CPMakeRange(0, 0),
        location = 0;

    while (location < [aString length])
    {
        result += " " + [[aString attributesAtIndex:location effectiveRange:range] objectForKey:@"format"] + CPStringFromRange(range);

        // A range that does not move on would never end.
        location = MAX(location + 1, CPMaxRange(range));
    }

    return result;
}

- (CPString)descriptionAfterReplacing:(CPRange)aRange withString:(CPString)aString inParts:(CPArray)someParts
{
    var string = [self stringWithParts:someParts];

    [string replaceCharactersInRange:aRange withString:aString];

    return [self descriptionOfString:string];
}

- (void)testReplacingTextAcrossFormatsKeepsTheLaterFormatsInPlace
{
    [self assert:@"abXef A{0, 3} B{3, 2}" equals:[self descriptionAfterReplacing:CPMakeRange(2, 2) withString:@"X" inParts:[@"abc", @"def"]]];
    [self assert:@"abXYZefgh A{0, 5} B{5, 2} C{7, 2}" equals:[self descriptionAfterReplacing:CPMakeRange(2, 2) withString:@"XYZ" inParts:[@"abc", @"def", @"gh"]]];
    [self assert:@"aXhi A{0, 2} C{2, 1} D{3, 1}" equals:[self descriptionAfterReplacing:CPMakeRange(1, 6) withString:@"X" inParts:[@"abc", @"def", @"gh", @"i"]]];
}

- (void)testReplacedTextTakesTheFormatOfTheFirstReplacedCharacter
{
    [self assert:@"abXYef A{0, 2} B{2, 2} C{4, 2}" equals:[self descriptionAfterReplacing:CPMakeRange(2, 2) withString:@"XY" inParts:[@"ab", @"cd", @"ef"]] message:@"exactly one format"];
    [self assert:@"abXf A{0, 2} B{2, 1} C{3, 1}" equals:[self descriptionAfterReplacing:CPMakeRange(2, 3) withString:@"X" inParts:[@"ab", @"cd", @"ef"]] message:@"from the start of a format"];
    [self assert:@"X A{0, 1}" equals:[self descriptionAfterReplacing:CPMakeRange(0, 6) withString:@"X" inParts:[@"ab", @"cd", @"ef"]] message:@"all of the text"];
}

- (void)testInsertedTextTakesTheFormatOfTheCharacterBeforeIt
{
    [self assert:@"abXcd A{0, 3} B{3, 2}" equals:[self descriptionAfterReplacing:CPMakeRange(2, 0) withString:@"X" inParts:[@"ab", @"cd"]] message:@"between two formats"];
    [self assert:@"abcdX A{0, 2} B{2, 3}" equals:[self descriptionAfterReplacing:CPMakeRange(4, 0) withString:@"X" inParts:[@"ab", @"cd"]] message:@"at the end"];
    [self assert:@"Xabcd A{0, 3} B{3, 2}" equals:[self descriptionAfterReplacing:CPMakeRange(0, 0) withString:@"X" inParts:[@"ab", @"cd"]] message:@"at the start, the character after it"];
}

/*
    Makes every replacement in a text of three formats, and compares it with the same replacement
    in a list that holds the format of each character.
*/
- (void)testEveryReplacementKeepsTheFormatOfTheOtherCharacters
{
    var parts = [@"ab", @"cd", @"ef"],
        replacements = [@"", @"X", @"XYZ"];

    for (var location = 0; location <= 6; location++)
        for (var length = 0; location + length <= 6; length++)
            for (var i = 0; i < replacements.length; i++)
            {
                var replacement = replacements[i],
                    characters = "abcdef".split(""),
                    formats = "AABBCC".split(""),
                    format = formats[length || !location ? MIN(location, 5) : location - 1];

                characters.splice(location, length, replacement);
                formats.splice(location, length, new Array(replacement.length + 1).join(format));

                var string = [self stringWithParts:parts],
                    formatsFound = "";

                [string replaceCharactersInRange:CPMakeRange(location, length) withString:replacement];

                for (var index = 0; index < [string length]; index++)
                    formatsFound += [string attribute:@"format" atIndex:index effectiveRange:nil];

                [self assert:characters.join("") + " " + formats.join("")
                      equals:[string string] + " " + formatsFound
                     message:CPStringFromRange(CPMakeRange(location, length)) + " with \"" + replacement + "\""];
            }
}

- (void)testReplacingOccurrencesInFormattedText
{
    var string = [self stringWithParts:[@"one tw", @"o two", @" end"]],
        count = [string replaceOccurrencesOfString:@"two" withString:@"2" options:0 range:nil];

    [self assert:2 equals:count];
    [self assert:@"one 2 2 end A{0, 5} B{5, 2} C{7, 4}" equals:[self descriptionOfString:string]];
}

/*
    Returns the number of replacements and the text after them.
*/
- (CPString)resultOfReplacing:(CPString)aTarget withString:(CPString)aReplacement options:(int)options range:(CPRange)aRange inText:(CPString)aText
{
    var string = [[_CPAttributedStringTestLimitedString alloc] initWithString:aText],
        count = [string replaceOccurrencesOfString:aTarget withString:aReplacement options:options range:aRange];

    return count + " " + [string string];
}

- (void)testReplacingOccurrencesDoesNotSearchTheNewText
{
    [self assert:@"2 cats cats" equals:[self resultOfReplacing:@"cat" withString:@"cats" options:0 range:nil inText:@"cat cat"]];
    [self assert:@"2 bobcat bobcat" equals:[self resultOfReplacing:@"cat" withString:@"bobcat" options:0 range:nil inText:@"cat cat"]];
    [self assert:@"2 cat cat" equals:[self resultOfReplacing:@"cat" withString:@"cat" options:0 range:nil inText:@"cat cat"] message:@"the same text"];
    [self assert:@"2 CATS CATS" equals:[self resultOfReplacing:@"cat" withString:@"CATS" options:CPCaseInsensitiveSearch range:nil inText:@"Cat cat"] message:@"any case"];

    // A replacement can bring the characters of the target together. They are not an occurrence.
    [self assert:@"1 ab" equals:[self resultOfReplacing:@"ab" withString:@"" options:0 range:nil inText:@"aabb"]];

    [self assert:@"0 cat" equals:[self resultOfReplacing:@"" withString:@"x" options:0 range:nil inText:@"cat"] message:@"no target"];
}

- (void)testReplacingOccurrencesStaysInTheRange
{
    var range = CPMakeRange(0, 7);

    [self assert:@"2 cats cats cat" equals:[self resultOfReplacing:@"cat" withString:@"cats" options:0 range:range inText:@"cat cat cat"]];
    [self assert:@"{0, 7}" equals:CPStringFromRange(range) message:@"the range that was passed"];

    [self assert:@"1 cats cat cat" equals:[self resultOfReplacing:@"cat" withString:@"cats" options:0 range:CPMakeRange(0, 6) inText:@"cat cat cat"]];
    [self assert:@"2 c c cat" equals:[self resultOfReplacing:@"cat" withString:@"c" options:0 range:range inText:@"cat cat cat"]];
    [self assert:@"2 cat cats cats" equals:[self resultOfReplacing:@"cat" withString:@"cats" options:CPBackwardsSearch range:CPMakeRange(3, 8) inText:@"cat cat cat"]];
}

- (void)testReplacingOccurrencesFromTheEnd
{
    [self assert:@"1 ba" equals:[self resultOfReplacing:@"aa" withString:@"b" options:0 range:nil inText:@"aaa"]];
    [self assert:@"1 ab" equals:[self resultOfReplacing:@"aa" withString:@"b" options:CPBackwardsSearch range:nil inText:@"aaa"]];
    [self assert:@"2 cats cats" equals:[self resultOfReplacing:@"cat" withString:@"cats" options:CPBackwardsSearch range:nil inText:@"cat cat"]];
}

/*
    An anchored search finds the target only at the start of the range, or at its end when it goes
    backwards. Occurrences that follow one another directly are all replaced.
*/
- (void)testReplacingAnchoredOccurrences
{
    [self assert:@"2 ccxab" equals:[self resultOfReplacing:@"ab" withString:@"c" options:CPAnchoredSearch range:nil inText:@"ababxab"]];
    [self assert:@"2 abxcc" equals:[self resultOfReplacing:@"ab" withString:@"c" options:CPAnchoredSearch | CPBackwardsSearch range:nil inText:@"abxabab"]];
    [self assert:@"0 xab" equals:[self resultOfReplacing:@"ab" withString:@"c" options:CPAnchoredSearch range:nil inText:@"xab"]];
}

//- (void)deleteCharactersInRange:(CPRange)aRange
- (void)testDeleteCharactersInRange
{
    var string = [self stringForTesting];

    [string deleteCharactersInRange:CPMakeRange(10, 5)];

    [self assertTrue:[string string] === "The quick  fox jumped over the lazy dog." message:"replacing 'brown' with '' produced: " + [string string]];

    testAttributesAtIndexWithValues(string, 10, {a:2, b:"baz", c:sharedObject}, self);
    testAttributesAtIndexWithValues(string, 27, {a:37, b:"baz", c:1, d:20, e:55, f:43}, self);
    testAttributesAtIndexWithValues(string, [string length] - 1, {a:37, b:"baz", c:1, d:20, e:55, f:43}, self);

    [string deleteCharactersInRange:CPMakeRange(0, [string length])];

    [self assertTrue:[string isEqual:[[CPAttributedString alloc] initWithString:""]] message:"emptry string was not equal: " + [string string]];

    var string = [self stringForTesting];

    //this deletes an exact rangeEntry
    [string deleteCharactersInRange:CPMakeRange(9, 11)];

    testAttributesAtIndexWithValues(string, 9, {a:2, b:"baz", c:"astring", d:[CPNull null]}, self);
}

//Private methods
//- (void)_indexOfRangeEntryForIndex:(unsigned)characterIndex splitOnMaxIndex:(BOOL)split
- (void)testIndexOfRangeEntryForIndexSplitOnMaxIndex
{
    var string = [self stringForTesting],
        index = [string _indexOfRangeEntryForIndex:4 splitOnMaxIndex:YES];

    [self assertTrue:index == 1 message:"index of character 4 should have been 1, was: " + index];

    [self assertTrue:CPEqualRanges(string._rangeEntries[0].range, CPMakeRange(0, 4)) message:"range 0 should be {0, 4}; was " + CPStringFromRange(string._rangeEntries[0].range)];

    [self assertTrue:CPEqualRanges(string._rangeEntries[1].range, CPMakeRange(4, 5)) message:"range 1 should be {4, 5}; was " + CPStringFromRange(string._rangeEntries[1].range)];

    [self assertTrue:[string isEqual:[self stringForTesting]] message:"should be equal to template attributed string but wasn't"];

    string = [self stringForTesting];

    index = [string _indexOfRangeEntryForIndex:8 splitOnMaxIndex:YES];

    [self assertTrue:index == 1 message:"index of character 8 should have been 1, was: " + index];

    [self assertTrue:CPEqualRanges(string._rangeEntries[0].range, CPMakeRange(0, 8)) message:"range 0 should be {0, 8}; was " + CPStringFromRange(string._rangeEntries[0].range)];

    index = [string _indexOfRangeEntryForIndex:9 splitOnMaxIndex:YES];

    [self assertTrue:index == 2 message:"index of character 9 should have been 2, was: " + index];

    [self assertTrue:CPEqualRanges(string._rangeEntries[0].range, CPMakeRange(0, 8)) message:"range 0 should be {0, 8}; was " + CPStringFromRange(string._rangeEntries[0].range)];

    [self assertTrue:CPEqualRanges(string._rangeEntries[1].range, CPMakeRange(8, 1)) message:"range 1 should be {8, 1}; was " + CPStringFromRange(string._rangeEntries[1].range)];

    [self assertTrue:CPEqualRanges(string._rangeEntries[2].range, CPMakeRange(9, 11)) message:"range 2 should be {9, 11}; was " + CPStringFromRange(string._rangeEntries[2].range)];

    string = [self stringForTesting];

    index = [string _indexOfRangeEntryForIndex:44 splitOnMaxIndex:YES];

    [self assertTrue:index == 4 message:"index of character 44 should have been 4, was: " + index];

    [self assertTrue:CPEqualRanges(string._rangeEntries[index].range, CPMakeRange(44, 1)) message:"range 3 should be {44, 1}; was " + CPStringFromRange(string._rangeEntries[index].range)];

    index = [string _indexOfRangeEntryForIndex:43 splitOnMaxIndex:YES];

    [self assertTrue:index == 4 message:"index of character 43 should have been 4, was: " + index];

    [self assertTrue:CPEqualRanges(string._rangeEntries[index - 1].range, CPMakeRange(32, 11)) message:"range 3 should be {32, 11}; was " + CPStringFromRange(string._rangeEntries[index - 1].range)];

    [self assertTrue:CPEqualRanges(string._rangeEntries[index].range, CPMakeRange(43, 1)) message:"range 4 should be {43, 1}; was " + CPStringFromRange(string._rangeEntries[index].range)];
}

//- (void)_coalesceRangeEntriesFromIndex:(unsigned)start toIndex:(unsigned)end
- (void)testCoalesceRangeEntriesFromIndexToIndex
{
    var templateString = [[CPAttributedString alloc] initWithString:"The quick brown fox jumped over the lazy dog."];

    templateString._rangeEntries = [];

    templateString._rangeEntries.push({
        range:CPMakeRange(0, 4),
        attributes:[CPDictionary dictionaryWithObjects:[1, "bar", sharedObject, 20] forKeys:["a", "b", "c", "d"]]
    });
    templateString._rangeEntries.push({
        range:CPMakeRange(4, 5),
        attributes:[CPDictionary dictionaryWithObjects:[1, "bar", sharedObject, 20] forKeys:["a", "b", "c", "d"]]
    });
    templateString._rangeEntries.push({
        range:CPMakeRange(9, 10),
        attributes:[CPDictionary dictionaryWithObjects:[2, "baz", sharedObject] forKeys:["a", "b", "c"]]
    });
    templateString._rangeEntries.push({
        range:CPMakeRange(19, 1),
        attributes:[CPDictionary dictionaryWithObjects:[2, "baz", sharedObject] forKeys:["a", "b", "c"]]
    });
    templateString._rangeEntries.push({
        range:CPMakeRange(20, 12),
        attributes:[CPDictionary dictionaryWithObjects:[2, "baz", "astring", [CPNull null]] forKeys:["a", "b", "c", "d"]]
    });
    templateString._rangeEntries.push({
        range:CPMakeRange(32, 1),
        attributes:[CPDictionary dictionaryWithObjects:[37, "baz", 1, 20, 55, 43] forKeys:["a", "b", "c", "d", "e", "f"]]
    });
    templateString._rangeEntries.push({
        range:CPMakeRange(33, 10),
        attributes:[CPDictionary dictionaryWithObjects:[37, "baz", 1, 20, 55, 43] forKeys:["a", "b", "c", "d", "e", "f"]]
    });
    templateString._rangeEntries.push({
        range:CPMakeRange(43, 2),
        attributes:[CPDictionary dictionaryWithObjects:[37, "baz", 1, 20, 55, 43] forKeys:["a", "b", "c", "d", "e", "f"]]
    });

    var string = [[CPAttributedString alloc] initWithAttributedString:templateString];

    [string _coalesceRangeEntriesFromIndex:0 toIndex:string._rangeEntries.length - 1];

    [self assertTrue:[string isEqual:templateString] message:"string should equal template string but does not."];

    [self assertTrue:CPEqualRanges(string._rangeEntries[0].range, CPMakeRange(0, 9)) message:"range 0 should be {0, 9}; was " + CPStringFromRange(string._rangeEntries[0].range)];
    [self assertTrue:CPEqualRanges(string._rangeEntries[1].range, CPMakeRange(9, 11)) message:"range 1 should be {9, 11}; was " + CPStringFromRange(string._rangeEntries[1].range)];
    [self assertTrue:CPEqualRanges(string._rangeEntries[2].range, CPMakeRange(20, 12)) message:"range 2 should be {20, 12}; was " + CPStringFromRange(string._rangeEntries[2].range)];
    [self assertTrue:CPEqualRanges(string._rangeEntries[3].range, CPMakeRange(32, 13)) message:"range 3 should be {32, 13}; was " + CPStringFromRange(string._rangeEntries[3].range)];

    var string = [[CPAttributedString alloc] initWithAttributedString:templateString];

    [string _coalesceRangeEntriesFromIndex:4 toIndex:7];

    [self assertTrue:[string isEqual:templateString] message:"string should equal template string but does not."];

    [self assertTrue:CPEqualRanges(string._rangeEntries[0].range, CPMakeRange(0, 4)) message:"range 0 should be {0, 4}; was " + CPStringFromRange(string._rangeEntries[0].range)];
    [self assertTrue:CPEqualRanges(string._rangeEntries[1].range, CPMakeRange(4, 5)) message:"range 1 should be {4, 5}; was " + CPStringFromRange(string._rangeEntries[1].range)];
    [self assertTrue:CPEqualRanges(string._rangeEntries[2].range, CPMakeRange(9, 10)) message:"range 2 should be {9, 10}; was " + CPStringFromRange(string._rangeEntries[2].range)];
    [self assertTrue:CPEqualRanges(string._rangeEntries[3].range, CPMakeRange(19, 1)) message:"range 3 should be {19, 1}; was " + CPStringFromRange(string._rangeEntries[3].range)];
    [self assertTrue:CPEqualRanges(string._rangeEntries[4].range, CPMakeRange(20, 12)) message:"range 4 should be {20, 12}; was " + CPStringFromRange(string._rangeEntries[4].range)];
    [self assertTrue:CPEqualRanges(string._rangeEntries[5].range, CPMakeRange(32, 13)) message:"range 5 should be {32, 13}; was " + CPStringFromRange(string._rangeEntries[5].range)];
}

//Changing Attributes
//- (void)setAttributes:(CPDictionary)aDictionary range:(CPRange)aRange
- (void)testSetAttributesRange
{
    var string = [self stringForTesting];

    [string setAttributes:@{} range:CPMakeRange(0, [string length])];

    testAttributesAtIndexWithValues(string, 10, {a:undefined, b:undefined, c:undefined, d:undefined, e:undefined, f:undefined}, self);

    string = [self stringForTesting];

    [string setAttributes:[CPDictionary dictionaryWithObjects:[1, 2, 3, 4, 5] forKeys:["a", "b", "c", "d", "e"]] range:CPMakeRange(0, [string length])];

    testAttributesAtIndexWithValues(string, 10, {a:1, b:2, c:3, d:4, e:5}, self);

    var range = CPMakeRange(0, 0);

    [string setAttributes:[CPDictionary dictionaryWithObject:"FOO" forKey:"BAR"] range:CPMakeRange(15, 20)];

    var value = [string attribute:"BAR" atIndex:16 longestEffectiveRange:range inRange:CPMakeRange(0, 45)];

    [self assertTrue:value === "FOO" message:"expected value to be 'FOO', was: " + value];
    [self assertTrue:CPEqualRanges(range, CPMakeRange(15, 20)) message:"expected key to be valid across {15, 20}, was: " + CPStringFromRange(range)];

    var index = range.location;

    while (index < CPMaxRange(range))
        [self assertTrue:[string attribute:"BAR" atIndex:index++ effectiveRange:nil] == "FOO" message:"incorrect value for key BAR"];

    string = [self stringForTesting];

    [string addAttributes:[CPDictionary dictionaryWithObject:"FOO" forKey:"BAR"] range:CPMakeRange(0, 45)];

    var value = [string attribute:"BAR" atIndex:16 longestEffectiveRange:range inRange:CPMakeRange(0, 45)];

    [self assertTrue:value === "FOO" message:"expected value to be 'FOO', was: " + value];
    [self assertTrue:CPEqualRanges(range, CPMakeRange(0, 45)) message:"expected key to be valid across {0, 45}, was: " + CPStringFromRange(range)];

    var index = range.location;

    while (index < CPMaxRange(range))
        [self assertTrue:[string attribute:"BAR" atIndex:index++ effectiveRange:nil] == "FOO" message:"incorrect value for key BAR"];
}

//- (void)addAttributes:(CPDictionary)aDictionary range:(CPRange)aRange
- (void)testAddAttributesRange
{
    var string = [self stringForTesting],
        range = CPMakeRange(0, 0);

    [string addAttributes:[CPDictionary dictionaryWithObject:"FOO" forKey:"BAR"] range:CPMakeRange(15, 20)];

    var value = [string attribute:"BAR" atIndex:16 longestEffectiveRange:range inRange:CPMakeRange(0, 45)];

    [self assertTrue:value === "FOO" message:"expected value to be 'FOO', was: " + value];
    [self assertTrue:CPEqualRanges(range, CPMakeRange(15, 20)) message:"expected key to be valid across {15, 20}, was: " + CPStringFromRange(range)];

    var index = range.location;

    while (index < CPMaxRange(range))
        [self assertTrue:[string attribute:"BAR" atIndex:index++ effectiveRange:nil] == "FOO" message:"incorrect value for key BAR"];

    string = [self stringForTesting];

    [string addAttributes:[CPDictionary dictionaryWithObjects:[1, 2, 3, 4, 5] forKeys:["a", "b", "c", "d", "e"]] range:CPMakeRange(0, [string length])];

    testAttributesAtIndexWithValues(string, 10, {a:1, b:2, c:3, d:4, e:5}, self);

    string = [self stringForTesting];

    [string addAttributes:[CPDictionary dictionaryWithObject:"FOO" forKey:"BAR"] range:CPMakeRange(0, 45)];

    var value = [string attribute:"BAR" atIndex:16 longestEffectiveRange:range inRange:CPMakeRange(0, 45)];

    [self assertTrue:value === "FOO" message:"expected value to be 'FOO', was: " + value];
    [self assertTrue:CPEqualRanges(range, CPMakeRange(0, 45)) message:"expected key to be valid across {0, 45}, was: " + CPStringFromRange(range)];

    var index = range.location;

    while (index < CPMaxRange(range))
        [self assertTrue:[string attribute:"BAR" atIndex:index++ effectiveRange:nil] == "FOO" message:"incorrect value for key BAR"];
}

//- (void)addAttribute:(CPString)anAttribute value:(id)aValue range:(CPRange)aRange
- (void)testAddAttributeValueRange
{
    var string = [self stringForTesting];

    [string addAttribute:"duck" value:"goose" range:CPMakeRange(10, 30)];

    testAttributeAtIndexWithValue(string, 10, "duck", "goose", self);
    testAttributeAtIndexWithValue(string, 30, "duck", "goose", self);
    testAttributeAtIndexWithValue(string, 40, "duck", undefined, self);
}

//- (void)removeAttribute:(CPString)anAttribute range:(CPRange)aRange
- (void)testRemoveAttributeRange
{
    var string = [self stringForTesting];

    [string removeAttribute:"a" range:CPMakeRange(10, 30)];

    testAttributeAtIndexWithValue(string, 10, "a", null, self);
    testAttributeAtIndexWithValue(string, 30, "a", null, self);
    testAttributeAtIndexWithValue(string, 40, "a", 37, self);
}

//Changing Characters and Attributes
//- (void)appendAttributedString:(CPAttributedString)aString
- (void)testAppendAttributedString
{
    var string = [self stringForTesting],
        addOn = [string attributedSubstringFromRange:CPMakeRange(41, 3)];

    [string appendAttributedString:addOn];
    [string appendAttributedString:addOn];

    [self assertTrue:[string string] === "The quick brown fox jumped over the lazy dog.dogdog" message:"wrong string after appending"];

    var range = CPMakeRange(0, 0),
        value = [string attribute:"c" atIndex:47 longestEffectiveRange:range inRange:CPMakeRange(0, [string length])];

    [self assertTrue:value === 1 message:"expected value to be '1', was: " + value];
    [self assertTrue:CPEqualRanges(range, CPMakeRange(32, 13 + 3 + 3)) message:"expected key to be valid across {32, 19}, was: " + CPStringFromRange(range)];
}

//- insertAttributedString:(CPAttributedString)aString atIndex:(CPString)anIndex
- (void)testInsertAttributedStringAtIndex
{
    var string = [self stringForTesting],
        addOn = [[self stringForTesting] attributedSubstringFromRange:CPMakeRange(41, 3)];

    [string insertAttributedString:addOn atIndex:[string length]];

    testAttributesAtIndexWithValues(string, 46, {a:37, b:"baz", c:1, d:20, e:55, f:43}, self);

    string = [self stringForTesting];

    addOn = [[self stringForTesting] attributedSubstringFromRange:CPMakeRange(41, 3)];

    [string insertAttributedString:addOn atIndex:9];

    testAttributesAtIndexWithValues(string, 9, {a:37, b:"baz", c:1, d:20, e:55, f:43}, self);

    addOn = [[self stringForTesting] attributedSubstringFromRange:CPMakeRange(41, 3)];

    [string insertAttributedString:addOn atIndex:8];

    testAttributesAtIndexWithValues(string, 8, {a:37, b:"baz", c:1, d:20, e:55, f:43}, self);

    var range = CPMakeRange(0, 0),
        value = [string attribute:"a" atIndex:9 longestEffectiveRange:range inRange:CPMakeRange(0, 45)];

    [self assertTrue:value === 37 message:"expected value to be '37', was: " + value];
    [self assertTrue:CPEqualRanges(range, CPMakeRange(8, 3)) message:"expected key to be valid across {8, 3}, was: " + CPStringFromRange(range)];

    value = [string attribute:"a" atIndex:11 longestEffectiveRange:range inRange:CPMakeRange(0, 45)];

    [self assertTrue:value === 1 message:"expected value to be '37', was: " + value];
    [self assertTrue:CPEqualRanges(range, CPMakeRange(11, 1)) message:"expected key to be valid across {11, 1}, was: " + CPStringFromRange(range)];
}

//- (void)replaceCharactersInRange:(CPRange)aRange withAttributedString:(CPAttributedString)aString
- (void)testReplaceCharactersInRangeWithAttributedString
{
    var string = [self stringForTesting],
        addOn = [string attributedSubstringFromRange:CPMakeRange(41, 3)];

    [string replaceCharactersInRange:CPMakeRange(41, 3) withAttributedString:addOn];

    [self assertTrue:[string string] === [[self stringForTesting] string] message:"wrong string after replacing."];

    var range = CPMakeRange(0, 0),
        value = [string attribute:"c" atIndex:42 longestEffectiveRange:range inRange:CPMakeRange(0, [string length])];

    [self assertTrue:value === 1 message:"expected value to be '1', was: " + value];
    [self assertTrue:CPEqualRanges(range, CPMakeRange(32, 13)) message:"expected key to be valid across {32, 13}, was: " + CPStringFromRange(range)];
}

//- (void)setAttributedString:(CPAttributedString)aString
- (void)testSetAttributedString
{
    var string = [[CPAttributedString alloc] initWithString:"HELLO THERE"];
    [string setAttributedString:[self stringForTesting]];

    [self assertTrue:[[self stringForTesting] isEqual:string] message:"setAttributedString should have made strings equal, but they were not"];
}

- (void)testReplaceAttributedString
{
    var string = [[CPMutableAttributedString alloc] initWithString:"HELLO <br> THERE"];
    [string replaceOccurrencesOfString:"<br>"
                            withString:"<tr>"
                               options:0
                                 range:nil];

    [self assertTrue:[string._string isEqual:"HELLO <tr> THERE"] message:"replaceOccurrencesOfString:withString:options:range: did not properly replace the search string with the replacement string. Result is: " + string._string];
}

- (void)testReplaceAttributedStringWithRange
{
    var string = [[CPMutableAttributedString alloc] initWithString:"HELLO <br> THERE"];
    [string replaceOccurrencesOfString:"<br>"
                            withString:"<tr>"
                               options:0
                                 range:CPMakeRange(0, 4)];

    [self assertTrue:[string._string isEqual:"HELLO <br> THERE"] message:"replaceOccurrencesOfString:withString:options:range: did not respect the range restriction. Result is: " + string._string];
}

- (void)testEncoding
{
    // We can't test using [self stringForTesting] because it contains attributes without coding support.
    var original = [[CPMutableAttributedString alloc] initWithString:@"firstsecondthird"];
    [original addAttribute:"color" value:[CPColor redColor] range:CPMakeRange(0, 5)];
    [original addAttribute:"color" value:[CPColor greenColor] range:CPMakeRange(5, 6)];
    [original addAttribute:"color" value:[CPColor blueColor] range:CPMakeRange(11, 5)];

    var encoded = [CPKeyedArchiver archivedDataWithRootObject:original],
        decoded = [CPKeyedUnarchiver unarchiveObjectWithData:encoded];
    [self assert:original equals:decoded];

    // Verify that the original and decoded are not incorrectly tied together.
    [original addAttribute:"color" value:[CPColor blueColor] range:CPMakeRange(0, 5)];
    [self assertFalse:[original isEqual:decoded]];
}

/*
    The attributes of an empty string go to the text that is inserted next. A text view without text
    keeps its font this way in a cib.
*/
- (void)testEncodingKeepsTheAttributesOfAnEmptyString
{
    var original = [[CPMutableAttributedString alloc] initWithString:@"" attributes:@{ @"format": @"A" }],
        decoded = [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:original]];

    [decoded replaceCharactersInRange:CPMakeRange(0, 0) withString:@"ab"];

    [self assert:@"ab A{0, 2}" equals:[self descriptionOfString:decoded]];
}

//Subclasses

/*
    Changes a text of three formats in each way that a mutable attributed string offers, once in a
    CPMutableAttributedString and once in a subclass that keeps its text elsewhere. Both give the
    same text with the same formats, and both can be read in the same way.
*/
- (void)testASubclassWithTheFourPrimitiveMethodsHasAllTheOthers
{
    var insertedText = [self stringWithParts:[@"X", @"Y"]],
        changes = [
            [@"no change", function(aString) { }],
            [@"appendAttributedString:", function(aString) { [aString appendAttributedString:insertedText]; }],
            [@"insertAttributedString:atIndex:", function(aString) { [aString insertAttributedString:insertedText atIndex:3]; }],
            [@"replaceCharactersInRange:withAttributedString:", function(aString) { [aString replaceCharactersInRange:CPMakeRange(1, 3) withAttributedString:insertedText]; }],
            [@"setAttributedString:", function(aString) { [aString setAttributedString:insertedText]; }],
            [@"deleteCharactersInRange:", function(aString) { [aString deleteCharactersInRange:CPMakeRange(1, 3)]; }],
            [@"addAttribute:value:range:", function(aString) { [aString addAttribute:@"format" value:@"Z" range:CPMakeRange(1, 3)]; }],
            [@"addAttributes:range:", function(aString) { [aString addAttributes:@{ @"format": @"Z", @"size": 2 } range:CPMakeRange(1, 3)]; }],
            [@"removeAttribute:range:", function(aString) { [aString removeAttribute:@"format" range:CPMakeRange(1, 3)]; }],
            [@"replaceOccurrencesOfString:withString:options:range:", function(aString) { [aString replaceOccurrencesOfString:@"b" withString:@"bb" options:0 range:nil]; }]
        ];

    for (var i = 0; i < changes.length; i++)
    {
        var parts = [self stringWithParts:[@"ab", @"cd", @"ef"]],
            string = [[CPMutableAttributedString alloc] init],
            subclassString = [[_CPAttributedStringTestSubclass alloc] init],
            name = changes[i][0];

        [string setAttributedString:parts];
        [subclassString setAttributedString:parts];
        changes[i][1](string);
        changes[i][1](subclassString);

        [self assert:[self descriptionOfString:string] equals:[self descriptionOfString:subclassString] message:name];
        [self assert:[self longestRangesOfString:string] equals:[self longestRangesOfString:subclassString] message:name];
        [self assertTrue:[string isEqualToAttributedString:subclassString] message:name];
        [self assertTrue:[subclassString isEqualToAttributedString:string] message:name];

        var range = CPMakeRange(1, [string length] - 1),
            copy = [[CPAttributedString alloc] initWithAttributedString:subclassString];

        [self assert:[self descriptionOfString:[string attributedSubstringFromRange:range]]
              equals:[self descriptionOfString:[subclassString attributedSubstringFromRange:range]]
             message:name];
        [self assert:[self descriptionOfString:string] equals:[self descriptionOfString:copy] message:name];
    }
}

- (void)testASubclassIsArchivedWithItsText
{
    var string = [[_CPAttributedStringTestSubclass alloc] init];

    [string setAttributedString:[self stringWithParts:[@"ab", @"cd", @"ef"]]];

    var decoded = [CPKeyedUnarchiver unarchiveObjectWithData:[CPKeyedArchiver archivedDataWithRootObject:string]];

    [self assertTrue:[decoded isKindOfClass:[_CPAttributedStringTestSubclass class]]];
    [self assert:@"abcdef A{0, 2} B{2, 2} C{4, 2}" equals:[self descriptionOfString:decoded]];
}

/*
    Returns, for each character, the longest range of its format and of all its attributes.
*/
- (CPString)longestRangesOfString:(CPAttributedString)aString
{
    var limit = CPMakeRange(0, [aString length]),
        result = [aString length] + ":";

    for (var index = 0; index < [aString length]; index++)
    {
        var formatRange = CPMakeRange(0, 0),
            attributesRange = CPMakeRange(0, 0),
            format = [aString attribute:@"format" atIndex:index longestEffectiveRange:formatRange inRange:limit],
            attributes = [aString attributesAtIndex:index longestEffectiveRange:attributesRange inRange:limit];

        result += " " + format + CPStringFromRange(formatRange) + [attributes count] + CPStringFromRange(attributesRange);
    }

    return result;
}

- (void)testLongestRangesJoinPartsWithTheSameFormat
{
    var string = [self stringWithParts:[@"ab", @"cd", @"ef"]];

    [string addAttribute:@"size" value:1 range:CPMakeRange(0, 6)];
    [string addAttribute:@"size" value:2 range:CPMakeRange(3, 1)];
    [string addAttribute:@"format" value:@"A" range:CPMakeRange(2, 2)];

    var formatRange = CPMakeRange(0, 0),
        attributesRange = CPMakeRange(0, 0),
        limitedRange = CPMakeRange(0, 0);

    [string attribute:@"format" atIndex:2 longestEffectiveRange:formatRange inRange:CPMakeRange(0, 6)];
    [string attributesAtIndex:2 longestEffectiveRange:attributesRange inRange:CPMakeRange(0, 6)];
    [string attribute:@"format" atIndex:2 longestEffectiveRange:limitedRange inRange:CPMakeRange(1, 2)];

    [self assert:@"{0, 4}" equals:CPStringFromRange(formatRange)];
    [self assert:@"{0, 3}" equals:CPStringFromRange(attributesRange)];
    [self assert:@"{1, 2}" equals:CPStringFromRange(limitedRange)];
}

/*
    Parts that get the same attributes become one.
*/
- (void)testPartsWithTheSameAttributesAreJoined
{
    var string = [self stringWithParts:[@"ab", @"cd", @"ef"]];

    [string addAttribute:@"format" value:@"Z" range:CPMakeRange(0, 6)];
    [self assert:@"abcdef Z{0, 6}" equals:[self descriptionOfString:string]];

    string = [self stringWithParts:[@"ab", @"cd", @"ef"]];
    [string removeAttribute:@"format" range:CPMakeRange(1, 4)];
    [self assert:@"abcdef A{0, 1} null{1, 4} C{5, 1}" equals:[self descriptionOfString:string]];
}

/*
    Setting an empty string removes the attributes of the earlier text too. Text that is inserted next
    takes those of the empty string.
*/
- (void)testSettingAnEmptyStringReplacesTheAttributes
{
    var string = [self stringWithParts:[@"ab", @"cd"]];

    [string setAttributedString:[[CPAttributedString alloc] initWithString:@"" attributes:@{ @"format": @"Z" }]];
    [string replaceCharactersInRange:CPMakeRange(0, 0) withString:@"x"];

    [self assert:@"x Z{0, 1}" equals:[self descriptionOfString:string]];
}

- (void)testAStringCanBeInsertedIntoItself
{
    var string = [self stringWithParts:[@"ab", @"cd"]];

    [string insertAttributedString:string atIndex:1];
    [self assert:@"aabcdbcd A{0, 3} B{3, 2} A{5, 1} B{6, 2}" equals:[self descriptionOfString:string]];

    [string setAttributedString:string];
    [self assert:@"aabcdbcd A{0, 3} B{3, 2} A{5, 1} B{6, 2}" equals:[self descriptionOfString:string]];
}

/*
    An empty string has no characters, so it brings no attributes with it.
*/
- (void)testInsertingAnEmptyStringLeavesTheAttributes
{
    var string = [self stringWithParts:[@"ab", @"cd"]],
        emptyString = [[CPAttributedString alloc] initWithString:@""];

    [string insertAttributedString:emptyString atIndex:0];
    [string insertAttributedString:emptyString atIndex:2];
    [string insertAttributedString:emptyString atIndex:4];

    [self assert:@"abcd A{0, 2} B{2, 2}" equals:[self descriptionOfString:string]];
}

- (void)testAnEmptyRangeAtTheEndOfTheText
{
    var string = [self stringWithParts:[@"ab", @"cd"]],
        endRange = CPMakeRange(4, 0);

    [string addAttribute:@"format" value:@"Z" range:endRange];
    [string removeAttribute:@"format" range:endRange];

    [self assert:@"abcd A{0, 2} B{2, 2}" equals:[self descriptionOfString:string]];
    [self assert:@"" equals:[[string attributedSubstringFromRange:endRange] string]];
}

/*
    An empty range has no characters, at the end of the text as anywhere else.
*/
- (void)testSettingTheAttributesOfAnEmptyRangeChangesNothing
{
    var string = [self stringWithParts:[@"ab", @"cd"]];

    for (var location = 0; location <= 4; location++)
    {
        [string setAttributes:@{ @"format": @"Z" } range:CPMakeRange(location, 0)];
        [self assert:@"abcd A{0, 2} B{2, 2}" equals:[self descriptionOfString:string] message:@"at " + location];
    }
}

- (void)testAttributesCanBeAddedAfterAllWereRemoved
{
    var string = [self stringWithParts:[@"ab", @"cd"]];

    [string setAttributes:nil range:CPMakeRange(0, 2)];
    [self assert:0 equals:[[string attributesAtIndex:0 effectiveRange:nil] count]];

    [string addAttribute:@"format" value:@"Z" range:CPMakeRange(0, 4)];
    [self assert:@"abcd Z{0, 4}" equals:[self descriptionOfString:string]];
}

/*
    A change is refused with an exception if any part of its range lies outside the text. The text
    stays as it was.
*/
- (void)testAChangeOutsideTheTextIsRefused
{
    var insertedText = [[CPAttributedString alloc] initWithString:@"x"],
        ranges = [CPMakeRange(3, 2), CPMakeRange(5, 0), CPMakeRange(CPNotFound, 0), CPMakeRange(2, -1)],
        classes = [CPMutableAttributedString, _CPAttributedStringTestSubclass],
        changes = [
            [@"replaceCharactersInRange:withString:", function(aString, aRange) { [aString replaceCharactersInRange:aRange withString:@"x"]; }],
            [@"replaceCharactersInRange:withAttributedString:", function(aString, aRange) { [aString replaceCharactersInRange:aRange withAttributedString:insertedText]; }],
            [@"deleteCharactersInRange:", function(aString, aRange) { [aString deleteCharactersInRange:aRange]; }],
            [@"setAttributes:range:", function(aString, aRange) { [aString setAttributes:@{ @"format": @"Z" } range:aRange]; }],
            [@"addAttributes:range:", function(aString, aRange) { [aString addAttributes:@{ @"format": @"Z" } range:aRange]; }],
            [@"addAttribute:value:range:", function(aString, aRange) { [aString addAttribute:@"format" value:@"Z" range:aRange]; }],
            [@"removeAttribute:range:", function(aString, aRange) { [aString removeAttribute:@"format" range:aRange]; }]
        ];

    for (var i = 0; i < changes.length; i++)
        for (var j = 0; j < ranges.length; j++)
            for (var k = 0; k < classes.length; k++)
            {
                var string = [[classes[k] alloc] init],
                    message = CPStringFromClass(classes[k]) + " " + changes[i][0] + " " + CPStringFromRange(ranges[j]);

                [string setAttributedString:[self stringWithParts:[@"ab", @"cd"]]];

                var exception = [self assertThrows:function() { changes[i][1](string, ranges[j]); }];

                [self assert:CPRangeException equals:[exception name] message:message];
                [self assert:@"abcd A{0, 2} B{2, 2}" equals:[self descriptionOfString:string] message:message];
            }
}

@end

/*
    Keeps its text in another attributed string. It has only the four methods that a subclass has to
    provide.
*/
@implementation _CPAttributedStringTestSubclass : CPMutableAttributedString
{
    CPMutableAttributedString _contents;
}

- (id)init
{
    if (self = [super init])
        _contents = [[CPMutableAttributedString alloc] init];

    return self;
}

- (CPString)string
{
    return [_contents string];
}

- (CPDictionary)attributesAtIndex:(CPUInteger)anIndex effectiveRange:(CPRangePointer)aRange
{
    return [_contents attributesAtIndex:anIndex effectiveRange:aRange];
}

- (void)replaceCharactersInRange:(CPRange)aRange withString:(CPString)aString
{
    [_contents replaceCharactersInRange:aRange withString:aString];
}

- (void)setAttributes:(CPDictionary)aDictionary range:(CPRange)aRange
{
    [_contents setAttributes:aDictionary range:aRange];
}

@end

/*
    Refuses more than ten replacements. An endless replacement then fails its test, where it would
    otherwise stop the whole run.
*/
@implementation _CPAttributedStringTestLimitedString : CPMutableAttributedString
{
    int _numberOfReplacements;
}

- (void)replaceCharactersInRange:(CPRange)aRange withString:(CPString)aString
{
    _numberOfReplacements = (_numberOfReplacements || 0) + 1;

    if (_numberOfReplacements > 10)
        [CPException raise:CPInternalInconsistencyException reason:@"The replacement does not end."];

    [super replaceCharactersInRange:aRange withString:aString];
}

@end

function isEqualAllowingUndefinedCast(a, b)
{
    return a === b || (a === undefined && a == b) || (b === undefined && a == b);
}

function testAttributesAtIndexWithValues(aString, anIndex, values, aSelf)
{
    var range = CPMakeRange(0, 0),
        attributes = [aString attributesAtIndex:anIndex effectiveRange:range];

    for (key in values)
        [aSelf assertTrue:isEqualAllowingUndefinedCast([attributes objectForKey:key], values[key]) message: "expecting '" + key + "' to be '" + values[key] + "', was '" + [attributes objectForKey:key]];

    var index = range.location;

    while (index < CPMaxRange(range))
    {
        attributes = [aString attributesAtIndex:index++ effectiveRange:nil];

        for (key in values)
            [aSelf assertTrue:isEqualAllowingUndefinedCast([attributes objectForKey:key], values[key]) message: "expecting '" + key + "' in loop to be '" + values[key] + "', was '" + [attributes objectForKey:key]];
    }
}

function testAttributeAtIndexWithValue(aString, anIndex, aKey, aValue, aSelf)
{
    var range = CPMakeRange(0, 0),
        attribute = [aString attribute:aKey atIndex:anIndex effectiveRange:range];

    [aSelf assertTrue:isEqualAllowingUndefinedCast(attribute, aValue) message: "expecting '" + aKey + "' to be '" + aValue + "', was '" + attribute];

    var index = range.location;

    while (index < CPMaxRange(range))
    {
        attribute = [aString attribute:aKey atIndex:index++ effectiveRange:nil];

        [aSelf assertTrue:isEqualAllowingUndefinedCast(attribute, aValue) message: "expecting '" + aKey + "' to be '" + aValue + "', was '" + attribute];
    }
}

function printRangeEntry(entry)
{
    print("range: " + CPStringFromRange(entry.range) + " " + [entry.attributes description]);
}
