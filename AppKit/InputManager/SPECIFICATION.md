# Cappuccino Text Subsystem: Input Manager Architecture Specification

Created by David Richardson on 2026-12-28.
Copyright David Richardson 2026.

## 1. Core decision

The input manager is a **Harel statechart** executed with **run-to-completion** semantics
by a **kernel** that is agnostic of text, responders, and browsers. The statechart is data
supplied to the kernel. The **browser adapter** translates browser events into events of the
statechart, and browser effects into calls to the browser's API. The **AppKit boundary**
exchanges events and messages with the text view and the application.

The application has a single statechart. Its concerns are orthogonal regions of one
configuration, not separate machines. Every region receives every event, and the
transitions of all regions execute in the same step. Each preemption is therefore
specified once per affected region rather than once per state combination, and invariants
can span regions.

### Rejected alternatives

- **Parser:** presumes a closed grammar over an append-only, terminated stream. Composed
  text mutates in place, can be canceled, and can replace completed text.
- **Flat FSM:** independent dimensions cause state explosion and duplicate every
  preemption.
- **Cooperating FSMs:** an invariant spanning two machines is expressible in neither.

JavaScript never preempts a step. Reentrancy arises only from events raised by the input
manager's own effects.

## 2. Layers

| Layer | Language | Depends on |
|---|---|---|
| 1. Kernel | JavaScript | Nothing |
| 2. Statechart | JavaScript | Kernel |
| 3. AppKit boundary | Objective-J | Events and effects of the statechart |
| 4. Browser adapter | JavaScript | Events and effects of the statechart |

Objective-J is confined to the exchange of messages with AppKit objects. All other code
consists of values and functions in `.js` files that bypass the Objective-J compiler.

**Text view** denotes `CPTextView` or any other view that adopts the `CPTextInputClient`
protocol.

## 3. Kernel

### Definitions

1. **Configuration:** maps each region to one state. A state has a name and optional data.
2. **Response:** the reaction of one region to an event in a configuration. One of:
   - **Transition:** a pure function of the configuration and the event. Returns an optional
     new state for its region, an optional list of internal events, and an optional list of
     effects.
   - **Ignore:** no-op.
   - **Impossible:** the event is an error.
3. **Step:** a pure function of a configuration and an event. All regions respond to the
   event in the same configuration; their new states form the next configuration. Raised
   internal events are then processed identically, in FIFO order. The step yields the final
   configuration and all effects, ordered by event, then by region. A step containing an
   error yields nothing.
4. **Handling:** the kernel computes the step for an event, commits the new configuration,
   and performs the effects. The result of an effect is an event and is processed next.

Definitions 1 to 3 are values and pure functions; only handling mutates state.

An event is external, internal, or the result of an effect. An effect is a **browser
effect** or a **message**. A browser effect carries values, returns nothing, and produces a
result only on failure. A message is sent to AppKit or, for `Replay` (section 4.1), to the
statechart itself, and always produces exactly one result.

### Laws

1. **Completeness.** Every region defines exactly one response per state and event. Each
   outcome of a message and the failure of each browser effect are distinct events, and
   this law applies to all of them. Guards are evaluated in order; the first that holds
   selects the response. Every guarded set ends with its only unguarded choice. Two sets for
   the same region, state, and event make a statechart ambiguous. Incomplete or ambiguous
   statecharts are rejected on construction.
2. **Single source of state.** State resides exclusively in the configuration, which only a
   step replaces. States, events, and effects are plain objects with a name; any other value
   in their place is an error. The kernel recursively copies and freezes the arrays and
   plain objects they contain, including those already frozen. Class instances in their data
   are not copied and are compared by identity.
3. **Configuration before effects.** Effects are performed only after the step has completed
   and its configuration has been committed. An event raised during an effect is processed
   immediately, in complete steps.
4. **One message for each step.** A step performs its browser effects first and emits at
   most one message, last. A second message is an error.
5. **One result for each message:** `Completed`, with any return value, `Rejected`, or
   `Failed`. The result is an event that identifies its message. The statechart defines
   message validity; the kernel evaluates it immediately before sending. An invalid message
   is not sent and yields `Rejected`.
6. **Synchronous completion.** All steps complete before the call that delivered the event
   returns.
7. **Failures.** An exception in an effect yields `Failed` and aborts the remaining effects
   of the step. `Failed` identifies the effect, the unperformed browser effects, and the
   unsent message, if any. The first exception propagates after all steps have completed;
   all others are reported.
8. **No clock.** The kernel has no concept of time.
9. **Termination of a step.** The statechart defines a total order on its internal events. A
   transition may raise only internal events that succeed the event it handles; external and
   result events precede all internal events. Every step therefore terminates.
10. **Errors in a step.** An impossible event, a second message, a violation of law 2 or 9,
    and an exception in a transition are errors. All are detected before any effect of the
    step is performed. The step is discarded: the configuration is unchanged, and none of
    its effects is performed. The error propagates like an exception in an effect.
11. **No unnecessary work.** A region performs no work for an event it ignores in its
    current state. Immutable copies are never recopied.

### Correctness

1. **Invariants hold between all steps.** An invariant that holds in the initial
   configuration and is preserved by every step holds in every configuration, for any event
   order. Only steps change the configuration, and steps never overlap: a transition cannot
   deliver an event, and the kernel commits the configuration before performing effects.
2. **Every step terminates.** By law 9, an internal event raises only its successors in a
   finite order, and each response raises finitely many.
3. **Every chain of steps terminates.** The kernel laws do not imply this, because the
   result of an effect starts another step. The statechart must supply a variant: a quantity
   in a well-founded order that every step of a chain decreases. An event raised during an
   effect starts its own chain; the number of such events depends on the browser and the
   application.

### Bounded reachability exploration

One test procedure explores every reachable configuration of a statechart with bounded
data. For each effect, the test specifies the possible results and the events that can
arise during it; the procedure exercises every combination. It reports invariant
violations, step errors, properties that this specification does not list for a state,
event, or effect, and step-limit exceedances. An additional region, inserted by the
procedure, enforces the step limit by throwing an error. The number of calls is also
limited; an exploration that reaches this limit is incomplete and fails.

## 4. Statechart

The statechart has nine orthogonal regions, in this order: `ClipboardAccess`,
`Preparation`, `Keyboard`, `InputContext`, `KeyClaim`, `Composition`, `KeyBinding`,
`Paste`, and `PasteContents`.

`ClipboardAccess` receives every external event and forwards it to `Preparation`, which
forwards it to the other seven regions. A region forwards an event by raising it as an
internal event in the same step. Results of effects are not forwarded; all regions receive
them directly.

**Refused** denotes `ReportRefusal`, plus `PreventDefault` if the event has a cancelable
default action. **Ignored** denotes no change and no report.

A decision or report that depends on the result of a message is issued in the step that
processes the result, not in the step that sends the message. By law 6, that step completes
before the adapter returns from the browser's event handler, so the browser has not yet
acted.

### 4.1 The region `ClipboardAccess`

| State | Behavior |
|---|---|
| `Handling` | Forwards every event |
| `Waiting(action, session, held, replaying)` | The browser is asking the user for clipboard access on behalf of the paste action `action`. Input is queued in `held` as specified below. `ContextChanged` marks all held input as refused, except pointer events, `KeyRelease`, and `ModifierChanged`. Marked input retains its position, because the text or the `paste` event of a marked key can still arrive; it never reaches the application |
| `Draining(held)` | Access is resolved, and a `Replay` is pending. The result of `Replay` sends the next held event; once `held` is empty, the region returns to `Handling`. New input is appended to `held`. Context changes do not affect held input. If access is required again, the region returns to `Waiting` |

When `Preparation` forwards an unmarked `PasteRequested` while `PasteContents` is
`Unavailable`, the state of the region determines the result:

| State | Result |
|---|---|
| `Handling`, `Draining` | Enters `Waiting` and performs `ReadClipboard`. From `Draining`, retains `held` and sets `replaying` to `YES` |
| `Waiting` | Appends the event to `held`. This occurs if a second paste is requested while `Preparation` holds the first |

- **Single outstanding `ReadClipboard`:** it is performed only on entry to `Waiting`, and
  only its answer or its failure exits `Waiting`.
- **No starvation:** new input is only appended, and the region returns from `Draining` to
  `Waiting` only during a `Replay`. The replayed event has already been removed from `held`,
  so the queue has advanced by one event. During the `Replay` of `PasteAnswered`, access is
  required again only if the text view requests a paste while executing `unmarkText`; a
  request during the paste itself executes immediately. Each such request delays the queue
  by one answer.

| Event in `Waiting` or `Draining` | Result |
|---|---|
| `KeyPress`, `KeyTaken`, `PasteKey`, `KeyRelease`, `ModifierChanged`, `PointerPress`, `PointerDrag`, `PointerRelease`, `Command`, `Paste`, and `Text` without a range | Held |
| `PasteRequested` in `Waiting`, while `PasteContents` is `Unavailable` | Held |
| Command-C, Command-X, or their equivalents; `Copy`, `Cut` | Refused; the browser requires the data synchronously |
| `CompositionStart`, `Recompose`, and `Text` with a range | Refused; they reference the text of the hidden element, which lacks the held input. `CompositionStart` also performs `EndComposition` |
| Any other | Forwarded immediately, including `ContextChanged`, `KeyboardLost`, and `KeyboardRegained`. In `Draining` this includes `PasteRequested`, so that a paste requested by a held key precedes the input queued behind that key |

| Held event | Decision on arrival |
|---|---|
| A text-producing key press, while the context is active | `AllowDefault`. Its text is held after it |
| `KeyTaken` | `AllowDefault` |
| `PasteKey` | `AllowDefault`. The data of its `paste` event is read on arrival, and the event is held after the key |
| Any other | `PreventDefault` |

`ClipboardRead(contents)` and `ClipboardRefused` resolve access and are impossible in any
state except `Waiting`. `ClipboardRead` prepends `PasteAnswered(contents, action, session)`
to `held`. `ClipboardRefused` is reported, and nothing is pasted. `Failed` for
`ReadClipboard` is equivalent to `ClipboardRefused`.

`Replay` is a message to the statechart itself, without a session. It redelivers a held
event with its mark and its arrival decision, and the region forwards the event
immediately. By laws 3 and 6, all steps caused by the event, including cleanup, complete
before `Replay` returns; its result therefore releases the next event. The transition that
sends `Replay` removes the event from `held`.

`replaying` is `YES` while a `Replay` is pending. When access is resolved:

- If `replaying` is `YES`, the region enters `Draining` without sending a message. The
  result of the pending `Replay` sends the first held event.
- Otherwise, if `held` is not empty, the region enters `Draining` and sends the first held
  event.
- Otherwise, the region returns to `Handling`.

A result of `Replay` received in `Waiting` sets `replaying` to `NO`. In `Handling` it is
impossible.

`Failed` is equivalent to `Completed`: the remaining input is still replayed. Cleanup has
already run within the `Replay`; if it suspended the context, the next held key or pointer
press activates it as usual. `Rejected` is impossible, because `Replay` is always
valid.

An event that carries its arrival decision receives neither `AllowDefault` nor
`PreventDefault` again. If the decision would now be `AllowDefault`, because nothing in the
application handles the event, `ReportRefusal` is performed.

### 4.2 The region `Preparation`

Some events require a preceding message: a suspended context is activated before a key
press is sent, and a composition is ended before other text is inserted. By law 4, the two
messages belong to separate steps. `Preparation` holds the event between them.

| State | Behavior |
|---|---|
| `Ready` | Forwards an event that requires no preparation. For any other event, starts the preparation and enters `Holding(event)` |
| `Holding(event)` | The preparation is in progress. Events raised during it are forwarded; none requires preparation, and one that did would be impossible. When the preparation ends, successfully or not, the region forwards the held event and returns to `Ready` |

A `ContextChanged` raised while the region holds another `ContextChanged` replaces it and is
not forwarded separately. Otherwise, the held event would restore a context that has already
been left.

Marked events require no preparation. For all others, the first matching row applies:

| Condition | Events | Preparation |
|---|---|---|
| The context is suspended, and its window has keyboard focus | `KeyPress`, `KeyTaken`, `PasteKey`, `PointerPress` | Activates the context |
| A composition exists | `Text`, `Command`, and `Recompose` from the window of the context; `ContextChanged` to another context; `Paste` and `PasteAnswered`, unless they will be refused; `PasteRequested` while `PasteContents` is `Unavailable`; `ChordBegan`; `Claim`, if it results in `insertText:` | Sets `Composition` to `None`, with `EndComposition` and `unmarkText` |

`PasteRequested`, `Paste`, `Copy`, and `Cut` require no activation, because their messages
target the application, not the text view.

All messages of a preparation, including those of its cleanup, are tagged. The preparation
ends with the first result that the cleanup (section 4.3) does not follow with another
tagged message. This includes the failure of a browser effect, such as `TakeFocus`, that
prevents the comparison from being sent.

### 4.3 The other regions

| Region | States | Meaning |
|---|---|---|
| **Keyboard** | `Absent` ↔ `Present(window)` | The browser window with keyboard focus. `KeyboardRegained(window)` sets `Present` with that window. `KeyboardLost(window)` sets `Absent`, unless another window has keyboard focus |
| **InputContext** | `NoContext`, `ContextNative(session)`, `ContextSuspended(session)`, `ContextActivating(session)`, `ContextActive(session)` | Tracks the current input context: that of the key window's first responder, if it is an editable text view or leaves text entry to the browser. The AppKit boundary creates a session for each new context, including a native one, because a pure function cannot create an object with an identity. A session identifies its view and window, is compared by identity, and ends only when the context changes |
| **KeyClaim** | `Unclaimed`, `Offered(key, session)`, `Claimed(key, session)`, `Declined(key)` | `Offered`: a key press has been sent to the application, and the message is pending. `Claimed`: a context has claimed the key as text, and the browser is about to deliver that text. `Declined`: the application did not claim a key whose text the browser may still deliver, or the key is marked; text delivered for it is refused |
| **Composition** | `None`, `Announced(range)`, `Composing(text, selection, replacementRange)` | `Composing`: the browser is composing text, including dead keys on macOS. Clauses are data, if the browser reports them. `Announced`: the browser is about to recompose the text in this range |
| **KeyBinding** | `Direct` ↔ `ChordPending(prefix)` | `ChordPending`: a multi-stroke key binding is in progress |
| **Paste** | `Idle` ↔ `PasteAwaited(presses)` | FIFO queue of Command-V presses whose `paste` event has not arrived, each with its key, session, and mark |
| **PasteContents** | `Unavailable` ↔ `Available(contents)` | `Available`: the message of a paste is pending. The general pasteboard holds the clipboard contents, and a paste action sent by the application executes immediately |

`ContextNative` is the context of a responder that leaves text entry to the browser, as
secure text entry requires. Events that the application does not handle are left to the
browser as well. This context and its session are called "native".

The initial state of each region is the first listed in the table; for the first two
regions, it is `Handling` and `Ready`.

Each browser window of the application contains one hidden element. Element effects target
the element of the session's window. `EndComposition` for a refused `CompositionStart`
targets the element that raised the event. `AllowDefault` and `PreventDefault` identify the
event they decide and are independent of any window.

#### Context

| Event | State | Result |
|---|---|---|
| `ContextChanged` to the same context | Any | Ignored |
| `ContextChanged` to no context | Any | `NoContext`. `ReleaseFocus`, if the previous context was that of a text view |
| `ContextChanged` to a native context | Any | `ContextNative` with the session of the event |
| `ContextChanged` to a text view | Any | Adopts the session of the event. Activates the context if its window has keyboard focus; otherwise suspends it |
| `KeyboardRegained(window)` | `ContextSuspended` | Activates the context, if the window is that of the session |
| `KeyboardRegained(window)` | `ContextActivating`, `ContextActive` | Suspends the context, if the window is not that of the session |
| `KeyboardLost(window)` | `ContextActivating`, `ContextActive` | Suspends the context, if the window is that of the session |
| `TextViewChanged` | `ContextActive` | The comparison |
| `ElementLostFocus` | `ContextActive` | `TakeFocus`, if the element is that of the session |
| `ElementChanged` | `ContextActive`, without a composition | `ReportRefusal` and the comparison, if the element is that of the session |

These events are ignored in all other states.

- **Activation:** enters `ContextActivating` with `TakeFocus` and the comparison.
  `Completed` for the comparison enters `ContextActive`; `Failed` suspends the context.
- **Suspension:** enters `ContextSuspended` and raises the internal event
  `ContextSuspended`, which ends a composition with `unmarkText` and ends a chord.
- While the context is suspended, no browser effect targets the hidden element, except
  `EndComposition` for a refused `CompositionStart`. Effects that do not target the element
  are still performed. Messages to the text view are unaffected and remain valid until the
  session ends.
- After a failure, the next key press, pointer press, focus change, or context change
  activates the context. Each such event triggers at most one attempt.

#### Keys

| Event | Result |
|---|---|
| `KeyPress` | Enters `Offered` and sends the event to the application. Ends a chord; the message carries its prefix. A marked event is refused; the state is `Declined` if its arrival decision was `AllowDefault`, and otherwise `Unclaimed` |
| `KeyTaken` | `Claimed` and `AllowDefault`, if the context is active or native. Refused with `Declined`, if the context is suspended or the event is marked. In neither case does the application receive the key. Without a context, no element exists in which an input method could compose, and the event is treated as a `KeyPress` |
| `PasteKey` | `Unclaimed` and `AllowDefault`. Appends the press to `Paste` with its session and mark |
| `KeyRelease` | Sent to the application. Enters `Unclaimed`, if the state names this key |
| `PointerPress` | Enters `Unclaimed` and sends the event to the application |
| `ModifierChanged`, `PointerDrag`, `PointerRelease` | Sent to the application |

`KeyPress`, `KeyTaken`, `PasteKey`, `PointerPress`, `KeyboardLost`, `CompositionStart`, and
context changes end a chord. A key that does not continue the chord is interpreted
independently.

For `Claim(event, context)`, the first matching row applies:

| Condition | Result |
|---|---|
| The claim originates from the current context, and the key is `Offered` with the current session. The context is active or native, and the arrival decision of the key was not `PreventDefault` | `Claimed` |
| The claim originates from the current context, which is that of a text view, and the event has characters | Sends `insertText:` with the characters of the event, because the browser will not deliver its text |
| Any other | Refused |

`ChordBegan(prefix)` sets `KeyBinding` to `ChordPending`, if a key is `Offered` and the
context is active or native. Otherwise it is ignored.

| Result of the message of a `KeyPress` | Decision | `KeyClaim` |
|---|---|---|
| `Completed`, and the key is `Claimed` | `AllowDefault` | Unchanged |
| `Completed` with `handled` `NO`, and the key has Command or Control or is a function key | `AllowDefault` | `Unclaimed`, or `Declined` if the event was held with `AllowDefault` |
| Any other | `PreventDefault`, which prevents keys such as Delete from leaving the page | As above |

The decision for a pointer event is `PreventDefault` if `handled` is `YES`, and otherwise
`AllowDefault`. For `KeyRelease` and `ModifierChanged` it is `AllowDefault`.

#### Text and compositions

`Text` is sent as `insertText:replacementRange:` and `Command` as `doCommandBySelector:`,
always with `PreventDefault`. The first matching row applies:

| Condition | Result |
|---|---|
| The event is marked, or the state is `Declined` | Refused |
| The state is `Claimed`, and the session of the claim has ended, is native, or belongs to another window than the event | Refused |
| The state is `Claimed` | Sent with the session of the claim |
| The context is active, and the event originates from its window | Sent with the current session |
| Any other | Refused |

| Event | While composing | Otherwise |
|---|---|---|
| `Recompose(range)` | The composition is ended first | `Announced(range)` with `PreventDefault`, if the context is active and the event originates from its window; otherwise refused |
| `CompositionStart`, if the context is active, the event originates from its window, and the key is neither `Declined` nor claimed for an ended session | The previous composition ended without a `compositionend`, and the new one begins. `unmarkText` is sent without `EndComposition`, which would end the new composition | `Composing` with the announced range, if any |
| Any other `CompositionStart` | Refused, with `EndComposition` for the element of its own window. Impossible, if that is the window of the context | Refused, with `EndComposition` |
| `CompositionText(text, selection)` | `setMarkedText:selectedRange:replacementRange:` | Refused, because its composition has ended. The comparison follows, if the context is active |
| `CompositionSelection(selection)` | `setMarkedText:selectedRange:replacementRange:` with unchanged text | Ignored |
| `CompositionEnd(text)` | `None`, and `insertText:` with the final text, which can be empty | As for `CompositionText` |
| `CompositionDiscarded` | `None`, with `EndComposition` and the comparison | Ignored |

While composing, `CompositionText`, `CompositionSelection`, `CompositionEnd`, and
`Recompose` from another window are treated as in the last column and leave the composition
unchanged.

`Announced` ends with the next forwarded event, except `CompositionSelection`, and with the
suspension of the context.

#### Paste and copy

For a `paste` event, the first matching row applies:

| Condition | Result |
|---|---|
| The event is marked, or the oldest press is marked or belongs to an ended session | Removes the oldest press, if any. The paste is refused |
| A valid press is recorded | Removes the oldest press and sends its key with its session |
| No press is recorded | Sends `paste:` to the application without a session |

| Event | Result |
|---|---|
| `PasteAnswered(contents, action, session)` | Refused, if the session has ended. Otherwise sends its action to the application |
| `PasteRequested(action, session)` | Refused, if marked. Otherwise, if `PasteContents` is `Available`, sends its action immediately. Otherwise `ClipboardAccess` responds |
| `Copy`, `Cut` | Sends `copy:` or `cut:` to the application |
| `PasteboardChanged` | `WriteClipboard` |

`PasteContents` is `Available` from the sending of the key or action of a `paste` event or
of `PasteAnswered` until its result.

| Result of the message | For `Paste` and `PasteAnswered` | For `Copy` and `Cut` |
|---|---|---|
| `Completed` with `handled` `YES` | `PreventDefault` | `PreventDefault` |
| `Completed` with `handled` `NO` | `AllowDefault` for a `Paste` that was not held, if the context is native; the browser then pastes into the element. Otherwise refused | `AllowDefault`, if the context is not that of a text view. Otherwise `PreventDefault` |
| `Failed`, `Rejected` | Refused | `PreventDefault` |

`PasteAnswered` and `PasteRequested` have no default action and receive no decision.
`Rejected` for the action of a `PasteRequested` is refused; its other results are ignored.

A press whose `paste` event never arrives remains recorded. The next `paste` event is then
attributed to it: it sends the recorded key, or is refused if the session has ended.

#### Cleanup

| Event | Configuration | Browser effects | Message |
|---|---|---|---|
| `Completed` for `insertText:` or `setMarkedText:` | Unchanged | None | The comparison |
| `Failed` for any message except `unmarkText`, the comparison, the query, and `Replay` | `Composition` becomes `None` | `EndComposition`, if there was a composition | `unmarkText`, if there was a composition. Otherwise the comparison |
| `Completed` for the comparison: match | Unchanged | `RestoreElement`, if there is no composition. `PositionElement` | None |
| `Completed` for the comparison: mismatch | `Composition` becomes `None` | `EndComposition`, if there was a composition | `unmarkText` |
| `Failed` for the comparison | The context is suspended, and `Composition` becomes `None` | None | `unmarkText` |
| Any result of `unmarkText` | Unchanged | None | The query |
| `Completed` for the query | Unchanged | `RestoreElement`, if there is no composition. `PositionElement` | None |
| `Failed` for the query | The context is suspended | None | `unmarkText`, if there was a composition |
| `Failed` for a browser effect on the element | The context is suspended, if it was active or activating | The unperformed effects that do not target the element. All others are discarded | `unmarkText`, if there was a composition. Otherwise the unsent message, unless it is the comparison or the query |
| `Failed` for `WriteClipboard` | Unchanged | None | None |
| `Rejected` for `insertText:`, `setMarkedText:`, or `doCommandBySelector:` | Unchanged | `ReportRefusal` | None |

The query reads the text and the selection of the text view. The comparison is a query that
also reads its marked text. It matches if the marked text equals the text of the
composition, or if both are empty. The query that follows `unmarkText` is not compared
again.

Activation sends the comparison in `ContextActivating`. In all other cases, the comparison
and the query are sent only in `ContextActive`; in any other state, a step for which the
table names one of them ends without a message. `TextViewChanged` and `ElementChanged` are
ignored in `ContextActivating`, because activation itself synchronizes the element with the
current text and selection of the text view.

The element is that of the session's window. The failure of `EndComposition` for the element
of another window neither suspends the context nor ends its composition.

If the session has ended, cleanup stops, because the element then belongs to the next
context. Cleanup always terminates: the comparison leads at most to `unmarkText`,
`unmarkText` leads only to the query, and `Completed` for the query leads to no message.
`Failed` for the comparison or the query suspends the context, after which no message
follows `unmarkText`.

### 4.4 Trace

The trace covers every external event in every state of `InputContext`, while
`ClipboardAccess` is `Handling`. `ContextActivating` exists only until the result of the
activating comparison. In that state, `KeyboardLost` and `KeyboardRegained` behave as in
`ContextActive`, and every other event behaves as in `ContextSuspended`, without
activation. Marked events arise only from `Replay` and are specified in section 4.3.

| Event | `NoContext` | `ContextNative` | `ContextActive` | `ContextActive`, composing | `ContextSuspended` |
|---|---|---|---|---|---|
| `KeyPress` | Sent to the application | Sent; if claimed, left to the browser | Sent; if claimed, its text follows | Sent; the composition continues | Activation, then sent |
| `KeyTaken` | Sent to the application | Claimed | Claimed | Claimed | Activation, then as active; refused if the context remains suspended |
| `PasteKey` | Recorded | Recorded | Recorded | Recorded | Activation, then recorded |
| `KeyRelease`, `ModifierChanged`, `PointerDrag`, `PointerRelease` | Sent | Sent | Sent | Sent | Sent |
| `PointerPress` | Sent | Sent | Sent | Sent | Activation, then sent |
| `Text` | Refused | Refused | `insertText:`; refused, if the key is `Declined` or claimed for an ended session | Composition ended, then as active | `insertText:`, if claimed for the current session; otherwise refused |
| `Command` | Refused | Refused | `doCommandBySelector:`; refused in the same cases as `Text` | Composition ended, then as active | `doCommandBySelector:`, if claimed for the current session; otherwise refused |
| `CompositionStart` | Refused | Refused | The composition begins; refused in the same cases as `Text` | `unmarkText`; the new composition begins | Refused |
| `CompositionText` | Refused | Refused | Refused; the comparison | `setMarkedText:` | Refused |
| `CompositionSelection` | Ignored | Ignored | Ignored | `setMarkedText:` | Ignored |
| `CompositionEnd` | Refused | Refused | Refused; the comparison | `insertText:` | Refused |
| `Recompose` | Refused | Refused | The range is announced | Composition ended, then the range is announced | Refused |
| `Paste`, if the oldest press is marked or belongs to an ended session | Refused | Refused | Refused | Refused; the composition continues | Refused |
| Any other `Paste` | Key or `paste:` sent; if not handled, refused | Key or `paste:` sent; if not handled, left to the browser | Key or `paste:` sent; if not handled, refused | Composition ended, then as active | Key or `paste:` sent; if not handled, refused |
| `Copy`, `Cut` | Action sent; if not handled, left to the browser | As without a context | Action sent; default action prevented | As active | As active |
| `ElementChanged` | Ignored | Ignored | Refused; the comparison | Ignored | Ignored |
| `ElementLostFocus` | Ignored | Ignored | `TakeFocus` | `TakeFocus` | Ignored |
| `KeyboardLost` | Updates `Keyboard` | Updates `Keyboard` | Suspension | Suspension with `unmarkText` | Updates `Keyboard` |
| `KeyboardRegained` | Updates `Keyboard` | Updates `Keyboard` | Suspension, if it is another window | Suspension with `unmarkText`, if it is another window | Activation, if it is the session's window |
| `ContextChanged` | New state | New state | New state | Composition ended, then new state | New state |
| `TextViewChanged` | Ignored | Ignored | The comparison | The comparison | Ignored |
| `CompositionDiscarded` | Ignored | Ignored | Ignored | `EndComposition`; the comparison | Ignored |
| `Claim` | Refused | Claimed, if offered; otherwise refused | Claimed, if offered; otherwise `insertText:` | Claimed, if offered; otherwise composition ended, then `insertText:` | `insertText:` |
| `ChordBegan` | Ignored | Chord, if a key is offered | Chord, if a key is offered | Composition ended, then as active | Ignored |
| `PasteRequested` | Action sent, or `ReadClipboard` | As without a context | As without a context | Action sent, or composition ended, then `ReadClipboard` | As without a context |
| `PasteboardChanged` | `WriteClipboard` | `WriteClipboard` | `WriteClipboard` | `WriteClipboard` | `WriteClipboard` |
| `ClipboardRead`, `ClipboardRefused` | Impossible | Impossible | Impossible | Impossible | Impossible |
| `Unknown` | Refused | Refused | Refused | Refused | Refused |

### 4.5 Invariants

1. Text delivered by the browser is sent to the text view exactly once or refused. It is
   never silently lost.
2. The text of a claimed key and the paste of a Command-V reach only the session in which
   the key was processed.
3. Text that belongs to neither a key press nor a composition is sent to the active context;
   without one, it is refused. Text of an ended composition is refused.
4. Loss or suspension of the context ends the composition and the chord. Claims and awaited
   pastes survive it.
5. `Composing` and `ChordPending` are mutually exclusive. Entering one ends the other in the
   same step.
6. Each `paste` event causes exactly one paste or is refused.
7. No result depends on elapsed time.
8. Each held event is forwarded exactly once, in FIFO order, and only after all steps of its
   predecessor have completed.
9. Each `KeyPress` is sent to the application exactly once or refused.
10. Each cancelable event receives exactly one of `AllowDefault` and `PreventDefault` before
    the call that delivered it returns.
11. When all steps have completed, `Preparation` is `Ready`, no key is `Offered`, no context
    is activating, and `PasteContents` is `Unavailable`. If the context is active without a
    composition at the end of a run loop pass, the hidden element holds the text and the
    selection of the text view.
12. No text view retains marked text without a composition, unless it failed to execute
    `unmarkText` or changed the context during a query.
13. When all steps have completed, the context is that of the last `ContextChanged`.
14. A composition exists only while the context is active and `ClipboardAccess` is
    `Handling`.

### 4.6 Timers

No timer changes a state.

- **Chord:** ends with the next key, a pointer press, or loss or suspension of the context.
  Apple's documentation of multi-stroke key bindings, "Text System Defaults and Key
  Bindings", mentions no timeout.
- **Lost `compositionend`:** the next event that contradicts the composition ends it.
- **Prohibited:** grace periods after `blur` or `compositionend`, and deferred changes to
  the text or the marked range.

### 4.7 Termination

Every chain of steps terminates if finitely many events are raised during its effects.
Unbounded recursion in the application is outside the scope of the input manager.

The variant is the following tuple in lexicographic order, evaluated after each step. Every
step of a chain after the first decreases it.

| Component | Value |
|---|---|
| **Events** | The number of events yet to be raised, directly or indirectly, during the effects of the chain, excluding events redelivered by `Replay` |
| **Preparation** | 1 if `Preparation` is `Holding`, otherwise 0 |
| **Queue** | The length of `held`, plus 1 if the step sends `Replay` |
| **Context** | 1 in `ContextActivating` and `ContextActive`, otherwise 0 |
| **Message** | 4 for `insertText:`, `setMarkedText:`, `doCommandBySelector:`, or a message to the application; 3 for the comparison; 2 for `unmarkText`; 1 for the query; 0 for `Replay` or no message |
| **Effects** | The number of browser effects of the step that can fail |

If an event was raised during the effects of the preceding step, **Events** decreases.
Otherwise, only an event redelivered by `Replay` can have changed the configuration since
the preceding step, and the first matching row applies:

| Result | Decreases | Reason |
|---|---|---|
| Any that ends the preparation | **Preparation** | The region returns to `Ready` |
| Any result of `Replay` | **Queue** | The next `Replay` removes its event from `held`, or no `Replay` is sent |
| `Failed` for the comparison, the query, or, in `ContextActivating` and `ContextActive`, a browser effect on the element | **Context** | The context is suspended |
| Any other result of a message | **Message** | The step sends a message of lower rank or none |
| Any other `Failed` for a browser effect | **Effects** | Only effects that were not performed are performed again. The message is the unsent one or none |

No component that precedes the decreasing one increases:

- **Preparation:** the region enters `Holding` only for a forwarded external event, never
  for a result.
- **Queue:** without an external event, `held` grows only if the end of a preparation
  forwards a `PasteRequested` to `ClipboardAccess` in `Waiting`, which decreases
  **Preparation**. `Replay` is sent only for a result of `Replay` or on resolution of
  access. If `ReadClipboard` fails without an intervening event, `held` is empty or
  `replaying` is `YES`, and no `Replay` is sent.
- **Context:** a context is activated only for an external event, including one forwarded
  at the end of a preparation.

No `Replay` is sent while another is pending. The chain of a redelivered event therefore
contains no `Replay` and terminates by the same variant. It ends with `Preparation` in
`Ready` and does not extend `held`: no composition exists in `Waiting` or `Draining`, so a
redelivered `PasteRequested` requires no preparation and enters `Waiting` directly.

### 4.8 Vocabulary

States, events, and effects carry exactly the listed properties, in addition to `name`.
Those not listed carry none. An absent value is `null`.

| Property | Value |
|---|---|
| `browserEvent` | The browser event; opaque and compared by identity. Only an event with a cancelable default action, a `Claim`, and a decision carry it. `null` in a `Recompose` raised for `compositionstart`; its decision has no effect |
| `window` | The window from which an event originates, or whose element an effect targets |
| `session` | The session of a context. Carries its own `window` |
| `code` | The physical key. Associates a `KeyRelease` with its key press |
| `kind` | `text`: a text-producing key. `copyOrCut`: Command-C, Command-X, or their equivalents. `shortcut`: any other key with Command or Control, or a function key. `other`: any other key |
| `isMarked` | `YES` if the event is refused as input for a previous context |
| `decision` | The arrival decision: `AllowDefault`, `PreventDefault`, or `null` if the event was not held or has no default action |
| `isPreparation` | `YES` if the message belongs to a preparation |
| `cause` | The `Paste`, `PasteAnswered`, `PasteRequested`, `Copy`, or `Cut` that a message executes; otherwise `null` |
| `action` | A selector or, in a `PasteRequested` and the message that executes it, the selector, target, and sender given by the application. Opaque to the statechart |
| `contents` | `strings`: maps `text/plain`, `text/rtf`, and `text/html` to the text that the clipboard holds in that format. `files`: the files on the clipboard |
| `range`, `replacementRange` | A `CPRange` in the text of the hidden element, or `null` for the selection |
| `selection` | A `CPRange` in the `text` that accompanies it. In a `CompositionSelection`, in the text of the composition |
| `rect` | A `CGRect` in the coordinate system of the window |

| State | Properties |
|---|---|
| `Waiting` | `action`, `session`, `held`, `replaying` |
| `Draining` | `held` |
| `Holding` | `event`, `isMarked`, `decision` |
| `Present` | `window` |
| `ContextNative`, `ContextSuspended`, `ContextActivating`, `ContextActive` | `session` |
| `Offered` | `key`, `session`, `decision` |
| `Claimed` | `key`, `session` |
| `Declined` | `key` |
| `Announced` | `range` |
| `Composing` | `text`, `selection`, `replacementRange` |
| `ChordPending` | `prefix` |
| `PasteAwaited` | `presses` |
| `Available` | `contents` |

An element of `held` consists of `event`, `isMarked`, and `decision`; an element of
`presses`, of `event`, `session`, and `isMarked`. `key` is the event of the key press.

| External event | Properties |
|---|---|
| `KeyPress`, `KeyTaken` | `browserEvent`, `window`, `code`, `kind` |
| `PasteKey`, `KeyRelease` | `browserEvent`, `window`, `code` |
| `ModifierChanged`, `PointerPress`, `PointerDrag`, `PointerRelease`, `Copy`, `Cut` | `browserEvent`, `window` |
| `Text` | `browserEvent`, `window`, `text`, `range` |
| `Command` | `browserEvent`, `window`, `selector` |
| `Recompose` | `browserEvent`, `window`, `range` |
| `Paste` | `browserEvent`, `window`, `contents` |
| `Unknown` | `browserEvent`, `window`, `type` |
| `CompositionStart`, `ElementChanged`, `ElementLostFocus`, `KeyboardRegained`, `KeyboardLost` | `window` |
| `CompositionText` | `window`, `text`, `selection` |
| `CompositionSelection` | `window`, `selection` |
| `CompositionEnd` | `window`, `text` |
| `ContextChanged` | `context` (`None`, `Native`, or `TextView`), `session` |
| `Claim` | `browserEvent`, `characters`, `session` |
| `ChordBegan` | `prefix` |
| `PasteRequested` | `action`, `session` |
| `ClipboardRead` | `contents` |
| `Replayed` | `event`, `isMarked`, `decision` |

`Replayed` is the event by which `Replay` redelivers a held event. It is impossible in any
state except `Draining`.

| Internal event, in order | Properties | Raised by |
|---|---|---|
| `Admitted <event>` | `event`, `isMarked`, `decision` | `ClipboardAccess`, which forwards the event to `Preparation` |
| `ActivationRequired` | | `Preparation`; `InputContext` activates the context |
| `CompositionEndRequired` | | `Preparation`; `Composition` ends the composition |
| `Forwarded <event>` | `event`, `isMarked`, `decision` | `Preparation`, which forwards the event to the other regions |
| `ContextSuspended` | | `InputContext` |

`<event>` is the name of an external event other than `ClipboardRead`, `ClipboardRefused`,
and `Replayed`, or `PasteAnswered`, which is only ever held and carries `contents`,
`action`, and `session`.

| Effect | Properties |
|---|---|
| `AllowDefault`, `PreventDefault` | `browserEvent` |
| `RestoreElement` | `window`, `text`, `selection` |
| `PositionElement` | `window`, `rect` |
| `EndComposition`, `TakeFocus`, `ReleaseFocus` | `window` |
| `ReportRefusal` | `type`: the name of the refused event or message, or the type of an `Unknown` |
| `InsertText` | `session`, `text`, `replacementRange` |
| `SetMarkedText` | `session`, `text`, `selection`, `replacementRange` |
| `DoCommand` | `session`, `selector` |
| `UnmarkText`, `Comparison`, `Query` | `session`, `isPreparation` |
| `SendEvent` | `session`, `event`, `prefix`, `cause`, `decision` |
| `SendAction` | `session`, `action`, `cause`, `decision` |
| `Replay` | `event`, `isMarked`, `decision` |

`InsertText`, `SetMarkedText`, `DoCommand`, `SendEvent`, and `SendAction` denote
`insertText:`, `setMarkedText:`, `doCommandBySelector:`, an event, and an action to the
application. `SendEvent` and `SendAction` carry a session only for a recorded press, a
`PasteAnswered`, or a `PasteRequested`.

| Message | Value |
|---|---|
| `Comparison` | `text`, `selection`, `rect`, `markedText` |
| `Query` | `text`, `selection`, `rect` |
| `SendEvent`, `SendAction` | `handled` |
| Any other | Not used |

## 5. AppKit boundary

### Objects

| Object | Responsibility |
|---|---|
| `CPTextInputClient` | The protocol that a text view adopts; corresponds to `NSTextInputClient` |
| `CPTextInputContext` | The input context of one text view; corresponds to `NSTextInputContext`. Reports key presses and changes of the text view to the input manager |
| `_CPInputManager` | Owns the kernel, raises the events of the boundary, and sends the messages of the statechart |
| `CPApplication` | Creates `_CPInputManager`. Requests each paste from it once the target of the action has been determined |
| `CPWindow` | Reports each change of the key window and of its first responder to `_CPInputManager` |
| `CPPlatformWindow` | Represents a browser window, in which it displays instances of `CPWindow`. Passes the events of the browser adapter to `_CPInputManager`, performs the run loop pass that follows them, and creates the `CPEvent` that corresponds to an event of the statechart |
| `CPTextView` | Adopts `CPTextInputClient`. Reports each change of its editability to `_CPInputManager` |
| `_CPFieldEditor`, `CPTokenField` | Edit text in an `<input>` or `<textarea>` element, and therefore have a native context |
| Browser adapter | Translates browser events into events of the statechart, and browser effects into calls to the browser's API. Obtains the `CPEvent` that corresponds to an event of the statechart from `CPPlatformWindow`. Returns `null` if there is nothing to send to the application |

The state of the boundary, apart from the configuration, consists of the messages in
progress, the pending coalesced events, the activated context, and the change count at which
the general pasteboard was last synchronized with the clipboard.

### Contexts

- **Current context:** that of the key window's first responder. It is `TextView` if the
  first responder's `inputContext` returns a context, `Native` if the responder leaves text
  entry to the browser, and otherwise `None`. `inputContext` returns `nil` for a view that
  does not adopt `CPTextInputClient` and for a text view that is not editable.
- **Session:** consists of the owner of the context, which is the `CPTextInputContext` or, for
  a native context, the first responder, and of the `CPPlatformWindow`. While both are
  unchanged, the current session is retained. The determination is therefore idempotent.
- **Resignation:** `CPWindow` ends the context, which raises `ContextChanged` with `None`,
  before it asks its first responder to resign and before it ceases to be the key window. A
  composition is therefore complete when the view, or its delegate, decides whether editing
  may end. `CPWindow` determines the next context once the change is complete. A view that
  refuses to resign retains its context with a new session.
- **Activation:** `CPTextInputContext` is activated while the statechart is in
  `ContextActive` with its session. `currentInputContext` returns the activated context.
  Each change sends `deactivate` to the previous context, then `activate` to the new one.

### Events

| Event | Raised when |
|---|---|
| `ContextChanged(context, session)` | The key window, its first responder, or the editability of the text view has changed. Carries a new session, unless the context is unchanged |
| `TextViewChanged` | The text, selection, or layout of the text view has changed. Coalesced: raised once, at the end of the run loop pass, and never during a message |
| `CompositionDiscarded` | The text view has called `discardMarkedText`, after relinquishing its marked text |
| `Claim(browserEvent, characters, session)` | `handleEvent:` finds no command for a text-producing key press, or a key press in a native context is left to the browser |
| `ChordBegan(prefix)` | `handleEvent:` determines that a key press begins or continues a multi-stroke key binding |
| `PasteRequested(action, session)` | The application is about to send `paste:`, `pasteAsPlainText:`, or `pasteAsRichText:`, and the action has a target |
| `PasteboardChanged` | The application has changed the general pasteboard. Coalesced: raised once, at the end of the run loop pass. Not raised for contents that originate from the browser's clipboard |

- **Events of the browser adapter:** processed in order. After the last event, the first error
  is thrown, and all others are passed to `CPLog.error`. An error does not prevent the
  remaining events, because the browser reports each of them only once. If `CompositionStart`
  were skipped, for example, the text composed afterwards would be refused.
- **Run loop:** `CPPlatformWindow` performs one pass after the events of each browser event
  and before the browser's event handler returns. Coalesced events are therefore raised
  before the next browser event, and `WriteClipboard` can still write into the event during
  `copy` or `cut`. Events that arise during another browser event, during an effect, or while
  a window is attached or detached cause no pass of their own, because that operation is not
  yet complete.
- **Coalescing:** the end of the run loop pass follows layout and display. An event pending
  during a message remains pending until the end of the next pass. The comparison and the
  query withdraw a pending `TextViewChanged`, because they have read the changed values. A
  typed character therefore causes one comparison.
- **Changes of the text view:** reported by `invalidateCharacterCoordinates`. `handleEvent:`,
  except for a text-producing key press, and `doCommandBySelector:` imply it, because
  either can change the text view.
- **Changes of the general pasteboard:** detected by its change count.
- **Paste requests:** the sending of an action by the statechart raises no `PasteRequested`.
  A paste that the application requests during that action does.
- **Without a browser adapter:** browser effects are discarded, and no clipboard contents
  arrive. A paste is sent immediately and raises no `PasteRequested`.

### Key presses

`interpretKeyEvents:` passes each key press to `handleEvent:` of the input context. The first
matching row applies:

| Condition | Result | Value of `handleEvent:` |
|---|---|---|
| The key begins or continues a multi-stroke key binding | `ChordBegan` | `YES` |
| The key has a key binding | `doCommandBySelector:` for each of its selectors | `YES` |
| The key produces text | `Claim` | `YES` |
| Any other | None | `NO` |

- **Chord:** the prefix of the message that delivers the key press precedes the key. A key
  that does not continue the chord is looked up independently.
- **Claim:** carries the browser event of the message that delivers the key press, or `null`
  if the application created the `CPEvent`, for example to remap a key. The session is
  that of the input context, or `null` if it is not the current one.
- **Native context:** a key press that the view leaves to the browser is claimed after the
  application has processed it, because the view can revoke its decision until then. The
  claim carries the session in which the key press was sent.
- **Unhandled key press:** sends `noResponderFor:` in the following cases. The browser then
  performs its own shortcut, such as Command-R.
  - The key press reaches the end of the responder chain.
  - `interpretKeyEvents:` finds neither a key binding nor text.
  - The application has no key window.
- **Command-V without a menu item:** has the key binding `paste:`. The key press is sent only
  after its `paste` event has supplied the contents, which `paste:` reads from the general
  pasteboard. Command-C and Command-X have no key binding: if unhandled, they are left to
  the browser, which dispatches a `copy` or `cut` event.
- **Key equivalents:** `CPMenu` handles the key equivalent of a menu item, even if the item is
  disabled and therefore sends no action. The browser then performs no command of its own.
  Exception: while an `<input>` or `<textarea>` element has the focus, the key equivalents of
  disabled items with the action `undo:`, `redo:`, or `pasteAsPlainText:` are left to the
  browser. Only the browser can perform these commands in the element.
- **Reserved keys:** `noResponderFor:` does not leave a key press to the browser if the
  application has reserved the key with a class method of `CPPlatformWindow`, such as
  `preventKeyCodesFromPropagating:`. Command-A is reserved by default. A reserved character is
  compared with `charactersIgnoringModifiers` and, for a letter or digit, with the key code.

### `CPPlatformWindow`

- **Adapter:** the class creates the adapter of the application, which `CPApplication` passes
  to `_CPInputManager`. Without a DOM, it returns `nil`.
- **Browser windows:** `CPPlatformWindow` attaches its browser window to the adapter before it
  registers its own event listeners. If the browser window gains or loses the focus, the event
  `KeyboardRegained` or `KeyboardLost` therefore precedes the change of the key window. When
  the page is closed, `CPPlatformWindow` first resigns the key window, which ends the context,
  and then detaches the browser window. `ReleaseFocus` therefore finds the window attached.
- **Key events:** `isARepeat` is the value reported by the browser.
- **Mouse events:** the window in which a button was pressed receives all events until the
  release of that button. One finger on a touch screen acts as the left mouse button. The
  application receives no `CPEvent` in the following cases:
  - The press or release of another button, while a button is pressed.
  - A release without a press, for example of a button that was pressed outside the page.
  - Any event during a native drag and drop operation.
- **Press on an `<input>` or `<textarea>` element:** a text field displays such an element
  during editing or selection of its text. The application receives the press, its drags, and
  its release. All of them are left to the browser, which positions the insertion point and
  selects text. A view can revoke this decision for each event. `_CPFieldEditor` leaves its
  selection unchanged on the press, and revokes the decision for the drags. It extends the
  selection and scrolls the text itself: Safari stops extending the selection when the
  pointer leaves the element. A drag after a Shift-press or a press on selected text remains
  left to the browser.
- **Native drag and drop:** if enabled, a press is left to the browser, whose default action
  starts the drag. A view can revoke this decision.
- **Events outside the scope of the input manager:** `CPPlatformWindow` has its own listeners
  for movements of the mouse without a pressed button, gestures with several fingers,
  scrolling, resizing, the context menu, drag and drop, and the focus of the browser window.

### Messages

| Message | Sent for |
|---|---|
| `insertText:replacementRange:` | `Text`, `CompositionEnd`, and `Claim` if the browser will not deliver the text |
| `setMarkedText:selectedRange:replacementRange:` | `CompositionText`, `CompositionSelection` |
| `unmarkText` | A composition ended by another event, and cleanup |
| `doCommandBySelector:` | `Command` |
| The comparison | Activation, `TextViewChanged`, `ElementChanged`, `CompositionDiscarded`, refused text of a composition, and cleanup |
| The query | A result of `unmarkText` |
| An event to the application | `KeyPress`, `KeyTaken` without a context, `KeyRelease`, `ModifierChanged`, `PointerPress`, `PointerDrag`, `PointerRelease`, and `Paste` with a recorded press |
| An action to the application | `Paste` without a recorded press, `PasteAnswered`, `PasteRequested`, `Copy`, `Cut` |

- **To the text view:** each message requires a session and cannot be constructed without
  one.
- **To the application:** the session is optional. An action is sent with
  `sendAction:to:from:` and is never converted into a message to the text view. The action
  of a `PasteRequested` retains its target and sender; every other action has neither.
- **Validity:** a message with a session is valid until that session ends. A message without
  a session is always valid.
- **`handled`:** `NO` in the following cases, and otherwise `YES`. The return values of
  `performSelector:` and `doCommandBySelector:` are never used.
  - `sendAction:to:from:` returns `NO`.
  - No key equivalent matches a key press, and the event reaches `noResponderFor:`.
  - The view leaves the event or the action to the browser. This applies to every message in
    progress: if a key equivalent sends an action that the view leaves to the browser, the
    key press is left to the browser as well.
  - The browser adapter returns no `CPEvent`.
- **Ranges:** the hidden element holds the text from the beginning of the paragraph to the
  end of the selection. The boundary converts ranges between this text and that of the text
  view by the location of the paragraph. By invariant 11, the element and the text view
  agree when the browser raises an event.
- **The comparison and the query:** `text` and `selection` are those of the hidden element.
  `rect` is that of the selection, from `firstRectForCharacterRange:actualRange:`. A text
  view without a selection is treated as if the insertion point were at the beginning of its
  text.
- **Reading text:** from `attributedString` if the text view implements it, and otherwise
  from `attributedSubstringForProposedRange:actualRange:`.
- **Paste contents:** the clipboard contents are written to the general pasteboard before
  the paste message is sent. The first matching row applies:

  | Contents | General pasteboard |
  |---|---|
  | No text and no files | Unchanged. The application may hold types that the clipboard cannot |
  | No files, the plain text of the general pasteboard, disregarding the kind of line ending, and either no RTF or the same RTF | Unchanged. It retains the types that the clipboard cannot hold |
  | No files, no plain text on either, and the same RTF, as for an image copied without surrounding text | Unchanged, for the same reason |
  | Any other | Replaced by the text in each format and by item providers for the files |
- **Undo:** each insertion is one edit. Changes to marked text register no undo; a completed
  composition is one undo step.
- **Veto:** an edit vetoed by the text view is `Completed`, because the message was
  delivered; the comparison exposes the outcome. `Rejected` denotes only an unsent message.
- **Queries:** the comparison and the query modify neither the text view nor the context.
- **Character boundaries:** no layer splits a surrogate pair. Grapheme clusters are the
  responsibility of the text view's commands.

### `CPTextView`

- **Context:** `inputContext` returns `nil` while the text is read-only, while a placeholder
  is displayed, and without a text storage.
- **Key presses:** `keyDown:` passes each key press to `interpretKeyEvents:`. In read-only
  text, commands that move the insertion point or change the selection are performed, and
  text is refused.
- **`copy:`, `cut:`:** write the selected text to the general pasteboard. Without a
  selection, neither has an effect; in read-only text, `cut:` has none. The general
  pasteboard and the clipboard then retain their contents.
- **`paste:`, `pasteAsPlainText:`:** insert the text on the general pasteboard. `paste:`
  retains its attributes, if the text view is a rich text view, and inserts images if the
  pasteboard holds no text. Text and an image can represent the same content: a spreadsheet,
  for example, copies cells as text and also as an image of these cells. Only the text is
  inserted, so that the content appears once and remains editable.
- **Undo:** one paste is one undo step, including the spaces inserted between a pasted word
  and its neighbors. All of its insertions occur in one run loop pass.

### Text fields

A text field edits its text in an `<input>` or `<textarea>` element, through the window's
field editor or, for a token field, directly. The first responder is the field editor or
the token field.

- **Key presses:** left to the browser, except for the commands that the first responder
  performs itself, such as `insertNewline:`. The field editor also leaves a Command-V that
  no menu item handles to the browser; a token field performs it as `paste:`.
- **`copy:`, `cut:`, `paste:`:** performed by the first responder, and therefore `handled`.
  `copy:` and `cut:` write to the general pasteboard, and `paste:` reads from it.
  `PasteboardChanged` writes the text to the browser's clipboard. A secure text field ignores
  `copy:` and `cut:`, which changes neither the general pasteboard nor the clipboard.
- **Changes made by the application**, including `cut:` and `paste:`: performed with
  `document.execCommand()` (`insertText`, `delete`), which records them in the browser's undo
  history. Setting the `value` of the element discards all recorded changes. It is set only if
  the element lacks the focus or the browser refuses the command.

## 6. Browser adapter

### Events

- The adapter classifies each event by its own values and by the contents of the hidden
  element. All decisions that depend on earlier events belong to the statechart.
- Composed text and other text are distinct kinds of event, distinguished by event type and
  `inputType`.
- The adapter encapsulates all browser differences, including `isComposing`, `keyCode` 229,
  and the modifier keys of each operating system.
- Only trusted events are accepted. An unknown type maps to the explicit event
  `Unknown(type)`, which the statechart refuses with `PreventDefault`.
- Automatic key repeat is passed as a value.
- Each event identifies its originating window.
- An event that the browser dispatches solely to execute an effect is part of that effect
  (e.g., the `copy` event of `document.execCommand("copy")`, or the `blur` event of the
  hidden element during `EndComposition`).
- All events of the statechart that result from one browser event are passed to the platform
  window in a single call, before the browser's event handler returns. A browser event without
  meaning for the statechart causes no call.

| Browser event | Event of the statechart |
|---|---|
| `keydown` | The first match: `ModifierChanged` for a modifier key; `KeyTaken` for a key consumed by an input method, identified by `keyCode` 229, the key name `Process`, or the key name `Dead` without Command or Control; `PasteKey` for Command-V or its equivalent; otherwise `KeyPress` |
| `keyup` | `ModifierChanged` for a modifier key; otherwise `KeyRelease` |
| `keypress` | None; duplicates `keydown` |
| `beforeinput`: `insertText`, `insertReplacementText` | `Text(text, range)`, or `Unknown(type)` if the event carries no text. The range is the target range of the event, if it differs from the selection set by `RestoreElement` (e.g., an accent chosen from a popup replaces the letter before the insertion point) |
| `beforeinput`: a type in the command table | `Command(selector)` |
| `beforeinput`: `deleteByComposition` | `Recompose(range)` |
| `beforeinput`: `insertCompositionText`, `insertFromComposition`, `deleteCompositionText` | None; `input` and `compositionend` report the change |
| `beforeinput`: any other type, such as formatting, lists, links, dropped text, or `insertFromPaste` | `Unknown(type)` |
| `compositionstart` | `CompositionStart`. If the selection of the element differs from that set by `RestoreElement`, the composition replaces the text selected by the browser, and `Recompose(range)` precedes it with that selection and without a browser event (e.g., Firefox composes an accent chosen from a popup) |
| `compositionupdate` | None; `input` follows it |
| `input`: `insertCompositionText` | `CompositionText(text, selection)` |
| `input`: `insertFromComposition`, `deleteCompositionText`, `deleteByComposition` | None; `compositionend` or the next `input` reports the change |
| `input`: any other type | `ElementChanged`; the browser modified the element although its default action was prevented |
| `compositionend` | `CompositionEnd(text)` |
| `selectionchange` | `CompositionSelection(selection)`, if the selection of the element differs from the last one set or reported. A typed character therefore raises none. Outside a composition, the selection refers to the text of the element |
| `select` | None |
| `copy`, `cut`, `paste` | `Copy`, `Cut`, `Paste(contents)` |
| `beforecopy`, `beforecut`, `beforepaste` | None. The adapter prevents their default action, so that the browser enables its commands without a selection or an editable element |
| `clipboardchange` | None; the clipboard is read only for a paste |
| `blur` of the hidden element | `ElementLostFocus`, if no other element, such as an `<iframe>`, receives focus and the document retains it. Otherwise none, because the application follows the focus with a change of its first responder |
| `focusout` of the hidden element | None; duplicates `blur` |
| `focus`, `focusin` of the hidden element | None |
| `focus`, `blur` of a window | `KeyboardRegained(window)`, `KeyboardLost(window)`. The adapter also raises `KeyboardRegained` when a window is attached whose document has focus, and `KeyboardLost` when a window is detached |
| `visibilitychange`, `pagehide` | `KeyboardLost(window)`, if the page becomes hidden |
| `mousedown`; `mousemove` with a pressed button; `mouseup` | `PointerPress`; `PointerDrag`; `PointerRelease` |
| `touchstart`, `touchmove` with one finger; `touchend` of the last finger, `touchcancel` | `PointerPress`, `PointerDrag`; `PointerRelease` |
| `pointerdown`, `pointermove`, `pointerup`, `pointercancel` | None; the default action of `mousedown`, not that of `pointerdown`, moves the focus and the selection |
| Other movements of the mouse, gestures with several fingers, and scrolling | None; outside the scope of the input manager |
| The answer to `ReadClipboard` | `ClipboardRead(contents)`, `ClipboardRefused` |

For the element of a native context, only keys, `copy`, `cut`, `paste`, and pointer events are
reported. All other events belong to the browser.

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
| `AllowDefault`, `PreventDefault` | Permits or prevents the default action of the browser | Each cancelable event |
| `RestoreElement` | Synchronizes the hidden element with the selection of the text view and its text from the beginning of the paragraph to the end of the selection. Writes only the differing part of the text | A matching comparison and a completed query, without a composition |
| `PositionElement` | Positions the element at the insertion point | The same, also during a composition |
| `EndComposition` | Ends a composition in the browser | A composition ended by another event, and a refused `CompositionStart` |
| `TakeFocus` | Gives the element the browser's keyboard focus | Activation, `ElementLostFocus` |
| `ReleaseFocus` | Removes the focus from the element | A change from a text view to no context |
| `ReadClipboard` | Requests the clipboard contents from the browser | `PasteRequested` |
| `WriteClipboard` | Writes the contents of the general pasteboard to the browser's clipboard: into the event during `copy` or `cut`, and otherwise through `document.execCommand("copy")` | `PasteboardChanged` |
| `ReportRefusal` | Reports the type of a refused event or message, never its text | Each refusal |

`AllowDefault`, `PreventDefault`, and `ReportRefusal` cannot fail. The AppKit boundary passes
the effects to the adapter unchanged, except that it adds the `contents` of the general
pasteboard to `WriteClipboard`.

- **`EndComposition`:** removes the focus from the element and returns it, because no browser
  offers a method that ends a composition. Has no effect on an element without focus.
- **`TakeFocus`, `EndComposition`:** fail if the element does not have the focus afterwards.
- **`WriteClipboard`:** fails if the browser refuses access, for example because the
  application copied without a key press or a click. If the general pasteboard holds no
  text, empty text is written. Otherwise, the clipboard would retain earlier text, and the
  next paste would insert it.
- **`ReadClipboard`:** calls `navigator.clipboard.read()` in the window with keyboard focus.
  Fails if the page has no access to the clipboard, as on an insecure connection. Images are
  returned as files.
- An effect on a window that is not attached fails.

### Hidden element

The hidden element receives the browser's text input events on behalf of the text view. The
browser opens its popup for composed characters (e.g., accented letters) at the insertion
point of this element. Typed text is inserted by the text view; its insertion into the
element is prevented. The browser changes the element only during a composition, and no
browser effect modifies its text or selection meanwhile. Text found in the element is never
interpreted as typing.

- **Type:** a `contenteditable` element, because `getTargetRanges()` returns no range for an
  `<input>` or a `<textarea>`.
- **Text:** a single text node that preserves white space. The browser can divide, replace,
  or remove it during a composition; `RestoreElement` then creates it anew.
- **Position:** the lower right corner of the element coincides with that of the `rect` of
  `PositionElement`, because the text of the element ends where the selection of the text
  view ends. The position therefore requires no measurement of the text, which is laid out
  from left to right in every script. It follows
  `firstRectForCharacterRange:actualRange:` after each layout change.
- **Appearance:** invisible, and not a target of pointer events. The browser's automatic
  correction, capitalization, spelling, and suggestions are disabled.
- **Lifetime:** from the attachment of the window until its detachment. The class
  `cpdontremove` retains the element when `CPPlatform` removes the original contents of the
  page.
- **Assistive technologies:** outside the scope of this specification, which must not impede
  their later support. The element therefore remains in the accessibility tree, and changes
  of its selection are reported outside a composition as well.

### Browser assumptions

Bounded reachability exploration relies on these assumptions, which are verified in each
browser.

- The text of a key press arrives before the next key press. A `paste` event can arrive
  after subsequent keys.
- According to the WebKit, Blink, and Gecko sources, each Command-V with `AllowDefault` is
  followed by a `paste` event, even if the clipboard is empty.
- `deleteByComposition` is immediately followed by `compositionstart`, except for selection
  changes.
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

1. **Kernel:** its laws, using minimal statecharts, including incomplete, ambiguous, and
   erroneous ones. The exploration procedure is tested against statecharts with known
   faults.
2. **Statechart:** its invariants under bounded reachability exploration, including browser
   effect failures during cleanup, and the variant in section 4.7 for every step without an
   intervening event. Every cell of the trace in section 4.4 is a test.
3. **AppKit boundary and browser adapter:** their conversions, using plain values and a
   minimal text view that adopts `CPTextInputClient`.
4. **Integration:** whether each browser dispatches the events that the statechart assumes,
   and whether the input manager works with `CPTextView`. These tests are decisive: if one
   contradicts this specification, the specification is wrong and is corrected first.

## 8. Open questions

- The events produced by dead keys in each browser on Windows and Linux.
