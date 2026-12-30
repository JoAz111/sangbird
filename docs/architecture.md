# Browser architecture

Plan · 30 December 2026 · [Blood 0.0.25](../workspace.blood)

> **Superseded in part.** Sangbird now uses Ladybird's engine for real websites. See
> [Building on Ladybird](ladybird.md). This document still describes our own experimental engine
> and the package rules.

**Decision: implement the browser in Blood, including our own JavaScript engine.** This covers
the shell, web algorithms, graphics, storage, networking, bindings, test drivers and generators.
Use Blood libraries where they meet the same rule. No embedded browser, external script VM,
native codec, or fallback to another engine when a feature is missing.

**Status: planning and verification.** The workspace contains five development tools.
The proposed product packages below are inactive. The first integration target is a scripted
document rendered offline. The desktop target is the macOS interaction model of **Cra**.

| Read next | What it decides |
|---|---|
| [Blood inventory](blood.md) | What ships in `std`, all 116 first-party packages, native dependencies and upgrade risks |
| [Library experiments](blood-probes.md) | Which URL, internationalized hostname, HTML, identity, string and graph cases passed |
| [JavaScript engine](javascript.md) | Language implementation, memory ownership, browser integration and Test262 gates |
| [First offline page](first-page.md) | A proposed input with exact script order, DOM mutations, geometry, pixels and negative controls |
| [Desktop shell](shell.md) | Cra measurements, interactions, ownership and acceptance cases |
| [Research catalog](../references/README.md) | Pinned specifications, tests and comparable code in four browsers |
| [Guardrails](guardrails.md) | What runs, negative controls, compiler experiments and remaining limits |

## What counts as Blood

All product algorithms and platform adapters are Blood source. The proposed external boundary
is the compiler/runtime and basic OS facilities: processes, sandbox controls, sockets, files,
clocks, entropy, window surfaces, input, accessibility and presenting pixels. Declare the
minimum OS calls in Blood under `platform/`. Review each symbol, callback and linked system
framework. An OS API that parses a web page, evaluates JS or performs HTTPS would move browser
implementation outside Blood and is excluded.

This matters even for first-party packages. Blood's `ui` and `ui.app` compile platform host
adapters (`mac/*.m`, `linux/*.c`, `win/*.c`) as Blood's official cross-platform GUI layer,
just as Blood's runtime bridges OS syscalls. Approve `ui`, `ui.app` and `ui.tokens` strictly
at the `app/desktop` boundary (matching Atrium and Lubdub) so we get native macOS/Linux/Windows
windows, GPU/frost/spring chrome, IME text fields, accessibility and headless screenshots,
while keeping every `browser/`, `engine/` and `protocol/` package strictly `caps: []`, zero
FFI and UI-free. Pure-Blood `image` (`caps: []`, zero FFI) is approved strictly for
`services/images`. Upstream test pages, scripts, fonts and Unicode tables are **input data**.
Run test scripts in our engine. Git, the toolchain, hooks and CI orchestration are development
infrastructure.

## Platform support

The project will be open source. macOS is the only platform we build and test today. Windows and
Linux are open to contributors, so the design must let them add one without changing the engine.

- `browser/`, `engine/` and `protocol/` contain no OS checks, OS types or native code.
- Each OS facility has one small interface in our own types, with its implementations under
  `platform/`. Planned facilities: secure transport, process sandbox, executable memory, files.
- Every implementation must pass the same conformance tests for its interface.
- A missing implementation fails closed with a typed "unsupported" result. It never falls back to
  a weaker one, such as plaintext or an unsandboxed page.
- Page output must not depend on OS fonts or metrics by default.

## Who owns a page?

The browser owns the tab and the authority to act for it. A renderer owns the document and
its script state. Services own outside resources. Each has one writer. A message requests a
change; its recipient decides whether the change is still valid.

```text
User input → browser session → navigation and Fetch policy ↔ network or fixture service
                   ↑                       ↓
              page events             authorized response
                   ↑                       ↓
              page scheduler ↔ decoder → HTML ↔ DOM ↔ bindings ↔ JS
                                  │              ↓
                                  └──→ CSS → style → layout → paint
                                                                ↓
                     platform surface ← compositor ← validated frame
```

These are interactions. The arrows below under *Package dependencies* describe compilation.

### Navigation when two loads overlap

1. A tab has a committed document and at most one pending cross-document navigation per
   frame. Starting B revokes an earlier pending A. The currently displayed document stays
   identifiable until commit. A failed provisional load cannot silently replace its origin.
2. The browser assigns the navigation, binds the initiating frame to its sender and derives
   the origin, top-level site, storage partition and applicable policies from trusted state.
   It authorizes each network hop. The renderer can suggest a URL; it cannot choose its
   effective principal, profile, credentials, privileged headers or destination socket.
3. The service returns status, headers and a bounded stream. The browser checks redirects,
   policy and response visibility before releasing data to the correct destination. Keep
   script-visible bytes separate from opaque resources permitted only for display.
4. The renderer prepares a document and acknowledges readiness. The browser accepts only the
   current sender, frame and navigation. It commits the final address, document identity,
   origin and history together. Loading, parsing and subresources can continue after commit.
5. Title, accessibility, input and frame updates carry the committed document ID and revision.
   A late completion for A releases its resources once and changes nothing in B. Closing a tab
   or losing a renderer invalidates its routes and outstanding work. Test slot reuse, duplicate
   replies, cancellation during redirect and crash before and after commit.

Keep same-document history changes separate: a fragment change need not create a new JS realm.
Keep the address being edited separate from the committed address and security indicator.

## Where code belongs

Create a folder with its first implementation and test. Each second-level product path below
is a candidate package boundary. Split when authority, ownership, consumers or testability
justify it. Keep implementation stages together otherwise. Every member has a unique package
name, one manifest and a public root namespace. For example, `engine/html` can be `web_html`
so the upstream `html` entity library keeps its name. Paths are distinct from package names.

| Path | Owns | Example subjects |
|---|---|---|
| `app/` | Executable roots, Blood `provide` wiring, delivery of messages | `headless`, `desktop`, `renderer`, service processes |
| `browser/` | Trusted decisions and user state | `session`, `navigation`, `policy`, `fetch`, `shell` |
| `engine/` | Documents, language and rendering algorithms | `page`, `text`, `html`, `dom`, `js`, `bindings`, `css`, `style`, `layout`, `paint`, `accessibility` |
| `protocol/` | Typed IDs, validated addresses, bounded values and codecs | `identity`, `address`, `navigation`, `resources`, `display` |
| `services/` | Sockets, durable data, asset decoding and output | `network`, `storage`, `images`, `fonts`, `compositor` |
| `platform/` | Blood bindings to permitted OS facilities | `window`, `process`, `sandbox`, `ipc` |
| `tools/` | Checks, test drivers and reference management | `check`, `goldens`, `models`, `scenarios`, `refs` |
| `references/` | Research pins, guide and ignored working copies | `pins.txt`, `README.md`, `src/` |
| `goldens/` | Our inputs and independently reviewed answers | mirror the subject being tested |
| `conformance/` | Upstream revisions, selection and local expectations | `wpt`, `test262` |
| `docs/` | Decisions, evidence and limits of each claim | this plan, source inventory, experiments |

### Package dependencies

Each row gives proposed direct dependencies. Blood uses qualified names, so a package must
name even a transitive dependency when it uses its types directly. Only the five tool rows in
[`policy.blood`](../tools/check/policy.blood) are currently approved.
The checker validates this proposed graph separately. A row here grants no build permissions.

<!-- proposed packages -->
```text
app/headless         → browser/session, engine/page, services/compositor, services/images,
                       platform/fonts, platform/fonts_macos,
                       protocol/navigation, protocol/resources, protocol/display
app/desktop          → browser/session, browser/shell, services/views, services/renderers,
                       services/compositor, platform/hub_macos,
                       platform/fonts, platform/fonts_macos,
                       platform/sandbox, platform/sandbox_macos, protocol/channel, protocol/identity,
                       browser/navigation, browser/policy, services/files, services/storage,
                       services/network, platform/transport,
                       protocol/address, protocol/navigation, protocol/resources,
                       platform/window, platform/process, platform/ipc, protocol/display
app/renderer         → engine/page, platform/ipc, platform/sandbox, platform/sandbox_macos,
                       protocol/channel, services/images,
                       protocol/navigation,
                       protocol/resources, protocol/display
browser/session      → browser/navigation, browser/fetch, browser/policy, protocol/navigation,
                       protocol/resources, protocol/identity
browser/shell        → browser/session, protocol/display, protocol/identity
browser/navigation   → browser/policy, protocol/navigation, protocol/address
browser/fetch        → browser/policy, protocol/resources, protocol/address
browser/policy       → protocol/address, protocol/identity, protocol/resources
engine/page          → engine/html, engine/dom, engine/js, engine/bindings, engine/css, engine/fonts,
                       engine/style, engine/layout, engine/paint, engine/accessibility,
                       protocol/navigation, protocol/resources, protocol/display
engine/bindings      → engine/js, engine/dom, engine/text
engine/jit           → standard library only
platform/codemem     → standard library only
platform/fonts       → standard library only
platform/fonts_macos → platform/fonts
engine/regexp        → standard library only
engine/syntax        → engine/regexp
engine/js            → engine/text
engine/html          → engine/dom, engine/text
engine/dom           → engine/text
engine/css           → engine/text
engine/style         → engine/css, engine/dom
engine/layout        → engine/style, engine/dom, engine/text, engine/fonts, protocol/resources
engine/paint         → engine/layout, protocol/display
engine/accessibility → engine/dom, engine/layout, protocol/display
engine/text          → standard library only
engine/brotli        → standard library only
engine/graphics      → standard library only
engine/fonts         → engine/graphics
services/files       → protocol/address
services/network     → protocol/resources, protocol/address, platform/transport, engine/brotli
services/storage     → standard library only
services/images      → protocol/resources, protocol/display
services/fonts       → protocol/resources, protocol/display
services/compositor  → protocol/display, platform/fonts, engine/fonts, engine/graphics
services/renderers   → protocol/channel, protocol/display, protocol/resources, platform/sandbox
services/views       → protocol/address, protocol/channel, protocol/display
protocol/navigation  → protocol/identity, protocol/address
protocol/resources   → protocol/identity, protocol/address
protocol/display     → protocol/identity
protocol/channel     → protocol/display, protocol/resources
protocol/identity    → standard library only
protocol/address     → standard library only
platform/window      → protocol/display
platform/process     → platform/sandbox
platform/ipc         → standard library only
platform/hub_macos   → standard library only
platform/sandbox     → standard library only
platform/sandbox_macos → platform/sandbox
platform/transport   → standard library only
platform/transport_macos → platform/transport
```

The [shell](shell.md) reads immutable session snapshots, renders trusted controls and sends
intents. It cannot obtain a DOM reference. `app/desktop` connects the compositor's output
to the OS surface. The headless host consumes the same pixel output in memory. Executable
roots for isolated services depend on the eventual process assignment.
Only `engine/page` exposes the renderer to product roots. The JS library can run in isolation.
`services/compositor` alone may depend on `engine/fonts` and `engine/graphics` so the
browser can draw from its own trusted installed faces with the renderer's exact advances.
Frames contain IDs and geometry only. Web font bytes must stay out of this process.
Tools can drive individual libraries through their public APIs. Product packages never depend
on tools. Protocol packages may depend on smaller protocol values alone.

Keep the `browser/`, `engine/` and `protocol/` packages free of host access. Put the authoritative
Fetch state machine in `browser/fetch`: a renderer must be unable to skip a redirect or credential
check. `engine/page` schedules resource demand and implements the web-facing response behavior.
`services/network` executes an approved hop. No hidden retries, automatic redirects or ambient
cookie jar. The headless driver supplies recorded events to the same state machines.

## Four contracts to settle first

### 1. Address, origin and site

`protocol/address` provides one bounded parse, resolve and serialization interface for the
address bar, links, redirects and network destinations. Start by testing `std.url` behind it.
The [probe](blood-probes.md) found **207 unexpected acceptances in 2,782 hostname cases**.
Require correct contextual joiner and bidirectional checks during domain conversion, before
the original Unicode information is lost. Prefer a verified upstream Blood fix; otherwise
implement the missing conversion in Blood behind this interface. No second hostname parser
in the transport. Keep live navigation disabled until the full set passes.

`browser/policy` distinguishes a canonical URL from an origin and a site. Compare tuple origins
by scheme, host and effective port. Each fresh opaque origin has its own identity even though
it serializes to `null`. Handle inherited and blob origins from creation context. Use a pinned
public suffix list for site/cookie rules, partition credentials and caches, apply SameSite,
CORS, CSP, referrer and mixed-content rules, and enforce permissions on every privileged action.
Desktop accepts explicit local HTML. URL a08ef586 `url.bs:3382–3384` leaves file origins
implementation-defined and recommends fresh opaque origins. We choose that rule, including
on reload. WebKit b543a040 `Source/WebCore/page/SecurityOrigin.cpp:305–311` also has a
file path separation policy; our rule does not grant access even for equal paths.
See WPT 268d47fe `url/resources/urltestdata.json` for file resolution cases. The host
checks parent directories with lstat and opens the final file nonblocking with nofollow;
parent renames remain a race. Use trusted local trees only.

Local page loads use `protocol/resources` for up to 1,024 jobs, 4 MiB per file and
32 MiB per document. `browser/policy` limits references to typed files below the
document directory. The host settles each reservation before delivering a result.
HTML dfb63a41 `source:69454,69932–70003,153487–153508` governs script preparation,
style blocking and deferred execution; compare WPT 268d47fe
`html/syntax/parsing/DOMContentLoaded-defer.html`. This synchronous file host services
async jobs at parser yields and EOF. It does not implement network task timing.

Desktop `--session-file PATH` opts into a single-writer snapshot in a trusted directory.
Version 1 stores a length and CRC32 around up to 8 MiB of UTF-8 JSON, including window
state and per-tab URL histories. Renderer leases and opaque origins are never restored.
Clean exit uses `std.sys.AtomicFile` with mode 0600, stable file sync, rename and directory
sync. A refused snapshot disables saving for that invocation. `--private-window` skips
session reads and writes. Blood 427981f4 `pkg/kv` and `pkg/bsqlite` have no production
dependencies or native inputs, but require Fs and Clock/Fs/Stdio respectively. The current
external dependency check requires empty caps; the standard library needs no new grants.

The desktop provides only numeric 127.0.0.1 HTTP on unprivileged ports. The transport test
driver provides local TLS. No external DNS, cookies or connection reuse. Each redirect goes back
through navigation and policy. The synchronous desktop test host limits each request to
two seconds and a bounded number of operations. RFC 9112 §§4–7 (HTTPWG 4e84bd7a) guides
GET response framing. Metadata is capped at 64 KiB, fields at 128, wire body and expanded
body at 2 MiB each. Gzip and zlib-wrapped deflate are accepted. `brotli` is outside the
frozen lock. The bundled `http` package pulls in `tls` and `tls.io` even for its byte
codecs and requests Clock, Fs, Net, Process, Random and Scheduler.

`browser/policy/suffix_*.blood` carries ICANN and private rules from publicsuffix/list
fb7b2f6c14cfb03225337305b59adbc9a0fadc1e under MPL 2.0. Regenerate with
`blood --frozen run models.main -- --suffixes references/src/suffixes/public_suffix_list.dat`
on the pinned checkout. The generator uses the address package for Unicode-to-ASCII conversion.

### 2. Delivery, cancellation and isolation

Use one explicit input per state transition. Emit owned, finite commands in order. Use Blood
services and layers at executable roots for host access. Route by an authenticated endpoint
plus typed instance, frame, document and request IDs as applicable. `std.SlotMap` rejects
stale keys within a table; identical keys can occur in different tables. A raw key grants
no authority. Check the route, sequence, state and budget again at the receiver.

- Give every stream a byte credit and item limit. Reserve before issuing work. Return credit
  after consumption or disposal. Reserve room for cancellation and a terminal reply even when
  the data queue is full. Account for still-running work until it actually stops.
- Use explicit states for headers, chunks and exactly one end, failure or cancellation.
  Separate compressed, decompressed, decoded and retained bytes. Cap each plus their aggregate
  per document and process. A full queue pauses the producer; it cannot block the UI thread.
- Start with typed in-memory messages. Test the same messages through a framed byte codec:
  validate version, kind, length and per-field limits before allocation, consume the full frame,
  reject truncation or trailing data. No borrowed views, DOM pointers, live VM values or OS
  handles in the wire schema. Reject malformed frames without partially mutating state.
- Trusted fixtures may share a process. Require separately sandboxed renderers for untrusted
  sites, a trusted broker, restricted network/storage services and isolated untrusted decoders.
  Prove denial of ambient file and network access, revocation and crash cleanup on each OS.
  Decide site-to-process assignment and IPC transport before enabling outside content.

### 3. Documents and scripts

Decode bytes incrementally, carrying split sequences and encoding sniffing state. Feed a
resumable HTML tokenizer and tree builder. Preserve source positions, insertion modes, open
elements, active formatting and parser input across suspension. Compare tokens and final trees
under different chunk boundaries. Never decode character references over the whole source.

`engine/page` owns scheduling. The parser yields at a blocking script; the page runs the
[JavaScript VM written in Blood](javascript.md) and resumes at the saved insertion point. The DOM owns tree
mutation. Bindings translate Web IDL calls and preserve wrapper identity. A synchronous getter
or event listener can re-enter script. Model that with explicit continuation frames, outside
the general message queue. Release borrows before re-entry. Run microtask checkpoints at
specified boundaries. The VM has no knowledge of tabs, HTML, clocks or sockets.

### 4. Rendering and input

Keep DOM, computed styles, layout fragments and display lists distinct. Build a correct full
recompute path first. Use `std.Worklist` for dirty IDs only after comparing incremental results
against full recomputation. Track document, stylesheet, viewport and font revisions. Discard
stale output. Derive hit testing and accessibility from the same committed revision as paint.

Use pinned font data and fixed metrics for initial layout tests. The Blood text path will need
font parsing, shaping, fallback, bidi and line breaking. Test actual shaping separately. Paint
emits bounded drawing commands and resource IDs. The compositor validates ranges, clips and
surface sizes, rasterizes into a defined pixel format in Blood and presents a page surface
inside trusted chrome. The page cannot draw over the address bar. Start with software pixels;
evaluate acceleration only against the same display lists and reference images.

## Guardrails before product code

Carry forward Atrium's pure reader and simulated host, Murmur's separate wire, models,
goldens and scenarios, and Lubdub's core/window separation. A browser needs separate owners
even within the pure code. Keep the small-project workflow: one local entry point, deterministic
answers, the same gate in CI and a quick hook. The [guardrail report](guardrails.md) records
the implemented checks and their limits. The following are ongoing acceptance criteria.

Use one policy table in `tools/check` keyed by the complete workspace member path. Each row
names the package, permitted direct dependencies, host capabilities and any native access.
Use the table to print a dependency diagram as well as to check the graph.

| Check | Rejection case to keep as a fixture |
|---|---|
| Ownership | A source has no member, two owners, the wrong namespace or a vague `utils` directory. |
| Dependencies | A tab imports the DOM, a shipping package imports a tool, or two members form a cycle. |
| Implementation language | A dependency pulls in foreign sources, a prebuilt engine, a native library or an unreviewed platform callback. |
| Authority | A parser asks for the clock, omits `caps`, acquires network access through a grant or enables FFI. |
| Interface | Code outside an engine subsystem reaches into a private implementation namespace. |
| Size | A Blood line exceeds 100 characters, a function 70 lines or a file 400 lines. |
| Control flow | A recursive call, a loop without a stated bound, or a catch that discards all errors. |
| Invariants | A logic package averages fewer than two assertions or contracts per non-predicate function. |
| Evidence | A sample has no answer, an answer has no sample, a suite is empty or an exception is stale. |
| Privacy | A real browser profile, cookie store, network capture, secret or personal path enters Git. |

Use `blood pkg info NAME --json --frozen` for resolved names, paths, dependencies, capabilities
and FFI. Check explicit manifest fields, workspace grants and test access separately. Blood
allows callers to supply services through `needs` even with `caps: []`. Inspect those signatures
too, along with direct access to timers and debug output. Fail if information is unavailable.

The checker combines a fresh compiler check, a file inventory, exact manifests and direct
reference reports. The compiler omits self-edges and does not provide a complete runtime call
graph. Keep source checks and review for these cases. The only permitted external dependency
is the pinned `verify` leaf for `tools/models`. Each new dependency needs a source and authority
review, an updated closure check and fixtures. Review native link inputs and outputs on each
target before adding a platform port.

Follow [TigerStyle](https://github.com/tigerbeetle/tigerbeetle/blob/aea893f0298328321d57015d84717082358c2d2d/docs/TIGER_STYLE.md):
safety, performance, then developer experience. A machine can count assertions and check for a
termination explanation. Reviewers still have to check the reasoning. Give input bytes, nesting,
queues, allocations and retries explicit limits. Exercise the last accepted value and the first
rejected one. Invalid page input gets a defined outcome. Assertions guard our own invariants.

Report code size per package and overall, with generated code visible. No total line budget
has been agreed. Require an explicit, measured limit and a defined exhaustion outcome for each
resource before accepting the code that consumes it.

## Proving a change

1. **Check the checker first.** Start from a valid miniature workspace. Change one thing at a
   time and require the exact rule and path. A compiler error alone cannot prove a rule works.
   Include a valid control and a case where an unstaged edit hides a staged violation.
2. **Make one command authoritative.** `blood --frozen run check.main` runs policy, compiler
   checks, lint including advice, tests, pin validation, known answers, models and scenarios.
   The quick hook includes the compiler graph. CI is configured to repeat the full run on a
   clean checkout. Normal runs never rewrite answers.
3. **Keep failures reproducible.** Record exact input, event order, viewport, fonts and time
   where relevant. Replay scenarios twice. Model small state spaces with `verify`; require a
   proof for real code and a counterexample for deliberately broken variants. A cutoff fails.
4. **Measure compatibility by test identity.** Pin upstream inputs separately from local
   expectations. Compare the same test IDs and subtests. Fail on a lost pass, missing test,
   unexpected skip, crash or timeout even if the total improves. Track unsupported tests
   separately. Keep suite updates and expectation changes reviewable.

## What we learned from other browsers

- **Cra:** [window geometry](shell.md) and interaction policies can be tested independently of
  page rendering. Preserve the visible behavior and rebuild the controls in Blood. Keep the
  browser responsible for profile boundaries and navigation decisions.
- **Firefox:** [session history](https://github.com/mozilla-firefox/firefox/blob/8afc9fca075bc49997797979259f4752d5fb6672/docshell/moz.build#L11-L14)
  and [layout](https://github.com/mozilla-firefox/firefox/blob/8afc9fca075bc49997797979259f4752d5fb6672/layout/moz.build#L8-L22)
  have distinct homes. Its [WPT configuration](https://github.com/mozilla-firefox/firefox/blob/8afc9fca075bc49997797979259f4752d5fb6672/testing/web-platform/wptrunner.ini)
  separates upstream tests, local tests and metadata.
- **Chromium:** [checkdeps](https://github.com/chromium/chromium/blob/68e9406ef785931489caf6a0ba3fd2d4815a9126/buildtools/checkdeps/README.md)
  makes directory dependencies enforceable. The [content API rules](https://github.com/chromium/chromium/blob/68e9406ef785931489caf6a0ba3fd2d4815a9126/content/public/README.md#L56-L94)
  explain what deserves a public interface.
- **WebKit:** [WebCore](https://github.com/WebKit/WebKit/blob/b543a040045354d10f0cdad7b953dc1211c72d91/Source/WebCore/Sources.txt)
  groups web algorithms by subject. [WebKit](https://github.com/WebKit/WebKit/blob/b543a040045354d10f0cdad7b953dc1211c72d91/Source/WebKit/Sources.txt)
  owns UI, web and network process integration.
- **Ladybird:** its [process map](https://github.com/LadybirdBrowser/ladybird/blob/3009d5e4cf406a68f0e7a92cba020ceb76ef7b52/Documentation/ProcessArchitecture.md)
  shows who owns each resource. The [Fetch check](https://github.com/LadybirdBrowser/ladybird/blob/3009d5e4cf406a68f0e7a92cba020ceb76ef7b52/Meta/Linters/check_fetch_engine_includes.py)
  follows indirect dependencies. The [JS check](https://github.com/LadybirdBrowser/ladybird/blob/3009d5e4cf406a68f0e7a92cba020ceb76ef7b52/Meta/Linters/check_libjs_includes.py)
  also rejects stale permissions to use public headers.

## Proposed order and exit criteria

| Stage | Evidence required to advance |
|---|---|
| 0. Toolchain and checker | Compare both compiler versions on disposable fixtures. Pin one release. Pass positive and negative controls, both hooks and a clean offline run. Record gaps in compiler visibility. |
| 1. Shared contracts | Prove stale IDs, route checks, bounded framing, cancellation and one terminal result under reordered delivery. Reproduce the URL and string baselines by case ID. |
| 2. Independent libraries | Test the JS frontend and VM without a DOM. Separately test decoding, HTML trees and DOM mutations without JS. Publish the exact supported subsets and failures. |
| 3. One scripted document, offline | A pinned fixture runs our JS, mutates the DOM, delivers a microtask, invalidates style and produces the same tree, geometry, pixels and event order on replay. |
| 4. Native host and isolation | Prove a Blood-only OS adapter, input/IME, accessible output, process sandbox and crash recovery. Check build inputs and linked libraries on the chosen platform. |
| 5. Live browsing | Require passing hostname, Fetch, cookie, storage and isolation gates plus a TLS stack whose findings are resolved. [Blood's AWS-LC binding](waves.md) is the interim candidate, under audit, with Blood's own TLS to follow. Remain offline until these exist. |

The offline fixture comes first. macOS is the reference for the desktop UI. The first supported
OS release, compatibility subset, numerical resource limits, exact OS allowances, process
assignment, license and product name remain open. Product implementation is a separate step.
