# HTML tree construction

From the workspace root with the pinned WPT checkout (`268d47fe`):

```sh
blood --frozen run htmltests.main -- --check
blood --frozen run htmltests.main -- --list
blood --frozen test tools/htmltests
```

Pass a resources directory as the last argument to read the checkout elsewhere. The default is
`references/src/wpt/html/syntax/parsing/resources`. The format follows that directory's README.
The file hash covers descriptions, error metadata, flags, inputs and expectations. Each row names
the file, one-based ordinal and scripting mode. A case passes only if every required mode passes.
Only serialized trees are compared; parse error counts are outside this suite. Fragment cases
compare the temporary root's children, including SVG and MathML contexts. The driver replays
inputs with executable inline scripts in the page engine. Scripting off suppresses execution.
Unresolved external scripts fail their runs.

The 3C.3 baseline preserves 3,894/3,904 runs and 1,967/1,973 complete cases. Remaining failures:

* `scripted_foster01.dat:1:on` and `:2:on`: removing the document element and promoting the
  table to document root needs document-level mutation support. The first tests fostered
  element insertion and the second tests fostered text after that script.
* `webkit02.dat:45–48`, both modes: form controls must copy the selected option into
  `selectedcontent`. The cases cover plain text, reconstructed formatting, implicit first
  selection and explicit selection of the second option.

## Parser throughput

```sh
blood --frozen bench --samples 1 --warmup-ms 0 --min-ms 1 tools/htmltests/throughput.blood
blood --frozen test engine/page/encoding_tests.blood --seeds 128
```

One sample per size on the shared Mac, decimal MB/s including DOM allocation and teardown:

| Input | 1 MB | 2 MB | 4 MB |
|---|---:|---:|---:|
| Plain text | 178.03 | 226.53 | 209.42 |
| Nested divs | 3.29 | 3.24 | 3.28 |
| 100,000 unclosed bold tags plus text | 4.92 | 9.49 | 18.13 |
| Two-cell table rows | 3.55 | 3.44 | 3.49 |

The input limit is 4 MiB. Open elements and active formatting entries each cap at 512;
deeper elements become siblings at the limit. The adoption outer loop caps at eight.
The parser skips paragraph scans when no paragraph could be open. Scope searches and
formatting reconstruction are bounded by stack depth. Duplicate-ID reordering can revisit
the whole document per mutation, bounded by the 1,048,576-slot arena.

HTML dfb63a41:144454, 148327, 151801, 152621, 153056, 154288 and 154802 govern prescan,
foreign dispatch, parser pauses, templates, foreign content, serialization and fragments.
Ladybird 3009d5e4 `HTML/Parser/Rust/src/parser.rs` and Blink 68e9406e `html_tree_builder.cc`
both separate template modes from open elements and check integration points before
ordinary insertion. Encoding 12e5ae95 and WPT `encoding/resources/two-boms-*` cover the
decoder boundary. The browser defaults to UTF-8, prescans 1,024 bytes and supports
windows-1252 and both UTF-16 byte orders. Transport overrides and late restarts remain open.

`--list` prints current rows. A missing test, changed file or lost pass exits 1. I/O errors and
malformed input exit 2. `--record` explicitly replaces `baseline.md`; review the diff before
committing. The pre-change baseline is in commit `51c76c1` (423/3904 runs, 5/1973 cases).

## End-to-end example and measurements

```sh
blood --frozen build headless.main -o out/headless
./out/headless --input tools/htmltests/example.md --width 180 --height 120 --stress
blood --frozen run htmltests.main -- --measure
blood --frozen bench -k trees_ --samples 5
```

`example.md` is raw HTML. The trace should include `adopted="twothree"` and
`fostered="beforemixed"`. The benchmark builds alternating elements and text, finds the final ID,
then moves each preceding element into that node. The size probe counts fixed storage per node
including the side vector header where applicable, excluding capacity, variable data, allocator
overhead, document-wide buffers and optional listeners. Its comparison struct mirrors the old
record. The old representation stored both UTF-8 and exceptional UTF-16 on the same node.

## DOM capacity and properties

Use the repository's offline environment and one Blood worker. The page owns 128 MiB of node
slots (1,048,576 at a 128-byte charge), 128 MiB for tag bytes, character data and attribute
records/names, and 4,194,304 UTF-16 attribute value units. Each registration costs 512 bytes
plus two copies of the event name against 64 MiB. Timers charge 256 bytes plus copied text
against 32 MiB. These are logical budgets. Allocator overhead, index and vector capacity, the
VM, layout and display buffers contribute separately to process RSS. The 100,000 listener test
shares a callable; the VM caps distinct live heap cells at 65,536.

IDs use a B-tree of exact UTF-16 keys. Reads visit the index and take the first match.
Duplicate insertion rebuilds that key's order in preorder. Listener matching scans the
target's registrations; serial lookup and timer cancellation use integer maps. Deadline
ordering uses a B-tree. On capacity failure the page pins the pending call operands, traces
both heaps, then retries once before reporting a guest exception.

```sh
sed '13,15d' tools/htmltests/lookup.md > out/25k.html
sed '14,15d' tools/htmltests/lookup.md > out/50k-lookup.html
for file in out/25k.html out/50k-lookup.html tools/htmltests/lookup.md; do
  /usr/bin/time -l nice -n 15 ./out/headless --input "$file" --width 128 --height 64
done
nice -n 15 ./out/headless --input tools/htmltests/listeners.md --width 128 --height 64
nice -n 15 ./out/headless --input tools/htmltests/expandos.md --width 128 --height 64
nice -n 15 ./out/headless --input tools/htmltests/apis.md --width 256 --height 64 --stress
```

Each lookup batch creates, assigns, appends and checks identity for 12,500 nodes. The
separate script tasks share the document and respect the VM instruction budget. For eager GC
use `sed 's/6000/80/'` on listeners or `sed 's/9000/80/'` on expandos and pass `--stress`.
Headless stops at EOF by default. `--advance-ms 32` visits timer and animation deadlines
through 32 ms before drawing, with a 65,536-turn ceiling.

## DOM API file runner

Build with `nice -n 15 blood --frozen build htmltests.main -o out/htmltests`. Set `WPT` to
the pinned checkout. The following zsh command reads the missing sparse paths via GET and
passes them directly to the runner. It writes no upstream files.

```zsh
(
  args=()
  pin=268d47fe0e5c674060fc32e088cf956d754715b0
  for file in html/dom/elements/global-attributes/{dataset-get,dataset-set,classlist-nonstring,style-01,style-01-ref}.html \
    html/dom/documents/resource-metadata-management/document-readyState.html \
    domparsing/insert-adjacent.html html/webappapis/animation-frames/{callback-invoked,callback-handle}.html \
    html/webappapis/timers/clearinterval-from-callback.any.js; do
    raw=$(nice -n 15 gh api -H 'Accept: application/vnd.github.raw' \
      "repos/web-platform-tests/wpt/contents/$file?ref=$pin") || exit 2
    args+=("$file" "$raw")
  done
  nice -n 15 ./out/htmltests --apis "$WPT" "${args[@]}"
)
```

`--apis "$WPT"` alone runs eight local files. The adapter implements a subset of
testharness.js. It reports registered tests, including those in partially executed files.
Uncaught errors, zero registrations and unfinished asynchronous callbacks mark a file
incomplete. Unsupported assertions fail the calling test. A `rel="match"` input takes its
reference from the next pair and compares display commands at 800×600. The runner exits 1
for failures or incomplete files and 2 for infrastructure errors. These counts describe the
selected files and adapter only. They do not estimate full WPT conformance.
