# ECMAScript regexp handoff (3A.5)

`engine/regexp` is pure Blood, with no capabilities or foreign calls. The JS worker owns
RegExp objects, strings, caching, exceptions, realm settings and scheduling. The matcher
returns UTF-16 offsets. It retains no subject buffer or JS object.

## Compilation and ownership

- For a literal use `tree.patterns[syntax.detail(tree, node).pattern]` on a `.Literal` whose
  `token_kind` is `.RegExp`. The front end parsed and lowered it once. Retain the owning tree
  or transfer the program to a source owner before discarding the tree. Each evaluation must
  still produce a fresh object. Keep the raw literal range for `source` and diagnostics.
- For a constructor call `regexp.compile(pattern_units, flags)` after JS conversions. Exclude
  the literal delimiters. `regexp.Error.at` is a UTF-16 pattern offset; flag errors use zero.
  Translate invalid patterns to SyntaxError. Apply the 8,388,608-unit input policy before
  calling, so the host can report an oversize pattern as a resource limit. There is no
  separate per-compilation allocation budget. Bound the number and total size of live programs.
- Key a bounded renderer cache by exact UTF-16 pattern (including isolated surrogates) and
  the validated flag set in `dgimsuvy` order. Validate before canonicalizing; repeats and
  `uv` are errors. Keep cache entries immutable and never include `lastIndex` or budget state.
  Discard caches when changing engine or Unicode versions. No persistent bytecode ABI.
- `Program.captures` excludes group zero. `Program.names` lists `(decodedName, number)` in
  source order. For duplicate names in disjoint alternatives select the participating group.
  `Program.flags` exposes `indices`, `global`, `sticky`, `unicode` (u or v), `sets` (v) and
  `modes` (i = 1, m = 2, s = 4). Lookaround and modifier scope are internal to the program.

## Calling and yielding

Pass `regexp.exec(program, input, last_index, mut budget)` a UTF-16 slice, a ToLength result
and a fresh `regexp.Budget { steps: ..., bytes: ... }` per operation. Keep `threshold` at its
default 1,024 rollback steps. A zero threshold forces immediate state suppression for testing;
`regexp.NONE` disables it. `switched` records activation. Use the **same** immutable program,
subject, starting index and suspended budget on every resume. Drop the budget to cancel.

| Outcome | JS responsibility |
|---|---|
| `.Hit(ranges)` | Half-open `(start,end)` in code units; pair zero is the match. `(regexp.NONE,regexp.NONE)` means undefined, distinct from an empty capture. Slice only participating pairs. |
| `.Miss` | Return null; reset `lastIndex` to zero for g or y. |
| `.Exhausted` | Preserve the continuation. Refill steps or increase the live scratch-byte ceiling and resume, or interrupt under page policy. Never publish a partial match or reset `lastIndex` on suspension. |

The step counter charges instructions, rollback, scanning and variable work such as clearing
captures. It measures abstract work, not elapsed nanoseconds. Individual class/property tests,
register resets and table allocations are atomic. The byte limit accounts for VM vectors and
projected stack growth, excluding program, subject, allocator metadata and host result objects.
Use process limits alongside it. A fixed small byte ceiling may require cancellation even after
step replenishment. Keep a cumulative page allowance across calls and replacements.

Without g/y the search starts at zero and leaves `lastIndex` unchanged. With y only the supplied
start is tried. With g the search can advance unless y is also present. On g/y success write
the whole match end using the specified throwing Set operation. A plain `exec` does not advance
an empty match. Create `index`, `input`, `groups` and, for d, `indices` and `indices.groups`
from the same capture vector. Group dictionaries have null prototypes. Preserve observable
`exec` overrides and JS conversion order above this internal matcher.

## Replace and split

For global replacement reset `lastIndex`, collect matches in order and advance empty matches
using AdvanceStringIndex (one surrogate pair in u/v when present, one unit otherwise).
Retain the original subject and offsets for prefix, suffix, numbered and named substitutions.
Pass undefined for nonparticipation to callbacks; string substitution uses an empty string for
an unmatched existing capture. Invoke JS callbacks outside borrowed matcher state.

For split construct the species-selected sticky splitter and maintain separate candidate and
previous-end offsets. Advance after a miss or zero progress. Emit the intervening substring,
then each capture including undefined until the limit. Handle empty input specially. Preserve
the original object's state. See ECMA-262 §22.2 RegExpBuiltinExec, @@replace and @@split.

## Sources and design

ECMA-262 `db75a09a`, §22.2 and Annex B.1.2 supply the grammar, Canonicalize and RepeatMatcher.
At V8 `ff634ebd`, `src/regexp/regexp-parser.cc` explains the forward capture census,
`regexp-interpreter.cc` the backtrack limit and `experimental/experimental-interpreter.cc`
the ordering of competing paths. Ladybird `3009d5e4`, `Libraries/LibJS/Rust/src/runtime/`
`regexp_object.rs` and `ecmascript_regex.rs` separate shared compilation and per-call capture
buffers. JavaScriptCore `yarr/YarrParser.h` was studied for class grammar only.

The compiler lowers postorder rows using explicit jobs. An assertion records an atomic fence;
lookbehind consumes backwards. A mutation log restores registers at choice points. Simple
greedy runs save one shorter endpoint; disjoint successors can discard that retry. UTF-16
SIMD compares 16 lanes at a time for eligible ranges and first-character rejection.

On eligible patterns the fallback visits each loop header once per input position, counter
state and enclosing progress bits. The first path has capture priority. Unbounded counts
saturate at their minimum for the key. Removing loop headers leaves an acyclic program, giving
linear time in input length **for a fixed pattern**. Constants and space can grow sharply with
nested counted repetitions. Large domains use a sparse binary trie instead of a dense bitmap.
Lookaround and references continue under the ordinary budget. A cutoff proves no verdict.

## Unicode data

Blood's `std.text.fold_char` and `upper_char` provide scalar mappings. Range closure also needs
inverse mappings, and legacy mode excludes multi-unit uppercase mappings and non-ASCII to
ASCII changes. `tools/regexptests/generate.blood` reads pinned Unicode 18 UCD and Emoji 17
sequence files (the available UTS #51 files under WebKit's `Source/JavaScriptCore/ucd`).
The sequence version trails the scalar data. The packed pages contain 72,050 u32 values
(288,200 bytes); pages and property index occupy 466,102 bytes of Blood source, excluding
identifier and grammar alias tables. See `engine/syntax/UNICODE.md` for Unicode License V3.

## Reproducing the measurements

From the workspace root with the offline Blood toolchain, set `REF` to the pinned source root
and `REAL` to either external library root. Run `--unicode` only for explicit regeneration.

```sh
export BLOOD_OFFLINE=1 BLOOD_JOBS=1 BLOOD_THREADS=1
nice -n 15 blood --frozen build regexptests.main --release -o out/regexptests
nice -n 15 out/regexptests --unicode "$REF/unicode/unicodetools/data/ucd/18.0.0" "$REF/webkit/Source/JavaScriptCore/ucd"
nice -n 15 out/regexptests --bench
nice -n 15 out/regexptests --pairs
nice -n 15 out/regexptests --libraries "$REAL"
nice -n 15 blood --frozen test 'regexp.mutated regexp and UTF16 input stay bounded' --fuzz 10000
nice -n 15 blood --frozen build syntaxtests.main --release -o out/syntaxfinal
nice -n 15 out/syntaxfinal "$REF/test262"
```

`--pairs` checks automatic against forced fallback and emits `out/regexp.tsv` with pattern,
flags, input (`~` means LF), starting lastIndex and outcome. The development oracle created a
Node v26.8.1 RegExp per row with d added if absent, set lastIndex, called exec and compared
all indices, serializing undefined as `-;` and pairs as `start,end;`. Node is outside the gate.

- 119,977 of 120,000 agree. In 19 cases Node extends scoped i to a subsequent class: e.g.
  `(?i:k)|[A-Z]` with v matches `b` there, and `(?i:k)|\w` with u matches `ſ`. This engine
  restores the enclosing flags. Four cases start at a trailing surrogate with a negative
  lookbehind: `(?<!b)` with uy at index 2 of `b😀` returns `[2,2]` in Node. RegExpBuiltinExec
  selects the input character containing the index. The assertion therefore sees `b` here.
- Test262: 47,995 files, 92,718 goals, `83742 38 8938 0 0`. The 716 additional rejections
  cover 56 Unicode set goals, 284 property escapes, 42 string property escapes, 226 other
  regexp literals and 108 named groups. All other directory counts match the 3A.3b baseline.
- Library/mutation parse verdicts: 2,344/2,344 and 5,752/5,752 agree. Executing the retained
  literal programs on one synthetic URL input exercised 20,563 and 23,718 programs with zero
  cutoffs. These execution smoke checks have no external result oracle.

Median of three 10,000,000-byte ASCII searches, decimal MB/s, same shared Apple arm64 Mac.
Compilation and subject preparation excluded. Node was warmed with one execution. Blood uses
UTF-16; Node may use one-byte strings. The class consumes all `a` characters. Other tests scan
`~` padding with a matching suffix except for the absent literal. The padding favors SIMD
rejection, so these numbers describe the fixtures only.

| Pattern | Blood ms | Blood MB/s | Node ms | Node MB/s |
|---|---:|---:|---:|---:|
| `zebra` | 0.760 | 13,151 | 0.256 | 38,999 |
| `[a-z]+` | 0.681 | 14,685 | 3.999 | 2,501 |
| `[a-z]+@[a-z]+\.[a-z]+` | 0.663 | 15,085 | 10.386 | 963 |
| 20 words, last alternative `zebra` | 1.590 | 6,289 | 3.360 | 2,976 |
| `zebra` absent | 0.796 | 12,559 | 0.289 | 34,592 |

Each following run stopped at 200,000 steps with 32 MiB available. The subjects are `a`
repeated up to a final `!`. Times are milliseconds to yield. None reached the switch before
the cutoff at these sizes. The final column uses 200 bytes so that retries dominate.

| Pattern | 250 kB | 500 kB | 1 MB | Steps at 200 bytes |
|---|---:|---:|---:|---:|
| `(a+)+$` | 0.0365 | 0.0366 | 0.0369 | 14,532 miss |
| `(a\|aa)+$` | 3.189 | 4.725 | 5.798 | 15,400 miss |
| `(.*)*x` | 2.251 | 0.894 | 0.973 | 11,389 miss |
| `(?=(a+)+$)a+` | 0.0350 | 0.0332 | 0.0342 | 200,000 exhausted |

With suppression disabled all four 200-byte searches exhausted 200,000 steps. With the
automatic switch the first three completed in 0.487, 0.245 and 0.228 ms respectively.
