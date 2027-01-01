# Cappuccino Text Subsystem: Text Change Specification

Created by David Richardson on 2027-01-01.
Copyright David Richardson 2027.

## Introduction

`CPTextView` displays and edits the text of a `CPTextStorage`. This document specifies how
the text changes: who is asked, what Undo reverses, and who is told, for two groups of
developers:

| Reader | Sections |
|---|---|
| Maintainers of `CPTextView` | All |
| Authors of applications, delegates, and `CPTextView` subclasses | 1, 4, and 8 |

Three requirements govern the design:

- **Every change by the user takes one route.** Typing, Paste, a drop, a font, and the
  numbering of a list differ in what they replace. They do not differ in who is asked and
  who is told.
- **One action of the user is one change.** It includes the replacements implied by the
  action, such as the new numbers of the list items that follow: one question, one undo step,
  and one report.
- **No other object sees an incomplete text.** Delegates, observers, and bound models run
  code of the application. They run before the change, or after all of it.

### Worked example

Consider a numbered list of two items. Each item begins with its marker, which is part of the
text: a tab, the number, a period, and another tab. `⇥` denotes a tab and `¶` a line end.

    ⇥1.⇥one¶⇥2.⇥two

The text has 15 characters, at indexes 0 to 14. The user places the insertion point after
"one", at index 7, and presses Return.

1. **The command** states what it replaces: nothing at index 7 by `¶`, and nothing at
   index 7 by an empty marker, `⇥⇥`.
2. **Completion** adds the implied replacements. The new item is the second, and the former
   second item becomes the third:

   | Replaced range | New text |
   |---|---|
   | `[7, 7)` | `¶` |
   | `[7, 7)` | `⇥2.⇥` |
   | `[8, 12)` | `⇥3.⇥` |

3. **The delegate** is asked whether the text may change. If it refuses, nothing has
   happened.
4. **The text storage** receives the three replacements as one edit, and the insertion point
   moves to index 12:

       ⇥1.⇥one¶⇥2.⇥¶⇥3.⇥two

5. **The delegate, the observers, and the bound model** are told once, of the finished text.

Undo is the same route with the reverse change, which was computed in step 2:

| Replaced range | New text |
|---|---|
| `[7, 8)` | (none) |
| `[8, 12)` | (none) |
| `[13, 17)` | `⇥2.⇥` |

### Terminology

| Term | Definition |
|---|---|
| Replacement | A range of the present text, and the attributed string that takes its place |
| Change | An ordered list of disjoint replacements that are made together, with the selection before and after them |
| Attribute replacement | A replacement whose new characters equal the present ones, so that only attributes differ, such as the font |
| Implied replacement | A replacement that those of a command make necessary, such as the new number of a list item |
| Completion | The computation that adds the implied replacements to those of a command |
| Undo step | A change that the undo manager holds, to be made when the user chooses Undo or Redo |
| Marker | The number or sign at the start of a list item, with the tab on either side of it |
| Marked text | Text that the user is still composing, such as an accent that waits for its letter |
| Typing attributes | The attributes of the text that the user types next |
| User change | A change made by a command, a key, a paste, or a drop |
| Application change | A change that the application makes by its own code |

Half-open intervals `[a, b)` denote the characters from index `a` up to, but excluding, `b`;
`[a, a)` is the place before the character at `a`. Indexes and lengths count the UTF-16 code
units of a JavaScript string: most characters occupy one, 😀 occupies two.

## 1. Core rule

Every user change passes through six steps, in this order:

| Step | Effect |
|---|---|
| 1. Complete | Computes the whole change and its reverse from a copy of the text |
| 2. Ask | Lets the delegate refuse the change |
| 3. Record | Registers the reverse change with the undo manager |
| 4. Replace | Makes all replacements as one edit of the text storage |
| 5. Select | Sets the selection and the typing attributes |
| 6. Report | Notifies the observers, the bound model, and the delegate |

Until the end of step 2 the text is unchanged, and a refusal needs no repair. Steps 3 to 5
contain no decision that could stop the change halfway: step 1 has established every
range. Step 6 is the last, so that an observer may itself change the text.

Undo and Redo make a change that is already complete and permitted. They enter at step 3.

### Rejected alternatives

- **Numbering the lists after the change, as a change of its own.** The bound model and the
  observers receive a text without numbers, the delegate does not learn of the numbers, and
  one action needs two undo steps.
- **Recording the undo step from the edits that the text storage reports.** The text storage
  cannot distinguish a user change from an application change, and reports a range without
  the former characters.
- **Storing a copy of the whole text for each undo step.** This is always correct, but the
  memory of a long document grows by its full length with each step, and layout would begin
  anew with each Undo.

## 2. Objects

| Object | Responsibility | State |
|---|---|---|
| `_CPTextChange` | A change, including its implied replacements, and its reverse; makes the replacements in a text | Immutable |
| `_CPTextChangeCompletion` | Computes the implied replacements on a copy of the affected paragraphs | Exists only during the computation |
| `CPTextView` | The route: asks, records, selects, and reports | Selection, typing attributes, and the composition in progress |
| `CPTextStorage` | The characters and attributes; fixes contradictory attributes and announces each edit to the layout managers | The text |
| `CPAttributedString` (list additions) | The markers that a text should have | None |
| `CPUndoManager` | The order of the undo steps, and their names | The steps |

A command of `CPTextView`, such as `-insertNewline:`, decides only which ranges it replaces by
what, and where the insertion point goes. It sends no message to the delegate, the undo
manager, or the text storage.

## 3. Changes

### Laws

Let `T` be a text, `c` a change of it, and `c(T)` the text after the change.

1. **Order:** The replacements of a change are disjoint and in the order of the text. Two
   insertions may share a place; the one that is listed first comes first in the text.
2. **Reversal:** The reverse of `c` restores the text and its attributes:
   `reverse(c)(c(T)) = T`. The reverse of the reverse is `c`.
3. **Completeness:** If the paragraphs of `T` are uniform in style and its lists numbered, so
   are those of `c(T)`, apart from ordinary text that has the form of a marker.
4. **Purity:** Computing `c` leaves `T` unchanged and sends no message outside the text
   objects.

Replacements are made from the last to the first, so that the earlier ranges stay valid. The
reverse follows from the change without a second computation: the replacement of `[a, b)` by
`n` characters is reversed by replacing `[a + d, a + d + n)` by the former characters, where
`d` is the sum of the differences in length of the replacements before it.

### Completion

Completion works on a copy of the paragraphs from the first replacement to the last. The copy
also includes the paragraph before them, whose list may continue in the new text, and extends
on both sides to the nearest paragraph outside any list, where counting begins anew. After
making the command's replacements in the copy, completion adds the implied replacements:

1. **Paragraph styles.** All characters of a paragraph have the paragraph style of its first
   character. A change that joins the end of one paragraph to another gives this end the
   style of the other. An attribute replacement states this explicitly, so that the reverse
   change restores the former style.
2. **Markers, in rich text.** A marker among the command's new characters receives the number
   of its item, as part of the command's replacement. Every other marker is replaced if the
   number of its item changes, or that of an enclosing item which it repeats, as in `2.1.`

A marker is part of the text, and the user's own text can have the same form: a word between
two tabs at the start of an item, or a marker into which the user has typed a letter.
Numbering must not delete it. Completion therefore replaces only new characters, and those of
a marker that showed the correct number before the change. Everything else is ordinary text.

The command specifies the selection for the text that results from its own replacements.
Completion moves it along with the characters as the markers change their length. A place
inside a replaced marker moves to the end of the new one.

A command that replaces nothing, such as Delete at the start of the text, makes no change:
nobody is asked, nothing is recorded, and nothing is reported.

**Cost:** Time proportional to the length of the copied paragraphs. Layout measures the
changed paragraphs again in any case.

## 4. The route

### Asking

A user change is permitted if all of the following hold:

1. The text view is editable.
2. Editing has begun, or the delegate permits it to begin: `textShouldBeginEditing:`.
3. `-shouldChangeTextInRanges:replacementStrings:` returns `YES`.

The ranges and strings of the third message are those of the replacements that alter
characters. If there are none, the ranges are those of the attribute replacements, and the
strings are `nil`. All ranges refer to the present text.

| The delegate implements | It receives |
|---|---|
| `textView:shouldChangeTextInRanges:replacementStrings:` | One message with all ranges |
| `textView:shouldChangeTextInRange:replacementString:` | One message for each range, in the order of the text, until it returns `NO` |
| Both | Only the first |

A single refusal refuses the whole change. In the worked example, the second form of the
delegate receives `[7, 7)` with `¶`, then `[7, 7)` with `⇥2.⇥`, then `[8, 12)` with `⇥3.⇥`.

A subclass may override `-shouldChangeTextInRange:replacementString:` or the form with several
ranges. Without an override, the form with several ranges sends the form with one range for
each of them, unless the delegate implements the first method of the table.

### Recording

If a composition is in progress and the change does not belong to it, the composition is
recorded first, so that Undo reverses it after the change.

The undo manager receives the reverse change, and then the name of the action. The order is
necessary: `CPUndoManager` names the group in which an action is registered, and ignores a
name when it has no group.

The undo manager of a text view is the one that the delegate returns from
`undoManagerForTextView:`, or otherwise that of the window. If `allowsUndo` is `NO`, nothing
is recorded.

### Replacing and selecting

`CPTextStorage` receives all replacements between `beginEditing` and `endEditing`. An
attribute replacement sets attributes only, so that the text storage reports it as such and
temporary attributes, such as the underline of a spelling error, remain.

The typing attributes after the change are:

| Change | Typing attributes |
|---|---|
| Typed text | Unchanged, so that a style chosen for the next letter also applies to those after it |
| A change that states them, such as the alignment of an empty last paragraph | As stated |
| All others | Those of the text at the new selection |

### Reporting

After the selection is set and the view has its new size, the following happens once for each
change, including Undo and Redo:

1. The selection is scrolled into view. A command that only sets attributes does not scroll;
   after Select All the text would move away from the lines that the user is reading.
   Undo and Redo always scroll, to show what they have changed.
2. Key-value observers of `objectValue` receive the new value.
3. `-didChangeText` stores the text in a continuously updating binding, and then posts
   `CPTextDidChangeNotification`.

The binding precedes the notification, so that a delegate that reads the model in
`textDidChange:` finds the new text.

## 5. Commands

| Command | Replacements | Selection afterwards | Action name |
|---|---|---|---|
| Typing, Tab, Return | The selection by the characters | After the new text | Typing |
| Return in a list item | The selection by a line end, and a new marker after it | After the new marker | Typing |
| Delete and its variants | The deleted range by nothing | At the place of the deleted text | Typing |
| Delete at the start of a list item, or before or inside its marker | The marker by nothing | At the start of the item | Typing |
| Accent chosen from the browser's popup | The letter by the accented letter | After the letter | Typing |
| Cut | The selection by nothing | At its place | Cut |
| Paste | The selection by the text and the spaces that separate it from the adjacent words | After the new text | Paste |
| Drop from another source | Nothing, at the drop location, by the text | The new text | Drag |
| Drop from the same text view | The selection by nothing, and nothing at the drop location by the text | The moved text | Drag |
| Font panel, Bigger, Bold, and Italic | Each run by the same characters in the converted font | Unchanged | Set Font |
| Color panel, dropped color | Each run by the same characters in the color | Unchanged | Set Color |
| Underline, Superscript, Subscript, Unscript, baseline commands, Paste Style | Each run by the same characters with the new attributes | Unchanged | AppKit's name of the command |
| Alignment, Paste Ruler | Each paragraph by the same characters with the new paragraph style | Unchanged | AppKit's name of the command |
| Tab stop or indent moved on the ruler | Each paragraph by the same characters with the new paragraph style | Unchanged | (none) |
| List style, nesting of an item | The marker of each paragraph, and its text with the new paragraph style | The same characters | (none) |

The names are those of AppKit's own string table for Undo. It contains no name for a deletion,
which is therefore part of typing, and none for lists or for a change on the ruler. For these
the menu item is "Undo".

### Ranges of format commands

| Message | Rich text | Plain text |
|---|---|---|
| `rangesForUserTextChange` | The selection | The selection |
| `rangesForUserCharacterAttributeChange` | The selection | The entire text |
| `rangesForUserParagraphAttributeChange` | Every paragraph that the selection touches, or the paragraph of the insertion point | The entire text |

Each returns `nil` if the text view is not editable. The forms with a single range return
the location `CPNotFound` instead.

In rich text with only an insertion point, a character command changes the typing attributes
and no text. The delegate then receives the messages for typing attributes, and none for a
change of the text.

### Dropped text

Deletion and insertion are two replacements of one change, both stated for the text before
the drop, so that a location after the deleted text needs no correction. If the delegate
refuses, the text stays in its place; it is neither lost nor doubled. A drop inside the
selection, or at either end of it, moves nothing and only places the insertion point there.

### Pasted text

The spaces around a pasted word are determined before the change, from the text and the
selection, by `-smartInsertForString:replacingRange:beforeString:afterString:`. They are part
of the one replacement.

## 6. Composition

To compose a character, such as `é` from an accent and a letter, or a Japanese word, the
browser delivers provisional text that it replaces several times. This marked text appears in
the text, underlined.

**Marked text is a change that has been made, but not yet recorded.** The text view keeps this
one change and its marked range:

| Event | Effect |
|---|---|
| The composition begins | A change replaces the selection by the marked text. It is completed, asked about, made, and reported, but not recorded |
| The marked text is replaced | The former change is withdrawn and a new one is made from the original text, as one edit |
| The final text arrives | It replaces the marked text in the same way, and the composition is accepted with it. One report follows |
| The composition is accepted without a final text, such as by a click elsewhere | The change is recorded, the underline is removed, and the change is reported again; a delegate may disregard marked text until it is final |
| The marked text becomes empty | The original text with the selection deleted is accepted |
| Undo or Redo by the application during a composition | The change is withdrawn first; the recorded steps refer to the original text |

The user's own Undo command accepts the composition and then reverses it.

When the marked text is replaced, the delegate is asked about the replacements that differ
from those already in the text: the marked range with its new characters, and a marker only if
its number changes. If it refuses new marked text, the previous marked text remains. If it
refuses the final text, the previous marked text is accepted; the browser has already ended
the composition.

Every composition is thereby one undo step, which restores the text and the selection from
before its first character.

## 7. Undo and Redo

The undo manager holds changes that include their implied replacements. Undo makes the reverse
change, and registers the change that it reverses, which then serves Redo. Both restore the
selection that belongs to the text they restore.

The delegate is not asked. A refused Undo would lose its step: the undo manager has already
removed it, and no later step would match the text.

### Joining typed letters

Consecutive typed letters form one undo step. A typed insertion extends the last step, rather
than adding one, if all of the following hold:

1. The last step is typing, and is the action that the undo manager would reverse next.
2. The undo manager holds nothing to redo.
3. The insertion replaces no characters, and its place is the end of the text that the step
   has inserted.
4. Neither change has implied replacements, such as a new marker.
5. Neither the selection nor the typing attributes have been changed in between by anything
   other than typing.
6. `-breakUndoCoalescing` has not been sent since.

The extended step is again one change, from the text before its first letter to the present
one, so that the laws of Section 3 apply to it unaltered.

A composition, and an accent chosen from the browser's popup, are always steps of their own:
Undo after a wrong choice of accent returns to the letter.

**Duty of the application:** Extending a step closes no undo group. A document that counts undo
groups to learn whether it has unsaved changes does not learn of letters that extend a step
from before the last save. The application therefore sends `-breakUndoCoalescing` to its text
views when it saves, as `NSTextView.h` describes.

## 8. Application changes

| Message | Asks | Records | Reports | Selection |
|---|---|---|---|---|
| `-performValidatedReplacementInRange:withAttributedString:` | Yes | Yes | Yes | As for a user change |
| `-setString:`, `-setObjectValue:` | No | No | No | Limited to the new text |
| `-replaceCharactersInRange:withString:`, and every method of `CPTextStorage` | No | No | No | Keeps its characters |
| `-setFont:`, `-setTextColor:`, and the forms with a range | No | No | No | Unchanged |

The first message takes the route of Section 1 and is the only one that does, so that an
application can offer its change for Undo. The others do not post
`CPTextDidChangeNotification`: a delegate may set the text in `textDidChange:` without
receiving another notification.

`-setFont:` and `-setTextColor:` also set the typing attributes, so that text typed next has
the same style.

When the application changes the text storage, the selection and the marked range keep their
characters: a replacement before them moves them, and one after them has no effect. A replaced
end of the selection moves to the end of the new characters. A replacement that extends
beyond the marked text ends the composition.

## 9. Failures

| Situation | Effect |
|---|---|
| The delegate refuses | The text, the selection, the undo steps, and the composition are unchanged |
| The delegate changes the text while it is asked, and permits the change | The change is abandoned if the length of the text is no longer the one it was computed for |
| The application has changed the length of the text since a step was recorded | Undo discards the steps of the text view, whose ranges no longer apply, and leaves the text unchanged |
| The application has replaced characters by as many others | Undo restores the recorded characters at their recorded place |
| A user change is requested while the text storage processes an edit | An exception is raised; the layout does not match the text |
| Code of the application raises an exception in steps 3 to 5, such as the delegate of the text storage | The exception propagates. The next change computes its ranges from the text as it is, and limits the selection to it |
| An observer raises an exception in step 6 | The change is complete, recorded, and consistent; the exception propagates |

The comparison of lengths is sufficient for safety: all ranges of a change lie inside a text
of the length it was computed for, so no step can raise a range exception. It is not a proof
that the text is the same one, as the fourth row states.

## 10. Correctness properties

1. **Undo restores the text.** By Law 2, for a single change. Between recording and reversing a
   step, user changes are themselves reversed first, in the opposite order, so that the step
   meets the text it was computed for. Application changes that alter the length are
   detected.
2. **Redo repeats the change.** The reverse of the reverse is the change itself (Law 2), and is
   stored, not computed again.
3. **Each object sees a complete text.** Code of the application runs in steps 2 and 3 on the
   former text, and from step 4 onward on a text that has all replacements. By Law 3, that
   text has its final markers and styles.
4. **One report for each change.** The route ends with step 6, and no command reports on its
   own. The second report of an accepted composition, in Section 6, is the one exception.
5. **No step for what the user did not do.** Only the route registers undo steps. An
   application change takes it only by the one message that asks for it.
6. **Independence of the commands.** A command supplies replacements and a selection. Any list
   of replacements that satisfies Law 1 is a valid change; a new command cannot bypass the
   delegate or the undo manager.

## 11. Relationship to AppKit

AppKit defines the interface and the behavior.

### Behavior specified by Apple's headers

| Specification | Reference header |
|---|---|
| Messages with several ranges supersede those with one; strings are `nil` if only attributes change, and otherwise as many as the ranges | `NSTextView.h` (`shouldChangeTextInRanges:replacementStrings:`, `NSTextViewDelegate`) |
| A delegate that implements the message with several ranges does not receive the one with a single range | `NSTextView.h` (`textView:shouldChangeTextInRange:replacementString:`) |
| `nil`, or the location `NSNotFound`, if the user may not make a change | `NSTextView.h` (`rangesForUserTextChange` and its relatives) |
| A validated replacement by the application; new text takes the attributes at the start of the range where it has none | `NSTextView.h` (`performValidatedReplacementInRange:withAttributedString:`) |
| Typing attributes are a copy | `NSTextView.h` (`typingAttributes`) |
| Typed letters are joined, with a break at a save point | `NSTextView.h` (`breakUndoCoalescing`) |
| Undo manager of the delegate | `NSTextView.h` (`undoManagerForTextView:`) |
| The notification of a change follows "any keyDown or paste which changes the contents" | `NSText.h` (`textDidChange:`) |
| `nil` as a text color removes the attribute | `NSText.h` (`setTextColor:range:`) |

### Behavior observed in AppKit

On macOS 27.3, in an `NSTextView` with TextKit 1:

- The delegate is asked about the line end that Return inserts, without the marker, and then
  about the markers of the list.
- One Undo restores the text, the markers, and the insertion point; one Redo repeats the change.
- When there is nothing to delete, the delegate is not asked and no change is reported.
- Letters typed before or inside a marker are inserted there.
- Backspace at the start of an item, or before or inside its marker, removes the marker. The
  paragraph remains part of its list, and the other items keep their numbers.

### Behavior unspecified in Apple's headers

| Decision | Rationale |
|---|---|
| The delegate is asked about the markers before the text changes, with ranges of the present text | The delegate can refuse without leaving a text with wrong numbers, and can read the characters that a range names |
| A refused marker refuses the whole change | The text would otherwise contain two items with the same number |
| A drop inside one text view is one change with two replacements | Two changes could be refused separately, which loses or doubles the text |
| Undo does not ask the delegate | Section 7 |
| Undo and Redo report their change | A bound model and the delegate would otherwise retain the former text |
| The steps of a text whose length the application has changed are discarded | Their ranges name other characters, or none |
| The selection keeps its characters when the application changes the text storage | The same rule already applies to marked text |

### Omitted AppKit APIs

| Omitted API | Reason |
|---|---|
| `setSelectedRanges:` with more than one range | The selection of `CPTextView` is a single range. The messages with several ranges are implemented and accept them |
| `allowsDocumentBackgroundColorChange`, `acceptsGlyphInfo`, `allowsImageEditing` | Not related to changes of the text by the user |

## 12. Verification suite

1. **Laws of a change:** For every text of up to three paragraphs, each plain or a list item,
   and every range of it, and for every pair of disjoint ranges in a list of two items, verify
   Laws 1 to 4 with new text that is empty, a letter, a line end, or a line end with an empty
   marker. The numbers of all lists are counted again in the whole text, without the
   restriction to the copied paragraphs.
2. **The route:** For every command of Section 5, verify the questions, the undo steps, and the
   reports with one recording delegate, one observer, and one continuously bound model. The
   same table of expectations applies to all commands.
3. **Refusal:** For every command, verify that a refusal leaves the text, the attributes, the
   selection, and the undo manager unchanged.
4. **Undo and Redo:** For every command, verify that Undo restores the text, the attributes, and
   the selection, and that Redo repeats the change.
5. **Composition:** Verify every row of the table in Section 6, in plain text and in a list,
   with and without an application change during the composition.
6. **Application changes:** Verify Sections 8 and 9, including a text that became shorter.
7. **Integration suite:** Verify typing, lists, formatting, Paste, drops, and the names in the
   Edit menu in `Tests/Manual/TextEditor`. These tests are decisive: if one contradicts this
   specification, the specification is corrected first.

## 13. Open questions

Neither Apple's headers nor the recorded observations settle the following. Each names the
rule that applies until then.

- **Undo of an application's format change.** `-setFont:range:` and `-setTextColor:range:` are
  not recorded.
- **The pair `-shouldChangeTextInRange:replacementString:` and `-didChangeText` around a change
  of the text storage.** The application's change is asked about and reported, but not
  recorded. An application that requires an undo step uses
  `-performValidatedReplacementInRange:withAttributedString:`.
- **Whether a typed line end is joined to the letters before it, and whether consecutive
  deletions are joined.** A line end is joined; each deletion is a step of its own.
- **Undo in a text view that is no longer editable.** Undo changes the text.
- **Plain text.** A format command changes the entire text, including its alignment and its
  underline.
- **Paste Style.** Whether it replaces a superscript. It does.
- **Selection after a drop.** The dropped text is selected.
- **Backspace in a nested list item.** The observation covers a list of one level. The same
  rule applies to all levels.
- **Return in a list item without a marker.** It inserts a line end, and no marker.
- **A marker that the user has altered.** Whether AppKit restores it when the number of its
  item changes. It remains as ordinary text.
