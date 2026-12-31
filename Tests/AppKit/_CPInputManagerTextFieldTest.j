/*
 *  _CPInputManagerTextFieldTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-30.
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

@import "_CPInputElementTestObjects.j"
@import "_CPInputManagerTestCase.j"

@implementation _CPInputManagerTextFieldTest : _CPInputManagerTestCase
{
    _CPFieldEditor  editor;
}

- (void)setUp
{
    [super setUp];
    [self setUpWindow];
}

- (id)fieldOfClass:(Class)aClass
{
    var field = [[aClass alloc] initWithFrame:CGRectMake(10.0, 10.0, 200.0, 29.0)];

    [field setEditable:YES];
    [[keyWindow contentView] addSubview:field];

    return field;
}

- (void)startWithFieldOfClass:(Class)aClass
{
    var field = [self fieldOfClass:aClass];

    [field setStringValue:@"Original"];
    [self startWithFirstResponder:field];
    [self endRunLoopPass];
    effects = [];

    editor = [field currentEditor];
    [editor setSelectedRange:CPMakeRange(1, 3)];
}

- (void)testTextFieldsHaveANativeContext
{
    var selectableField = [self fieldOfClass:CPTextField],
        tokenField = [self fieldOfClass:_CPTokenFieldTestField],
        fields = {
            "text field": [self fieldOfClass:CPTextField],
            "selectable text field": selectableField,
            "secure text field": [self fieldOfClass:CPSecureTextField],
            "search field": [self fieldOfClass:CPSearchField],
            "combo box": [self fieldOfClass:CPComboBox],
            "token field": tokenField
        };

    [selectableField setEditable:NO];
    [selectableField setSelectable:YES];
    tokenField._testInputElement = _CPInputElementForTest("TEXTAREA", @"", CPMakeRange(0, 0));

    Object.keys(fields).forEach(function(aName)
    {
        [self makeFirstResponder:fields[aName]];
        [self assert:@"ContextNative" equals:[self stateOf:@"InputContext"].name message:aName];

        [self makeFirstResponder:nil];
        [self assert:@"NoContext" equals:[self stateOf:@"InputContext"].name message:aName];
    });
}

// MARK: - Keys

- (CPArray)pressKey:(CPString)someCharacters kind:(CPString)aKind
{
    var event = [CPEvent keyEventWithType:CPKeyDown location:CGPointMakeZero() modifierFlags:0
        timestamp:0 windowNumber:[keyWindow windowNumber] context:nil
        characters:someCharacters charactersIgnoringModifiers:someCharacters isARepeat:NO keyCode:0 isActionKey:NO];

    event._DOMEvent = {};
    effects = [];
    [self deliver:@"KeyPress" forEvent:event with:{ kind: aKind }];

    return [self effectNames];
}

- (void)testTheBrowserReceivesTextAndEditingKeys
{
    [self startWithFieldOfClass:CPTextField];

    editor._DOMInputElement = _CPInputElementForTest("INPUT", [editor string], [editor selectedRange]);
    editor._isInputFocused = YES;

    [self assert:[@"AllowDefault"] equals:[self pressKey:@"a" kind:@"text"]];
    [self assert:[@"AllowDefault"] equals:[self pressKey:CPDeleteCharacter kind:@"other"]];
    [self assert:[@"AllowDefault"] equals:[self pressKey:CPLeftArrowFunctionKey kind:@"other"]];
    [self assert:[@"PreventDefault"] equals:[self pressKey:CPCarriageReturnCharacter kind:@"other"]];
}

// MARK: - Clipboard

- (void)testCopyWritesTheSelectedTextToTheClipboard
{
    [self startWithFieldOfClass:CPTextField];
    [self deliver:@"Copy" with:{}];
    [self endRunLoopPass];

    [self assert:[@"PreventDefault", @"WriteClipboard"] equals:[self effectNames]];
    [self assertValue:{ "text/plain": @"rig" } equals:effects[1].contents.strings];
    [self assert:@"Original" equals:[editor string]];
}

- (void)testCutWritesTheSelectedTextToTheClipboardAndDeletesIt
{
    [self startWithFieldOfClass:CPTextField];
    [self deliver:@"Cut" with:{}];
    [self endRunLoopPass];

    [self assert:[@"PreventDefault", @"WriteClipboard"] equals:[self effectNames]];
    [self assertValue:{ "text/plain": @"rig" } equals:effects[1].contents.strings];
    [self assert:@"Oinal" equals:[editor string]];
}

- (void)testASecureFieldWritesNothingToTheClipboard
{
    [self startWithFieldOfClass:CPSecureTextField];
    [self deliver:@"Copy" with:{}];
    [self deliver:@"Cut" with:{}];
    [self endRunLoopPass];

    [self assert:[@"PreventDefault", @"PreventDefault"] equals:[self effectNames]];
    [self assert:@"Original" equals:[editor string]];
}

- (void)testPasteReplacesTheSelectedTextWithThatOfTheClipboard
{
    [CPTextField, CPSecureTextField].forEach(function(aClass)
    {
        [self startWithFieldOfClass:aClass];
        [self deliver:@"Paste" with:{ contents: { strings: { "text/plain": @"new" }, files: [] } }];
        [self endRunLoopPass];

        [self assert:[@"PreventDefault"] equals:[self effectNames] message:[aClass className]];
        [self assert:@"Onewinal" equals:[editor string] message:[aClass className]];
    });
}

@end
