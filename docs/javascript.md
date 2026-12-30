# A JavaScript engine written in Blood

**Decision:** implement ECMAScript, its built-ins, garbage collection, regular expressions
and browser bindings in Blood. JavaScript is guest input. Neither the browser nor its test
driver can invoke another JS engine, delegate a missing feature to the OS, or compile page
source by spawning a program. An unsupported feature is a recorded gap.

**Proposed starting design:** a standalone interpreter with a small, validated stack
bytecode. An explicit stack lets us pause for a browser operation, inspect every live value
during collection, meter execution and run recursive JS without recursive Blood calls.
The interpreter is the reference for every faster tier, including the JIT now in scope. See
[the direction](waves.md). Persistent bytecode caches remain outside the initial scope.

## Interpreter contract for compiler work (wave 3)

Use the private `engine/js` types as the reference. This is a source-level contract within
the JS package. Blood enum discriminant values, field offsets and a native calling convention
are **not frozen**. No compiled-code entry point exists yet.

- **Values.** Object and environment descriptors use `Stored` (`stored.blood`), a Blood
  `Copy` enum tested at 16 bytes on arm64. Immediates are undefined, null, boolean, binary64
  and host ID. Object and function payloads are generation-checked raw `Cell` keys. A function
  cell supplies `function_body` and its captured `parent`. Text, native and builtin slots
  hold generation-checked keys in the realm's separate `Payload` pool. Strings contain UTF-16
  units including lone surrogates. Collector marks follow both pools; dense positions move on
  sweep. Never persist a dense position or borrowed address across a safepoint. Operand stack,
  frame temporaries, constants and host calls still use owned `Value`; `pack` and `unpack`
  convert descriptor values. A compiler must materialize owned operands on interpreter entry.
- **Code.** A `Body` is addressed by realm-local index, an `Op` by zero-based instruction
  index. Targets are absolute indices within that body. `Binary` and `Unary` use the tags in
  `operators.blood`. Calls carry arity, method and construction bits; `Read.keep` counts saved
  operands. `Parameter` addresses a validated parameter index. Direct calls to eligible
  functions keep callee and arguments in `Frame.prefix` stack entries below `base`. Parameter
  `i` lives at `base - prefix + 1 + i`; unwind removes the entire prefix. For zero prefix,
  resolve via the parameter name in the environment. Preserve the prefix across safepoints.
  Remaining load/store names, short-circuit operators and literal values still have owned
  operands. `stack_map` validates reachable edges, handler entry and stack effects before
  installation. `heights[pc]` is the operand count relative to `Frame.base` **before** normal
  dispatch; `None` means unreachable. Never enter compiled code at an unreachable instruction.
- **Feedback.** Each body reserves at most 64 entries, indexed by PC for its first 64 ops.
  Unary/binary, call and property sites record input type bitsets and a layout or target hint.
  A change sets `varied` permanently. Object hints hash ordered own names only. Collisions,
  descriptor mutations and prototype mutations are possible. Treat feedback as advisory.
  Any future cache must guard the key, receiver, descriptor flags and relevant prototype
  chain, and validate generations. Feedback owns no guest references.
- **Safepoints.** The dispatch loop may yield between completed instructions. A guarded
  discarded string append can retire six straight-line operations together when no guest
  code can intervene. Exit compiled code **before** an unsupported operation: save the next
  PC, exact operand stack and base, lexical scope and level, receiver, construct/listener
  state, pending completions, exception and remaining task credit. Use the interpreter for
  host requests, exception routing, conversions, iteration and joins. Their continuation
  states can have a noncanonical stack and resume at `pc - 1` for conversion or replay.
  Never re-execute a completed side effect. Only collect with all roots materialized and no
  unanswered host request. `run` returns `Yield`, `Request` or `Done`; yields preserve task
  credit. The page requests 256 steps (one in stress mode) with an independent 8,388,608
  work-unit policy. Standalone realms default to 1,000,000. Bulk charges can cross a slice.

## One language package, two hosts

```text
tools/test262 ────────────────────────────→ engine/js → engine/text
                                              ↑
engine/page → engine/bindings ─────────────────┘
     │              │
     └──────────────┴─────────────────────→ engine/dom → engine/text
```

These are dependency directions; `page` also drives `js` directly. `engine/js` has
`caps: []`, no FFI, no ambient services and no dependency on DOM or UI types. The standalone
test host supplies a fresh realm, harness operations and fixture modules. The page host
supplies Web IDL objects, event delivery, script policy and module loading. Both run the
same interpreter. Clocks, entropy and locale data enter as controlled inputs.

Keep one `js` package initially. The following are subjects within it, created as needed.
Expose compilation, execution, rooting and host operations at its root. Keep heap layouts,
opcodes, parser states and dispatch details private. A new folder alone grants no new access.

| Subject | Owns | First independent evidence |
|---|---|---|
| `source` and `lexer` | Code-unit spans, line terminators, escapes, identifiers, lexical goals | Division versus a regexp literal, template substitutions, line breaks after `return` |
| `parser` and `scope` | Script/module grammar, strictness, automatic semicolon insertion, declarations and early errors | Valid and invalid pairs differing by one token or directive; parse negatives execute nothing |
| `bytecode` | Immutable instructions, constants, source map, handler ranges, stack limits | Reject invalid targets, operands, inconsistent stack heights and underflow before dispatch |
| `value` and `object` | Tagged values, references, property keys, descriptors, prototypes and internal methods | Signed zero, `NaN`, conversion order, getter receiver, inherited setters and key order |
| `heap` | Agent-local handles, roots, tracing, limits and reclamation | Collect after each eligible allocation; reachable objects survive and disconnected cycles disappear |
| `vm` and `realm` | Frames, environments, `this`, intrinsics, exception handlers and continuation state | Closures, temporal dead zone, nested calls, `finally`, separate globals and bounded recursion |
| `builtins` and `regexp` | Library objects, iterators, arrays, typed arrays, JSON, dates and ECMAScript regexp semantics | Descriptor attributes, capture indices, string coercions and stateful `lastIndex` |
| `jobs` and `modules` | Promise reactions, async continuations, module records, linking, live bindings and evaluation | Microtask order, a cyclic import, a failed link and a rejected top-level await |

### From source to execution

1. Keep immutable source with an identity and line index. Preserving UTF-16 offsets matters
   for escapes, diagnostics and `eval`. The parser requests the lexical goal for `/` and
   template tails. Retain line-terminator information even across skipped comments.
2. Build syntax in a typed `std.arena.Arena`. Use explicit parser and traversal stacks.
   Resolve scope and early errors before executing anything. Keep an identifier reference
   distinct from the result of reading it: method calls need the receiver.
3. Lower syntax into a code object with functions and source spans. Check every reachable
   instruction path, including exception edges. Only internally built, validated code objects
   may run. Release parser scratch; retain source information required by observable APIs.
4. A bounded dispatch loop advances frames. Language completions represent normal results,
   return, throw, break and continue, including labels. `finally` can replace a completion.
   A Blood `fails` value represents an implementation failure; a JS throw carries a JS value.
   Invalid JS must never cause a Blood assertion or indexing trap.
5. `eval` and function constructors, once supported, enter the same frontend with the correct
   realm, scope, grammar and policy. Module resolution asks the host for a module record.
   The browser enforces origin, content type, CSP and Fetch rules before supplying source.

### Values and identity

- **Strings:** represent ECMAScript strings and Web IDL `DOMString` as immutable sequences of
  UTF-16 code units. Start with `Vec<u16>` behind a handle. A lone surrogate is a valid unit.
  Use `std.utf16` for conversions and lossless WTF-8 if storage demands it. Convert to scalar
  text with replacement only at a `USVString` boundary. Indexing and `.length` count units;
  string iteration combines valid surrogate pairs. Blood `str` alone cannot represent this.
- **Numbers:** use `f64`, with separate equality operations for strict equality, `SameValue`
  and `SameValueZero`. Test conversions for signed zero, infinities, `NaN`, integer boundaries
  and the decimal/exponent cutovers. Blood's [shortest formatter][float] can emit `-0.0`,
  `1e16` and `inf`; JS string conversion requires `0`, `10000000000000000` and `Infinity`.
  Own the ECMAScript spelling, numeric grammar and coercion rules.
- **BigInt:** trial [std.bigint.BigInt][bigint] for arithmetic. Check size and operation
  limits before calling it; translate specified errors such as division by zero into JS
  exceptions. Never narrow an unchecked exponent or transparently mix BigInt with Number.
- **Objects:** begin with explicit tags and ordinary property descriptors. Keep symbol
  identity independent of its description. Separate the lookup index from specified property
  enumeration order: array indices first in numeric order, then strings and symbols in their
  respective creation orders. Arrays, proxies and typed arrays need their own internal methods.
  Any conversion or property operation capable of invoking user code needs a continuation.
- **RegExp and JSON:** implement the specified semantics in Blood. `syntax` highlights JS,
  `regex` offers its own dialects, and `std.json` decodes data. None implements the JS APIs.
  Test UTF-16 indexing, Unicode modes and captures, and for JSON test lone surrogates,
  property order, revivers, replacers and user-defined `toJSON`.

## Heap ownership and the DOM

Blood manages the interpreter's own storage. Guest objects form a graph with cycles. Start
with one heap per ECMAScript agent, shared by its realms. An agent is the unit that executes
one script stack at a time. A realm has its own global environment and intrinsics. A tab,
frame, document and realm have different lifetimes.

1. Use generation-checked `std.SlotMap` handles scoped to the owner. No pointers into
   growable buffers survive mutation. A slot can move in memory during removal. Stable
   identity comes from the handle. Charge object payloads, backing stores and metadata.
2. At explicit safe points, stop that agent and mark iteratively from live realms, frames,
   operand stacks, environments, modules, queued jobs, exceptions, temporary roots and
   host-held references. Reserve tracing scratch before admitting new objects. Sweep unmarked
   slots and invalidate handles. Start with full collections; measure pauses before complicating it.
3. `engine/bindings` maintains the association between a DOM node and its wrapper in the
   relevant realm. Repeated exposure must preserve identity. A detached node may still be
   reachable through script. An identity cache alone must keep neither side alive forever.
4. Coordinate tracing at the page boundary. Starting from live documents and JS roots, follow
   DOM children and related nodes, registered listeners, reachable wrappers and captured JS
   references across both stores until neither side discovers new work. Preserve observable
   wrapper state while its node is live. Sweep only after both agree. Neither store imports
   the other. `WeakMap` needs a further ephemeron fixed point; defer weak references and
   finalization until their liveness and job semantics have dedicated tests.

**Required counterexample:** make a node reference a listener whose closure captures the
node. Removing it from the document while a script retains the wrapper must preserve the
listener and custom properties. Drop the final root and collect: both sides must be released.
Reusing either slot must leave old handles invalid. A collector that treats every listener
as a permanent root must fail this test.

## Calls across the browser boundary

The interpreter can finish, throw, suspend for a host operation, yield for a scheduling
budget or terminate. A suspended frame owns its operands and rooted arguments. Bindings
validate the receiver and realm, perform Web IDL conversions in order, and return a result,
throw or request a nested JS call. Never hold an exclusive DOM or heap borrow while invoking
guest code. The renderer services synchronous property reads locally.

Example: a parser-blocking script calls `dispatchEvent`. A listener mutates the document and
queues a promise reaction. The listener runs before `dispatchEvent` returns. The outer script
continues before the reaction. At the next required microtask checkpoint, drain the ordered
queue, including newly enqueued jobs. Resume the parser at its saved insertion point according
to HTML's script processing rules. Preserve this order even if execution yields for CPU time.
The [first offline page](first-page.md) isolates this ordering with `queueMicrotask` before
we need promises, event dispatch or timers.

Count source size, tokens, nesting, emitted instructions, frames, heap bytes, job backlog and
execution work. Charge expensive built-ins and regexp steps too. A soft yield preserves the
current turn and permits cancellation; it cannot admit unrelated script into the middle of
that turn. A hard host termination is outside JS exception handling. The browser can stop a
runaway renderer even if it never reaches another safe point.

## What earns a compatibility claim

Use the [ECMA-262 draft snapshot][spec] and [Test262 snapshot][suite] as proposed reference
points. The [offline runner](../tools/test262/README.md) measures the three pinned directories.

| Order | Gate |
|---|---|
| 1 | Unit tests for strings, numbers, descriptors and completion propagation. Golden tokens, trees and bytecode plus early-error cases. These are local results. |
| 2 | A standalone shell can run the applicable Test262 harness files in our interpreter. Prove the runner with intentional wrong-phase, wrong-type, timeout and missing-include cases. |
| 3 | Pin test paths and variants for expressions, declarations, functions, closures, control flow and objects. Compare with collection at every safe point and with ordinary collection. |
| 4 | Expand by named cohorts: built-ins, RegExp, promises, modules, generators, async, buffers and agents. Track internationalization separately against ECMA-402. |
| 5 | Run WPT for Web IDL, DOM, HTML script order and event loops. Check cross-realm identity, navigation during callbacks and stale jobs against the actual page scheduler. |

Follow [Test262's interpretation rules][runner]: preserve input bytes, use a fresh realm per
variant, run strict and non-strict where required, respect `raw`, `module`, `includes` and
`async`, and keep `_FIXTURE` files out of standalone enumeration. Match negative results by
phase **and** error constructor. Require explicit asynchronous completion. Record unsupported
host hooks, features and harness failures separately. A missing test, crash, timeout or
unexpected skip cannot count as a pass. The detector must fail if a previously passing test
disappears even when the aggregate count rises.

[float]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/std/text/float.blood#L648-L662
[bigint]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/std/bigint/arith.blood#L518-L560
[spec]: https://github.com/tc39/ecma262/tree/db75a09a00ea648ad4e66657162e7b43f21922f8
[suite]: https://github.com/tc39/test262/tree/3bdf15a6e251c469fea90cc613486b84272785a7
[runner]: https://github.com/tc39/test262/blob/3bdf15a6e251c469fea90cc613486b84272785a7/INTERPRETING.md
