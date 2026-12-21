@import <Foundation/CPFormatter.j>
@import <Foundation/CPRange.j>

@class CPFormatterTestReplacingFormatter

@implementation CPFormatterTest : OJTestCase

- (void)testThatCPFormatterIsConstructed
{
    [self assertNotNull:[[CPFormatter alloc] init]];
}

- (void)testStringForObjectValue
{
    var formatter = [[CPFormatter alloc] init];

    [self assertThrows:function(){ [formatter stringForObjectValue:@"Hello World"]; }];
}

- (void)testEditingStringForObjectValue
{
    var formatter = [[CPFormatter alloc] init];

    [self assertThrows:function(){ [formatter editingStringForObjectValue:@"Hello Wolrd"]; }];
}

- (void)testGetObjectValueForString
{
    var formatter = [[CPFormatter alloc] init];

    [self assertThrows:function(){ [formatter getObjectValue:@"Hello World" forString:@"Hello World" errorDescription:nil]; }];
}

- (void)testTheDefaultAcceptsEveryPartialStringAndOffersNoReplacement
{
    var formatter = [[CPFormatter alloc] init],
        newString = @"untouched",
        error = @"untouched";

    [self assertTrue:[formatter isPartialStringValid:@"Hello" newEditingString:@ref(newString) errorDescription:@ref(error)]];
    [self assertNull:newString];
    [self assertNull:error];
}

- (void)testTheDefaultAcceptsAPartialStringWithoutReferences
{
    var formatter = [[CPFormatter alloc] init];

    [self assertTrue:[formatter isPartialStringValid:@"Hello" newEditingString:nil errorDescription:nil]];
}

- (void)testTheDefaultWithASelectionKeepsTheStringAndTheSelection
{
    var formatter = [[CPFormatter alloc] init],
        partialString = @"Hello",
        selectedRange = CPMakeRange(5, 0),
        error = nil;

    [self assertTrue:[formatter isPartialStringValid:@ref(partialString) proposedSelectedRange:@ref(selectedRange) originalString:@"Hell" originalSelectedRange:CPMakeRange(4, 0) errorDescription:@ref(error)]];
    [self assert:@"Hello" equals:partialString];
    [self assertTrue:CPEqualRanges(CPMakeRange(5, 0), selectedRange)];
}

- (void)testTheSelectionMethodGivesTheCompatibilityMethodTheString
{
    var formatter = [[CPFormatterTestReplacingFormatter alloc] init],
        partialString = @"Hello",
        selectedRange = CPMakeRange(5, 0),
        error = nil;

    [self assertFalse:[formatter isPartialStringValid:@ref(partialString) proposedSelectedRange:@ref(selectedRange) originalString:@"Hell" originalSelectedRange:CPMakeRange(4, 0) errorDescription:@ref(error)]];
    [self assert:@"Hello" equals:[formatter receivedString]];
    [self assert:@"Help" equals:partialString];
    [self assertTrue:CPEqualRanges(CPMakeRange(4, 0), selectedRange)];
}

@end

/*
    A formatter that implements only the compatibility method: it records the
    partial string it is given and replaces it with "Help".
*/
@implementation CPFormatterTestReplacingFormatter : CPFormatter
{
    CPString    _receivedString @accessors(readonly, property=receivedString);
}

- (BOOL)isPartialStringValid:(CPString)aPartialString newEditingString:(CPStringRef)aNewString errorDescription:(CPStringRef)anError
{
    _receivedString = aPartialString;

    if (aNewString)
        @deref(aNewString) = @"Help";

    return NO;
}

@end
