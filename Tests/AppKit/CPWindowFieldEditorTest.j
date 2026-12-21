/*
 *  CPWindowFieldEditorTest.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-21.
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
    Tests of the window's field editor against the NSWindow contract:
    fieldEditor:forObject:, the delegate's windowWillReturnFieldEditor:toObject:
    and endEditingFor:.
*/

@import <AppKit/AppKit.j>

@class _CPWindowFieldEditorTestDelegate
@class _CPWindowFieldEditorTestTextDelegate
@class _CPWindowFieldEditorTestResponderView

@implementation CPWindowFieldEditorTest : OJTestCase
{
    CPWindow    theWindow;
}

- (void)setUp
{
    /* Sets the global CPApp, which AppKit uses. */
    [[CPApplication alloc] init];

    theWindow = [self makeWindow];
}

- (CPWindow)makeWindow
{
    return [[CPWindow alloc] initWithContentRect:CGRectMake(0.0, 0.0, 300.0, 100.0) styleMask:CPBorderlessWindowMask];
}

// MARK: - The field editor

- (void)testAWindowMakesItsFieldEditorWhenAsked
{
    var editor = [theWindow fieldEditor:YES forObject:nil];

    [self assertNotNull:editor];
    [self assertTrue:[editor isKindOfClass:[CPText class]]];
    [self assertTrue:[editor isFieldEditor]];
}

- (void)testAWindowHasNoFieldEditorUntilOneIsMade
{
    [self assertNull:[theWindow fieldEditor:NO forObject:nil]];

    var editor = [theWindow fieldEditor:YES forObject:nil];

    [self assert:editor same:[theWindow fieldEditor:NO forObject:nil]];
}

- (void)testAWindowGivesEveryObjectTheSameFieldEditor
{
    var firstObject = [CPObject new],
        secondObject = [CPObject new];

    [self assert:[theWindow fieldEditor:YES forObject:firstObject] same:[theWindow fieldEditor:YES forObject:secondObject]];
}

- (void)testEachWindowHasItsOwnFieldEditor
{
    var otherWindow = [self makeWindow];

    [self assert:[theWindow fieldEditor:YES forObject:nil] notSame:[otherWindow fieldEditor:YES forObject:nil]];
}

// MARK: - The delegate's field editor

- (void)testTheDelegateCanSupplyAFieldEditor
{
    var windowDelegate = [_CPWindowFieldEditorTestDelegate new],
        object = [CPObject new],
        customEditor = [[_CPFieldEditor alloc] initWithFrame:CGRectMakeZero()];

    [windowDelegate setEditor:customEditor forObject:object];
    [theWindow setDelegate:windowDelegate];

    [self assert:customEditor same:[theWindow fieldEditor:YES forObject:object]];
    [self assert:theWindow same:[windowDelegate lastWindow]];
    [self assert:object same:[windowDelegate lastObject]];
}

- (void)testTheWindowsFieldEditorServesWhenTheDelegateSuppliesNone
{
    var windowDelegate = [_CPWindowFieldEditorTestDelegate new],
        customEditor = [[_CPFieldEditor alloc] initWithFrame:CGRectMakeZero()];

    [windowDelegate setEditor:customEditor forObject:[CPObject new]];
    [theWindow setDelegate:windowDelegate];

    var editor = [theWindow fieldEditor:YES forObject:[CPObject new]];

    [self assertNotNull:editor];
    [self assert:customEditor notSame:editor];
    [self assert:editor same:[theWindow fieldEditor:NO forObject:nil]];
}

// MARK: - Ending editing

- (void)testEndingEditingForcesTheFieldEditorToResign
{
    var editor = [theWindow fieldEditor:YES forObject:nil],
        textDelegate = [_CPWindowFieldEditorTestTextDelegate new];

    [[theWindow contentView] addSubview:editor];
    [editor setDelegate:textDelegate];
    [theWindow makeFirstResponder:editor];
    [editor insertText:@"typed"];

    [theWindow endEditingFor:nil];

    [self assert:theWindow same:[theWindow firstResponder]];
    [self assertTrue:[textDelegate didEndEditing]];
    [self assert:@"typed" equals:[textDelegate stringAtEnd]];
    [self assertNull:[editor superview]];
    [self assertNull:[editor delegate]];
    [self assert:@"" equals:[editor string]];
}

- (void)testEndingEditingForAnObjectEndsItsSession
{
    var object = [CPObject new],
        editor = [theWindow fieldEditor:YES forObject:object],
        textDelegate = [_CPWindowFieldEditorTestTextDelegate new];

    [[theWindow contentView] addSubview:editor];
    [editor setDelegate:textDelegate];
    [theWindow makeFirstResponder:editor];

    [theWindow endEditingFor:object];

    [self assert:theWindow same:[theWindow firstResponder]];
    [self assertTrue:[textDelegate didEndEditing]];
}

- (void)testEndingEditingLeavesAnotherFirstResponderAlone
{
    var editor = [theWindow fieldEditor:YES forObject:nil],
        textDelegate = [_CPWindowFieldEditorTestTextDelegate new],
        otherResponder = [[_CPWindowFieldEditorTestResponderView alloc] initWithFrame:CGRectMake(0.0, 0.0, 10.0, 10.0)];

    [[theWindow contentView] addSubview:editor];
    [[theWindow contentView] addSubview:otherResponder];
    [editor setDelegate:textDelegate];
    [theWindow makeFirstResponder:otherResponder];

    [theWindow endEditingFor:nil];

    [self assert:otherResponder same:[theWindow firstResponder]];
    [self assertFalse:[textDelegate didEndEditing]];
    [self assert:[theWindow contentView] same:[editor superview]];
    [self assert:textDelegate same:[editor delegate]];

    [editor setDelegate:nil];
}

- (void)testEndingEditingWithoutAFieldEditorDoesNothing
{
    [theWindow endEditingFor:nil];

    [self assertNull:[theWindow fieldEditor:NO forObject:nil]];
    [self assert:theWindow same:[theWindow firstResponder]];
}

@end

/*
    A window delegate that supplies its own field editor for one object.
*/
@implementation _CPWindowFieldEditorTestDelegate : CPObject
{
    CPText      _editor;
    id          _editorObject;
    CPWindow    _lastWindow @accessors(readonly, property=lastWindow);
    id          _lastObject @accessors(readonly, property=lastObject);
}

- (void)setEditor:(CPText)anEditor forObject:(id)anObject
{
    _editor = anEditor;
    _editorObject = anObject;
}

- (CPText)windowWillReturnFieldEditor:(CPWindow)aWindow toObject:(id)anObject
{
    _lastWindow = aWindow;
    _lastObject = anObject;

    return anObject === _editorObject ? _editor : nil;
}

@end

/*
    A field editor delegate that refuses to end editing, so that only a
    forced end can end it, and records the end.
*/
@implementation _CPWindowFieldEditorTestTextDelegate : CPObject
{
    BOOL        _didEndEditing @accessors(readonly, property=didEndEditing);
    CPString    _stringAtEnd @accessors(readonly, property=stringAtEnd);
}

- (BOOL)textShouldEndEditing:(CPText)aTextObject
{
    return NO;
}

- (void)textDidEndEditing:(CPNotification)aNotification
{
    _didEndEditing = YES;
    _stringAtEnd = [[aNotification object] string];
}

@end

/*
    A view that accepts first responder.
*/
@implementation _CPWindowFieldEditorTestResponderView : CPView

- (BOOL)acceptsFirstResponder
{
    return YES;
}

@end
