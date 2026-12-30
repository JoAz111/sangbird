# Browser build waves and checkpoint ledger

Living tracker for parallel implementation waves on Sangbird (called `browser-blood` until wave 4). Update this ledger at
every wave boundary and worker audit. Record only verified evidence from executed commands
and source inspections.

## Non-negotiable engineering rules

1. **Always verify against primary source code; never guess.**
   - **Standing rule — always check what Blood gives you first:** before writing a utility,
     proposing a dependency, or claiming what a package supports, verify `docs/blood.md`,
     `blood guide list` / `blood guide TOPIC`, `blood map --sig 'std.*'`, `blood show NAME`,
     and the pinned `references/src/blood/pkg/<name>/{package.blood,README.md}` — checking
     local AND transitive `caps`, `ffi`, `c_sources`, `libs`, and `allow_callbacks`.
   - **Use Blood to the maximum extent of its abilities:** typed effects (`needs`/`provide`
     with `MemFs`, `Clock.Test`, `Random.Fixed`, `std.sim.SimHost`), seeded/tape property
     tests (`(seed: u64, mut t: std.Tape)`, `blood test --fuzz` / `--seeds` / `--replay`),
     `verify` (`verify.property`, `verify.compare`, `verify.spec`, `verify.breaks`), `linear`
     handles with `defer`/`errdefer`, `requires`/`ensures`, `@budget`, `blood profile`,
     `blood bench`, and `ui.FakeShell` / `ui.app.Runner.open_headless`.
   - **Web behavior:** verify against pinned standards (`references/src/html`, `dom`,
     `ecma262`, `webidl`, `css`, `url`, `fetch`, `unicode`), upstream suites
     (`references/src/wpt`, `references/src/test262`) and reference engines
     (`references/src/{firefox,chromium,v8,webkit,ladybird}`).
   - **Desktop shell UX/UI:** verify geometry, tones, interactions and edge cases in
     `references/src/cra/Packages/CraCore/`, `Sources/Cra/UI/` and `Tests/Scenarios/`.
2. **No vertical-slice shortcuts or reward hacking.**
   - Implement general spec algorithms, never fixture-specific hacks or hardcoded test rows.
   - Never weaken `tools/rules/`, add unreviewed waivers to `tools/rules/exceptions.txt`,
     modify `goldens/` to fit broken code, or write tautological assertions (`assert true`).
   - Every subagent works in an isolated sandbox and must pass line-by-line manager audit,
     independent spec/test verification, `blood --frozen lint` (0 findings), `blood --frozen test`
     and `blood --frozen run check.main` before merging into the main repository.
3. **Verified Blood 0.0.25 package audit (checked directly from `references/src/blood/pkg/**/package.blood`):**
   - **Pure Blood (`ffi: false`, zero transitive FFI/C/ObjC):** `image` (`caps: []`, PNG/JPEG/GIF/WebP/BMP/QOI/PPM), `svg` (`caps: []`), `color` (`caps: []`), `motion` (`caps: []`), `gpu` (`caps: []`), `brotli` (`caps: []`), `html` (`caps: []`), `xml` (`caps: []`), `ui.tokens` / `ui.doc` / `ui.render_plan` / `ui.authority` / `ui.handoff` (`caps: []`), `verify` (`caps: []`), `bsqlite` (`caps: [.Clock, .Fs, .Stdio]`, SQLite 3 WAL engine; exclude `bsqlite.cabi`), `kv` (`caps: [.Fs]`), `tls` (`caps: [.Fs]` for `TlsRoots`, **EARLY PRE-ALPHA & UNAUDITED**), `tls.io` (`caps: [.Fs, .Net]`), `http` / `http.tls` (`caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler]`, **EARLY PRE-ALPHA & UNAUDITED** for crypto/TLS).
   - **Native Blood OS host layer (`ffi: true`):** `ui` (`mac/*.m`, `linux/*.c`, `win/*.c`, `allow_callbacks: ["blood_ui_live_relayout_cb"]`) and `ui.app` (`Dep { name: "ui", allow_ffi: true }`). Approved strictly for `app/desktop` (matching Atrium and Lubdub) so we get native macOS/Linux/Windows windows, Metal/D3D12/Vulkan, frost/glass/squircle/springs, IME text fields, a11y, and `Runner.open_headless` + `.screenshot()`. All `browser/`, `engine/` and `protocol/` packages stay `caps: []` and UI-free.
   - **Excluded foreign packages:** `quic`, `http.h3`, `bsqlite.cabi`, `image.cabi`, `watch.cabi`.

---

## Wave 0 — Architecture, references and guardrails (Complete)

- [x] Audited Blood 0.0.25 stdlib (33 subdirs) and all 116 catalog packages (`docs/blood.md`).
- [x] Designed and machine-checked 33-package acyclic architecture (`docs/architecture.md`).
- [x] Installed and verified 91 pinned upstream reference repos (`references/pins.txt`).
- [x] Built TigerStyle + compiler-graph + authority checker, hooks, models and scenarios
      (`tools/{check,goldens,models,scenarios,refs}`).
- [x] Built initial end-to-end vertical slice (`engine/*`, `protocol/display`,
      `services/compositor`, `app/headless`) passing `goldens/page/{order,sync,static}.html`
      (2,037 lines, 43/43 tests, 0 lint findings).

---

## Wave 1 — Real Engine, Protocol & Cra Core Foundations (Complete)

Five parallel `openai/gpt-6.3-astra` workers ran in isolated sandboxes, audited line-by-line,
steered/corrected on spec & assertion findings, and integrated into the main workspace.

| Worker | Owned packages | Primary source references | Verification target | Audit & Verified Outcome |
|---|---|---|---|---|
| 1. `url-idna` | `protocol/identity`, `protocol/address` | `references/src/blood/std/url/`, `references/src/unicode/unicodetools/data/ucd/18.0.0/extracted/`, `references/src/wpt/url/resources/` | Owned generational IDs, bounded wire framing, **0/3,772** WPT URL/IDNA/ToASCII failures | **Merged.** Independent WPT audit: **3,772/3,772 passed (0 failures)** — all 207 previous hostname acceptances fixed, 0 regressions; **0/3,342,336** Unicode 18.0.0 table mismatches |
| 2. `js-engine` | `engine/js` | `references/src/ecma262/spec.html`, `references/src/test262/test/language/` | IEEE-754 `f64` + spec `Number::toString`, full operators/coercions + `ToPrimitive`, `let`/`const` TDZ, loops/labels/`switch`, `try`/`catch`/`finally`/`throw`, `SlotMap` objects/arrays/prototypes/built-ins, cycle-collecting GC | **Merged.** Steered live to add resumable `ToPrimitive`, explicit `-0 === +0`, and strip assert padding. **697/986 Test262 variants** (352/501 files clean via real `sta.js` + `assert.js`), 25 JS unit tests, 3,469 lines |
| 3. `html-parser` | `engine/html` | `references/src/html/source` §13.2.5–§13.2.6, `references/src/blood/pkg/html/entity/`, `references/src/wpt/html/syntax/parsing/` | Streaming UTF-8/CRLF/NULL handling, full tokenizer states (incl. script escaped/double-escaped), all 2,231 named + numeric entities with attribute-context rules, tree-builder insertion modes & implicit tags | **Merged.** Independent entity audit: **2,231/2,231 WHATWG entities exact**; 17 HTML tests; quirks §13.2.6.4.1 verified against `references/src/html/source:149364-149377`, 1,762 lines |
| 4. `css-layout` | `engine/css`, `engine/style`, `engine/layout`, `engine/paint` | `references/src/css/{css-syntax-3,selectors-4,css-cascade-5,css2,css-flexbox-1}`, `references/src/wpt/css/css-syntax/` | CSS Syntax 3 tokenizer + spec error recovery, Selectors 4 (compound, 7 attr ops, 4 combinators, `:nth-child`/`:not`/`:first-child`, specificity, `!important`), cascade + inheritance, full box model + margin collapse + Flexbox + `relative`/`absolute` + borders | **Merged.** Steered live to remove dangerous `len <= 20` assert padding; added >20-char error-recovery negative controls. 21 CSS/style/layout/paint tests, 1,949 lines |
| 5. `cra-shell` | `browser/session`, `browser/shell` | `references/src/cra/Packages/CraCore/`, `references/src/cra/Tests/CraCoreTests/`, `references/src/cra/Tests/Scenarios/`, `docs/shell.md` | Authoritative profiles/spaces/sidebar tree, `PinnedNavigation`, `CloseSuccessor`, splits, Clear Today undo, archive/auto-archive; exact Cra geometry oracles, hit-testing, shortcuts and `display.Frame` chrome painting | **Merged.** Caught & fixed Cra #1443 `afterPinned` handover against `CloseSuccessor.swift:93-97`. 35 session/shell tests, all 1440×900 oracles exact, 2,441 lines |

### Wave 1 integration gate (Passed)
- [x] Audited every worker diff line-by-line (caught `ToPrimitive`, crashing CSS `len <= 20`, Cra #1443, and tautological assertion padding before merge).
- [x] Independently re-verified 3,772/3,772 WPT URL/IDNA rows, 3,342,336/3,342,336 Unicode 18.0.0 entries, and 2,231/2,231 WHATWG entities.
- [x] Integrated all 5 tracks into the repository root -> **11,310 lines** of pure Blood browser code across 16 product packages.
- [x] Full `BLOOD_OFFLINE=1 blood --frozen run check.main` passed: `our rules: ok`, **0 lint findings**, **148/148 tests passed**, **13/13 goldens** (10 checker + 3 page with exhaustive split & stress GC replay), **512-state cycle model + mutant caught**, **all compiler graph & Git hook scenarios verified**.

---

## Wave 2 — Interactive Native Blood Desktop Browser (Merged, partly wired)

A native macOS window renders local HTML, CSS and JavaScript with text, layout and clicks.
Images, origin policy, resource budgets and the navigation state machine are merged as tested
libraries. **No application calls them yet**, so the desktop does not have those features.

Four parallel `openai/gpt-6.3-astra` workers ran in isolated sandboxes under `workers-w2/`,
then merged. The first review missed the integration gaps recorded in Wave 2.5.

| Worker | Owned packages | Primary source references | Verification target | Audit & Verified Outcome |
|---|---|---|---|---|
| 2A. `policy-nav` | `protocol/navigation`, `protocol/resources`, `browser/policy`, `browser/navigation`, `tools/models` | `docs/architecture.md`, `references/src/html/source`, `references/src/fetch/fetch.bs`, `references/src/blood/pkg/verify/README.md` | Stream budgets + reserved cancel slot, WHATWG tuple/opaque origins + eTLD+1 site + SameSite/CORS/mixed-content/referrer, overlapping A/B navigation + fragment history + crash cleanup, **`verify.spec` finite-state proof + `verify.breaks` mutant** in `models.main` | **Merged.** `verify.spec` navigation proof: **10,559 states, 10,558 edges, depth 4 (`.Proved`)** + `verify.breaks` caught stale-A mutant `[0, 1]`; 14 unit + 2 property tests (128 cases) |
| 2B. `dom-events` | `engine/dom`, `engine/bindings`, `engine/page` (+ surgical `.Host` property get/set in `engine/js`) | `references/src/dom/dom.bs`, `references/src/html/source`, `references/src/wpt/dom/{nodes,events}/` | Mutable DOM tree links + detachment + `snapshot_preorder` + `textContent` + `EventTarget` capture/target/bubble, real JS `.Host` property access, synchronous re-entrant `dispatchEvent`, `setTimeout`/`clearTimeout`, `page.{load,resize,frame,click,tick,title}`, seeded/tape DOM fuzzing | **Merged.** Cross-store DOM↔JS cycle GC counterexample proven, synchronous re-entrant `dispatchEvent` + exact microtask timing, `page.click` mutating pixels, 256-seed DOM invariant fuzzer |
| 2C. `text-images` | `engine/text`, `services/images`, `protocol/display`, `engine/layout`, `engine/paint`, `services/compositor` | `references/src/css/css-text-3/Overview.bs`, `references/src/blood/pkg/image/`, `references/src/blood/std/enc/` | CSS Text 3 white-space collapsing & greedy word wrapping + tape property tests, pure-Blood `image` decoding (PNG/JPEG/GIF/WebP/BMP/QOI/PPM + `data:image/...;base64,...`), `display.{TextRun,ImageBlit}`, visible wrapped text layout + paint, pure-Blood 5×7 bitmap font + straight-alpha image blitter + `compositor.rgba_bytes` | **Merged.** 256-seed `std.Tape` text property test, all 7 pure-Blood `image` codecs + base64 data URLs, 95-glyph printable ASCII bitmap font, straight-alpha compositing |
| 2D. `desktop-ui` | `app/desktop` (using Blood `ui`, `ui.app`, `ui.tokens`) | `references/src/blood/pkg/ui/`, `blood guide ui`, `docs/shell.md`, Atrium & Lubdub `app/` patterns | Native macOS Blood `ui` + `ui.app` Cra window mounting live `engine/page` + `services/compositor` RGBA textures via `Window.upload_image`, IME Command Bar, splits, `--screenshot`, headless Metal tests, full native `blood --frozen build desktop.main` | **Merged + live-click wired.** Wired `shell.start(bounds)`, zero-clone `Option.take()` live `page.click`, visible HTML text, and `compositor.rgba_bytes`. **6/6 headless Metal tests pass** (incl. live click flipping `#three` coral->gold in Metal framebuffer); native binary `out/browser-blood` (2.8 MB) built and `out/cra-welcome.png` (1280×800) visually verified |

### Wave 2 integration gate
- [x] Combined workspace passed the full gate with 193 tests before live clicks were wired.
- [x] Built the native executable and inspected its 1280×800 screenshot.
- [ ] An earlier version of this entry claimed the gate passed *after* wiring live clicks. That
      run had failed lint on a discarded `page.click` error. See Wave 2.5 for the repair.

---

## Wave 2.5 — Audit and repair (Complete)

Hostile and ordinary pages were run through the real `headless.main` binary. Unit tests had
missed these faults because one of them asserted the wrong behavior.

| Found | Repair |
|---|---|
| Any uncaught exception, syntax error, `console.log`, `window.x` or unknown DOM call failed the whole page. A test required this, contrary to HTML "run a classic script". | Failures end one script, job, timer or listener and are reported. DOM failures are catchable exceptions. |
| JSON data blocks and modules ran as classic scripts. `<script src>` and `<noscript>` were mishandled. | Script type rules follow HTML "prepare the script element". External scripts are reported as unavailable. |
| Garbage was collected only after a script ended, so a 5,000-iteration loop exhausted the heap. | Collection runs at allocation safe points. String storage is measured after each sweep. |
| The page stopped working after 1,024 events. | Unreachable event records are reused. |
| 512 nodes, 64 KiB of HTML or a font over 256 px produced no page. | Limits raised. Over-limit documents keep the parsed prefix. Large fonts clamp. |
| 3,000 array pushes and reads took 25.7 s. | Dense lookup and tail operations no longer scan or copy: 0.07 s. Bulk work spends the task budget. |
| The desktop never ran page timers and kept a released texture ID after a failed repaint. | Timers use the runner clock. Each failure path retires the texture once. |

- [x] Full gate after these repairs exited 0: 208/208 tests, 0 lint findings, 13/13 goldens,
      91 pins, both models and the hook scenarios. The desktop binary built and rendered.

Known gaps: no scrolling, networking, `<img>`, web fonts, inline fragmentation, `setInterval`,
Promises, classes or modules. Objects still use linear property lookup, and style matching
visits every rule for every element. Detached nodes are never reclaimed. The Test262 figure in
Wave 1 is worker-reported. Its runner was removed, so nobody can reproduce it yet.

---

## Wave 3 — Active tracks

Five `openai/gpt-6.3-astra` workers started from the Wave 2.5 baseline in isolated sandboxes
under `workers-w3/`. A feature counts only when real HTML reaches it through an executable.
Status is as reported here only after the manager has rerun the checks.

**First merge, 2026-12-30:** scrolling (3B) and the first parser round (3C). The combined copy
passed the full gate: 223/223 tests, 0 lint, 13/13 goldens, both models and the scenarios. The
manager reran the WPT tree tests: 2,331/3,904 runs and 1,155/1,973 cases, up from 423 and 5. All
52 hostile and benchmark pages exited 0. Known gaps: `position: fixed` is ignored, nested and
horizontal scrolling are missing, and SVG and `<template>` parsing mostly fail.

| Track | Scope, in order | Status |
|---|---|---|
| 3A `js-engine` | Permanent Test262 runner and baseline, property and scope lookup cost, modern language features, Promises, `RegExp` | Running |
| 3B `render-scroll` | Scrolling, `<img>`, inline formatting across elements, style indexing and coverage | Scrolling merged. Images, inline text and style coverage continue |
| 3C `dom-html` | html5lib tree runner and baseline, full tree builder, node reclamation, common web APIs, link activation | Test runner and first parser round merged. Remaining parser, node reuse and web APIs continue |
| 3D `load-nav` | Navigation and policy as the real loading path, local subresources, saved sessions, loopback-only HTTP/1.1 | Running |
| 3E `jit` | Proof that Blood can run generated code, arm64 assembler, compiler tests, tier and security design | Foundation merged. Waiting for the JavaScript bytecode contract |
| 3F `mac-tls` | Network.framework transport from Blood, loopback only, with certificate rejection tests | Running |
| 3G `isolation` | Renderer process, message channel, macOS sandbox and crash recovery | Running |
| 3H `graphics` | Skia's software rendering core in Blood: paths, anti-aliasing, gradients, blending, glyph outlines | Running |

**Second merge, 2026-12-30:** the JIT foundation (3E), usable only by its own test tool. Blood
runs generated arm64 code on macOS without C. The manager reran the native tests and checked that
a hardened binary runs generated code with the JIT entitlement and refuses without it. The
checker now requires an exact list of native symbols for each package. Known gaps: random tests
cover straight-line arithmetic, not control flow or calls, and JavaScript cannot use it yet.

**JavaScript checkpoint, not merged yet:** commit `dcfa75f` keeps 701/986 Test262 variants, which
the manager reran, and long loops now finish. The manager's own pages found that `Array.sort` is
missing, strings stop at 65,536 units, and deep recursion ends the script instead of throwing a
catchable `RangeError`. All three went back to track 3A.

### Strategy and how work is assigned

The project owner's strategy: every part of a browser already has a reference. Take the best
existing answer, write it in pure Blood, then optimize it hard. The desktop UI is a faithful
conversion of Cra. Nothing about it is designed here.

Workers get one task at a time, large or small: named packages, a "Done when" list and a hard
stop. They commit each verified step. The manager reads those commits while they work, then
checks and merges the result before sending the next. The first Wave 3 prompts were too broad, so all
tracks were rescoped on 2026-12-30. At most seven workers run, with one build job each.

**Current tasks**

| Task | Finish line | Status |
|---|---|---|
| 3A.1 | 16-byte copyable JavaScript values on stacks, locals and calls | Merged |
| 3A.2 | Interned names, object shapes, dense arrays, long strings, catchable stack overflow, sort | Done, part of `wip/js-engine` |
| 3A.4 | Register bytecode, inline caches and a fast interpreter on the new parser, then the rest of the language | Paused. Runs the old baseline, not switched on |
| 3A.3 | Complete parser with AST and scope analysis, judged by all of Test262 | Merged, not used by the engine yet |
| 3A.3b | Let the parser drive the lexer, parse every real library, reach tens of MB/s | Merged with both gaps closed, not used by the engine yet |
| 3A.5 | Regular expressions: all syntax, Unicode data, a matcher that cannot hang a page | Merged, not used by the engine yet |
| 3A.6 | Faster patterns on real text; numbers, BigInt, dates, JSON and Unicode strings as pure packages | Reported done, not reviewed |
| 3B.1 | Images and inline text | Merged |
| 3B.2 | Default styles from the HTML standard, faster style matching | Merged |
| 3B.4 | A CSS score from WPT reference tests, then correct normal flow judged by it | Merged |
| 3B.5 | The CSS real sites use: variables, `@media`, `::before`, stacking, complete flexbox | Paused near its end, not reviewed |
| 3C.1 | Link activation and node reuse | Merged |
| 3C.2 | Realistic page limits, properties on elements, common web APIs | Merged |
| 3C.3 | Finish the HTML parser: at least 98% of the tree tests, encodings, no quadratic input | Merged |
| 3C.4 | Forms, focus, typing, selection and form submission | Combined with fonts (`1bbb09b`), final check not run on the merge |
| 3C.5 | Forms in the app: real text measurement, macOS look, more WPT passes | Paused in step 2, last commit does not build |
| 3D.1 | Navigation, resources, sessions and loopback HTTP on the current base | Merged |
| 3D.2 | Browser network rules: Fetch, CORS, cookies, HSTS, private addresses, cache, CSP | Reported done, not reviewed. Stays off |
| 3F.1 | One real TLS 1.3 loopback connection and one refused certificate | Merged, not linked into the app |
| 3F.2 | HTTPS through our own HTTP client on loopback, with a full certificate refusal matrix | Merged, not linked into the app |
| 3F.3 | Many requests at once: connection reuse, streaming bodies, HTTP/2, attack bounds | Merged, loopback only |
| 3F.4 | One client API for both protocols, Brotli, uploads, sensible time limits | Merged, loopback only |
| 3G.1 | Page in its own process, output identical to the in-process page | Merged, not used by the app yet |
| 3G.2 | macOS sandbox for the page process, with denial tests | Merged, not used by the app yet |
| 3G.3 | The app shows every page from a sandboxed process and survives crashes, hangs and lies | Merged |
| 3G.4 | Loading never blocks the window, fonts and input reach page processes, many tabs | Fonts merged. Input committed, not reviewed. Loader and tabs paused |
| 3H.1, 3H.2 | TrueType text drawn by our rasterizer, with kerning and a glyph cache | Merged, pages do not use it yet |
| 3H.4 | Find, match and measure installed fonts, with fallback per character | Merged, pages do not use it yet |
| 3B.3 | Pages measure and draw with real fonts | Merged, in the app too |
| 3H.3 | Background images, gradients, rounded corners, shadows, layers, transforms | Reported done, last checks not run, not reviewed |
| 3I.1 | Cra's space gradient, tones, row look and shadow as pure Blood rules | Merged |
| 3I.2 | Draw the sidebar like Cra: gradient, white selected row, icons, tiles, bottom bar | Merged |
| 3I.3 | Cra's command bar, ranking rules and default shortcuts | Merged |
| 3I.4 | Closer match with Cra, page toolbar, favicons, motion, dragging | Merged. Favicons wait for page processes to send them |
| 3I.5 | Smooth at 120 Hz with 200 tabs, nothing running at rest, exact motion, welcome page | Paused in step 1 |

## Wave 4: Sangbird on Ladybird's engine

Direction set on 2026-12-30, see [Building on Ladybird](ladybird.md). Our own engine becomes an experiment.
Work on it is paused, and the checkpoint below stays as its record.

| Task | What | State |
|---|---|---|
| 4A | Build the pinned Ladybird on GitHub's Macs, resumable, and keep the app | Workflow written, no successful run yet |
| 4B | One engine service for the window | [Isolated and scripted layers](isolation.md#window-engine-service) plus installed Hub dispatch |
| 4C | Bridge: one website in the Sangbird window, with input, scrolling, title and navigation | [Installed Hub](bridge.md): Blood Mach client, 1× and 2× desktop captures and two-view input test |
| 4D | Merge typing in pages (`wip/isolation`) and the faster sidebar (`wip/shell`) if the window still needs them | Not started |
| 4E | Downloads, permissions, dialogs, find, zoom, sign-in, following Cra's checklist | Partial: editing, plain text, find and zoom; downloads, permission requests and dialogs declined |
| 4F | Extension buttons, popups and prompts | Waits for 4C |

The `wip/*` branches named below exist only on the maintainer's Mac and are not published.

**Checkpoint, 2026-12-30 14:35. All work is paused.**

`main` is the thirteenth merge and the last state the manager checked in full (500 of 500 tests).
Unmerged work is kept as local branches. Their numbers come from the workers.

| Branch | State | First step on return |
|---|---|---|
| `wip/isolation` `98dcf4d` | Typing, selection, clipboard, Tab, Return and GET forms in the app | Review the messages, attack them, full gate, merge first |
| `wip/isolation-loader` `07cbf6f` | Loader, many tabs, boundary table. Older base, one failing test | Rebuild on `wip/isolation`; then no polling at rest |
| `wip/dom-html` `c3b95e4` | Last commit does not build: `layout.cell_width` is gone. `1bbb09b` before it is good | Use `layout.pens` for caret, selection and hit testing |
| `wip/graphics` `78b3c47` | CSS 2,543. All 16 paint timings miss 120 frames per second | Run the open checks, merge, then draw on the GPU or in tiles |
| `wip/render-scroll` `fb6cfdd` | CSS 2,552 on its own base. One desktop timing test failed under load | Repeat that test on a quiet Mac, merge with `wip/graphics` |
| `wip/js-engine` `33bf826` | Old baseline 705 of 986, was 701. Stack engine still in use | Close 168 pattern losses in `test/language`, switch over, delete the old engine |
| `wip/jit` `1c697cf` | Numbers, BigInt, dates, JSON, Unicode strings, 463 tests | Compare with Node independently, merge, connect to the engine |
| `wip/load-nav` `ae0d48d` | Network rules, 20 tests, 3 broken models caught | Full review. Connected address and uploads are not wired |
| `wip/shell` `e82a2c2` | Faster sidebar, target not reached | Measure on a quiet Mac, then idle wakeups and the welcome page |

- Full `test/language` before the new engine: 9,664 of 45,015 runs pass. Classes, arrow functions,
  `for…of`, `async`, generators and modules are the bulk. JavaScript now limits the whole browser,
  so give it more than one worker on return.
- `wip/*-stash` are leftovers of three workers, probably obsolete. `wip/*` branches are for this
  machine only: do not push them. Probe pages and scripts are in `build/checkpoint/`.
- Resume with three to five workers while the person is using the Mac.

**Next, in order**

1. The JIT on top of 3A.4, checked against the interpreter with random programs.
2. 3A.7 Connect 3A.5 and 3A.6 to the engine, then Map and Set, typed arrays, Proxy, modules.
3. Images from files and the network in pages; today only `data:` images are decoded.
4. 3G.5 One process per site for frames inside a page; shared memory only if measurements ask for it.
   3B.6 Grid and tables.
5. 3F.5 Ready for public sites: DNS, certificate rules, address reporting for 3D.2, then a review.
6. 3I.6 Settings window, downloads, find in page, zoom, each compared with Cra.
7. Faster drawing: tiles on several threads, damage tracking or the GPU, as 3H.3 measures.
8. 3A.5 onward: built-ins and language features by area, judged by their Test262 directories.
9. Site compatibility: WebKit has a `Quirks.cpp` with fixes for named sites and Firefox ships
   473 site fixes as data files. Fix the general cause first. Keep any site fix as data, with
   the site, the reason, a test and a removal condition.

**Third merge, 2026-12-30:** link activation, node reuse (3C.1) and the separate page process
(3G.1). The combined copy passed the full gate, and the manager's own pages found no memory
fault in node reuse.

**Fourth merge, 2026-12-30:** navigation, resources, saved sessions and loopback HTTP (3D.1),
Cra's appearance rules (3I.1), copyable JavaScript values (3A.1) and the full Test262 pin.
Reproduced on the combined copy: full gate, 299 tests, 13 goldens, Test262 701/986 unchanged,
60 of 60 pages identical from the page process, every hostile page exits cleanly.

**Fifth merge, 2026-12-30:** macOS TLS bridge (3F.1) and TrueType text (3H.1, 3H.2), after the
full gate on the combined copy. Neither is linked into the browser yet.

**Sixth merge, 2026-12-30:** images, inline text, default page styles, indexed style matching
(3B.1, 3B.2), the macOS page sandbox (3G.2) and the pin for the core CSS tests. Full gate passed
on the combined copy. HTML score unchanged at 1,155 of 1,973 cases. The page process matches on
56 of 61 pages until 3G.3 carries the new font fields.

**Seventh merge, 2026-12-30:** page limits by memory and the first web APIs (3C.2), HTTPS on one
transport interface (3F.2), Cra's sidebar (3I.2) and installed fonts (3H.4). Reproduced on the
combined copy: full gate with 359 tests, HTML 1,243 of 1,973 cases, Test262 701/986, the live
certificate matrix, sandbox denial tests and every hostile page.

**Eighth merge, 2026-12-30:** the complete JavaScript parser (3A.3) as its own package, after the
full gate. The engine starts using it in 3A.4.

**Audit notes, 2026-12-30**

- 3I.4: the dark bar measures 26 over black and 47 over white, Cra's own numbers. Toolbar, blur and selection
  match in captures. With 200 tabs most turns take about 19 ms and 120 Hz needs 8.3 (worker-reported,
  development build). At rest the merged app uses 1.5% of a core, down from about 4%. Both are in 3I.5.
- 3G.4 fonts: the app draws pages with installed fonts. Page processes ask by number and copy from one
  read-only map. The manager reviewed the code and approved four manifest changes (`Scheduler` for
  the desktop, `Env` for launch arguments, `mprotect` for denial tests, `memcpy`). 14 of 14 escape
  attempts fail, 61 of 61 pages match. Open: 4 ms polling uses about 4% of a core at rest, and
  pages can see which font tables other tabs have loaded.
- 3C.4: a form with every control fills in and submits through commands. WPT for focus, forms and
  events: 45 pass, 251 fail, 1,041 cannot run yet (worker-reported).
- 3H.3 (worker-reported): none of 16 paint benchmarks reaches 120 frames per second on the processor.
- **Thirteenth merge** (3I.3, 3I.4: command bar, toolbar, motion, dragging): 500 of 500 tests, 0 lint
  findings, 13 goldens, 61 of 61 pages identical, 14 of 14 escape attempts refused.
- **Twelfth merge** (3G.4 fonts in the app, bytes after compressed streams): 480 of 480 tests, 0 lint
  findings, 13 goldens, 61 of 61 pages identical, 14 of 14 escape attempts refused.
- **Eleventh merge** (3A.5, 3F.4): 471 of 471 tests, 0 lint findings, 13 goldens, 61 of 61 pages
  identical. The manager reproduced 8,938 of 8,938 rejected Test262 programs, with 38 valid ones still
  rejected. No new area starts until fonts, forms and Cra's window work together in the app.
- **Tenth merge** (3B.3 with the new layout): 439 of 439 tests, 0 lint findings, 13 goldens, all probe
  pages in both font modes, 61 of 61 pages identical across the process boundary, 2,159 CSS tests.
- **Ninth merge** (3A.3b, 3B.4, 3C.3, 3F.3, 3G.3), checked on a fresh clone: 430 of 430 tests, 0 lint
  findings, 13 goldens, all probe pages, 61 of 61 pages identical across the process boundary,
  HTML 1,967/1,973, CSS 1,779 passing reference tests, Test262 701/986 (engine unchanged).
- 3A.5: all 8,938 invalid programs of Test262 are rejected (worker-reported). The manager compared 16 everyday
  patterns with Node on 4 MB of text: every match agrees. Catastrophic patterns take time
  proportional to length. The worker's claim of beating Node came from padding: on real text Node
  is 1.3 to 65 times faster. 3A.6 narrows that.
- 3F.4: the manager compared Brotli with Node on 3,380 real, cut and damaged streams: 3,375 agree.
  The other five have extra bytes after the end, which Chromium ignores and we rejected; being fixed.
- 3B.3 combined with the new layout: reproduced 2,159 passing CSS tests, none lost. 381 are new
  because tests that need the Ahem font now run. All probe pages pass with and without fonts.
- 3B.3: captures show correct Helvetica and Menlo with bold, italics and underlines at 2x. The worker measured
  layout of 100,000 words at 10.9 ms, down from 58. Combining it with 3B.4 and 3G.3 conflicts in
  nine files. Page processes cannot read fonts yet, so desktop pages need one more step.
- 3I.3: ranking matches Cra's rules. The dark bar is lighter than Cra's stated tone, two rows are lit
  while the bar is open, and there is no blur or motion. All three are in 3I.4.
- 3G.3: the manager attacked a live page process of the desktop from outside: file, network, Mach
  and fork were refused. Killing it left the app running. 61 of 61 pages match. On a fresh clone
  the desktop tests failed because the page process was not built, so `check.main` builds it now.
- 3F.3: reproduced 100 files in 99 ms over HTTP/2 against 546 ms over HTTP/1.1 (20 ms delay).
  Reading the code showed total time limits that cut long downloads, one bad header byte ending
  the whole connection, and GET as the only method. All are in 3F.4.
- 3C.3: reproduced 1,967 of 1,973 cases (3,894 of 3,904 runs). The manager also compared it with
  parse5 on 12,000 random fragments: 11,988 agree. Two causes were our bugs that WPT does not
  cover (`rp` and `rt` restore formatting, `form` in a table lands in the wrong place) and went
  back to the worker. On NUL characters and CDATA in SVG the standard agrees with us.
  Deeply nested pages parse at about 3 MB/s against 200 MB/s for plain text.
- 3A.3b: the first library set now has no wrong rejection. A second set of 500 libraries (146 MB)
  and 5,200 damaged copies gave 5,736 of 5,752 agreements with Node. One library failed on a
  missing semicolon after `let x`. The other four differences are regular expression patterns.
  The worker measured 40 MB/s on real code, short of the 50 MB/s aim, and half the memory.
- 3A.2: 13 of the manager's 16 scripts on holes, sparse arrays, long strings, recursion and sort
  gave the right answer. The other three need `for (var k in o)`, which arrives with the new
  parser. A string that grows past the heap stops the script instead of throwing. Sent to 3A.4.
- 3G.3 so far: 61 of 61 pages match after load, scroll, resize, click and timers. The worker
  measured 18 ms from navigation to first frame for a small page and 1.6 ms per scroll frame.
- 3A.3: 83,742 of 83,780 valid Test262 variants parse and every invalid one outside regular
  expression patterns is refused. The manager compared it with Node on 350 real libraries (100 MB)
  and about 1,600 damaged copies: 2,331 of 2,344 verdicts agree. Two libraries fail because the
  lexer guesses whether `/` starts a regular expression. Test262 did not show this. Speed is 9 to
  12 MB/s and linear. Both are the subject of 3A.3b.
- 3H.4: reads only the two system font folders, and pages never see a path. Merging showed that a
  node limit test needed 32 of its allowed 30 seconds on a busy Mac. It now fills the page with
  cloned groups and takes 3 seconds, with the same limit and assertions.
- 3F.2: reproduced by the manager. 18 bad certificates and 4 bad protocol setups were refused
  with zero application bytes sent, and each repaired control worked. Apple's defaults accepted
  an old cipher (RSA with CBC), so the client now lists the allowed ones. macOS cannot tell a
  clean end from a cut connection, so HTTPS responses without an explicit length are refused.
  All of this used private test certificates; public sites follow extra rules not tested here.
- 3C.2: on the current base, 15 new DOM pages (listeners, objects on elements, `innerHTML`, moves
  into itself, 60,000 discarded elements, ready events) end cleanly with the right text or a
  known JavaScript limit. Real web API coverage is still low: 63 of 224 checks in the worker's
  run. Pages with timers cannot be checked from the command line yet, so 3C.3 adds virtual time.
- 3G.2: the profile denies everything except two pipes. The manager wrote a separate C program
  with the same profile: 24 operations that succeed freely are refused, and macOS reports the
  real page process as confined. Executable memory is still allowed, to be closed in 3G.3. The
  API is deprecated by Apple, though Chromium and WebKit rely on the same mechanism. Merging
  showed that the process link dropped the new font fields without any error, so 5 of 61 pages
  differed. 3G.3 starts by making that impossible.
- 3B.1, 3B.2: 57 probe pages, 150 random style pages and 7 stress pages exit cleanly on the
  combined copy, and an article page has the usual look. Found: `<ol start>` is ignored and the
  first heading loses its top margin. Both went to 3B.4. Speedups of 85 to 132 times in style
  matching are the worker's own measurement.
- 3H.1, 3H.2: the manager drew text with all 203 `.ttf` files in the macOS font folders. 196 drew,
  7 were refused cleanly (symbol fonts and files above the 16 MB limit). 900 damaged copies of
  Arial aimed at each table gave no trap and no timeout. No hinting, so 12 px text is a bit soft.
- 3C.1: found with the manager's pages: a page may only have 256 event listeners, unreachable
  ones are not collected before that limit is enforced, script cannot store objects on elements
  (`el.data = {}`), and 16,384 nodes is too few for large pages. All went to 3C.2.
- 3A.1: correct, with 701/986 Test262 variants kept, but one loop iteration still takes about
  600 ns. The manager read the loop: variables are found by name at run time, every instruction
  is copied with its strings, and rare states are tested each step. Tuning cannot fix that, so
  the engine moves to the structure V8, JavaScriptCore and LibJS share, in 3A.2, 3A.3 and 3A.4.
- 3F.1: the manager read the one Objective-C file and reproduced the exchange, the refusal with
  zero application bytes, 200 cycles with zero live connections, `leaks` with none reported, and
  a run with freed memory overwritten. `NSZombieEnabled` raises the memory use past the test's
  limit because it keeps freed objects by design. Loopback only, one kind of bad certificate.
- 3G.1: the process gave identical display lists on 68 of 68 pages, and stops cleanly on garbage,
  random and empty input. It has no operating system restrictions yet, so it protects nothing.

- 3D: the manager reran the full gate on a copy (231/231 tests, 0 lint, 13/13 goldens). Eight
  outside, privileged or misleading addresses were refused. Private windows left no file. Empty,
  cut and random session files were rejected without a crash. Page loads still block the window
  while they read, which ends when pages move to their own process (3G).
- 3B.1: images, wrapping across elements and hostile image data worked on the manager's pages,
  and 227/227 tests passed. The merge was undone because a page with enormous CSS sizes now
  fails completely instead of drawing. The gate had no test for it, so one is required.
- 3F: a first version proved a TLS 1.3 handshake and a refused certificate, using 274 lines of
  Objective-C to reach Network.framework. The manager first rejected it. The project owner then
  allowed it: a small bridge to an operating system service is fine. The exception covers that
  one file, holds no browser logic, and the checker still refuses any other non-Blood source.

### Learn from the other browsers first

Standing rule from the project owner, 2026-12-30. Before designing a structure, a limit or a
process boundary, a worker reads how at least two engines solved it, starting with Ladybird, and
reports what it chose and why. Code that is not on disk is read through GitHub at the pinned
revision, not downloaded. First findings from Ladybird at `3009d5e`:

| Finding | Effect here |
|---|---|
| Every JavaScript value fits in 8 bytes (`layout/value.rs`) | Track 3A reconsiders its 16-byte value before more code depends on it |
| Two tiers: an interpreter with caches, then one optimizing JIT. No baseline tier | Track 3E compares this with V8 and Firefox before building a baseline compiler |
| Its JIT is compared with the interpreter by a fuzzer and by modes that force exits, garbage collection and invalidation | Same test modes required before our JIT runs page code |
| Young objects are collected separately without moving them | Candidate for our collector after the value layout settles |
| A central process launches the others. Decoding images and networking run apart from the page | Track 3G compares its process list with this one |
| Layout of unchanged blocks is reused under an exact key of everything it read | Candidate for incremental layout in track 3B |

### Direction set before the engine grows

Sent to tracks 3A, 3B and 3C while running. None of it is built or measured yet.

1. **Small values, interned names.** JS values copy without allocating. Strings live behind heap
   handles. Property, tag and attribute names are IDs. CSS properties are IDs and enums.
2. **Full recompute is the reference.** Incremental style, layout and paint must match it under
   random changes. Layout output is immutable and separate from the DOM.
3. **One process per site before public browsing.** Pages exchange bounded messages with the
   browser. Ending the process reclaims all memory for that site instance.
4. **Everything external is an input.** Recorded time, randomness, input and network replies
   should replay a page exactly.
5. **A JIT is in scope.** The owner's goal is the fastest and most secure browser, built in Blood.
   An earlier entry ruled out a JIT for now. The manager wrote that without approval. The JIT is
   an explicit track with the interpreter as its reference. Generated code runs only inside a
   sandboxed renderer, and memory is never writable and executable at once.

Interpreter gap measured on 2026-12-30, busy machine, best of 7 to 9 runs: `fib(20)` took about
16 ms here, after subtracting 4 ms of startup. JavaScriptCore took 0.58 ms with its JIT off and
0.36 ms with it on. Node took 0.66 ms and 0.30 ms. A 60,000-iteration loop hit our step cutoff.

6. **Portable from day one, macOS first.** See [platform support](architecture.md#platform-support).
   After this round merges, build and test the headless renderer on Linux to find hidden macOS
   assumptions. Before publishing: choose a license, check adapted sources and bundled data
   against [notices](../NOTICE.md), and write a guide to adding a platform.

### Next after the Wave 3 merge: conformance and performance gates

Measured on 2026-12-30: no Test262, WPT or timing gate exists in this repository. The pins contain
54,111 Test262 tests and 172,235 WPT files, most of which are not checked out.

- [ ] WPT runner in Blood: `testharness.js` results, reference comparisons and crash tests, listed
      by test identity. Unsupported tests, skips and timeouts count against the total.
- [ ] Coverage map from each normative algorithm we implement to its spec section, code and tests.
      It lists unimplemented sections, because a test suite cannot show what it does not cover.
- [ ] Regressions against the committed Test262, html5lib and WPT results fail `check.main`.
- [ ] Differential runs against Firefox, Chromium and WebKit where a spec or test is unclear.
- [ ] Repository benchmarks for load, style, layout, paint, scroll, script and collection. Each has
      time and peak-memory bounds and n/2n/4n scaling checks.
- [ ] Long-run memory test: repeated navigation, DOM churn and closed tabs return to a baseline.
- [ ] Replace the one-million-step script cutoff with time slices that keep the UI responsive.
- [ ] Incremental style and layout, compact DOM and JS values, then generational collection.

Baseline at 1000x800 on a busy machine: 1,000 rules over 16,384 nodes took 2.14 s and 38 MB peak.
The same size page without those rules took 0.06 s and 37 MB.

The plan below is the original Wave 3 scope. TLS and public hosts stay disabled.

**Proposed TLS route (not built):** evaluate Blood's `tls.awslc`, merged upstream on 2026-12-30
in [PR 12067](https://github.com/anomalyco/blood/pull/12067) after the 0.0.27 release. It replaces
the Linux-only `tls.openssl` from 0.0.26 and pins AWS-LC archives for macOS. It implements the
`tls.Tls` service, so Blood's own TLS can replace it later. Its bindings are unaudited and it is
TLS 1.3 only. It needs a Blood upgrade, to be tested on a separate checkout between waves.
The user approved this route and our own audit of the bindings, pinned at Blood `b2bac378`:

- [ ] Certificate trust, supply chain and upkeep: first report received, follow-up running. The
      manager reran its nine certificate controls with the same results. The macOS archive matches
      its pinned hash, and none of six AWS-LC advisories lists v5.19.0. Open findings:
      - No revocation, Certificate Transparency or browser certificate rules (key size, signature
        algorithm, lifetime). Public sites need these before the handshake completes.
      - TLS 1.3 only. The 2025 Web Almanac saw TLS 1.2 on 13-15% of home pages. We infer that many
        of those servers lack TLS 1.3 and would fail. The report gives no failure rate.
      - Release tooling uses movable tags. The binary was not rebuilt from source.
      - Weak keys, wrong usage, bad issuers and name constraints are not tested yet.
- [x] Binding code (Claude worker): only low-severity findings in 367,339 sanitizer cases. The
      manager reran 40,638 with no violations, and a planted defect was caught. The Blood half was
      reviewed by reading only. This is not an independent professional audit.

Do not adopt `tls.awslc` until both are complete and their findings are resolved. Audit any later
upstream changes too.

**Chosen for the first macOS version: Network.framework.** Apple updates it with macOS, and it
supports TLS 1.2. A loopback prototype is running as track 3F. AWS-LC through our own wrapper is
the alternative for other platforms. What the pinned browser sources use on macOS:
Chromium has BoringSSL (TLS 1.2 minimum) with its own certificate verifier. Firefox has NSS with
mozpkix. Ladybird has libcurl with OpenSSL. WebKit has NSURLSession. Options considered:

1. Network.framework for the whole connection, the closest match to WebKit.
2. AWS-LC through our own small wrapper, with TLS 1.2 and `SSL_CTX_set_custom_verify` passing the
   chain to macOS. This follows Chromium's structure.
3. Blood's `tls.awslc` plus a macOS certificate verdict. It is TLS 1.3 only.

Public hosts also wait for process isolation, whichever library is used.

---

## Wave 3 — Real Web Networking, Storage & JS Completeness (Planned)

Goal: browse real public websites over HTTP/HTTPS with persistent profiles, cookies,
subresources and modern JavaScript.

- [ ] **3A. Fetch & Network Service** (`browser/fetch`, `services/network`):
  - Authoritative Fetch state machine in `browser/fetch` (one-hop authorization, redirects,
    CORS/CSP checks, credential partitioning, cookie jar with pinned Public Suffix List).
  - HTTP/1.1 + HTTP/2 streaming in `services/network`, gzip/deflate/brotli with strict byte
    caps, external `<link rel="stylesheet">`, `<script src>`, `<img>`, `fetch()`.
  - Pure-Blood TLS 1.3 integration behind an explicit un-audited-crypto notice/gate until
    independently audited.
- [ ] **3B. Persistent Profile Storage** (`services/storage`):
  - Per-profile pure-Blood persistence (`bsqlite` or `kv`, no C shims) for Cra spaces/tabs,
    history, cookies, `localStorage`/`sessionStorage`, and cache with quotas and private-mode
    ephemeral disposal.
- [ ] **3C. JavaScript Wave 2** (`engine/js`):
  - Promises + `async`/`await` wired to the page microtask queue.
  - ECMAScript `RegExp`, `JSON.parse`/`JSON.stringify`, ES Modules, `class`/`extends`,
    `Map`/`Set`/`Symbol`, iterators/`for..of`, destructuring/spread/rest, template literals.
  - Broad Test262 cohort runner (`tools/test262`) tracking pass/fail by test identity.

---

## Wave 4 — Modern Web Apps & Full Cra Parity (Planned)

- [ ] HTML5 forms & interactive controls (`<input>`, `<textarea>`, `<button>`, `<select>`,
      form submission), scrolling containers, `position: fixed`/`sticky`, stacking contexts
      (`z-index`), `border-radius`, `box-shadow`, opacity, transforms.
- [ ] CSS Grid, `@media` queries, CSS custom properties (`var(--...)`), `calc()`, `@font-face`
      web fonts, SVG rendering.
- [ ] HTML5 adoption agency algorithm, full table foster parenting, `<template>`,
      `MutationObserver`, `requestAnimationFrame`.
- [ ] Cra parity: tab/split drag-and-drop, Little Windows, Archive/Library UI, Find (`⌘F`),
      downloads, DevTools/DOM+console inspector drawer.

---

## Wave 5+ — Process Isolation, Conformance & Performance (Planned)

- [ ] Sandboxed multi-process architecture (`platform/process`, `platform/sandbox`,
      `platform/ipc`, `app/renderer`) isolating untrusted site renderers from browser authority.
- [ ] Large-scale WPT + Test262 conformance gates and `blood profile`/`blood bench`
      optimization on hot paths.
- [ ] Independent cryptographic/TLS review before enabling sensitive authenticated browsing.
