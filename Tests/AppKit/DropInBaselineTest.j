/*
 *  DropInBaselineTest.j
 *  AppKit
 *
 *  Created by David Richardson on 31/10/2026.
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

@import "DropInSnapshot.j"

/*
    Compares the running frameworks with the recorded drop-in baseline. See
    DropInSnapshot.j for what the baseline holds and DropInBaselineGenerator.j for
    how to update it.

    Each test reports every difference it finds. A list is more useful here than
    a failure at the first difference, because one change often affects several
    classes.
*/
var fs = require("fs"),
    path = require("path"),
    DropInBaseline = nil,
    DropInCurrent = nil;

/*
    2026-12-17: Deliberate changes to the drop-in contract. The test checks
    these values in place of the ones that the baseline recorded from main.
    Text fields draw through their cells, as in canonical AppKit: a field's
    background colour is the text background colour until one is set, and a
    field has a bezel or a border, not both, so a combo box and a search
    field, which are bezeled, are not bordered.

    2026-12-18: A new box has the title "Title" at the top, as in canonical
    AppKit, so it holds its title view beside its box view.
*/
var DropInTextBackgroundColor = "CPColor:rgba(255, 255, 255, 1)",
    DropInConstructionChanges = {
        "CPBox":                { "subviews": ["CPTextField", "CPView"] },
        "CPComboBox":           { "backgroundColor": DropInTextBackgroundColor, "isBordered": "false" },
        "CPSearchField":        { "backgroundColor": DropInTextBackgroundColor, "isBordered": "false" },
        "CPSecureTextField":    { "backgroundColor": DropInTextBackgroundColor },
        "CPTextField":          { "backgroundColor": DropInTextBackgroundColor },
        "CPTokenField":         { "backgroundColor": DropInTextBackgroundColor }
    };

/*
    Public instance methods removed on purpose, by class. The baseline still
    lists them, as main had them.

    2026-12-21: -[CPTextField setSecure:] turned a plain text field into a
    password field. Canonical AppKit's NSTextField has no such method: a
    password field is an NSSecureTextField, whose cell hides the text. With
    two ways to make a password field, each had to be kept secure on its own.
    An application that sent it creates a CPSecureTextField instead; one that
    still sends it raises an exception, rather than show a password.

    2026-12-21: -isSecure told the two kinds of field apart while both were
    a CPTextField. Canonical AppKit has no such method on either class. The
    class of the field now answers the question:
    [aField isKindOfClass:[CPSecureTextField class]].

    2026-12-22: The items, the list and the completion of a combo box belong
    to its cell, as in canonical AppKit, and the combo box has only the
    methods of NSComboBox. Gone are -setForceSelection:, for which a delegate
    refuses the text in -control:textShouldEndEditing:, and the methods
    between the combo box and its list, which were public. The list is now
    private to the cell. -completedString: is a method of the cell.

    2026-12-22: The search menu and the places of the buttons and the text of
    a search field belong to its cell, as in canonical AppKit, and the search
    field has only the methods of NSSearchField for them.
    -searchTextRectForBounds:, -searchButtonRectForBounds: and
    -cancelButtonRectForBounds: are methods of the cell; the field has
    -searchTextBounds, -searchButtonBounds and -cancelButtonBounds.
    -defaultSearchMenuTemplate made a template with the usual items for the
    recent searches; an application makes its own, with the documented tags.
    The other three methods were steps of the field's own drawing and menu,
    and nothing takes their place.

    2026-12-24: -[CPTextStorage setEditedMask:] and -setChangeInLength:
    overwrote the text storage's record of a change that it had not yet
    processed. In canonical AppKit both properties are read-only. A subclass
    reports a change with -edited:range:changeInLength:, which updates the
    record.

    2026-12-24: -[CPTextContainer textViewFrameChanged:] received the
    notification of a text view's new frame. NSTextContainer has no such
    method. The text view now fits its text container itself, and nothing
    takes the method's place.

    2026-12-26: -[CPTextView moveToLeftEndOfLine:byExtending:] and
    -moveToRightEndOfLine:byExtending: were each a step of two commands.
    NSTextView has only the commands, which are still here:
    -moveToLeftEndOfLine:, -moveToLeftEndOfLineAndModifySelection:, and the
    same two for the right end.
*/
var DropInRemovedInstanceMethods = {
        "CPComboBox":           ["comboBoxCompletedString:", "comboBoxSelectionDidChange:",
                                 "comboBoxSelectionIsChanging:", "comboBoxWillDismiss:",
                                 "comboBoxWillPopUp:", "completedString:", "forceSelection",
                                 "itemWasClicked:", "list:displayValueForObjectValue:",
                                 "list:objectValueForItemAtIndex:", "list:stringValueForObjectValue:",
                                 "listDelegate", "listDidDismiss:", "listIsVisible",
                                 "numberOfItemsInList:", "numberOfVisibleItemsInList:", "popUpList",
                                 "popupButtonRectForBounds:", "reloadDataSourceForSelector:",
                                 "setContent:", "setContentValues:", "setForceSelection:",
                                 "setListDelegate:", "takeStringValueFromList"],
        "CPSearchField":        ["cancelButtonRectForBounds:", "defaultSearchMenuTemplate",
                                 "menuWillOpen:", "searchButtonRectForBounds:",
                                 "searchTextRectForBounds:", "themedLayoutFunctionCompletionHandler",
                                 "updateSearchButton"],
        "CPSecureTextField":    ["isSecure"],
        "CPTextContainer":      ["textViewFrameChanged:"],
        "CPTextField":          ["isSecure", "setSecure:"],
        "CPTextStorage":        ["setChangeInLength:", "setEditedMask:"],
        "CPTextView":           ["moveToLeftEndOfLine:byExtending:", "moveToRightEndOfLine:byExtending:"]
    };

@implementation DropInBaselineTest : OJTestCase

- (void)setUp
{
    // This will init the global var CPApp which are used internally in the AppKit
    [[CPApplication alloc] init];

    if (DropInBaseline)
        return;

    var baselinePath = path.join(path.dirname(__filename), "Resources", "DropInBaseline.json");

    DropInBaseline = JSON.parse(fs.readFileSync(baselinePath, {encoding: 'utf-8'}));
    DropInCurrent = DropInCreateSnapshot();
}

- (void)assertNoDifferences:(CPArray)differences
{
    [self assertTrue:differences.length === 0 message:"\n" + differences.join("\n")];
}

/*
    A themed application reads these values whenever its theme supplies none, so a
    changed default changes the application.
*/
- (void)testThemeAttributeDefaultsAreUnchanged
{
    var differences = [];

    for (var className in DropInBaseline.themeAttributes)
    {
        var expected = DropInBaseline.themeAttributes[className],
            current = DropInCurrent.themeAttributes[className];

        if (!current)
        {
            differences.push(className + ": class no longer declares theme attributes");
            continue;
        }

        for (var attribute in expected)
            if (expected[attribute] !== current[attribute])
                differences.push(className + " " + attribute + ": " + expected[attribute] + " is now " + current[attribute]);
    }

    [self assertNoDifferences:differences];
}

- (void)testPublicClassesExist
{
    var differences = DropInBaseline.publicClasses.filter(function(aName)
    {
        return !objj_getClass(aName);
    });

    [self assertNoDifferences:differences];
}

/*
    A public method may move to a superclass, since the class still responds to it.
    It may not disappear, unless DropInRemovedInstanceMethods lists it. This test
    cannot detect a method that remains but no longer does its work. Behavior tests
    cover that.
*/
- (void)testPublicMethodsExist
{
    var differences = [];

    DropInBaseline.publicClasses.forEach(function(aName)
    {
        var aClass = objj_getClass(aName);

        if (!aClass)
            return;

        var removedMethods = DropInRemovedInstanceMethods[aName] || [];

        DropInBaseline.instanceMethods[aName].forEach(function(aSelector)
        {
            if (!class_getInstanceMethod(aClass, aSelector) && removedMethods.indexOf(aSelector) === -1)
                differences.push("-[" + aName + " " + aSelector + "]");
        });

        DropInBaseline.classMethods[aName].forEach(function(aSelector)
        {
            if (!class_getClassMethod(aClass, aSelector))
                differences.push("+[" + aName + " " + aSelector + "]");
        });
    });

    [self assertNoDifferences:differences];
}

/*
    The list of removed methods holds only methods that the baseline has and the
    frameworks no longer do, so it cannot hide a method that disappears later.
*/
- (void)testRemovedMethodsAreGone
{
    var differences = [];

    for (var className in DropInRemovedInstanceMethods)
    {
        var aClass = objj_getClass(className),
            baselineMethods = DropInBaseline.instanceMethods[className] || [];

        DropInRemovedInstanceMethods[className].forEach(function(aSelector)
        {
            if (baselineMethods.indexOf(aSelector) === -1)
                differences.push("-[" + className + " " + aSelector + "]: not in the baseline");

            if (class_getInstanceMethod(aClass, aSelector))
                differences.push("-[" + className + " " + aSelector + "]: still exists");
        });
    }

    [self assertNoDifferences:differences];
}

/*
    A view created in code has these values until the application changes them.
*/
- (void)testDefaultViewConstructionIsUnchanged
{
    var differences = [];

    for (var className in DropInBaseline.construction)
    {
        var expected = DropInBaseline.construction[className],
            current = DropInCurrent.construction[className];

        if (!current)
        {
            differences.push(className + ": cannot be created");
            continue;
        }

        var changes = DropInConstructionChanges[className] || {};

        for (var key in expected)
        {
            var expectedValue = String(changes.hasOwnProperty(key) ? changes[key] : expected[key]),
                currentValue = String(current[key]);

            /*
                2026-12-17: A BOOL is compared by its truth. Problem: a getter
                that reported NO where the baseline recorded nil was reported
                as a difference. Cause: the comparison took the recorded words
                as they were, while an unset BOOL is nil and means NO, as the
                snapshot of a view's tree records it.
            */
            if (DropInIsBooleanGetter(key))
            {
                expectedValue = String(expectedValue === "true");
                currentValue = String(currentValue === "true");
            }

            if (expectedValue !== currentValue)
                differences.push(className + " " + key + ": " + expectedValue + " is now " + currentValue);
        }
    }

    [self assertNoDifferences:differences];
}

/*
    The public subviews of a window view are the controls a person sees in the
    title bar, so they are part of how an existing application looks.
*/
- (void)testWindowControlsAreUnchanged
{
    var differences = [];

    for (var style in DropInBaseline.windows)
    {
        var expected = String(DropInBaseline.windows[style]),
            current = String(DropInCurrent.windows[style]);

        if (expected !== current)
            differences.push(style + ": " + expected + " is now " + current);
    }

    [self assertNoDifferences:differences];
}

@end
