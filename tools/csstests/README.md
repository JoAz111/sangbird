# Static CSS reftests

From the workspace root with WPT `268d47fe0e5c674060fc32e088cf956d754715b0`:

```sh
BLOOD_OFFLINE=1 BLOOD_JOBS=1 BLOOD_THREADS=1 nice -n 15 blood --frozen run csstests.main -- references/src/wpt --check
```

Replace `--check` with one or more root-relative folders for a focused run, or omit it
to measure the full tree. `out/css.tsv` contains path, outcome and rejected properties
or syntax. Columns in `counts.md` are directory, passed, failed, both-white, skipped.
The starting measurement at `f43ad79` was 572 / 7867 / 128 / 6425. `passes.md` freezes
individual paths. One missing pass exits 1 even if the total rises. Changing named green
from `#008000` to `#008001` temporarily reduced the score to 551 and exited 1.

This measures static comparisons at 800×600, not all WPT. The adapter uses the browser
HTML parser for HTML-compatible XHTML, removes CDATA wrappers in style text, resolves
local linked stylesheets and `img` sources on a stable checkout, and never runs scripts.
Unsupported declarations on either side prevent a pass, even for deliberate invalid
syntax tests. This is conservative. Parsing a value still does not prove its rendering
is complete. Missing prerequisites, script-driven tests and unsupported resources have
explicit skip reasons. Non-test support documents without references are excluded.
CSS imports and CSS image painting, XML namespaces, remote resources and nested browsing
contexts are unsupported. Fuzzy bounds use inclusive per-channel and changed-pixel ranges.

## Installed fixture checkpoint

`--check` now protects 2,159 paths (7,925 failures, 136 both-white, 4,781 skips).
The bitmap run before enabling Ahem passed 1,782 paths, including all 1,778 from
the normal flow checkpoint. The new list adds 381 paths and drops none.
The adapter reads `fonts/Ahem.ttf` from the supplied WPT root at runtime. It
recognizes `/fonts/ahem.css` as a request for that fixture. Only explicit family
matches use it; generic text retains bitmap metrics. Other `@font-face` rules
remain unsupported. The CSS parser accepts `font: size[/line-height] family`,
including `font: 20px/1 Ahem` in `css/CSS2/linebox/line-height-017.xht`.

## Normal flow checkpoint

The original files at `9612d70` preserve the starting score. The check at `7f79af7` protected
all 1,778 passes (6,662 failures, 127 both-white, 6,425 skips). These are the CSS2
subdirectories measured in the same run. The final column counts the first diagnostic
per unsupported test. Pixel mismatches have no rejected declaration to explain them.

| Directory | Pass | Pixels | Unsupported | Skip | Leading diagnostics |
|---|---:|---:|---:|---:|---|
| normal-flow | 370 | 58 | 176 | 231 | display 57, at-rule 46, width 11 |
| margin-padding-clear | 315 | 71 | 170 | 128 | display 99, border-spacing 18, background 8 |
| floats | 29 | 48 | 34 | 45 | border-spacing 17, width 9, z-index 2 |
| floats-clear | 54 | 44 | 74 | 54 | display 23, z-index 13, border-spacing 8 |
| positioning | 275 | 70 | 83 | 118 | display 50, position 14, background 6 |
| box-display | 27 | 4 | 29 | 70 | display 14, position 5, table 3 |

CSS2 `a4b56897` §§8.3.1, 9.5, 10 and CSS Display 3 guide the algorithms.
Ladybird `3009d5e4` (`Libraries/LibWeb/Rust/src/layout/`) and Blink `68e9406e`
(`third_party/blink/renderer/core/layout/`) provided these comparisons:

- Ladybird `block_formatting_context.rs` tracks clearance through collapsing boxes;
  Blink `geometry/margin_strut.h` holds both signs. Blood folds extrema bottom-up.
  Trailing empty blocks and height constraints still limit propagation.
- Ladybird `float_reduced_inline_opportunity` and Blink `floats_utils.cc` search
  available intervals. Per-side stacks bound the work here, but a nested block
  forwards only one edge and deepest extent per side, losing stepped contours.
- Ladybird `line_builder.rs` (`atomic_inline_baseline`) and Blink
  `inline/inline_box_state.cc` separate baseline and line-relative alignment.
  Blood defers top/bottom placement to line completion using bitmap font metrics.
- Ladybird `abspos_engine.rs` (`aligned_static_offset`) and Blink
  `out_of_flow_layout_part.cc` track static positions separately from insets.
  A preorder cursor approximates this for blocks; inline and flex positions differ.
- Ladybird `sizing_context.rs` and Blink `length_utils.cc` distinguish indefinite
  bases. Reuse horizontal measurements only when the containing width is unchanged
  within a pass. See `engine/layout/benchmark.md` for the layout-only fixture.

The line-alignment commit message lists 1,433 as its starting score by mistake.
The preceding positioning run had already reached 1,456.
