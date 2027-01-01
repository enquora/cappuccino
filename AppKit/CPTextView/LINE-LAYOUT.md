# Cappuccino Text Subsystem: Line Layout Specification

Created by David Richardson on 2026-12-31.
Copyright David Richardson 2026.

## Introduction

Line layout divides text into lines and determines the geometry of each line fragment and
the position of each constituent glyph. This document specifies how `CPTypesetter` and
`CPLayoutManager` perform this task for two groups of developers:

| Reader | Sections |
|---|---|
| Maintainers of `CPTypesetter` or `CPLayoutManager` | All |
| Authors of `CPTypesetter` subclasses | 1 to 6, and 9 |

Developers using `CPTextView` require no knowledge of this specification.

Two architectural requirements govern the design:

- **Every edit can alter layout.** Re-measuring an entire document on every keystroke is
  prohibitive. Only affected paragraphs are re-measured and re-laid out, and the resulting
  layout must be identical to a full-text layout.
- **Publishing workflows require line-breaking algorithms that AppKit does not provide.** A
  subclass must be able to replace line-break selection while inheriting measurement and
  placement.

### Text system components

- `CPTextStorage` holds the backing character string and its attributes, such as fonts and
  paragraph styles.
- `CPTextContainer` defines the geometric region available for lines, such as the content
  width of a `CPTextView`.
- `CPTypesetter` computes line breaks and line fragment geometry.
- `CPLayoutManager` caches line fragments, renders them, and requests incremental layout
  from the typesetter following text or attribute changes.

### Text beyond ASCII

In ASCII, a character is a number from 0 to 127 and occupies one index of a string. Neither
holds for other text:

1. **Unicode assigns a number to each letter, sign, and mark: its code point.** It is written
   as `U+` and a hexadecimal number. "e" has the code point `U+0065`, the same number as in
   ASCII. 😀 has `U+1F600`.
2. **A JavaScript string consists of code units of 16 bits**, an encoding named UTF-16. A code
   point above `U+FFFF` does not fit into one code unit and occupies two. Indexes and lengths
   count code units: the length of "😀" is 2.
3. **A character that a reader sees can consist of several code points.** "é" can be stored
   as "e" followed by `U+0301`, an accent drawn over the preceding letter. The flag 🇫🇷 consists
   of two code points, which stand for the letters F and R.

| Text | Code units | Code points | Characters |
|---|---|---|---|
| "e" | 1 | 1 | 1 |
| "é", stored with `U+0301` | 2 | 2 | 1 |
| 😀 | 2 | 1 | 1 |
| 🇫🇷 | 4 | 2 | 1 |

An index can therefore lie inside a character. A line that ended there would separate the
accent from its letter, or divide 😀 into two halves that no font can display.

In this document, a **character** is what a reader sees as one, or a line end. The terms
"character index" and "character range" are AppKit's, and count code units.

### Notation and worked example

Half-open intervals `[a, b)` denote index ranges from `a` up to, but excluding, `b`. Open
intervals `(a, b)` exclude `a` as well. For a range structure `r`, `maxRange(r)` denotes
`r.location + r.length`. All string indexes refer to UTF-16 code units in `CPTextStorage`.

Consider the text `"one two three"`, followed by a line end, laid out with right alignment
within an available width (hereafter **room**) of 90 points. Assume each letter and space has
an advancement of 10 points, and each line has a height of 12 points. `"one"` begins at
index 0, `"two"` at 4, and `"three"` at 8; the line end occupies index 13.

1. **Analysis** computes glyph advancements and identifies break opportunities at indexes 4
   and 8 (each following a space) and at 14 (following the line end).
2. **Breaking** partitions the paragraph into line ranges. `"one two"` requires 70 points
   and fits; `"one two three"` requires 130 points and overflows. The first line is
   therefore `[0, 8)`, and the second is `[8, 14)`.
3. **Placement** computes coordinates. `"one two"` starts at `x = 20` points and `"three"`
   at `x = 40` points so both align flush with the right margin. The trailing space after
   `"two"` remains in `[0, 8)` and hangs past the right margin. The top edges of the lines
   are placed at `y = 0` and `y = 12` points.

Inserting a character into this paragraph re-executes the three phases for that paragraph.
Subsequent paragraphs are translated vertically if the paragraph's height changes, without
re-measurement.

### Terminology

| Term | Definition |
|---|---|
| Glyph | The visual shape of a character in a font. In Cappuccino, UTF-16 code units map 1:1 to glyph indexes; multi-code-unit characters carry their full advancement on their initial glyph and zero advancement on trailing code units |
| Advancement | The horizontal distance from the origin of one glyph to the origin of the next |
| Baseline | The horizontal reference line upon which glyphs sit |
| Ascent, depth | The vertical extent of a font above and below the baseline, respectively |
| Leading | Inter-line spacing prescribed by a font in addition to ascent and depth |
| Leading and trailing margins | The margins at which a line starts and ends: left and right in left-to-right text, right and left in right-to-left text. Unrelated to typographic leading |
| Kerning | Context-dependent adjustment of the distance between adjacent glyphs, such as `"A"` and `"V"` |
| Greedy breaking | Filling each line to maximum capacity before considering subsequent lines |
| Extra line fragment | The line fragment without characters that exists when the text is empty or terminates with a line end, and in which the insertion point can stand |
| Line break class | A Unicode property grouping characters with identical line-breaking behavior (e.g., `OP` for opening punctuation) |

## 1. Core architecture

The **paragraph** is the atomic unit of layout. Its lines are computed in three pure,
deterministic phases:

1. **Analysis** maps a paragraph's string and attributes to its characters, glyph
   advancements, and break opportunities.
2. **Breaking** maps the analysis output and available line room to line ranges.
3. **Placement** maps a single line range and its container position to its line fragment
   rectangles, baseline offset, and glyph advancements.

Because placement depends on the line range, and not on the algorithm that selected it,
subclasses can override breaking independently.

The typesetter computes line fragments and stores them in the layout manager. The layout
manager exclusively tracks invalidation and determines which previously cached line
fragments remain valid after an edit.

### Rejected alternatives

- **Incremental glyph-by-glyph accumulation with backtracking:** Coupling measurement,
  breaking, and placement introduces mutable intermediate state. Special cases for trailing
  whitespace, tabs, attachments, and line ends proliferate across state transitions, leaving
  custom ranges from subclasses without well-defined placement semantics.
- **Line-by-line equivalence checks for early termination:** Visually identical lines can
  span shifted character ranges, and matching a single line proves nothing about downstream
  wrapping or container pagination.
- **Delegating line breaking to the browser layout engine:** The DOM exposes line breaks
  only indirectly through rendered element geometry, lacks aligned tab stops, precludes
  per-opportunity break control, and requires live DOM nodes during layout.

## 2. Objects

| Object | Responsibility | State |
|---|---|---|
| `CPTypesetter` | AppKit-compatible interface: default delegate/override results and line storage dispatch | Stateless |
| `CPSimpleTypesetter` | Paragraph layout using greedy line breaking | Reference to the active `Layout` |
| `Layout` | Execution context for a single typesetter invocation: layout manager, text container, and position of the next line | Mutable, confined to one invocation |
| `Paragraph` | Analysis results for one paragraph | Immutable |
| `LineMeasurement` | Accumulated advancements and end position of the characters in a line | Mutable, confined to one line |
| `LineBreaker` | Greedy selection of the line ranges of one paragraph | Immutable |
| `Line` | Computed placement for one line range | Immutable |
| Line break rules | Evaluation of break opportunities across a string | Stateless (pure JavaScript functions and lookup tables) |
| `CPLayoutManager` | Line fragment storage, validity tracking, and delegate messaging | Cached lines and dirty bounds since last layout |
| `_CPLineFragment` | Stored line record: glyph positions and DOM rendering metadata | Range, rectangles, advancements, and DOM elements; only the range location and the origin of a retained line change |
| `CPTextContainer` | Available layout geometry | Container size and padding |
| `CPTextAttachment` | Custom inline object bounds within a proposed line fragment | Attachment content and bounds |
| `CPParagraphStyle` | Paragraph-level typographic attributes; tab stops are maintained sorted by location | Style properties |

`Layout`, `Paragraph`, `LineMeasurement`, `LineBreaker`, and `Line` denote private classes,
whose names begin with `_CPTypesetter`, such as `_CPTypesetterParagraph`. Objects communicate
exclusively via messages; no object accesses the instance variables of another.

## 3. Analysis

All indexes refer to UTF-16 code units in `CPTextStorage`. Because a page has no access to
the glyphs of a font, each code unit is assigned one glyph index, equal to its own index.

### Characters

1. **Line end:** `U+000A`, `U+000D`, the pair `U+000D U+000A`, `U+000B`, `U+000C`,
   `U+0085`, `U+2028`, or `U+2029`. The `CRLF` pair constitutes a single line end.
2. **Character:** A line end or a composed character sequence, AppKit's term for the code
   points that a reader sees as one character. A character spans one or more UTF-16 code
   units; its initial glyph index carries the character's entire advancement, and
   subsequent glyph indexes carry zero advancement. An attachment is always a character of
   its own; an accent after it does not join it.
3. **Control character:** A line end, `U+0009`, or any code point in Unicode general
   category `Cc`. The general category is a property of each code point that distinguishes
   letters, digits, marks, spaces (`Zs`), and control codes (`Cc`), among others. The
   **control action** of a control character governs its layout behavior:

| Character | Default action | Layout effect |
|---|---|---|
| `U+000A`, `U+000D`, `U+000D U+000A`, `U+2029` | `ParagraphBreak` | Terminates both the current line and the current paragraph |
| `U+000B`, `U+0085`, `U+2028` | `LineBreak` | Terminates the current line; the paragraph continues |
| `U+000C` | `ContainerBreak` | Terminates the current line; the next line begins in the subsequent text container, or behaves as `LineBreak` in the final container |
| `U+0009` | `HorizontalTab` | Advances to the next applicable tab stop. **Tab** denotes any character assigned this action |
| Any other control character | `ZeroAdvancement` | Assigned zero width and omitted from rendering |

`U+000C` is the ASCII character *form feed*, which advanced a printer to the next page.

The actions that terminate a line assign zero width. The action `Whitespace` assigns a
control character the width of the rectangle returned by
`boundingBoxForControlGlyphAtIndex:…` while omitting it from rendering.

4. **Paragraph:** A range beginning at index 0 or immediately after a `ParagraphBreak`, and
   extending through the end of the next `ParagraphBreak` or the end of the text. It
   comprises its content and its trailing separator (which is empty if the text ends without
   a `ParagraphBreak`).
5. **White space:** Tabs and all characters in Unicode general category `Zs` except the
   non-breaking spaces `U+00A0`, `U+2007`, and `U+202F`. A space with an accent drawn over it
   is visible, and therefore not white space.

### Widths

6. **Segment:** The atomic unit of text measurement. A segment is a contiguous run of
   characters sharing identical attributes, free of control characters and attachments.
   Runs with differing attributes render in separate DOM elements, across which browsers
   apply no kerning. Homogeneous runs are further partitioned after each space, so that the
   measured width of a word can be reused wherever the word occurs, and after 64 characters
   without a space, to bound measurement cost. To preserve kerning across partition
   boundaries, each sub-segment is measured prepended with its preceding character, whose
   standalone width is then subtracted.
7. **Advancement of a character in a segment:** The measured width of the segment prefix up
   to and including the character, minus the measured width of the prefix preceding it.
8. **Advancement of a tab:** Determined by the tab's distance `x` from the leading margin,
   the first tab stop located strictly beyond `x`, and the text `t` extending from the tab
   to the next tab, line end, or range end. Candidate tab stops consist of the paragraph
   style's explicit stops followed by positive multiples of `defaultTabInterval` (when
   positive). The tab terminates so that the aligned portion of `t` meets the stop: zero
   width for a left stop, half of `t`'s width for a center stop, all of `t` for a right stop,
   and the prefix of `t` preceding the first column terminator for a stop with column
   terminators, such as a decimal stop. Tab advancement is clamped below at 0 so subsequent
   text never overprints preceding text. If no tab stop exists beyond `x`, the tab extends
   to the trailing margin.
9. **Advancement of an attachment:** The width of the rectangle returned by
   `attachmentBoundsForTextContainer:proposedLineFragment:glyphPosition:characterIndex:`.
   Because this message supplies the proposed line fragment and glyph position,
   attachments may size themselves dynamically relative to their line.
10. **Width of a range:** The sum of the advancements of its characters. A segment that
    contains the range's lower bound is cut there, and measured without its preceding
    character: the browser draws each line separately and applies no kerning between two
    lines. Tabs, attachments, and control characters with the action `Whitespace` are the
    sole characters whose advancements are position-dependent.

### Break opportunities

11. **Break opportunity:** A UTF-16 index within a paragraph at which a line may legally
    terminate, computed according to the Unicode Line Breaking Algorithm
    ([UAX #14](https://www.unicode.org/reports/tr14/)) over the paragraph string.

The rule table is declarative: an ordered sequence of context patterns matching line break
classes on either side of a candidate boundary, where the first matching rule governs. The
class of each code point is derived from the Unicode Character Database, the data files
published with the Unicode Standard. Where UAX #14 permits implementation tailoring,
Cappuccino applies the following choices:

| Context | Choice |
|---|---|
| Attachments (`CB`) | The UAX #14 default: break opportunities before and after each attachment unless inhibited by a higher-precedence rule (such as before closing punctuation) |
| Small kana (`CJ`), Japanese letters written smaller than others, such as "ゃ" | The UAX #14 default: treated as nonstarters (`NS`), which do not begin a line |
| Hangul syllables, the characters of Korean | The UAX #14 default: break opportunities between syllables |
| Scripts without inter-word spaces, such as Thai (`SA`) | Break opportunities at word boundaries identified by `Intl.Segmenter` |
| Soft hyphen (`U+00AD`), an invisible mark at which a word can be hyphenated | No break opportunity after it; breaking at soft hyphens requires visible hyphen insertion via hyphenation (Section 9) |
| Composed character sequences | Never split internally, even where UAX #14 permits it, such as between a space and an accent drawn over it |

The rule engine accepts word boundaries as an external input and reduces to the untailored
UAX #14 baseline when none are supplied. Soft-hyphen and composed-sequence constraints
filter opportunities out of the rule engine's output.

`-[CPAttributedString lineBreakBeforeIndex:withinRange:]` returns the last break
opportunity at or before the given index within the specified range, or `CPNotFound`.

## 4. Breaking

### Room

Horizontal distances are measured from the leading margin: the left edge in left-to-right
paragraphs and the right edge in right-to-left paragraphs. Let `W` be the width of the text
container minus twice its `lineFragmentPadding`.

- **Leading indent:** `firstLineHeadIndent` for the first line of a paragraph; `headIndent`
  for subsequent lines.
- **Trailing margin:** `tailIndent` if positive; `W + tailIndent` otherwise.
- **Room:** The distance from the leading indent to the trailing margin, clamped below at 0.

### Line break mode

The effective line break mode is taken from `CPParagraphStyle`. On the final line permitted
by `maximumNumberOfLines` of a `CPTextContainer`, the container's `lineBreakMode` overrides
the paragraph's mode unless the container's mode is `CPLineBreakByWordWrapping`.

### Line range selection

Let a line start at index `a`, and let `z` be the index immediately following the first
character at or after `a` whose control action terminates a line, or the end of the
paragraph if none exists.

A range `[a, i)` **fits** if no range `[a, j)` that ends at a character boundary `j` with
`a < j <= i` is wider than the room. The width depends on the line break mode: under
`CPLineBreakByWordWrapping`, it excludes trailing white space and a line end, which hang
past the trailing margin; under `CPLineBreakByCharWrapping`, all characters count toward it.
If the first character of the line is wider than the room, its width replaces the room.

A width exceeds the room if it is greater by more than 0.001 points. Sums of fractional
widths carry rounding errors: in JavaScript, `0.1 + 0.1 + 0.1` is greater than `0.3`. The
tolerance keeps text that fills the room exactly on one line.

This definition has two consequences. The first character of a line always fits, so that
every line contains at least one character. A range that extends past the first overflowing
character never fits, so that a line is measured only up to that character.

The line occupies `[a, e)`, where `e` is chosen by the first matching rule:

1. `z`, if the effective line break mode is non-wrapping.
2. `z`, if `[a, z)` fits.
3. Under `CPLineBreakByWordWrapping`, the greatest permitted break opportunity `i` in
   `(a, z)` such that `[a, i)` fits. An opportunity `i` is permitted if
   `shouldBreakLineByWordBeforeCharacterAtIndex:` returns `YES`; candidates are queried in
   descending index order until one is permitted.
4. The greatest character boundary `i` in `(a, z)` such that `[a, i)` fits.

A line terminated by rule 3 or rule 4 is **wrapped**.

Invariants resulting from these rules:

- Under word wrapping, a line end, tab, or space never begins a line due to insufficient
  room.
- A word following a tab or attachment moves to the next line intact unless it exceeds an
  entire line's room, in which case it begins on a fresh line before breaking mid-word.
- An oversized attachment remains on the current line if it is the first character on that
  line. Under word wrapping, white space and a line end after it remain there as well.

In a cursive script such as Arabic, a letter can join the preceding one and make the text
narrower. A line can then end one opportunity early, since the shorter range did not fit.

## 5. Placement

Placement takes a line range, its target `CPTextContainer`, its top `y` coordinate, and two
boolean flags indicating whether the line is the first in its paragraph and whether it is
the first in its container.

### Vertical metrics

1. **Ascent and depth:** The maximum extent above and below the baseline across the fonts
   of all characters in the line range (including hanging white space and any line end) and
   the bounds of all attachments. Font leading is included in depth if `usesFontLeading` is
   `YES`.
2. **Line height:** The sum of ascent and depth, scaled by `lineHeightMultiple` when
   positive, then raised to `minimumLineHeight` if lower and reduced to `maximumLineHeight`
   if higher. A `maximumLineHeight` of 0 imposes no limit. Any adjustment between the raw
   sum and the resulting line height is applied to the space above the baseline.
3. **Spacing:** `lineSpacing` is added below the text and is included in both the line
   fragment rectangle and the used rectangle. `paragraphSpacingBefore` and
   `paragraphSpacing` apply exclusively to the line fragment rectangle. The first line in a
   text container omits `paragraphSpacingBefore`. A line includes `paragraphSpacing` if
   and only if it ends with a `ParagraphBreak`.

### Horizontal placement

4. **Visible range:** The line range excluding any trailing line end and trailing white
   space.
5. **Alignment:** Positions the visible range horizontally within the room. Natural
   alignment resolves to left or right according to the paragraph's writing direction.
   Hanging white space extends past the trailing edge of the visible range.
6. **Justification:** Distributes unused room evenly across occurrences of `U+0020` and
   `U+00A0` within the visible range that follow its final tab. Justification applies to all
   lines in a wrapping mode except the final line of a paragraph, which falls back to
   natural alignment.
7. **Clipping:** Under `CPLineBreakByClipping`, glyphs starting at or past the trailing
   margin are assigned zero width, and the glyph intersecting the margin is clipped to the
   remaining width.
8. **Truncation:** Under truncating modes, an ellipsis (`U+2026`) replaces the minimal
   contiguous span of characters—at the start, middle, or end of the visible range—required
   for the visible range to fit within the room. Replaced characters remain in the line's
   glyph range with zero width. If the ellipsis itself exceeds the room, it is clipped.

### Rectangles

9. **Line fragment rectangle:** Spans the full width of the text container. Its top edge
   aligns with the bottom edge of the preceding line fragment, or `0` for the first line in
   a container.
10. **Used rectangle:** The sub-rectangle enclosing the rendered text plus
    `lineFragmentPadding` on both horizontal ends. It is always contained within the line
    fragment rectangle.
11. **Location:** The starting point of the text on the baseline, expressed relative to the
    origin of the line fragment rectangle.

### Empty lines

An empty paragraph consists solely of its `ParagraphBreak` separator and is placed using
the standard rules above.

The **extra line fragment** exists if and only if the text is empty or ends with a
line-terminating character (`ParagraphBreak`, `LineBreak`, or `ContainerBreak`), and the
final text container has not reached `maximumNumberOfLines`. It represents an empty glyph
range placed by the standard rules, styled using `attributesForExtraLineFragment`: the
attributes of text typed on that line. These are the owning `CPTextView`'s
`typingAttributes` while its insertion point is at the end of the text, and otherwise the
attributes of the final character.

It is the first line of a new, empty paragraph unless the preceding character is a
`LineBreak` or `ContainerBreak`, in which case it continues that character's paragraph and
has its paragraph style. An empty paragraph with a natural writing direction is
left-to-right.

## 6. Typesetter interface

### Message sequence

    layoutCharactersInRange:forLayoutManager:maximumNumberOfLineFragments:
        layoutParagraphAtPoint:                                for each paragraph
            beginParagraph
            beginLineWithGlyphAtIndex:                         for each line
            endLineWithGlyphRange:
                getLineFragmentRect:usedRect:…
                willSetLineFragmentRect:forGlyphRange:usedRect:baselineOffset:
                setLineFragmentRect:forGlyphRange:usedRect:baselineOffset:
                setLocation:withAdvancements:forStartOfGlyphRange:
            endParagraph

`layoutCharactersInRange:forLayoutManager:maximumNumberOfLineFragments:` expands the
requested range to whole paragraph boundaries, lays out those paragraphs, and returns the
character range actually laid out. The line fragment limit is checked after each
paragraph; layout stops early if the limit is reached or all text containers are filled.
When layout reaches the end of the text, the extra line fragment is laid out as part of
the pass.

`layoutGlyphsInLayoutManager:startingAtGlyphIndex:maxNumberOfLineFragments:nextGlyphIndex:`
is provided for AppKit compatibility and external callers; it lays out exactly the
specified number of line fragments, unless the text or the text containers end first. It
starts at a line-initial glyph index and writes the next unlaid glyph index to
`nextGlyphIndex`. `CPLayoutManager` itself invokes only
`layoutCharactersInRange:forLayoutManager:maximumNumberOfLineFragments:`. `CPTypesetter`
implements that method through the glyph-based one, so a direct subclass must implement only
the latter; its layout passes then always extend to the end of the text.

`endLineWithGlyphRange:` computes placement and commits the line fragment to the layout
manager. Its argument range must start at the glyph index passed to the matching
`beginLineWithGlyphAtIndex:`, end on a character boundary, contain at least one character,
and contain a line-terminating character only at its final position.

`getLineFragmentRect:usedRect:…` abbreviates two methods, distinguished by one argument.
The method with `forParagraphSeparatorGlyphRange:` is used for lines that contain only a
paragraph separator, and with an empty range for the extra line fragment; it determines the
height of the line and its spacing, then sends the other method. The method with
`forStartingGlyphAtIndex:` is used for every line, and queries the available room via
`CPTextContainer`'s `lineFragmentRectForProposedRect:atIndex:writingDirection:remainingRect:`.
The result determines only the rectangles: breaking and alignment use the width of the text
container.

To commit a line fragment, the typesetter first sends `setTextContainer:forGlyphRange:` to
the layout manager, which allocates the line record. It then sends itself
`setLineFragmentRect:forGlyphRange:usedRect:baselineOffset:` and
`setLocation:withAdvancements:forStartOfGlyphRange:`, which forward to the layout manager,
followed by `setNotShownAttribute:forGlyphRange:` for each character whose action is
`HorizontalTab` or `Whitespace`, and `setAttachmentSize:forGlyphRange:` for each attachment.
A hidden character divides the text of the line into separate DOM runs, since a browser
would otherwise draw the text after it without the gap. A committed line fragment replaces
every line fragment from its first character onward, including the extra line fragment.

The extra line fragment contains no glyphs. It is committed by
`setExtraLineFragmentRect:usedRect:textContainer:` instead, without
`willSetLineFragmentRect:…` or any message of the preceding paragraph.

### Delegate and subclass hooks

The default implementation of each hook queries the layout manager's delegate if the
delegate responds to the corresponding selector, and returns the default below otherwise. An
override in a subclass therefore takes precedence over the delegate, and includes the
delegate's answer by sending the message to `super`:

| `CPTypesetter` method | `CPLayoutManager` delegate selector (`layoutManager:…`) | Default behavior |
|---|---|---|
| `actionForControlCharacterAtIndex:` | `shouldUseAction:forControlCharacterAtIndex:` | Control action table in Section 3 |
| `boundingBoxForControlGlyphAtIndex:…` | `boundingBoxForControlGlyphAtIndex:…` | `CGRectMakeZero()` |
| `shouldBreakLineByWordBeforeCharacterAtIndex:` | Same selector | `YES` |
| `shouldBreakLineByHyphenatingBeforeCharacterAtIndex:` | Same selector | `YES` (queried only by a subclass that hyphenates) |
| `lineSpacingAfterGlyphAtIndex:…` | Same selector | `lineSpacing` |
| `paragraphSpacingBeforeGlyphAtIndex:…` | Same selector | `paragraphSpacingBefore` |
| `paragraphSpacingAfterGlyphAtIndex:…` | Same selector | `paragraphSpacing` |
| `willSetLineFragmentRect:…` | `shouldSetLineFragmentRect:…` | Rectangles and baseline offset unmodified |

For the extra line fragment, `lineSpacingAfterGlyphAtIndex:…` and
`paragraphSpacingBeforeGlyphAtIndex:…` receive the number of glyphs as the index, since no
glyph belongs to that line.

`shouldBreakLineByWordBeforeCharacterAtIndex:` is queried only if a line overflows, from the
last opportunity that fits backward until one is permitted. If none is, the line ends at the
last character that fits.

`shouldSetLineFragmentRect:…` receives copies of both rectangles and the baseline offset,
which the typesetter adopts only if the delegate returns `YES`.

Subclasses may additionally override
`textTabForGlyphLocation:writingDirection:maxLocation:`, `attributesForExtraLineFragment`,
and any method in the message sequence above.

During an active layout pass, `layoutManager`, `textContainers`, `currentTextContainer`,
`currentParagraphStyle`, `attributedString`, `paragraphGlyphRange`,
`paragraphSeparatorGlyphRange`, and their character-range equivalents reflect the active
layout context. Outside a layout pass, they evaluate to `nil` or empty ranges.

`usesFontLeading` and `typesetterBehavior` are properties of the layout manager, and
`lineFragmentPadding` is a property of the text container. The typesetter's methods of these
names forward to the objects of the active layout pass, since several layout managers can
share one typesetter. Outside a layout pass, the setters have no effect, and the getters
return `YES`, `CPTypesetterLatestBehavior`, and `0`.

### Invariant laws

1. **Partition:** Stored line fragments are contiguous, monotonically ordered, and
   non-empty, covering the exact range returned by the typesetter.
2. **Character integrity:** No line fragment boundary splits a composed character sequence
   or `CRLF` pair.
3. **Line termination:** Any character whose control action terminates a line appears
   exclusively as the final character of its line fragment.
4. **Fit:** The range of a wrapped line fits, as defined in Section 4.
5. **Greedy breaking:** A line wrapped at a break opportunity terminates at the last
   permitted opportunity whose range fits. This law binds `CPSimpleTypesetter` and may be
   relaxed by subclasses.
6. **Paragraph locality:** The lines of a paragraph depend exclusively on that paragraph's
   text and attributes, the room and line break mode of each line, whether a line is first
   in its container, and the return values of overridden or delegate methods (which must
   themselves depend only on their arguments and the enclosing paragraph). If external state
   affecting a hook changes, the application must explicitly invalidate layout.
7. **Vertical translation invariance:** Shifting a paragraph's vertical origin within a
   text container alters only the vertical positions of its line fragments, provided the
   paragraph does not cross a container boundary or hit `maximumNumberOfLines`.

`CPLayoutManager` enforces Law 1 unconditionally and raises an exception if a committed line
fragment is empty or does not start where the preceding one ends, ensuring the structural
precondition required for incremental line reuse.

## 7. Incremental layout and valid lines

### Invalidation state

`CPLayoutManager` caches the line fragments from the preceding layout pass, the length `n`
of the text at that pass, and two counters bounding the unchanged prefix and suffix:

- **`above`:** Count of unchanged UTF-16 code units from the start of the text.
- **`below`:** Count of unchanged UTF-16 code units from the end of the text.

Following a complete layout, both counters equal `n`. After each edit, let `r` be the range
of the replacement in the resulting text, and `m` the length of that text. The counters
become:

    above = min(above, r.location)
    below = min(below, m - maxRange(r))

Attribute-only invalidation, such as resizing an attachment without mutating text, applies
the exact same update. Multiple edits may accumulate before layout runs; no stored line
ranges require adjustment prior to layout.

### Incremental layout procedure

Let `m` be the length of the text at the time of layout, and let `u` denote the upper bound
of the last cached line fragment (`u < n` if the text containers filled before reaching the
end of the text).

1. The layout manager requests layout over `[v, min(m, m - below + 1))`, where `v` is the
   start of the paragraph containing the index `max(0, min(above, u) - 1)`. The request spans
   the dirty region plus one code unit of context on each side. Until the layout runs, the
   lines ending at or before `v` are the valid ones.
2. The typesetter expands this request to whole paragraph boundaries, lays out `[s, t)`, and
   returns `[s, t)`. The first newly computed line starts at the bottom edge of the last
   cached line ending at or before `s`. If the text containers fill before the end of the
   requested range, the layout ends there, since no subsequent line has room.
3. Cached line fragments ending at or before `s` are retained unmodified.
4. Cached line fragments starting at or after `t - (m - n)` in old coordinates are
   **retained** if the reuse condition below holds. Each retained fragment has its range
   shifted by `m - n` and its vertical origin shifted by `deltaY` (the bottom edge of the
   last new line minus the bottom edge of the last replaced line). The extra line fragment
   is retained and shifted identically.
5. If the reuse condition does not hold, the layout manager requests layout over `[t, m)`.
   Text containers that filled inside a paragraph leave `t` inside it; the typesetter then
   lays out that paragraph again, and its lines replace identical ones.

**Reuse condition:** The last newly computed line, the last replaced line, and the first
candidate retained line must all reside in the same `CPTextContainer`, and at least one of
the following must hold:

- `deltaY == 0` and the number of lines in that container is unchanged.
- That container has no `maximumNumberOfLines` limit and contains every candidate line and
  the extra line fragment, and is either the final text container or still tall enough for
  them after the shift by `deltaY`.

Any change to the `CPTextContainer` array, container geometry, active `CPTypesetter`, or
`usesFontLeading` invalidates the entire text and discards all cached lines. Setting or
removing a delegate that implements a hook of Section 6 also invalidates the entire text.

### Reentrancy and error handling during layout

- While layout is executing, previously cached lines before `s` and all lines committed so
  far are readable. Reentrant layout requests on the same `CPLayoutManager` are ignored.
- Invalidation requests arriving mid-layout are deferred and applied once the current pass
  completes. Both counters are reset when a pass begins, so such a request reduces the
  counters of the subsequent pass.
- Mutating `CPTextStorage` during an active layout pass is an error and raises an
  exception.
- If an exception is raised during layout, all cached lines are purged before the exception
  propagates, forcing a full layout on the next invalidation or edit.

### Extra line fragment invalidation

`CPTextView` invalidates the end of the text whenever the attributes of text typed on the
extra line fragment change: after a change of `typingAttributes`, and when the insertion
point reaches or leaves the end of the text.

## 8. Correctness properties

1. **Equivalence of retained and recomputed lines:** By construction, `s` is either `0` or a
   paragraph start strictly less than `above`. Because paragraph boundaries depend solely on
   the adjacent code units at `s - 1` and `s`—both of which lie in the unchanged prefix—`s`
   was also a paragraph start in the previous text. By symmetry, `t` (when `t < m`)
   corresponds to a paragraph start `t - (m - n)` in the previous text. Consequently, no
   cached line straddles `s` or `t - (m - n)`. Because paragraphs outside `[s, t)` are
   unchanged, Laws 6 and 7 together with the reuse condition guarantee that a full layout
   would produce identical line fragments: those before `s` in place, and those from `t`
   onward shifted vertically by `deltaY`.
2. **Incremental equivalence:** Follows immediately from Property 1 for retained lines and
   from phase determinism for newly computed lines in `[s, t)`.
3. **Termination:** Every line consumes at least one character, and every paragraph
   terminates at or before the end of the text. The total number of line fragments is
   bounded above by the length `m` (plus one for the optional extra line fragment).
4. **Cross-document reentrancy:** All per-pass state is encapsulated within a `Layout`
   instance. `CPSimpleTypesetter` swaps its active `Layout` reference on entry and restores
   it in a `finally` block. Because JavaScript executes synchronously to completion, nested
   layouts of distinct `CPLayoutManager` instances follow a strict call-stack discipline,
   allowing a delegate to safely trigger layout on another text view at any point.

**Asymptotic complexity:** An edit re-measures only paragraphs intersecting or immediately
adjacent to the modified range, requiring time proportional to the length of those
paragraphs. Retaining downstream lines requires zero measurement and `O(k)` coordinate
updates for `k` retained lines.

## 9. Extension points

The architecture accommodates the following capabilities without providing built-in
implementations. Each extension is isolated to specific phases:

| Extension | Affected components | Unaffected components |
|---|---|---|
| **Hyphenation** | Break opportunities (carrying a conditional hyphen whose advancement is included during line fitting and rendered at line end) | Backing text, line storage, retained lines |
| **Knuth–Plass / whole-paragraph breaking** | Range selection in an override of `layoutParagraphAtPoint:` | Break opportunities, placement, line storage, retained lines |
| **Line break strategies** | Break opportunities for `NSLineBreakStrategyHangulWordPriority`; range selection for `NSLineBreakStrategyPushOut` | Placement, line storage, retained lines |
| **Tightening before truncation** | Glyph advancements in Section 5, Rule 8 | Analysis, breaking, retained lines |
| **Bidirectional / right-to-left text** | Visual glyph ordering within a line (computing glyph x-offsets from advancements in `_CPLineFragment`; swapping left/right tab stop semantics in Section 3, Rule 8) | Breaking, which operates in logical character order |
| **Non-rectangular containers and text blocks** | Available room via `lineFragmentRectForProposedRect:atIndex:writingDirection:remainingRect:` (potentially yielding multiple fragments per line) | Analysis, retained lines |
| **Multi-page and multi-column pagination** | Target container selection per line and the container predicate in the Section 7 reuse condition | Analysis, breaking |

Treating the paragraph as the unit of layout is essential for whole-paragraph breaking,
where editing the final word of a paragraph can alter break choices on its first line.

Subclasses implementing whole-paragraph breaking obtain candidate opportunities via
`lineBreakBeforeIndex:withinRange:` and require exact substring widths. Note that while
AppKit exposes `-[NSAttributedString size]`, `CPAttributedString` does not currently
provide an equivalent public method.

Optical margin alignment (protrusion) and glyph expansion modify glyph advancements passed
to `setLocation:withAdvancements:forStartOfGlyphRange:`. Because browsers render each DOM
span with uniform `letter-spacing` and `word-spacing`, `_CPLineFragment` must split DOM
runs wherever the delta between stored and measured advancements changes.

## 10. Relationship to AppKit

AppKit defines the target API and behavioral specification. Departures are permitted only
where the browser rendering environment cannot reproduce canonical AppKit semantics. Where
Apple's headers are silent, the rationale for each decision is stated below.

### Behavior specified by Apple's headers

| Specification | Reference header |
|---|---|
| Control character actions | `NSLayoutManager.h` (`NSControlCharacterAction`) |
| `U+000C`, `U+2028`, and `U+2029` as form feed, line separator, and paragraph separator | `NSText.h` |
| Paragraph boundaries and separator ranges | `NSString.h` (`getParagraphStart:end:contentsEnd:forRange:`) |
| Tab stops sorted by location; 12 default left stops at 28-point intervals; `defaultTabInterval` defaulting to `0` | `NSParagraphStyle.h` |
| Tab stop column terminators | `NSParagraphStyle.h` (`NSTextTab`) |
| Attachment bounds (`bounds`, falling back to image size when `bounds` is empty) | `NSTextAttachment.h` |
| Return semantics of `lineBreakBeforeIndex:withinRange:` | `NSAttributedString.h` |
| Indents, line height constraints, spacing, and line break modes | `NSParagraphStyle.h` |
| Omission of `paragraphSpacingBefore` on the first line of a text container | `NSParagraphStyle.h` (`paragraphSpacingBefore`) |
| Override of `lineBreakMode` on the final line of a text container | `NSTextContainer.h` (`lineBreakMode`) |
| Inclusion of `lineSpacing` in both rectangles vs. paragraph spacing in line fragment rectangle only | `NSTypesetter.h` (`getLineFragmentRect:usedRect:remainingRect:…`) |
| Natural alignment of the last line of a justified paragraph | `NSText.h` |
| Conditions for generating the extra line fragment | `NSLayoutManager.h` (`setExtraLineFragmentRect:usedRect:textContainer:`) |
| Attributes of the extra line fragment | `NSTypesetter.h` (`attributesForExtraLineFragment`) |
| Typesetter message sequence and subclass override points | `NSTypesetter.h`, `NSLayoutManager.h` |

### Behavior unspecified in Apple's headers

| Decision | Rationale |
|---|---|
| Break opportunities governed by UAX #14 | Provides a formal specification with an official conformance test suite |
| Hanging trailing white space | Trailing spaces separate words without consuming room; otherwise a word fitting the exact container width would wrap unnecessarily |
| Container `CPLineBreakByWordWrapping` preserves paragraph break mode | `CPLineBreakByWordWrapping` is the default container mode and would otherwise nullify paragraph-level modes on the last line |
| Font leading included in depth | Keeps the distance from the top edge of a line to its baseline independent of `usesFontLeading` |
| Line height adjustments modify space above the baseline | Preserves uniform baseline-to-baseline rhythm across lines of equal height and depth |
| Justification expands `U+0020` and `U+00A0` | Matches browser `word-spacing` expansion behavior |
| Justification applies only after the final tab on a line | Tab stops anchor horizontal coordinates for preceding and subsequent text |
| Extra line fragment uses `typingAttributes` only while the insertion point is at the end of the text | `NSTypesetter.h` uses them "if possible"; elsewhere they describe text typed on another line, and the height of the text would change with each movement of the insertion point |
| Whole-paragraph layout granularity | Required for incremental correctness (Section 8) and whole-paragraph breaking (Section 9) |
| Exceptions on non-contiguous lines or mid-layout text mutation | Enforces preconditions required by Section 8 |

### Legacy compatibility methods

`typesetterBehavior`, `defaultTypesetterBehavior`, and `sharedSystemTypesetterForBehavior:`
historically selected legacy macOS layout behavior. Cappuccino implements a single modern
layout model regardless of the behavior constant supplied.

### Omitted AppKit APIs

| Omitted API | Reason |
|---|---|
| `getGlyphsInRange:…`, `substituteGlyphsInRange:withGlyphs:`, `insertGlyph:…`, `deleteGlyphsInRange:`, `setHardInvalidation:forGlyphRange:`, `printingAdjustmentInLayoutManager:…` | Browser DOM/Canvas APIs do not expose underlying font glyph tables or glyph-level substitution |
| `substituteFontForFont:` | Browser environments do not distinguish screen fonts from printer fonts |
| `hyphenationFactor`, `usesDefaultHyphenation`, `hyphenationFactorForGlyphAtIndex:`, `hyphenCharacterForGlyphAtIndex:`, `lineBreakByHyphenatingBeforeIndex:withinRange:` | Deferred to Hyphenation extension (Section 9) |
| `bidiProcessingEnabled`, `setBidiLevels:forGlyphRange:` | Deferred to Bidirectional text extension (Section 9) |
| `lineBreakStrategy` | Deferred to Line break strategies extension (Section 9) |
| `allowsDefaultTighteningForTruncation`, `tighteningFactorForTruncation` | Deferred to Tightening extension (Section 9) |
| `textBlocks`, `setLayoutRect:forTextBlock:glyphRange:` | Deferred to Text blocks extension (Section 9) |
| `setDrawsOutsideLineFragment:forGlyphRange:` | Text is not clipped to its line fragment rectangle |
| `setAttributedString:`, `setParagraphGlyphRange:separatorGlyphRange:` | The layout pass determines both values from the layout manager's text |

All other public `NSTypesetter` methods are implemented.

## 11. Browser environment constraints

- **Asynchronous web font loading:** String width measurements reflect the currently active
  fallback font until web fonts finish loading. `CPLayoutManager` must be invalidated once
  applicable `@font-face` resources resolve.
- **Font metrics:** CSS `line-height: normal` includes font leading, whereas Canvas
  `TextMetrics` reports raw ascent and depth excluding leading.
- **Dictionary-based word segmentation:** `Intl.Segmenter` provides word boundary detection
  for scripts in Unicode class `SA` (e.g., Thai). In environments lacking `Intl.Segmenter`,
  `SA` runs break only at explicit spaces.
- **Absence of native break-opportunity APIs:** Web platform APIs expose no function for
  querying UAX #14 break opportunities directly.
- **Wrapping divergence in `CPCell`:** The browser wraps the text of a `CPCell` and applies
  its own UAX #14 tailorings; identical strings may therefore wrap differently in a `CPCell`
  than in a `CPTextView`.

## 12. Verification suite

1. **UAX #14 conformance:** Pass all test vectors in the official Unicode `LineBreakTest.txt`
   for the untailored baseline, plus dedicated unit tests for every choice in Section 3 that
   differs from the UAX #14 default.
2. **Exhaustive small-alphabet breaking:** Verify Laws 1–5 exhaustively across all strings
   up to a bounded length over the alphabet `{letter, space, tab, hyphen, attachment,
   U+000A, U+000D}` for rooms of 0 to 4 letter widths.
3. **Placement rules:** Verify every rule in Section 5 using synthetic line ranges,
   including non-greedy ranges that `CPSimpleTypesetter` would not produce.
4. **Incremental layout equivalence:** For every string in a bounded corpus, every single
   range replacement from that corpus, and every pair of sequential replacements prior to
   layout, verify that incremental layout produces line fragments identical to a fresh
   full-text layout.
5. **Delegate and subclass protocol:** Verify argument values, return-value handling, and
   cross-document reentrancy for every delegate and subclass hook in Section 6.
6. **Integration suite:** Verify wrapping, tab alignment, line separators, and empty lines
   in Cappuccino's test application `Tests/Manual/TextEditor`. These tests are decisive: if
   one contradicts this specification, the specification is corrected first.

## 13. Open questions

Apple's public headers leave the following edge cases unspecified:

- Default control character actions for `U+000B`, `U+000C`, and `U+0085`.
- Whether a line terminated by `U+2028` (Line Separator) is justified; `NSText.h` explicitly
  exempts only the final line of a paragraph.
- Whether a trailing tab at the end of a non-left-aligned line contributes to its aligned
  width.
- Behavior of a tab beyond the final explicit tab stop when `defaultTabInterval == 0`. This
  specification extends the tab to the trailing margin so that subsequent text wraps to the
  start of the next line.
- Whether the insertion point may be placed between the `U+000D` and `U+000A` code units of
  a `CRLF` sequence.
- The reference origin of `baselineOffset`. This specification defines `baselineOffset` as
  the downward distance from the top edge of the line fragment rectangle to the baseline.
