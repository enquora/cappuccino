/*
 *  CPCell+Editing.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-08.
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

@import "CPCellCore.j"

@class CPText

/*
    2026-12-08: Field editing. The cell implements the NSCell editing
    contract against the field editor it is given. CPTextField still edits
    through its own DOM input element; it moves to the window's field editor
    (-[CPWindow fieldEditor:forObject:]) when it moves to its cell.

    CPText does not have most of the attribute API of NSText (delegate,
    text and background colours, drawsBackground, alignment,
    setSelectedRange:, richText, importsGraphics, baseWritingDirection),
    and CPTextView has only part of it. The cell sends each of these
    messages only if the editor responds to it. Implication: a field editor
    that lacks a method keeps its own setting for that attribute, until
    CPText has the NSText API.
*/

/*
    Sends aSelector with anArgument to anObject, if anObject responds to it.
*/
function _CPCellSendIfImplemented(anObject, aSelector, anArgument)
{
    if ([anObject respondsToSelector:aSelector])
        [anObject performSelector:aSelector withObject:anArgument];
}

@implementation CPCell (Editing)

/*!
    Returns a field editor of the cell's own for editing in the view.
    CPCell returns nil, so the window supplies the field editor.
*/
- (CPText)fieldEditorForView:(CPView)aView
{
    return nil;
}

/*!
    Sets the text and background attributes of the field editor from the
    cell, and returns it.

    Apple documents the colours: the text colour is grey for a disabled
    cell and the default colour otherwise; the background is the text
    background colour for a bezeled cell and the colour of the control
    otherwise. The cell also sets the font, the alignment, whether the text
    can be edited and selected, rich text, graphics, undo and the writing
    direction, as GNUstep does, so that the editor shows the text as the
    cell draws it.

    @param textObject the field editor
    @return textObject
*/
- (CPText)setUpFieldEditorAttributes:(CPText)textObject
{
    if (!textObject)
        return textObject;

    var view = [self _themeView];

    /*
        2026-12-08: The text colour is the colour that the cell draws its
        text with (theme "text-color", then the documented defaults), so the
        text does not change colour when editing starts. For a disabled cell
        that is the disabled text colour, which follows the appearance where
        Apple's "dark gray" does not.
    */
    _CPCellSendIfImplemented(textObject, @selector(setTextColor:), [self _textColorInView:view]);

    var backgroundColor = [self isBezeled] ? [CPColor textBackgroundColor] : [view backgroundColor];

    _CPCellSendIfImplemented(textObject, @selector(setBackgroundColor:), backgroundColor);
    _CPCellSendIfImplemented(textObject, @selector(setDrawsBackground:), !!backgroundColor);

    [textObject setFont:[self font]];
    [textObject setEditable:[self isEditable]];
    [textObject setSelectable:[self isSelectable]];

    _CPCellSendIfImplemented(textObject, @selector(setAlignment:), [self alignment]);
    _CPCellSendIfImplemented(textObject, @selector(setRichText:), [self allowsEditingTextAttributes]);
    _CPCellSendIfImplemented(textObject, @selector(setImportsGraphics:), [self importsGraphics]);
    _CPCellSendIfImplemented(textObject, @selector(setAllowsUndo:), [self allowsUndo]);
    _CPCellSendIfImplemented(textObject, @selector(setBaseWritingDirection:), [self baseWritingDirection]);

    return textObject;
}

/*!
    Starts editing the text of the cell with the field editor. A cell that
    is not a text cell does not edit. The field editor covers the title
    rectangle of the cell in aView, gets the text and the attributes of the
    cell, gets aDelegate and becomes first responder. A CPLeftMouseDown
    event is passed on to the editor, which places the insertion point.

    The delegate ends editing; it calls -endEditing: when it does.

    @param aRect the frame of the cell in the coordinates of aView
    @param aView the view that shows the cell
    @param textObject the field editor
    @param aDelegate the delegate of the field editor
    @param anEvent the event that started editing
*/
- (void)editWithFrame:(CGRect)aRect inView:(CPView)aView editor:(CPText)textObject delegate:(id)aDelegate event:(CPEvent)anEvent
{
    if (![self _beginEditingWithFrame:aRect inView:aView editor:textObject delegate:aDelegate])
        return;

    if ([anEvent type] === CPLeftMouseDown && [textObject respondsToSelector:@selector(mouseDown:)])
        [textObject mouseDown:anEvent];
}

/*!
    Starts editing the text of the cell with the field editor, as
    -editWithFrame:inView:editor:delegate:event: does, and selects a range
    of the text. It can be called in any situation, not only when a press
    starts editing. It does nothing if aView or textObject is nil, or if
    the cell is not a text cell.

    @param selStart the start of the selection
    @param selLength the length of the selection
*/
- (void)selectWithFrame:(CGRect)aRect inView:(CPView)aView editor:(CPText)textObject delegate:(id)aDelegate start:(CPInteger)selStart length:(CPInteger)selLength
{
    if (![self _beginEditingWithFrame:aRect inView:aView editor:textObject delegate:aDelegate])
        return;

    _CPCellSendIfImplemented(textObject, @selector(setSelectedRange:), CPMakeRange(selStart, selLength));
}

/*!
    Ends editing with the field editor: the editor loses its delegate and
    its text, and leaves the view. The cell draws its title again. An
    editor that is not the current editor of the cell is only removed.
    @param textObject the field editor
*/
- (void)endEditing:(CPText)textObject
{
    /*
        2026-12-08: An editor that is not the current editor of the cell
        belongs to a session that has ended: a new edit with another editor
        ended it. A late call with that editor only removes the editor and
        leaves the current session alone; otherwise the cell would show its
        title under an editor that is still editing.
    */
    var endsCurrentSession = !textObject || !_fieldEditor || textObject === _fieldEditor,
        editorView = [textObject superview],
        editsElsewhere = !!_editingView && !!editorView && editorView !== _editingView;

    if (endsCurrentSession)
    {
        /*
            2026-12-08: The cell keeps the view in which it edits, so that
            it can ask that view to draw its title again even when
            textObject is nil or has already left the view.
        */
        var view = _editingView || [textObject superview];

        _fieldEditor = nil;
        _editingView = nil;

        [view setNeedsLayout];
    }

    if (!textObject)
        return;

    /*
        2026-12-22: The window's controls share one field editor. While the
        cell's session is ending, an observer can start an edit in another
        control, which takes the editor. The editor then belongs to that
        control's session, with its delegate and its text, and stays there.
    */
    if (endsCurrentSession && editsElsewhere)
        return;

    /*
        2026-12-08: Apple documents that the delegate removes the data from
        the field editor. The cell also empties it, so that a shared editor
        never shows the text of the last cell it edited.
    */
    _CPCellSendIfImplemented(textObject, @selector(setDelegate:), nil);
    [textObject setString:@""];
    [textObject removeFromSuperview];
}

/*!
    Returns YES if the field editor posts text change notifications while
    the user edits marked text. CPCell returns NO.
*/
- (BOOL)wantsNotificationForMarkedText
{
    return NO;
}

/*
    Puts the field editor over the title of the cell and starts editing.
    Returns NO, and does nothing, if aView or textObject is nil or the cell
    is not a text cell.

    2026-12-08: The editor covers the title rectangle, not the whole frame,
    so that it sits where the cell draws its text, as GNUstep does. A
    scrollable cell does not put the editor in a clip view (GNUstep does):
    the scrolling of a field editor is set up with the window field editor.
*/
- (BOOL)_beginEditingWithFrame:(CGRect)aRect inView:(CPView)aView editor:(CPText)textObject delegate:(id)aDelegate
{
    if (!aView || !textObject || [self type] !== CPTextCellType)
        return NO;

    /*
        2026-12-08: In AppKit, the window gives every cell the same field
        editor, so a cell never edits with two editors at once. A window
        delegate (windowWillReturnFieldEditor:toObject:) or a cell
        (-fieldEditorForView:) can supply another editor, so the cell ends a
        session with another editor before it starts this one; otherwise
        the first editor would stay in its view. A session with the same
        editor is taken over: the editor moves, and gets the text and
        attributes again. A view that the editor leaves draws the title
        again.
    */
    if (_fieldEditor && _fieldEditor !== textObject)
        [self endEditing:_fieldEditor];

    var previousView = _editingView;

    [self setControlView:aView];

    var cell = self;

    [self _performWithActiveView:aView function:function()
    {
        [textObject setFrame:[cell _fieldEditorFrameForBounds:aRect inView:aView]];
        [aView addSubview:textObject];
        [textObject setString:[cell _stringForEditing]];
        [cell setUpFieldEditorAttributes:textObject];
        _CPCellSendIfImplemented(textObject, @selector(setDelegate:), aDelegate);
    }];

    _fieldEditor = textObject;
    _editingView = aView;

    if (previousView && previousView !== aView)
        [previousView setNeedsLayout];

    [aView setNeedsLayout];

    [[aView window] makeFirstResponder:textObject];

    return YES;
}

/*
    Returns the frame of the field editor in aView, for a cell drawn in
    aRect: its title rectangle. A subclass places the editor where it
    draws its text.
*/
- (CGRect)_fieldEditorFrameForBounds:(CGRect)aRect inView:(CPView)aView
{
    return [self titleRectForBounds:aRect];
}

/*
    Returns the text that the field editor starts with: the formatter's
    editing string for the value, or the string the cell shows.

    2026-12-21: The editor was given the string the cell shows. A
    formatter's editingStringForObjectValue: gives the string to edit,
    which can differ from the one shown: a value shown with its unit is
    edited as the number alone. NSFormatter's default editing string is
    the string shown, so a formatter that does not distinguish them edits
    what it shows.

    2026-12-21: A cell whose text can be selected but not edited gives the
    string it shows. The user reads and copies it there, and it must not
    change because it is selected.
*/
- (CPString)_stringForEditing
{
    var formatter = [self formatter],
        canOnlySelect = [self isSelectable] && ![self isEditable];

    if (formatter && !canOnlySelect && [self hasValidObjectValue])
    {
        var string = [formatter editingStringForObjectValue:[self objectValue]];

        if (string !== nil && string !== undefined)
            return string;
    }

    return [self stringValue];
}

/*
    Returns the field editor that edits the text of the cell in aView, or
    nil.

    2026-12-22: An editor that has moved to another view edits another cell
    by now, and its text is not the text of this cell. This happens while
    the cell's session is ending; see -endEditing:.
*/
- (CPText)_fieldEditorInView:(CPView)aView
{
    return _editingView === aView && [_fieldEditor superview] === aView ? _fieldEditor : nil;
}

/*
    Returns YES while a field editor edits the text of the cell.
*/
- (BOOL)_isEditingText
{
    return !!_fieldEditor;
}

/*
    Returns YES while a field editor edits the text of the cell in aView.
*/
- (BOOL)_isEditingTextInView:(CPView)aView
{
    return !!_fieldEditor && _editingView === aView;
}

@end
