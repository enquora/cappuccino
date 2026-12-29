# Cappuccino Text Subsystem: Input Manager Architecture Specification

Created by David Richardson on 2026-12-28.
Copyright David Richardson 2026.

## 1. Core decision

The input manager is a **Harel statechart**, executed in **run-to-completion** steps by a
**kernel** that contains nothing about text, responders or browsers. The statechart is data
given to the kernel. The **browser adapter** translates the events of the browser and acts
on the browser. The **AppKit boundary** exchanges events and messages with the text view
and the application.

There is one statechart for the application. Its concerns are orthogonal regions of a
single configuration, not machines of their own. Every region receives every event, and
the transitions of all regions belong to the same step. A preemption is therefore stated
once in each region that it concerns, not once for each combination of states, and an
invariant can span any number of regions.

### Alternatives rejected

- **Parser:** it assumes a closed grammar over a stream that only grows and has a
  defined end. Composed text changes in place, can be canceled, and can replace text
  that is already finished.
- **Flat FSM:** independent dimensions multiply its states, and each preemption is
  repeated in many places.
- **Cooperating FSMs:** an invariant that spans two machines can be stated in neither.

JavaScript never interrupts a step. The only possible re-entrancy is an event raised by
one of the input manager's own effects.

## 2. Layers

| Layer | Language | Depends on |
|---|---|---|
| 1. Kernel | JavaScript | Nothing |
| 2. Statechart | JavaScript | Kernel |
| 3. AppKit boundary | Objective-J | Events and effects of the statechart |
| 4. Browser adapter | JavaScript | Events and effects of the statechart |

Objective-J is used only where the input manager exchanges messages with AppKit objects.
Everything else consists of values and functions, in `.js` files that the Objective-J
compiler does not process.

**The text view** is `CPTextView`, or any other view that adopts the protocol
`CPTextInputClient`.

## 3. Kernel

### Definitions

1. A **configuration** contains one state for each region. A state has a name and can have
   data.
2. A **response** is what one region does with an event in a configuration. It is one of
   the following:
   - A **transition** gives a new state of the region, a list of internal events and a list
     of effects. Each of the three can be absent. A transition is a function without side
     effects: its result depends only on the configuration and the event.
   - **Ignore:** the region does nothing.
   - **Impossible:** the event is an error.
3. A **step** takes a configuration and an event. All regions respond to the event in this
   configuration, and their new states form the next one. The internal events that they
   have raised are then taken in the same way, in the order in which they were raised. The
   step gives the last configuration and all effects. The effects for one event follow the
   order in which the statechart lists the regions. A step that contains an error gives
   nothing.
4. To **handle** an event, the kernel takes the step, keeps the new configuration and then
   performs the effects. The result of an effect is an event and is handled next.

The first three are values and functions. Only the fourth changes anything.

An event comes from outside, is internal, or is the result of an effect. An effect is a
**browser effect** or a **message**. A browser effect carries values, asks for nothing, and
has a result only if it fails. A message is sent to AppKit or, in the case of `Replay` in
section 4.1, to the statechart itself. It always has one result.

### Laws

1. **Completeness.** Every region has exactly one response to every event in every state.
   Each result of a message, and the failure of each browser effect, is an event of its
   own, so this law applies to each of them. If a response depends on guards, they are
   tried in their order, and the first that holds decides. Every set of guarded responses
   ends with an unguarded one and contains no other. A statechart is ambiguous if it
   contains two sets for the same region, state and event. An incomplete or ambiguous
   statechart cannot be created.
2. **Single source of state.** State exists only in the configuration, and only a step
   replaces the configuration. States, events and effects are plain JavaScript objects with
   a name. Any other value in their place is an error. The kernel copies the arrays and
   plain objects that they contain, including frozen ones, and the copies cannot be
   changed. Their data can contain instances of a class, which are not copied and are
   compared by identity.
3. **Configuration before effects.** No effect is performed until the step has ended and
   the kernel has kept its configuration. An event raised during an effect is handled at
   once, in complete steps.
4. **One message for each step.** A step performs its browser effects first and ends with
   at most one message. A second message in the same step is an error.
5. **One result for each message:** `Completed`, with any value returned, `Rejected` or
   `Failed`. The result is an event and names its message. The statechart defines when a
   message is valid. The kernel checks this immediately before sending. An invalid
   message is not sent, and its result is `Rejected`.
6. **Synchronous completion.** All steps are finished before the call that delivered the
   event returns.
7. **Failures.** An exception in any effect gives the result `Failed`, and the remaining
   effects of that step are not performed. `Failed` names the effect, the browser effects
   that were not performed and, if there is one, the message that was not sent because of
   it. The first exception propagates when all steps are finished. Any others are
   reported.
8. **No clock.** The kernel has no concept of time.
9. **Termination of a step.** The statechart lists the internal events in an order. A
   transition can raise only internal events that come later in it than the event that it
   takes. Events from outside and results come before all internal events. Every step
   therefore ends.
10. **Errors in a step.** Reaching "impossible", a second message, a violation of law 2 or 9
    and an exception in a transition are errors. They are found before any effect of the
    step is performed. The step is discarded: the configuration does not change, and none
    of its effects is performed. The error propagates in the same way as an exception in an
    effect.
11. **No unnecessary work.** A region does no work for an event that it ignores in its
    state. A copy is not copied again.

### Correctness

1. **Invariants hold between all steps.** An invariant that holds in the initial
   configuration and is preserved by every step holds in every configuration, whatever the
   order of the events. Nothing but a step changes the configuration, and two steps never
   overlap: a transition cannot deliver an event, and the kernel keeps the configuration of
   a step before it performs the effects.
2. **Every step ends.** By law 9, an internal event raises only events that come later in a
   finite list, and each response raises a finite number of them.
3. **Every chain of steps ends.** The result of an effect begins another step, so this does
   not follow from the laws of the kernel. The statechart must provide a quantity that each
   step of a chain decreases and that cannot decrease without end. An event raised during an
   effect begins a chain of its own. The number of such events depends on the browser and
   the application.

### Tests of every reachable configuration

One test procedure visits every reachable configuration of a statechart, with its data
bounded. For each effect it is given the results that the effect can have and the events
that can arise during it, and it tries all of them. It reports violated invariants, errors
in a step, data that this specification does not list for a state, event or effect, and
calls that do not return within a given number of steps. It stops such a call through a
region of its own, which it adds to the statechart and which causes an error at the limit.
The number of calls is also limited. If this limit is reached, the test is incomplete and
fails.

## 4. Statechart

The statechart has nine orthogonal regions, in this order: `ClipboardAccess`,
`Preparation`, `Keyboard`, `InputContext`, `KeyClaim`, `Composition`, `KeyBinding`,
`Paste` and `PasteContents`.

An event from the browser adapter or the AppKit boundary is taken by `ClipboardAccess`,
which passes it on to `Preparation`, which passes it on to the other seven regions. A
region passes an event on by raising it as an internal event in the same step. Results of
effects are not passed on in this way: all regions receive them directly.

**Refused and reported** means `ReportRefusal`, together with `PreventDefault` if the event
has a default action that can be prevented. **Ignored** means that nothing changes and
nothing is reported.

A decision or a report that depends on the result of a message is issued in the step that
takes the result, not in the step that sends the message. By law 6, that step is finished
before the adapter returns from the browser's event, so the browser has not yet acted.

### 4.1 The region `ClipboardAccess`

| State | Behavior |
|---|---|
| `Handling` | Every event is passed on |
| `Waiting(action, session, held, replaying)` | The browser is asking the user for access to the clipboard, because of the paste action in `action`. Input is held in order, as described below. `ContextChanged` marks everything that is held as refused, except events of the pointer, `KeyRelease` and `ModifierChanged`. Marked input keeps its place, because the text or the `paste` event of a marked key can still arrive; it never reaches the application |
| `Draining(held)` | Access has been decided, and a `Replay` has not returned. The result of `Replay` sends the next held event. When none is left, the region returns to `Handling`. New input is held behind the rest. A change of context does not affect the held input. If access is needed again, the region returns to `Waiting` |

When `Preparation` passes on an unmarked `PasteRequested` while `PasteContents` is
`Unavailable`, the state of the region decides:

| State | Result |
|---|---|
| `Handling`, `Draining` | The region changes to `Waiting` and performs `ReadClipboard`. From `Draining` it keeps the held input, and `replaying` is `YES` |
| `Waiting` | The event is held behind the rest. This happens if a second paste is requested while `Preparation` holds the first |

- **No second `ReadClipboard`:** it is performed only on the change to `Waiting`, and only
  its answer or its failure ends `Waiting`. At most one is therefore unanswered.
- **No starvation:** new input is held only behind the rest, and the region returns from
  `Draining` to `Waiting` only during a `Replay`. A held event has already been removed from
  `held` when its `Replay` begins, so the held input has then advanced by one event. During
  the `Replay` of `PasteAnswered`, access is needed again only if the text view requests a
  paste while it carries out `unmarkText`, because a request during the paste itself is
  carried out at once. Each such request delays the held input by one answer.

| Event while the region is `Waiting` or `Draining` | Result |
|---|---|
| `KeyPress`, `KeyTaken`, `PasteKey`, `KeyRelease`, `ModifierChanged`, `PointerPress`, `PointerDrag`, `PointerRelease`, `Command`, `Paste`, and `Text` without a range | Held |
| `PasteRequested` in `Waiting`, while `PasteContents` is `Unavailable` | Held |
| Command-C, Command-X or their equivalents, `Copy`, `Cut` | Refused and reported, because the browser requires the data at once |
| `CompositionStart`, `Recompose`, and `Text` with a range | Refused and reported, because they refer to the text of the hidden element, which lacks the held input. `CompositionStart` also causes `EndComposition` |
| Any other | Passed on at once, including `ContextChanged`, `KeyboardLost` and `KeyboardRegained`. In `Draining` this includes `PasteRequested`, so that a paste requested by a held key precedes the input behind that key |

| Held event | Decision on its arrival |
|---|---|
| A key press that types text, while the context is active | `AllowDefault`. Its text is held after it |
| `KeyTaken` | `AllowDefault` |
| `PasteKey` | `AllowDefault`. The data of its `paste` event is read when the event arrives, and the event is held after the key |
| Any other | `PreventDefault` |

`ClipboardRead(contents)` and `ClipboardRefused` decide the access. In any state except
`Waiting` they are impossible. `ClipboardRead` puts `PasteAnswered(contents, action,
session)` before the held input. `ClipboardRefused` is reported, and nothing is pasted. A
`Failed` for `ReadClipboard` has the same effect as `ClipboardRefused`.

`Replay` is a message to the statechart itself, without a session. It delivers a
held event again, with its mark and with the decision taken on its arrival, and the region
passes it on at once. By laws 3 and 6, all steps that the event causes, including the
cleanup, are finished when `Replay` returns. Its result is therefore the event that allows
the next one. The transition that sends `Replay` removes the event from `held`.

`replaying` is `YES` while a `Replay` has not returned. When access is decided:

- If `replaying` is `YES`, the region changes to `Draining` and sends nothing. The result
  of that `Replay` sends the first held event.
- Otherwise, if input is held, the region changes to `Draining` and sends the first held
  event.
- Otherwise, the region returns to `Handling`.

A result of `Replay` that arrives in `Waiting` sets `replaying` to `NO`. In `Handling` it
is impossible.

`Failed` has the same effect as `Completed`: the remaining input is still passed on. The
cleanup has already taken place within the `Replay`. If it has suspended the context, the
next held key or press of the pointer activates it, like any other. `Rejected` is
impossible, because `Replay` is always valid.

For an event that carries the decision taken on its arrival, neither `AllowDefault` nor
`PreventDefault` is issued again. If the decision would now be `AllowDefault`, because
nothing in the application handles the event, it is reported as refused.

### 4.2 The region `Preparation`

Some events require another message before their own: a suspended context is activated
before a key press is sent, and a composition is ended before other text is inserted. By
law 4, the two messages belong to different steps. `Preparation` holds the event from the
first step to the second.

| State | Behavior |
|---|---|
| `Ready` | An event that needs no preparation is passed on. For any other, the preparation begins, and the region changes to `Holding(event)` |
| `Holding(event)` | The preparation has not ended. Events that arise during it are passed on; none of them needs a preparation, and one that did would be impossible. When the preparation ends, whether or not it has succeeded, the held event is passed on, and the region returns to `Ready` |

A marked event needs no preparation. For any other, the first row that applies decides:

| Condition | Events | Preparation |
|---|---|---|
| The context is suspended, and its window has the keyboard | `KeyPress`, `KeyTaken`, `PasteKey`, `PointerPress` | The context is activated |
| A composition exists | `Text`, `Command` and `Recompose` from the window of the context; `ContextChanged` to another context; `Paste` and `PasteAnswered`, unless they will be refused; `PasteRequested` while `PasteContents` is `Unavailable`; `ChordBegan`; `Claim`, if it causes `insertText:` | `Composition` becomes `None`, with `EndComposition` and `unmarkText` |

`PasteRequested`, `Paste`, `Copy` and `Cut` need no activation, because their messages go to
the application and not to the text view.

The messages of a preparation, including those of its cleanup, are marked as such. The
preparation ends with the first result that the cleanup in section 4.3 does not follow with
another of these messages. This includes the failure of a browser effect, such as
`TakeFocus`, because of which the comparison is not sent.

### 4.3 The other regions

| Region | States | Meaning |
|---|---|---|
| **Keyboard** | `Absent` ↔ `Present(window)` | The browser window that has the keyboard. `KeyboardRegained(window)` changes the state to `Present` with that window. `KeyboardLost(window)` changes it to `Absent`, unless another window has the keyboard |
| **InputContext** | `NoContext`, `ContextNative(session)`, `ContextSuspended(session)`, `ContextActivating(session)`, `ContextActive(session)` | Follows the current input context: that of the first responder in the key window, if it is an editable text view or a native field. The AppKit boundary creates a session for each new context, including that of a native field, because a transition cannot create an object with an identity. The session names its view and its window, is compared by identity, and ends only when the context changes |
| **KeyClaim** | `Unclaimed`, `Offered(key, session)`, `Claimed(key, session)`, `Declined(key)` | `Offered`: a key press has been sent to the application, and the message has not returned. `Claimed`: a context has claimed the key as text, and the browser is about to deliver that text. `Declined`: the application did not claim a key whose text the browser may still deliver, or the key is marked as refused; text delivered for it is refused and reported |
| **Composition** | `None`, `Announced(range)`, `Composing(text, selection, replacementRange)` | `Composing`: the browser is composing text. On a Mac this includes dead keys. Clauses are data, if a browser reports them. `Announced`: the browser is about to compose the text in this range again |
| **KeyBinding** | `Direct` ↔ `ChordPending(prefix)` | `ChordPending`: a key binding of several strokes has begun |
| **Paste** | `Idle` ↔ `PasteAwaited(presses)` | The Command-V presses whose `paste` event has not arrived, in order, each with its key, its session and its mark |
| **PasteContents** | `Unavailable` ↔ `Available(contents)` | `Available`: the message of a paste has not returned. The general pasteboard has the contents of the clipboard, and a paste action sent by the application is carried out at once |

`ContextNative` is the context of a field that keeps a visible `<input>` or `<textarea>`,
such as a password field. The browser carries out the typing there. Whatever the
application does not handle is left to it.

At the start, every region is in the state that is named first in the table, or in
`Handling` and `Ready`.

There is one hidden element in the document of each platform window. An effect on the
element acts on that of the session's window. `EndComposition` for a refused
`CompositionStart` acts on the element from which the event came. `AllowDefault` and
`PreventDefault` name the event that they decide, and depend on no window.

#### Context

| Event | State | Result |
|---|---|---|
| `ContextChanged` to the same context | Any | Ignored |
| `ContextChanged` to no context | Any | `NoContext`. `ReleaseFocus`, if the previous context was that of a text view |
| `ContextChanged` to a native field | Any | `ContextNative` with the session of the event |
| `ContextChanged` to a text view | Any | The session is that of the event. If its window has the keyboard, the context is activated. Otherwise it is suspended |
| `KeyboardRegained(window)` | `ContextSuspended` | If the window is that of the session, the context is activated |
| `KeyboardRegained(window)` | `ContextActivating`, `ContextActive` | If the window is not that of the session, the context is suspended |
| `KeyboardLost(window)` | `ContextActivating`, `ContextActive` | If the window is that of the session, the context is suspended |
| `TextViewChanged` | `ContextActive` | The comparison |
| `ElementLostFocus` | `ContextActive` | `TakeFocus`, if the element is that of the session |
| `ElementChanged` | `ContextActive`, without a composition | `ReportRefusal` and the comparison, if the element is that of the session |

These events are ignored in all other states.

- **Activation:** the state becomes `ContextActivating`, with `TakeFocus` and the
  comparison. `Completed` for the comparison changes it to `ContextActive`. `Failed`
  suspends the context.
- **Suspension:** the state becomes `ContextSuspended`, and the internal event
  `ContextSuspended` is raised. A composition then ends with `unmarkText`, and a chord
  ends.
- No browser effect on the hidden element is attempted while the context is suspended,
  except `EndComposition` for a refused `CompositionStart`. Effects that do not act on the
  element are still issued. Messages to the text view are not affected; they are valid until
  the session ends.
- After a failure, the next key press, press of the pointer, or change of focus or context
  activates the context. Each such event causes one attempt at most.

#### Keys

| Event | Result |
|---|---|
| `KeyPress` | `Offered`, and the event is sent to the application. A chord ends, and the message carries its prefix. If the event is marked, it is refused and reported; the state is `Declined` if the decision on its arrival was `AllowDefault`, and otherwise `Unclaimed` |
| `KeyTaken` | `Claimed` and `AllowDefault`, if the context is active or native. If the context is suspended or the event is marked, it is refused and reported, and the state is `Declined`. The application does not see the key. Without a context there is no element in which an input method could compose, and the event is treated as a `KeyPress` |
| `PasteKey` | `Unclaimed` and `AllowDefault`. The press is recorded in `Paste` with its session and its mark |
| `KeyRelease` | Sent to the application. The state becomes `Unclaimed`, if the key is the one that it names |
| `PointerPress` | `Unclaimed`, and the event is sent to the application |
| `ModifierChanged`, `PointerDrag`, `PointerRelease` | Sent to the application |

`KeyPress`, `KeyTaken`, `PasteKey`, `PointerPress`, `KeyboardLost`, `CompositionStart` and a
change of context end a chord. A key that does not continue the chord is interpreted on its
own.

| When `Claim(event, context)` arrives | Result |
|---|---|
| The claim comes from the current context, and the key is `Offered` with the current session. The context is active or native, and the decision on the arrival of the key was not `PreventDefault` | `Claimed` |
| The claim comes from the current context, which is that of a text view, and the event has characters | The browser will not deliver the text of this event. `insertText:` is sent with its characters |
| Any other | Refused and reported |

`ChordBegan(prefix)` changes `KeyBinding` to `ChordPending`, if a key is `Offered` and the
context is active or native. Otherwise it is ignored.

| Result of the message of a `KeyPress` | Decision | `KeyClaim` |
|---|---|---|
| `Completed`, and the key is `Claimed` | `AllowDefault` | Unchanged |
| `Completed` with `handled` `NO`, and the key has Command or Control or is a function key | `AllowDefault` | `Unclaimed`, or `Declined` if the event was held with `AllowDefault` |
| Any other | `PreventDefault`, so that a key such as Delete does not leave the page | As above |

After an event of the pointer, the decision is `PreventDefault` if `handled` is `YES`, and
otherwise `AllowDefault`. After `KeyRelease` and `ModifierChanged` it is `AllowDefault`.

#### Text and compositions

`Text` is sent as `insertText:replacementRange:`, and `Command` as `doCommandBySelector:`,
always with `PreventDefault`. The first row that applies decides:

| Condition | Result |
|---|---|
| The event is marked, or the state is `Declined` | Refused and reported |
| The state is `Claimed`, and the session of the claim has ended or is that of a native field | Refused and reported |
| The state is `Claimed` | Sent with the session of the claim |
| The context is active, and the event comes from its window | Sent with the current session |
| Any other | Refused and reported |

| Event | While composing | Otherwise |
|---|---|---|
| `Recompose(range)` | The composition is ended first | `Announced(range)` with `PreventDefault`, if the context is active and the event comes from its window. Otherwise refused and reported |
| `CompositionStart`, if the context is active, the event comes from its window, and the key is neither `Declined` nor claimed for an ended session | The old composition has ended without a `compositionend`. The new one begins. `unmarkText` is sent without `EndComposition`, which would end the new composition | `Composing` with the announced range, if there is one |
| Any other `CompositionStart` | Refused and reported, with `EndComposition` for the element of its own window. If that is the window of the context, the case is impossible | Refused and reported, with `EndComposition` |
| `CompositionText(text, selection)` | `setMarkedText:selectedRange:replacementRange:` | It belongs to a composition that has ended. Refused and reported. The comparison follows, if the context is active |
| `CompositionSelection(selection)` | `setMarkedText:selectedRange:replacementRange:` with the same text | Ignored |
| `CompositionEnd(text)` | `None`, and `insertText:` with the final text, which can be empty | As for `CompositionText` |
| `CompositionDiscarded` | `None` with `EndComposition` and the comparison | Ignored |

`Announced` ends with the next event that is passed on, except `CompositionSelection`.

#### Paste and copy

| When a `paste` event arrives | Result |
|---|---|
| The event is marked, or the oldest press is marked or belongs to an ended session | The oldest press, if any, is removed. The paste is refused and reported |
| A valid press is recorded | The oldest is removed, and its key is sent with its session |
| No press is recorded | `paste:` is sent to the application without a session |

| Event | Result |
|---|---|
| `PasteAnswered(contents, action, session)` | If the session has ended, it is refused and reported. Otherwise its action is sent to the application |
| `PasteRequested(action, session)` | If it is marked, it is refused and reported. Otherwise, if `PasteContents` is `Available`, its action is sent at once. Otherwise `ClipboardAccess` responds |
| `Copy`, `Cut` | `copy:` or `cut:` is sent to the application |
| `PasteboardChanged` | `WriteClipboard` |

`PasteContents` is `Available` from the sending of the key or action of a `paste` event or
of `PasteAnswered` until its result.

| Result of the message | For `Paste` and `PasteAnswered` | For `Copy` and `Cut` |
|---|---|---|
| `Completed` with `handled` `YES` | `PreventDefault` | `PreventDefault` |
| `Completed` with `handled` `NO` | `AllowDefault` for a `Paste` that was not held, if the context is native; the browser then pastes into the field. Otherwise refused and reported | `AllowDefault`, if the context is not that of a text view. Otherwise `PreventDefault` |
| `Failed`, `Rejected` | Refused and reported | `PreventDefault` |

`PasteAnswered` has no default action, so no decision is issued for it.

A press whose `paste` event never arrives remains recorded. The next `paste` event is then
taken for its own: it sends the key, or it is refused and reported if the session has ended.

#### Cleanup

| Event | Configuration | Browser effects | Message |
|---|---|---|---|
| `Completed` for `insertText:` or `setMarkedText:` | Unchanged | None | The comparison |
| `Failed` for any message except `unmarkText`, the comparison, the query and `Replay` | `Composition` becomes `None` | `EndComposition`, if there was a composition | `unmarkText`, if there was a composition. Otherwise the comparison |
| `Completed` for the comparison: marked text and composition agree | Unchanged | `RestoreElement`, if there is no composition. `PositionElement` | None |
| `Completed` for the comparison: they differ | `Composition` becomes `None` | `EndComposition`, if there was a composition | `unmarkText` |
| `Failed` for the comparison | The context is suspended, and `Composition` becomes `None` | None | `unmarkText` |
| Any result of `unmarkText` | Unchanged | None | The query |
| `Completed` for the query | Unchanged | `RestoreElement`, if there is no composition. `PositionElement` | None |
| `Failed` for the query | The context is suspended | None | `unmarkText`, if there was a composition |
| `Failed` for a browser effect on the element | The context is suspended, if it was active or being activated | Of the effects that were not performed, those that do not act on the element. The others are discarded | `unmarkText`, if there was a composition. Otherwise the message that was not sent, unless it is the comparison or the query |
| `Failed` for `WriteClipboard` | Unchanged | None | None |
| `Rejected` for `insertText:`, `setMarkedText:` or `doCommandBySelector:` | Unchanged | `ReportRefusal` | None |

The query asks for the text and the selection of the text view. The comparison is a query
that also asks for its marked text. They agree if the marked text is the text of the
composition, or if both are empty. The query that follows `unmarkText` is not compared
again.

Activation sends the comparison while the state is `ContextActivating`. In every other case
the comparison and the query are sent only in `ContextActive`; in any other state the step
ends without a message where the table names one of them. `TextViewChanged` and
`ElementChanged` are ignored in `ContextActivating`, because the activation itself gives the
element the current text and selection of the text view.

If the session has ended, the cleanup stops, because the element then belongs to the next
context. The cleanup always ends: the comparison leads at most to `unmarkText`,
`unmarkText` leads only to the query, and `Completed` for the query leads to no message.
`Failed` for the comparison or the query suspends the context, and after that no message
follows `unmarkText`.

### 4.4 Trace

Every event that the browser adapter or the AppKit boundary can raise, in every state of
`InputContext`, while `ClipboardAccess` is `Handling`. `ContextActivating` exists only until
the result of the comparison that activates the context. In that state `KeyboardLost` and
`KeyboardRegained` have the same result as in `ContextActive`, and every other event has
the same result as in `ContextSuspended`, without an activation. "Reported" stands for
"refused and reported". Marked events arise only from `Replay`; section 4.3 gives their
results.

| Event | `NoContext` | `ContextNative` | `ContextActive` | `ContextActive`, composing | `ContextSuspended` |
|---|---|---|---|---|---|
| `KeyPress` | Sent to the application | Sent; if the field claims it, left to the browser | Sent; if claimed, its text follows | Sent; the composition continues | Activation, then sent |
| `KeyTaken` | Sent to the application | Claimed | Claimed | Claimed | Activation, then as active; reported if the context remains suspended |
| `PasteKey` | Recorded | Recorded | Recorded | Recorded | Activation, then recorded |
| `KeyRelease`, `ModifierChanged`, `PointerDrag`, `PointerRelease` | Sent | Sent | Sent | Sent | Sent |
| `PointerPress` | Sent | Sent | Sent | Sent | Activation, then sent |
| `Text` | Reported | Reported | `insertText:`; reported, if the key is `Declined` or claimed for an ended session | Composition ended, then as active | `insertText:`, if claimed for the current session; otherwise reported |
| `Command` | Reported | Reported | `doCommandBySelector:`; reported in the same cases as `Text` | Composition ended, then as active | `doCommandBySelector:`, if claimed for the current session; otherwise reported |
| `CompositionStart` | Reported | Reported | The composition begins; reported in the same cases as `Text` | `unmarkText`; the new composition begins | Reported |
| `CompositionText` | Reported | Reported | Reported; the comparison | `setMarkedText:` | Reported |
| `CompositionSelection` | Ignored | Ignored | Ignored | `setMarkedText:` | Ignored |
| `CompositionEnd` | Reported | Reported | Reported; the comparison | `insertText:` | Reported |
| `Recompose` | Reported | Reported | The range is announced | Composition ended, then the range is announced | Reported |
| `Paste`, if the oldest press is marked or belongs to an ended session | Reported | Reported | Reported | Reported; the composition continues | Reported |
| Any other `Paste` | Key or `paste:` sent; if not handled, reported | Key or `paste:` sent; if not handled, left to the browser | Key or `paste:` sent; if not handled, reported | Composition ended, then as active | Key or `paste:` sent; if not handled, reported |
| `Copy`, `Cut` | Action sent; if not handled, left to the browser | As without a context | Action sent; the browser's action is prevented | As active | As active |
| `ElementChanged` | Ignored | Ignored | Reported; the comparison | Ignored | Ignored |
| `ElementLostFocus` | Ignored | Ignored | `TakeFocus` | `TakeFocus` | Ignored |
| `KeyboardLost` | Noted | Noted | Suspension | Suspension with `unmarkText` | Noted |
| `KeyboardRegained` | Noted | Noted | Suspension, if it is another window | Suspension with `unmarkText`, if it is another window | Activation, if it is the session's window |
| `ContextChanged` | New state | New state | New state | Composition ended, then new state | New state |
| `TextViewChanged` | Ignored | Ignored | The comparison | The comparison | Ignored |
| `CompositionDiscarded` | Ignored | Ignored | Ignored | `EndComposition`; the comparison | Ignored |
| `Claim` | Reported | Claimed, if offered; otherwise reported | Claimed, if offered; otherwise `insertText:` | Claimed, if offered; otherwise composition ended, then `insertText:` | `insertText:` |
| `ChordBegan` | Ignored | Chord, if a key is offered | Chord, if a key is offered | Composition ended, then as active | Ignored |
| `PasteRequested` | Action sent, or `ReadClipboard` | As without a context | As without a context | Action sent, or composition ended, then `ReadClipboard` | As without a context |
| `PasteboardChanged` | `WriteClipboard` | `WriteClipboard` | `WriteClipboard` | `WriteClipboard` | `WriteClipboard` |
| `ClipboardRead`, `ClipboardRefused` | Impossible | Impossible | Impossible | Impossible | Impossible |
| `Unknown` | Reported | Reported | Reported | Reported | Reported |

### 4.5 Invariants

1. Text delivered by the browser is sent to the text view exactly once, or it is refused and
   reported. It never disappears silently.
2. The text of a claimed key, or the paste of a Command-V, reaches only the session in
   which the key was processed.
3. Text that belongs neither to a key press nor to a composition goes to the active
   context. Without one it is refused and reported. Text of a composition that has ended
   is refused and reported.
4. The loss or suspension of the context ends the composition and the chord. Claims and
   awaited pastes outlast it.
5. `Composing` and `ChordPending` exclude each other. Entering one ends the other in the
   same step.
6. Each `paste` event causes exactly one paste, or is refused and reported.
7. No result depends on elapsed time.
8. Each held event is passed on exactly once, in its original order, and only after all
   steps of the previous one are finished.
9. Each `KeyPress` is sent to the application exactly once, or it is refused and reported.
10. Exactly one of `AllowDefault` and `PreventDefault` is issued for each event whose
    default action can be prevented, before the call that delivered the event returns.
11. When all steps are finished, `Preparation` is `Ready`, no key is `Offered`, no context
    is being activated, and `PasteContents` is `Unavailable`. If, at the end of the pass of
    the run loop, the context is active without a composition, the hidden element holds the
    text and the selection of the text view.
12. No text view keeps marked text without a composition, unless it has failed to carry out
    `unmarkText` or has changed the context during a query.

### 4.6 Timers

No timer changes a state.

- **Chord:** it ends with the next key, a press of the pointer, or the loss or suspension
  of the context. Apple's description of key bindings of several strokes, in "Text System
  Defaults and Key Bindings", mentions no timeout.
- **Lost `compositionend`:** the next event that contradicts the composition ends it.
- **Prohibited:** grace periods after `blur` or `compositionend`, and any delay of a
  change to the text or the marked range.

## 5. AppKit boundary

### Events

| Event | Raised when |
|---|---|
| `ContextChanged(context, session)` | The first responder of the key window, the key window, or whether the text view can be edited has changed. The event names the kind of the context and its window. Its session is a new one, unless the context is still the same |
| `TextViewChanged` | The text, the selection or the layout of the text view has changed. It is raised once, at the end of the pass of the run loop, and never during a message |
| `CompositionDiscarded` | The text view has called `discardMarkedText`, after giving up its marked text |
| `Claim(event, context)` | `interpretKeyEvents:` finds no command for a key press that stands for text, or a native field leaves a key press to the browser |
| `ChordBegan(prefix)` | `interpretKeyEvents:` finds that a key press begins or continues a key binding of several strokes |
| `PasteRequested(action, session)` | The application is about to send `paste:`, `pasteAsPlainText:` or `pasteAsRichText:`, and the action has a target |
| `PasteboardChanged` | The application has changed the general pasteboard. It is raised once, at the end of the pass of the run loop. Contents that come from the browser's clipboard do not raise it |

### Messages

| Message | Sent for |
|---|---|
| `insertText:replacementRange:` | `Text`, `CompositionEnd`, and `Claim` if the browser will not deliver the text |
| `setMarkedText:selectedRange:replacementRange:` | `CompositionText`, `CompositionSelection` |
| `unmarkText` | A composition that is ended by another event, and the cleanup |
| `doCommandBySelector:` | `Command` |
| The comparison | Activation, `TextViewChanged`, `ElementChanged`, `CompositionDiscarded`, refused text of a composition, and the cleanup |
| The query | A result of `unmarkText` |
| An event to the application | `KeyPress`, `KeyTaken` without a context, `KeyRelease`, `ModifierChanged`, `PointerPress`, `PointerDrag`, `PointerRelease`, and `Paste` with a recorded press |
| An action to the application | `Paste` without a recorded press, `PasteAnswered`, `PasteRequested`, `Copy`, `Cut` |

- **To the text view:** each message requires a session and cannot be created without one.
- **To the application:** the session is optional. An action is sent with
  `sendAction:to:from:` and no target, and is never converted into a message to the text
  view.
- **Validity:** a message with a session is valid until that session ends. A message
  without a session is always valid.
- **`handled`:** `Completed` for an action carries the result of `sendAction:to:from:`.
  For a key press it carries `NO` if no key equivalent matches and the event reaches
  `noResponderFor:`, and otherwise `YES`. For an event of the pointer it carries `NO` if
  the view leaves the event to the browser, as a native field does, and otherwise `YES`.
  The return values of `performSelector:` and `doCommandBySelector:` are never used.
- **Contents of a paste:** the general pasteboard is given the contents of the clipboard
  before the message of the paste is sent.
- **Undo:** each insertion is one edit. Changes to marked text register no undo, and a
  finished composition is one undo step.
- **Veto:** an edit that the text view refuses is `Completed`, because the message was
  carried out. The comparison shows its consequences. `Rejected` means only that a
  message was not sent.
- **Queries:** the comparison and the query change neither the text view nor the context.
- **Resignation:** the change of context is reported before the view gives up any of its
  state.
- **Character boundaries:** no layer splits a surrogate pair. Grapheme clusters are the
  responsibility of the text view's commands.

## 6. Browser adapter

### Events

- The adapter classifies each event from its own values only. Whatever depends on
  earlier events is decided by the statechart.
- Composed text and other text are different kinds of event. The adapter distinguishes
  them by the type of the event and its `inputType`.
- It contains all knowledge of browser differences, including `isComposing`, `keyCode`
  229 and the modifier keys of each operating system.
- Only events that the browser marks as trusted are accepted. An unknown type becomes an
  explicit event, `Unknown(type)`, which the statechart refuses with `PreventDefault`.
- Automatic key repeat is passed on as a value.
- Each event names the window from which it comes.
- An event that the browser sends only to carry out an effect is part of that effect. An
  example is the `copy` event of `document.execCommand("copy")`.

| Browser event | Event of the statechart |
|---|---|
| `keydown` | The first that applies: `ModifierChanged` for a modifier key; `KeyTaken`, if an input method has taken the key, which has `keyCode` 229, the key name `Process`, or the name `Dead` without Command or Control; `PasteKey` for Command-V or its equivalent; otherwise `KeyPress` |
| `keyup` | `ModifierChanged` for a modifier key. Otherwise `KeyRelease` |
| `keypress` | None. It repeats `keydown` |
| `beforeinput`: `insertText`, `insertReplacementText` | `Text(text, range)`. The range is the target range of the event, if it differs from the selection that `RestoreElement` has set. An accent chosen from a popup, for example, replaces the letter before the insertion point |
| `beforeinput`: a type in the table of commands | `Command(selector)` |
| `beforeinput`: `deleteByComposition` | `Recompose(range)` |
| `beforeinput`: `insertCompositionText`, `insertFromComposition`, `deleteCompositionText` | None. `input` and `compositionend` report the change |
| `beforeinput`: any other type, such as formatting, lists, links, dropped text or `insertFromPaste` | `Unknown(type)` |
| `compositionstart` | `CompositionStart` |
| `compositionupdate` | None. `input` follows it |
| `input`: `insertCompositionText` | `CompositionText(text, selection)` |
| `input`: `insertFromComposition`, `deleteCompositionText`, `deleteByComposition` | None. `compositionend` or the next `input` reports the change |
| `input`: any other type | `ElementChanged`. The browser has changed the element although its default action was prevented |
| `compositionend` | `CompositionEnd(text)` |
| `selectionchange` | `CompositionSelection(selection)` |
| `select` | None |
| `copy`, `cut`, `paste` | `Copy`, `Cut`, `Paste(contents)` |
| `beforecopy`, `beforecut`, `beforepaste` | None. The adapter prevents their default action, so that the browser enables its commands without a selection or an editable element |
| `clipboardchange` | None. The clipboard is read only for a paste |
| `blur`, `focusout` of the hidden element | `ElementLostFocus`, if no other element receives the focus and the document still has it. Otherwise none, because the application follows the focus with a change of its first responder |
| `focus`, `focusin` of the hidden element | None |
| `focus`, `blur` of a window | `KeyboardRegained(window)`, `KeyboardLost(window)`. The adapter also raises `KeyboardRegained` when it starts, if the document of a window has the focus |
| `visibilitychange`, `pagehide` | `KeyboardLost(window)`, if the page becomes hidden |
| `pointerdown`; `pointermove` with a pressed button; `pointerup`, `pointercancel` | `PointerPress`; `PointerDrag`; `PointerRelease` |
| Other events of the pointer, and scrolling | None. They do not concern the input manager |
| The answer to `ReadClipboard` | `ClipboardRead(contents)`, `ClipboardRefused` |

From the element of a native field, only keys, `copy`, `cut`, `paste` and events of the
pointer are reported. Everything else belongs to the browser.

| `inputType` | Selector |
|---|---|
| `insertParagraph`, `insertLineBreak` | `insertNewline:`, `insertLineBreak:` |
| `deleteContentBackward`, `deleteContentForward` | `deleteBackward:`, `deleteForward:` |
| `deleteWordBackward`, `deleteWordForward` | `deleteWordBackward:`, `deleteWordForward:` |
| `deleteSoftLineBackward`, `deleteSoftLineForward` | `deleteToBeginningOfLine:`, `deleteToEndOfLine:` |
| `deleteHardLineBackward`, `deleteHardLineForward` | `deleteToBeginningOfParagraph:`, `deleteToEndOfParagraph:` |
| `deleteContent` | `delete:` |
| `insertTranspose`, `insertFromYank` | `transpose:`, `yank:` |
| `historyUndo`, `historyRedo` | `undo:`, `redo:` |

### Browser effects

| Effect | Purpose | Performed for |
|---|---|---|
| `AllowDefault`, `PreventDefault` | Leaves the default action to the browser, or prevents it | Each event whose default action can be prevented |
| `RestoreElement` | Gives the hidden element the text of the text view, from the beginning of the paragraph to the end of the selection, and the selection. Only the part of the text that differs from that of the element is written | A comparison that agrees and a completed query, without a composition |
| `PositionElement` | Places the element at the insertion point | The same, also during a composition |
| `EndComposition` | Ends a composition in the browser | A composition that is ended by another event, and a refused `CompositionStart` |
| `TakeFocus` | Gives the element the browser's keyboard focus | Activation, `ElementLostFocus` |
| `ReleaseFocus` | Takes it away | A change from a text view to no context |
| `ReadClipboard` | Asks the browser for the contents of the clipboard | `PasteRequested` |
| `WriteClipboard` | Gives the browser's clipboard the contents of the general pasteboard. During a `copy` or `cut` event it fills that event. Otherwise it uses `document.execCommand("copy")` | `PasteboardChanged` |
| `ReportRefusal` | Reports the type of a refused event or message, never its text | Each refusal |

`AllowDefault`, `PreventDefault` and `ReportRefusal` cannot fail.

The hidden element is where the browser delivers text and places its candidate window.
It follows `firstRectForCharacterRange:actualRange:` after each change of layout. Text
found in it is never interpreted as typing. Its text and its selection are not changed
during a composition.

### Assumptions about the browser

The tests of every reachable configuration use these assumptions. They are checked in each
browser.

- The text of a key press arrives before the next key press. A `paste` event can arrive
  after later keys.
- According to the sources of WebKit, Blink and Gecko, each Command-V with `AllowDefault`
  is followed by a `paste` event, also when the clipboard is empty.
- `deleteByComposition` is followed directly by `compositionstart`, except for changes of
  the selection.
- Each `ReadClipboard` that does not fail is answered once, with the contents or a refusal.

| Effect | Events that can arise during it |
|---|---|
| `EndComposition` | `CompositionText`, `CompositionEnd`, `Text` |
| `TakeFocus` | `ElementLostFocus` from the element of another window |
| `ReadClipboard` | `KeyboardLost` |
| Any message except `Replay` | `ContextChanged` |
| An event to the application | `Claim`, `ChordBegan`, `PasteRequested`, `CompositionDiscarded` |
| `insertText:`, `setMarkedText:`, `unmarkText` | `PasteRequested` |
| `doCommandBySelector:` | `PasteRequested`, `CompositionDiscarded` |
| The message of a paste | `PasteRequested` |

## 7. Verification

1. **Kernel:** its laws, with small statecharts made for the tests, including incomplete
   and ambiguous ones and those that cause an error in a step. The procedure that visits
   every reachable configuration is tested with statecharts that contain a known fault.
2. **Statechart:** its invariants, in every reachable configuration, and the quantity that
   each step of a chain decreases. This includes a browser effect that fails during the
   cleanup. Every cell of the trace in section 4.4 is a test.
3. **AppKit boundary and browser adapter:** their conversions, with plain values and a text
   view made for the tests.
4. **Integration:** whether each browser sends the events that the statechart assumes, and
   whether the input manager works with `CPTextView`. These tests are decisive. If one of
   them contradicts this specification, the specification is wrong and is corrected first.

## 8. Open questions

- The quantity that each step of a chain in section 4 decreases.
- How dead keys arrive in each browser on Windows and Linux.
