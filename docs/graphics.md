# TrueType text in Blood

`gfxlab.main` draws real local fonts through `fonts` and `graphics`. Pages still use
the existing compositor font. Neither engine package reads files or calls a native library.

## Run the evidence

From the workspace root, set `R` to the directory containing the pinned checkouts.
The tool accepts one local font path, writes PNG to stdout and diagnostics to stderr.

```sh
export BLOOD_OFFLINE=1 BLOOD_JOBS=1 BLOOD_THREADS=1
mkdir -p out
nice -n 15 blood --frozen test engine/fonts
nice -n 15 blood --frozen test engine/fonts --seeds 32
nice -n 15 blood --frozen test engine/graphics
nice -n 15 blood --frozen build gfxlab.main -o out/gfxlab
F="$R/cra/resources/fonts/Inconsolata-Medium.ttf"
nice -n 15 ./out/gfxlab "$F" > out/inconsolata.png
nice -n 15 ./out/gfxlab "$R/wpt/fetch/api/request/destination/resources/dummy.ttf" > out/dummy.png
```

Cra d0fc691479ad supplies Inconsolata Medium (SIL OFL 1.1, see
`resources/licenses/Inconsolata.txt`). WPT 268d47fe0e5c supplies CanvasTest. No font
or generated specimen is tracked. Unit tests construct their own small sfnt.

I inspected the output at native size. Inconsolata's sample and five eight-word lines
are legible at 12, 16 and 32 px. At 12 px the punctuation is faint, especially the
period and comma, and stems vary in apparent weight. At 16 px some thin horizontal
strokes still look soft. At 32 px I saw no missing letters, clipped descenders or
filled counters. Paragraph line breaks are fixed for inspection. The 32 px CanvasTest
lines extend beyond the sheet; most characters map to the same hollow missing-glyph
box. Its mapped A is a solid block. This fixture tests decoding, not readability.
Repeated Inconsolata PNGs compared equal with `cmp`. No Skia pixel comparison was run.

### Independent font-byte check

I used `xxd -g2 -s OFFSET -l LENGTH "$F"` directly on the file. The directory at
12 gives cmap 0x1118, hmtx 0x208, loca 0x2c28 and glyf 0x33b4. The format 4
subtable at 0x112c has 133 segments. For U+003A–007E the range word at 0x1462
is 0x122 with zero delta. Thus the five big-endian words at 0x1592 give A–E.
Each advance is the first word at `0x208 + 4*id`. Head selects short loca;
double the word at `0x2c28 + 2*id` and add 0x33b4 to locate each glyph.
Read the contour count, then its last zero-based endpoint from the array at byte 10.

| Character | ID | glyf address | Endpoints (hex) | Advance | Points | gfxlab |
|---|---:|---|---|---:|---:|---|
| A | 1 | 33b4 | 7,a | 500 | 11 | match |
| B | 28 | 3774 | e,17,20 | 500 | 33 | match |
| C | 29 | 3810 | 22 | 500 | 35 | match |
| D | 36 | 3944 | b,14 | 500 | 21 | match |
| E | 42 | 3a98 | b | 500 | 12 | match |

The tool tries every original table start, last byte and end as a prefix length
(excluding the full file). Inconsolata refused 53/53 truncations, CanvasTest 41/41.
For each font, seed 3102 drives 1,000 independent single-byte XOR mutations. Each probe
tries parsing, a mask for the affected glyph or a random glyph, and an `AVé0` run.
156 Inconsolata and 143 CanvasTest probes rejected input or skipped a glyph. Both
completed without traps. This samples corruption; it cannot prove safety for all fonts.

### Timing

One shared-Mac run of the command above, 16 px Inconsolata. Each iteration draws
32 distinct characters at x=0.25. Cold clears before each iteration; cached warms
once. Timing includes layout, lookup, mask generation on misses and compositing.
File reading, parsing and PNG encoding are excluded. The last two columns count
glyphs per second. Scheduling noise is substantial at these short durations.

| Glyphs | Cold ns | Cached ns | Cold/s | Cached/s |
|---:|---:|---:|---:|---:|
| 512 | 9754792 | 2654375 | 52487 | 192889 |
| 1024 | 20438417 | 2138750 | 50101 | 478784 |
| 2048 | 56059834 | 4472875 | 36532 | 457871 |

Cold hits were zero; all cached glyphs hit at each size.

## API and adoption

1. A trusted host supplies identical versioned face bytes to layout and compositor.
   Each calls `fonts.parse` once and retains its own `Face`. There is no global cache.
   Use `fonts.metrics` in design units scaled by `size / units`; descent is signed.
   The reader follows OpenType 1.9.1, including OS/2 USE_TYPO_METRICS for v4+.
2. In layout use `fonts.measure(face,text,size)` on each candidate run. Keep the
   fractional result through line fitting. `engine/text/lines.blood` currently assumes
   a fixed advance. Pass measured widths into wrapping or change its dependency policy.
   Callers can use `glyph`, `advance` and `kerning` for incremental fitting. Restart
   pair positioning at line breaks. Never measure every growing prefix of a long run.
3. Carry a validated face revision, UTF-8 text, size, fractional x, integer baseline,
   ink and clip in display commands. Reject stale face revisions. These are values;
   layout and the compositor need no dependency on each other.
4. Replace `lettering` in `services/compositor/raster.blood` with `fonts.draw` on a
   `graphics.Surface` using premultiplied RGBA8 ink. Translate its pixels to the
   compositor's opaque packed 0xRRGGBBAA once at presentation. Apply run clips separately;
   draw clips to surface bounds. Check `Drawn.skipped` and preserve `Drawn.width`.
   For separate blending, `fonts.mask` gives a baseline-relative grayscale bitmap
   with phase 0–3. `outline` exposes the decoded outline for `point_count`.
5. Update the architecture and manifest rows together. The current `permits` rule
   forbids services importing engine packages; compositor adoption needs a reviewed
   dependency decision. No policy exception has been added here.

## Limits and gaps

- A file accepts up to 80 MiB, 256 faces, 128 table records per face and 65,535 glyphs
  per face. Table reads use
  checked offsets. The parser checks the used fields, not checksums or every optional
  table. Unicode cmap 12 takes precedence over 4; missing glyphs map to ID zero.
- An outline permits 8,192 points and 2,048 contours. Composite expansion uses up to
  32 active frames and 512 traversal steps, rejects cycles, and supports point attachment
  and scaled XY placement. No grid fitting, variation deltas or phantom-point handling.
  Advances come from hmtx; USE_MY_METRICS is not separately applied.
- Pair positioning uses horizontal legacy kern format 0 or the first GPOS `kern`
  feature, lookup type 2 formats 1/2 with first XAdvance only. No script selection,
  lookup filtering, extension lookups, mark positioning, ligatures or complex shaping.
  Inconsolata has only `mark` and `mkmk`; synthetic tests cover both pair formats.
- A run accepts up to 4,096 UTF-8 bytes, sizes in (0,512] px and 16,777,216 stamped
  mask pixels. A mask is at most 1,024 px per side and 524,288 pixels. Rasterization
  also caps path nodes at 524,288 and edge-row references at 2,097,152. Expensive
  misses still cost work before the stamp budget check. Callers must bound runs per frame.
- Each face retains up to 4 MiB of alpha vector capacity plus 1,024 fixed-size slots
  and allocator overhead. Slot collisions replace one bitmap; exceeding the byte
  budget clears the cache. `cache_bytes` reports retained alpha capacity only.
  Invalid faces/runs return `Invalid`. Broken outlines skip ink but keep advances.
  Coverage integrates horizontal intervals at 16 vertical samples, without hinting.

## What we learned

Ladybird 3009d5e4cf40 `Libraries/LibGfx/Rust/src/sfnt.rs` (`Reader`, `find_table`)
checks table ranges before handing them out. `woff2.rs` distinguishes simple and
composite flags. `path/glyph_outlines.rs` converts y-up outlines to y-down pixels;
`path.rs` caches outlines by face and glyph. Skia 721a284b `src/core/SkFont.cpp`
separates `measureText` from `getPaths`, while `SkGlyph.h` rounds positions to
quarter pixels and `SkStrikeCache.cpp` bounds memory and count. Here the face owns
its cache; a hit avoids both outline decoding and coverage generation. No host font
library or callback owns borrowed Blood buffers. WebRender's `doc/text-rendering.md`
at Firefox 8afc9fca075b explains why grayscale coverage can be stored independently
of ink. The same mask can therefore be reused for different colors.

## Installed font requests (3H.4)

Build `gfxlab.main` as above, then run this on macOS:

```sh
nice -n 15 ./out/gfxlab --installed > out/installed.png
nice -n 15 blood --frozen test engine/fonts/collection_tests.blood --seeds 1000
```

The tool prints the choice, TTC index, synthetic style flags, variable default status
and expected answer for each request. The expectations in `tools/graphics/installed.blood`
come from the family/style records (`fc-query --format='%{index} %{family[0]} %{style[0]}\n'`)
and the CSS Fonts 4 search order. In Helvetica.ttc the OS/2 tables at 0xd20, 0xcc0 and
0xb40 give weights 300, 400 and 700 (`xxd -g2 -l8 -s OFFSET`). Requests 100–300 pick
Light, 400–500 Regular, 600–900 Bold. The installed run matched 30/30 and parsed all
30 selected faces. The unknown family picked Helvetica. Impact required synthetic
weight or slant. `-apple-system` chose the variable System Font regular default.

The inspected sheet has a bold Helvetica heading and a Times paragraph with real
bold and italic faces and Menlo time digits. Apple Symbols covers Latin and Greek
but lacks Cyrillic, which falls through to Menlo. Cyrillic looks distinctly bigger
and heavier at the same em size. U+10FFFF is deliberately missing and shows a narrow
box. No unexpected clipping or broken counters were visible. The line breaks and
baselines are set in the tool; this does not exercise page layout.

Listing plus description decoding returned 646 faces, 101 skipped files or faces
(including unsupported outlines). First observed time 142,216,750 ns, subsequent
13,340,334 ns with warm filesystem caches. No forced OS cache eviction. The table
vectors retained 1,966,298 capacity bytes. Blood's cumulative thread heap allocation
delta during listing was 3,197,642 bytes, an upper bound on newly retained Blood
allocations for this run, below an 8 MiB measurement target. This excludes process
startup and allocator overhead. On other systems the provider caps table capacity
at 16 MiB plus up to 4,096 records and 4,096 private locations. The tool found no
traps over 2,196 prefixes ending in Helvetica's header, directory or name data
(all rejected) and 1,000 independent XOR mutations there (159 rejected). Another
1,000 seeded synthetic collection cases cover both metadata and outline parsing.

### Host and renderer wiring

1. Provide `fonts_macos.System` with `std.sys.Fs` in the broker. `font_store.Installed`
   has `list` and `read(id)` only. The default refuses; `font_store.Memory` supplies
   fixtures. Listing reads only headers, directory entries, name, OS/2 and head ranges
   under `/System/Library/Fonts` and its `Supplemental` directory. It opens regular
   files without following the final symlink. The selected path never crosses the API.
   A stable ID uses 56 bits of FNV-1a over that path and eight index bits. Colliding
   files are skipped. IDs identify locations, not content; discard old faces on relist.
2. Build `fonts.Description` values with `describe_tables`, then release the raw
   catalog. Map the supplied aliases and fallback order into `fonts.Generics`. Send
   descriptions, generic settings and a catalog generation to the renderer. Respond to
   listed ID requests with the original bytes and face index; reject stale generations.
   `parse_at` accepts absolute TTC offsets. Songti.ttc is roughly 64 MiB and
   Arial Unicode.ttf about 22 MiB here, motivating 80 MiB per file. The file LRU
   retains at most 96 MiB of byte capacity and 64 files, sharing sibling TTC faces.
   Temporary reads, returned bytes and renderer-owned parsed faces need separate budgets.
3. Pass computed family strings in order, stretch in percent, weight 1–1000, style,
   angle and synthesis permissions in `fonts.Request`. `select` returns the first
   result. `candidates` returns one choice per family followed by platform fallbacks.
   Use `coverage` on successfully opened choices and `runs` for half-open UTF-8 byte
   ranges. Collect maps lazily if initial faces cover the run. `measure` and `draw_choice`
   use the same advances; shear and horizontal ink expansion affect only the image.
4. CSSWG a4b5689780f8 `css-fonts-4/Overview.bs` #font-style-matching and #cluster-matching
   govern selection. Width precedes slope, then weight. Each request allows 32 names
   and 32 fallback families. Missing clusters stay together with the longest supported
   prefix, even when that leaves a missing mark. No canonical composition or mark
   positioning. Name selection prefers English Windows or Unicode records, with ASCII
   Macintosh fallback. Matching uses simple Unicode folding, not full localized alias
   enumeration. Generic strings are reserved; quoted literals with the same spelling
   are not distinguished. OS/2 provides categorical slope; no variable axis changes.

Ladybird 3009d5e4cf40 `LibGfx/Rust/src/system_fonts/font_files.rs` shares mappings
between collection faces; `shared_font_provider.rs` uses IDs and generations. We
use bounded reads and an LRU in the provider. `face.rs::read_declared_style` uses
OS/2 with head fallback. Chromium 68e9406ef785 Blink `platform/fonts/`
`font_selection_algorithm.cc` separates `StretchDistance`, `StyleDistance` and
weight; `font_fallback_iterator.cc::Next` advances through candidates. Blood uses
ordered static ranks and `std.text.next_grapheme` over caller-supplied coverage maps.

### Measuring repeated words

`fonts.measure_word(mut face, text, size)` returns width and hit status. Each face
owns one lazy 4,096-slot cache. It admits up to 64 UTF-8 bytes per key (at most
256 KiB of key payload plus slots and allocator overhead). Larger words bypass the
cache. Four-way sets bound comparisons even with adversarial hash collisions.
Exact text and fractional pixel size must match. `clear_words` drops the storage.
Measure complete candidate runs when kerning can cross a proposed word boundary.

At WebKit b543a0400453 the requested `platform/graphics/WidthCache.h` is absent.
`rendering/text/FontCascadeFonts.h` uses `TextMeasurementCache.h` with length
and memory limits and adaptive admission. Chromium's Blink `shaping/ng_shape_cache.h`
uses a per-primary-font `NGShapeCache` and a `ShapeCacheKey` containing text, offsets,
features, locale and direction. Here the measured value is scoped to one face,
without shaping context. Add those dimensions to the key before enabling shaping.

`--installed` also measures a synthetic article by repeating the 3,400 whitespace
tokens in this revision of `docs/architecture.md` in order, using Times at 16 px.
This deliberately tests reuse, not a corpus of 400,000 unique words. One untimed
split precedes all passes. Cold starts empty and warms during the pass. Warm starts
with the previous pass's entries. Both totals must equal uncached measurement exactly.

| Words | Uncached ns | Cold ns / hits | Warm ns / hits |
|---:|---:|---:|---:|
| 100,000 | 29,743,917 | 9,639,542 / 94,310 | 6,362,333 / 95,889 |
| 200,000 | 55,033,666 | 15,665,875 / 190,158 | 10,467,958 / 191,714 |
| 400,000 | 135,916,209 | 38,605,875 / 381,829 | 31,243,375 / 383,399 |

One shared-Mac run, one Blood thread. Warm throughput ranged from 12.8 to
19.1 million words per second. These timings exclude line breaking and painting.

## Page text (3B.3)

Headless defaults to bitmap cells. Use `--fonts system` for installed faces or
`--font-file FILE` for a trusted local test font. The desktop lists once on first
document paint. Times, Helvetica, Menlo and System Font supply the generic families.
The browser's list is the authority for both ID and TTC index. No renderer reply
can register a file. On a new catalog generation discard page and compositor caches.

### Process boundary

The page process needs generic mappings, fallback order and either the decoded
descriptions or `page.register` inputs: nonzero u64 ID, TTC index, name/OS/2/head
ranges and variable flag. The observed raw catalog contained 646 faces and 1,966,298
bytes of table vector capacity, excluding record headers and strings. A wire encoding
has not been selected. Allow 4,096 records and 16 MiB of table data; chunk replies.
Never send paths. `page.resolve_fonts` requests bytes through `page.FontBytes.fetch_face`
before layout and on changed document or stylesheet revisions. A new primary is
requested on first use, then fallbacks on uncovered clusters. Scrolling alone
needs no new page-side reads. A reply contains the complete installed file (up to
80 MiB), or refusal. Times.ttc here is 899,600 bytes; regular and bold may request
the same file via distinct IDs. The renderer limits attempts to 32 per page and
charges 96 MiB of input bytes, counting each parsed face separately. These budgets
exclude parsed structures, word slots and transient copies.

The frame transport must preserve `display.TextRun` face ID, signed origin and
baseline in CSS pixels, horizontal fraction in 1/65536 px, synthetic bold and
angle, clip rectangle, size, color, underline and UTF-8. Zero ID denotes bitmap.
`compositor.raster_installed` fetches from its own trusted provider on first visible
use; an unknown ID fails the frame. The per-card cache holds up to 32 faces and
4 MiB of mask capacity per face. Desktop 2× rerasterizes at twice the em, preserving
CSS layout; frames with installed runs over 256 px stay at 1×. Sizes
above the rasterizer's 512 px ceiling use bitmap metrics on both sides.

### Sandboxed desktop merge (7f79af7)

Desktop pages currently send bitmap runs. The browser retains the installed catalog
in `State.installed` and a trusted `compositor.FontCache` per card. `publish_frame`
calls `raster_screen` at the window or screenshot density. To enable installed text,
adapt the catalog registration and `Reader` in `9200b93:app/desktop/fonts.blood`
**inside the page process**. Send the catalog before the first layout, answer ID
requests from the same browser provider. The text codec already carries the fields
above: tag 1 in the RGB high byte adds ID, fraction, signed origin, baseline and
angle (five big-endian 64-bit words), then a bold byte. Ordinary bitmap runs use
tag 0. The old in-process page, frame creation and fallback are intentionally gone.

CSS Lists 3 outside symbols follow Blink `68e9406e` `core/paint/text_fragment_painter.cc`
(filled ellipse, stroked ellipse, rectangle). A marker uses the high byte of the
wire RGB word for disc (1), circle (2) or square (3), then three big-endian u32
values: diameter, clipped x and clipped y offsets. Zero retains the original fill
encoding. The compositor evaluates coverage at device pixel centers and blends over
the underlying fill. Tests cover hollow centers, partial edges and corners at both
densities and a clipped marker round trip through the channel.

### Measurements and references

CSS2 §10.8.1, WPT `css/CSS2/linebox/line-height-017.xht`, Ladybird 3009d5e4cf40
`LibWeb/Rust/src/layout/line_builder.rs` and Blink 68e9406ef785
`core/layout/inline/line_breaker.cc` distinguish baseline alignment and advances
from ink bounds. `layout` combines word advances in font units and includes joining
pairs only when the word fits. Like Ladybird `LibGfx/Rust/src/font.rs`'s ASCII
coverage cache, the fast path requires a covering primary. Blink `platform/fonts/`
`simple_font_data.cc` retains the space glyph and width. Here the face retains
128 ASCII glyph IDs; the page memoizes up to 64 ordered family selections.

```sh
AHEM=PATH/TO/wpt/fonts/Ahem.ttf BLOOD_NO_VERDICT_CACHE=1 \
  blood --frozen test app/headless/ahem.blood --engine native --show-output
FONT_ARTICLE=1 BLOOD_NO_VERDICT_CACHE=1 \
  blood --frozen test app/headless/article_tests.blood --release --engine native --show-output
```

The Ahem test checks the three origins and baselines and all 1,280 pixels. The
benchmark repeats a ten-word English sentence in one text node, Times 16 px,
720×480. Parsing and listing precede timing. Layout includes demand and flow.
First paint includes frame construction, independent browser face loading and
rasterization. Scroll is the mean of 20 retained paints near the end. Times below
are milliseconds on a shared Mac, before (9200b93 plus driver) and after (median
of three runs per column). Scroll checksums matched at every size.

| Words | Layout before → after | Paint before → after | Scroll before → after |
|---:|---:|---:|---:|
| 100,000 | 58.05 → 10.85 | 5.57 → 3.43 | 5.39 → 2.29 |
| 200,000 | 105.12 → 22.93 | 8.32 → 5.55 | 4.89 → 3.87 |
| 400,000 | 226.38 → 65.81 | 5.52 → 4.40 | 5.65 → 2.78 |

The inspected 1× and 2× samples retained heading, emphasis, code and link styles.
When `code` wraps at 560 px the existing inline background covers the union of
both line fragments. Underlines stop at gaps between separate styled runs.
