/*
 *  _CPTextInputElementTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-29.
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
@import <AppKit/_CPTextInputAdapter.j>

@import "_CPTextInputAdapterTestObjects.j"

@implementation _CPTextInputElementTest : OJTestCase
{
    JSObject    page;
    JSObject    hiddenElement;
}

- (void)setUp
{
    page = new _CPTextInputAdapterTestDocument();
    hiddenElement = _CPTextInputElementMake(page);
}

- (JSObject)textNode
{
    return hiddenElement.element.firstChild;
}

- (void)restoreText:(CPString)aString selection:(CPRange)aRange
{
    hiddenElement.restore(aString, aRange);
}

- (void)assertValue:(JSObject)expected equals:(JSObject)actual
{
    [self assert:JSON.stringify(expected) equals:JSON.stringify(actual)];
}

// MARK: - Text

- (void)testTheTextAndTheSelectionAreRestored
{
    [self restoreText:@"one two" selection:CPMakeRange(4, 3)];

    [self assert:@"one two" equals:[self textNode].data];
    [self assertValue:{ location: 4, length: 3 } equals:hiddenElement.selectedRange()];
    [self assertValue:{ location: 4, length: 3 } equals:hiddenElement.restoredSelection()];
}

- (void)testOnlyTheDifferingPartOfTheTextIsWritten
{
    var changes = [
        [@"caf", @"cafe", [3, 0, @"e"]],
        [@"cafe", @"caf", [3, 1, @""]],
        [@"cafe", @"café", [3, 1, @"é"]],
        [@"one three", @"one two three", [5, 0, @"wo t"]],
        [@"aa", @"aaa", [2, 0, @"a"]],
        [@"aaa", @"aa", [2, 1, @""]],
        [@"", @"a", [0, 0, @"a"]]
    ];

    for (var i = 0; i < changes.length; i++)
    {
        [self restoreText:changes[i][0] selection:CPMakeRange(0, 0)];
        [self textNode].changes = [];

        [self restoreText:changes[i][1] selection:CPMakeRange(0, 0)];

        [self assert:changes[i][1] equals:[self textNode].data];
        [self assertValue:[changes[i][2]] equals:[self textNode].changes];
    }
}

- (void)testAnUnchangedElementIsNotWritten
{
    [self restoreText:@"cafe" selection:CPMakeRange(4, 0)];

    var changeCount = page.selection.changeCount;

    [self textNode].changes = [];
    [self restoreText:@"cafe" selection:CPMakeRange(4, 0)];

    [self assertValue:[] equals:[self textNode].changes];
    [self assert:changeCount equals:page.selection.changeCount];
}

- (void)testTheTextNodeIsRestoredAfterTheBrowserHasReplacedIt
{
    [self restoreText:@"cafe" selection:CPMakeRange(4, 0)];

    var contents = [
        [],
        [page.createElement()],
        [page.createTextNode(@"ca"), page.createTextNode(@"fe")]
    ];

    for (var i = 0; i < contents.length; i++)
    {
        hiddenElement.element.childNodes = [];

        for (var j = 0; j < contents[i].length; j++)
            hiddenElement.element.appendChild(contents[i][j]);

        [self restoreText:@"cafes" selection:CPMakeRange(5, 0)];

        [self assert:1 equals:hiddenElement.element.childNodes.length];
        [self assert:@"cafes" equals:[self textNode].data];
        [self assertValue:{ location: 5, length: 0 } equals:hiddenElement.selectedRange()];
    }
}

// MARK: - Ranges

- (void)testARangeRefersToTheTextOfAllNodes
{
    var first = page.createTextNode(@"ca"),
        second = page.createTextNode(@"fe"),
        element = hiddenElement.element;

    element.childNodes = [];
    element.appendChild(first);
    element.appendChild(second);

    [self assertValue:{ location: 1, length: 2 }
               equals:hiddenElement.rangeInText(_CPTextInputAdapterTestRange(first, 1, second, 1))];
    [self assertValue:{ location: 2, length: 2 }
               equals:hiddenElement.rangeInText(_CPTextInputAdapterTestRange(element, 1, element, 2))];
}

- (void)testARangeOutsideTheElementIsNull
{
    [self assertNull:hiddenElement.selectedRange()];
    [self assertNull:hiddenElement.rangeInText(_CPTextInputAdapterTestRange(page.body, 0, page.body, 1))];
}

// MARK: - Position and attributes

- (void)testTheLowerRightCornerIsAtTheInsertionPoint
{
    hiddenElement.position(CGRectMake(30, 40, 0, 15));

    var container = page.body.firstChild,
        element = hiddenElement.element;

    [self assert:[@"fixed", @"30px", @"40px", @"0px", @"15px"]
          equals:[container.style.position, container.style.left, container.style.top, container.style.width,
                  container.style.height]];
    [self assert:[@"absolute", @"0px", @"0px"]
          equals:[element.style.position, element.style.right, element.style.bottom]];
}

- (void)testTheElementIsEditableAndRemainsAccessible
{
    var attributes = hiddenElement.element.attributes;

    [self assert:@"true" equals:attributes.contenteditable];
    [self assertFalse:("aria-hidden" in attributes)];
}

- (void)testTheElementRemainsWhenThePageIsCleared
{
    [self assert:@"cpdontremove" equals:page.body.firstChild.className];
}

- (void)testARemovedElementLeavesTheDocument
{
    hiddenElement.remove();

    [self assert:0 equals:page.body.childNodes.length];
}

@end
