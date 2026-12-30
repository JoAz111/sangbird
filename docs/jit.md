# Native tier experiment: Darwin arm64

**Yes.** Blood 0.0.25 can map, publish and call ARM64 code entirely in Blood. This is an
offline compiler laboratory. Only `jitlab` and native tests request the adapter. No page,
script engine, app or renderer reaches it. There is no JavaScript performance claim here.

## Evidence and reproduction

From the repository root on macOS arm64, with the frozen package cache:

```sh
export PATH="$HOME/.blood/bin:$PATH" BLOOD_OFFLINE=1 BLOOD_JOBS=1 BLOOD_THREADS=1
mkdir -p out
nice -n 15 blood --frozen test platform/codemem
nice -n 15 blood --frozen test engine/jit
nice -n 15 blood --frozen test tools/jit --engine native --release
nice -n 15 blood --frozen test 'jit.branch validation agrees with the allowed interval' --fuzz 24
nice -n 15 blood --frozen bench -k jit_compile --samples 5
nice -n 15 blood --frozen build jitlab.main -o out/jitlab
nice -n 15 ./out/jitlab
otool -L out/jitlab
nm -u out/jitlab
```

The add test writes `add x0,x0,x1; ret` and gets 42 for (19,23). See Blood `427981f4d5a5`
`std/rt/{sys,libc}.blood` (private mapping interface and protection flags), `blood guide ffi`
and `pkg/jni/jni.blood` (typed vtable dispatch). An `@indirect` extern operation consumes the
first u64 as its target. The remaining arguments use the C ABI. No trampoline, callbacks,
extra libraries or C sources. `otool` listed only libSystem. The tool needs an empty FFI
grant to provide `std.Unsafe` outside the Darwin service; private operations keep raw
addresses inside `platform/codemem`. `engine/jit` has empty caps and no dependencies.

Darwin SDK `usr/include/sys/mman.h`: `0x1802` = ANON | PRIVATE | JIT, `7` requests the
maximum read/write/execute permissions. **Effective W^X is per thread.** Refuse unsupported
hosts before mapping. `pthread.h`: switch the publishing thread to writable/non-executable,
copy once, switch back to executable/non-writable. No callbacks, allocation or suspension in
that interval. `libkern/OSCacheControl.h`: invalidate the instruction cache over the written
range before entering. Synchronous return precedes `munmap`. No address escapes. These calls
ran successfully; no independent hardware permission probe or concurrent writer test ran.

For Hardened Runtime, give only the eventual JIT renderer `com.apple.security.cs.allow-jit`.
No unsigned executable memory, disabled library validation or disabled page protection needed.
The optional `com.apple.security.cs.jit-write-allowlist` **forbids** this direct toggle API
(`pthread.h:656–666`); adopting it requires the allowlisted callback API and a fresh review.
See WebKit `Source/JavaScriptCore/jit/ExecutableAllocator.cpp:132`. Local ad hoc control:

```sh
cat > out/jit.plist <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>com.apple.security.cs.allow-jit</key><true/></dict></plist>
PLIST
cp out/jitlab out/hardened
codesign --force -s - --options runtime --entitlements out/jit.plist out/hardened
nice -n 15 ./out/hardened   # passed both workloads
cp out/jitlab out/denied
codesign --force -s - --options runtime out/denied
nice -n 15 ./out/denied     # exit 1, no measurements
```

This did not test distribution signing, notarization, App Sandbox or arm64e.

## What the compiler accepts

`jit.Op` is temporary compiler IR with no serialization or JS opcode assignments. Each
function receives one integer. Four signed 64-bit slots (modular add/sub/mul) and four
binary64 slots (add/sub/mul/div) map directly to x2–x9. Doubles travel as bits except in
d0/d1 during arithmetic and comparisons. Entry initializes all slots. Ordered floating LT
uses MI after FCMP to exclude unordered NaN. A private leaf square helper exercises BL/RET;
there is no ABI yet for allocating or throwing VM calls. Self calls spill every slot in
pairs. The outer frame stores the exit reason through its third argument. x18 is untouched.

The pure interpreter owns an explicit call stack. Both paths cap active frames at 128
(about 10 KiB generated stack including spills) and debit a caller-supplied fuel counter on
self calls and every backward branch instruction, even a conditional that falls through.
The benchmark supplies 30 million. Status 0 returns raw bits, 1 reports fuel exhaustion,
2 depth exhaustion and 3 + IR index identifies a failed guard. A nonzero status discards
result bits. These are exit signals; no JS frame reconstruction exists. The lab can replay
pure inputs from entry. Never replay observable effects this way.

The compiler validates up to 4,096 operations including unreachable instructions, slot
classes, indices, targets and final return. It rejects unsupported programs with `None`.
The buffer and adapter cap each image at 65,536 words (256 KiB); each op has bounded emission,
fixups and literal storage. Labels resolve only inside text. The aligned literal pool follows
RET. No veneers: signed imm19 and imm26 overflows reject compilation. Single-threaded lab
runs own one image at a time. Mapping or release failure returns `None`; the driver stops.

Independent encoder check: assemble this excerpt, then compare the instruction words with
`engine/jit/arm_tests.blood`. The branch PC is the current word, including for negative deltas.

```sh
clang -x assembler -c -o out/arm.o - <<'ASM'
start:
 stp x29,x30,[sp,#-16]!
 mov x29,sp
 stp x2,x3,[sp,#-16]!
 ldp x2,x3,[sp],#16
 ldp x29,x30,[sp],#16
 add x2,x3,x4
 sub x2,x3,x4
 mul x2,x3,x4
 cmp x3,x4
 fmov d0,x3
 fmov d1,x4
 fmov x2,d0
 fadd d0,d0,d1
 fsub d0,d0,d1
 fmul d0,d0,d1
 fdiv d0,d0,d1
 fcmp d0,d1
 b.mi start
 bl start
 b start
 ldr x2,end
 subs x10,x10,#1
 b.lo start
 cbz x11,start
 sub x11,x11,#1
 add x11,x11,#1
 mov x2,x3
 mov x2,#0
 ret
end:
 .quad 42
ASM
otool -tvVj out/arm.o
```

Native differential tests drive `std.tape.fresh` directly over seeds 0–255 because Blood's
shrinking property runner refused the host effect. Tests include loops, recursive calls,
exhaustion, NaN guards and the deliberately wrong ADD→SUB rule (9 + 3 becomes 6).
The pure Tape test ran 24 VM fuzz cases on the final backend interface. This is sampled
evidence, no compiler correctness proof or Test262 coverage.

## Timings, 2026-12-30

Apple M1, macOS 27.2.1, Node v26.8.1, system JSC, shared host. Milliseconds, median of three
after one discarded trial per row, same process within each column. Checksums matched.
The typed column excludes compilation and includes map/copy/protect/call/unmap per invocation.
`blood bench` measured 632.5 ns median per fib compilation over five samples. JS timers include
any ongoing tier changes. The first Node sum ranged 11.41–34.75 ms;
the final typed fib batch ranged 37.27–91.87 ms. The machine was shared.

| Work | Typed IR | Node | Node --jitless | jsc |
|---|---:|---:|---:|---:|
| sum 5M | 1.700 | 28.570 | 65.928 | 4.820 |
| sum 10M | 3.368 | 22.821 | 132.080 | 3.320 |
| sum 20M | 6.760 | 45.703 | 264.474 | 7.020 |
| fib(30) × 1 | 9.267 | 8.072 | 77.423 | 4.160 |
| fib(30) × 2 | 18.524 | 16.143 | 152.592 | 8.360 |
| fib(30) × 4 | 37.326 | 32.256 | 305.775 | 16.600 |

The typed loop has preassigned integer registers, no boxing, dynamic types, overflow exits,
heap roots or JS calls. JS engines must preserve Number semantics, check speculation and
handle exceptions. Even with those advantages the typed recursive workload trails both
native JS tiers. Varying repetitions holds the exponential recursion tree fixed.

```sh
cat > out/jit.js <<'JS'
const log = typeof print === 'function' ? print : console.log;
function sum(n) { let s = 0; for (let i = 0; i < n; ++i) s += i; return s; }
function fib(n) { return n < 2 ? n : fib(n - 1) + fib(n - 2); }
function measure(fn, n, repeat, expected) {
    for (let trial = 0; trial < 4; ++trial) {
        let total = 0;
        const start = performance.now();
        for (let i = 0; i < repeat; ++i) {
            const value = fn(n);
            if (value !== expected) throw Error('wrong result');
            total += value;
        }
        const ms = performance.now() - start;
        if (trial) log(`${fn.name} ${n} x${repeat}: ${ms} ms; checksum ${total}`);
    }
}
for (const k of [1, 2, 4]) {
    const n = 5000000 * k;
    measure(sum, n, 1, n * (n - 1) / 2);
    measure(fib, 30, k, 832040);
}
JS
nice -n 15 node out/jit.js
nice -n 15 node --jitless out/jit.js
JSC=/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc
nice -n 15 "$JSC" out/jit.js
```

## Recommended production design (unimplemented)

Start with SpiderMonkey's shared inline-cache model. Keeping the guard sequence and miss
semantics executable in the interpreter gives us a reference for each native fast path and
keeps the JIT-off configuration useful. The sparse local Firefox and V8 trees omit
`js/src/jit` and `src/baseline`; these observations use the checked-out consumers:

* Firefox `8afc9fca075b`, `js/src/vm/PortableBaselineInterpret.cpp:328,518–538,891,1151`:
  typed operands, `CallNextIC`, `ICInterpretOps`, CacheIR reader and `GuardShape`. Use a
  closed set of side-effect-free checks before a terminal action. On a miss, try the next
  case, then a generic implementation. Keep attachment and invalidation in the VM.
* V8 `ff634ebd610c`, `src/interpreter/interpreter-assembler.cc:1006–1103,1485–1613`:
  feedback slots including a megamorphic sentinel and transitions to cached baseline code.
  Adopt saturating counters and bounded polymorphism. Postpone on-stack replacement until
  entry/exit maps round-trip through the interpreter.
* WebKit `b543a0400453`, `Source/JavaScriptCore/jit/JIT.cpp:130–164,583` separates slow
  cases. `dfg/DFGOSRExit.cpp:58,146,187` associates exits with bytecode origins and argument
  recovery. Use cold helper blocks and explicit recovery records. A second optimizing
  backend like FTL would multiply validation work before we know where it helps.
* Ladybird `3009d5e4cf40`, `Libraries/LibJS/JIT/ARCHITECTURE.md` §§1–2 and
  `Libraries/LibJS/Rust/src/jit/{snapshot,tier_up}.rs`, `executable_snapshot`,
  `should_install`, `install_finished_compiles`: compile an immutable snapshot and recheck
  dependencies on install. Adopt this separation. A direct jump to optimization would
  require SSA, inline-frame recovery and speculation before testing a simple native tier.

### VM agreement needed before any integration

1. The interpreter owns bytecode, values and cache storage. Supply a versioned, validated
   view of function identity, realm, instruction boundaries, operands and resolved slots,
   exceptional successors, source offsets, stack heights and live sets. Publish feedback by
   site ID with shape/prototype generations, interned key IDs and saturation state. Specify
   tag tests, payload widths, canonical NaNs, negative zero, heap handles and write barriers.
   The compiler must decline mismatched versions. No dependence on Blood enum layout.
2. Baseline initially enters only at function start, using interpreter-compatible frames.
   Translate operations in order; branch to common helpers for generic semantics. Check tags,
   signed overflow, negative zero, holes, bounds, backing-store identity and detach generation
   before loads and stores. Preserve exception and re-entry order. Never hold a borrowed heap
   address across a call. Stop specializing a site after four cases; collect misses in the
   interpreter. Tune tier thresholds from warm-up, compile time, code bytes and miss data.
3. At each call, allocation, loop poll and exit, associate native PC with bytecode PC, live
   tagged registers and spill offsets. Distinguish doubles and integers from GC references.
   Spill to a published frame before a collecting helper and reload relocated roots after it.
   Pass interrupt, cancellation, recursion and time budgets through safepoints. A missing map
   rejects installation. Test with collection and interrupts at every permitted boundary.
4. Add an optimizing SSA tier only for stable hot functions. Verify dominance, representations,
   effects, allocation and maps after lowering. Each guard must reconstruct every inlined
   frame, arguments, locals, operand stack, pending exception and exact next operation. Record
   whether an effect already committed. `jit.recover` only restarts pure IR with guards off;
   production must resume without repeating property access, callbacks or writes.
5. Index dependencies by realm and versioned handles. Invalidate on shape/prototype or code
   changes, debugger entry, navigation and policy revocation. Unpublish entry points first,
   exit active frames at polls, drain stack references, then reclaim by epoch. Reject stale
   compiler results at install. Repeated exits reduce tier priority.

### Security gates before page execution

* Browser policy defaults to interpreter-only. A per-site opt-out must prevent allocation,
  compilation and entry, including cached code, workers and subframes. Bind the choice to
  the trusted site/process assignment. On revocation replace the renderer with a JIT-less
  process. Neither pages nor renderer messages can grant permission.
* Only a sandboxed, site-isolated renderer may execute generated page code. Never grant JIT
  to the browser, network or storage services. The current unsandboxed test binary accepts
  no external programs. Its adapter trusts the supplied words; it is unsafe for arbitrary
  bytes. Keep the dependency barrier until independent validation and sandbox denial tests.
* Compile snapshots off the execution thread without heap access or executable mappings.
  Treat output as untrusted: independently decode and validate instructions, CFG targets,
  spill bounds, stack discipline, helper IDs, relocations, literal boundaries and safepoints.
  Reject writable aliases, arbitrary branches and raw pointers. Recheck on installation.
  The owning renderer alone publishes. A separate compiler process is useful only with
  that validator. Fuzz the decoder and compare execution, exceptions and effects by site.
* Proposed renderer budget: one 16 MiB MAP_JIT arena, at most 256 KiB per function,
  4 MiB metadata, two pending snapshots of at most 1 MiB each. Stop execution during
  publication; a single writer copies into unused space, seals, flushes and then publishes.
  Never patch live code. Evict cold inactive code or stay interpreted on pressure. Deny
  the tier if per-thread W^X is unavailable. On arm64e require authenticated entry and
  helper pointers and signed returns with matching ABI support; disable unsupported targets.
  No pointer authentication, product arena, machine-code validator or isolation exists yet.

## Adding a backend

1. Implement `jit.Backend.lower` in a new pure source file. `jit.compile` validates IR and
   caps the byte image. The implementation must also reject invalid direct calls. Keep
   instruction words, physical registers, relocations and ABI details local, as in
   `arm.blood` and `lower.blood`. Honor the portable slot, alias, call, exit and fuel rules
   in `backend.blood` and `ir.blood`. A CPU may spill any slot. Return `None` if unsupported.
2. Implement `codemem.Memory` for the OS. `invoke` owns a synchronous lease from publication
   through retirement. The only inputs are bytes, argument bits and fuel; the output is
   optional (status, result) with zero result on exits. For two views of one backing object,
   keep the execution view inaccessible while writing, revoke or unmap **every** writable
   alias, synchronize caches as required, then enable RX. Drain readers and disable RX before
   reopening any writable alias. Permanent simultaneous RW and RX aliases violate this rule.
   Refuse the tier if those transitions cannot be enforced. Review symbols and link inputs.
3. Pair the backend in `tools/jit/host.blood` with the matching `codemem.Host` bundle. Run
   `tools/jit/differential_tests.blood` unchanged; check that `jitlab.main` reports native
   timings on the port. Add independent disassembler vectors and OS-specific permission tests.
   `codemem.Disabled` exercises the interpreter-only path without `std.Unsafe`. `evaluate`
   also falls back on a declined image or failed publication. The timing driver deliberately
   refuses to report interpreter time as native time. Only Darwin arm64 ran here; no other
   target has been cross-built or tested.
