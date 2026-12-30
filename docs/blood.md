# What Blood gives this browser

30 December 2026 · [Architecture](architecture.md) · [Experiments](blood-probes.md) · [JavaScript](javascript.md)

The repository pins **Blood 0.0.28**. This inventory was made from 0.0.25 at [this release][release]. Its compiler ships a
standard library. The [first-party catalog][catalog] lists **116** separately fetched
packages, **40** marked early. The `pkg/` tree has 119 manifests: three additional ones
are `abi.export_tests`, `bsqlite.acid` and `ui.examples`. Only `verify` is currently
[locked here](../package.lock). A catalog entry is a candidate, never an automatic dependency.

This review covered the language and tool guides, standard-library tree, catalog and package
manifests, then checked source and documentation for the browser-facing APIs. The
[experiments](blood-probes.md) identify exactly what ran. The remaining assessments are based
on source review. The scope is the official release; Blood also accepts arbitrary Git
dependencies and has no central registry of every third-party project.

For local review, `blood --frozen run refs.main -- --fetch --only blood` installs this
release under `references/src/blood/`. Start at `pkg/README.md` and `docs/guide/README.md`.
It is separate from the selected compiler and dependency cache.

## Reuse decisions

| Need | Proposed use in this browser | What we must supply or prove |
|---|---|---|
| URLs | Wrap `std.url.parse`, `resolve` and `Url` in one pure address package. | `parse_view` has RFC 3986 semantics. The WHATWG path also needs the [hostname corrections](blood-probes.md) before live use. Origin identity, site and navigation policy live with the browser. |
| Character encoding | `std.bytes`, `std.text`, `std.utf16`, Windows-1252 conversion and Unicode tables. | BOM, transport metadata, HTML encoding prescan/restart, streaming decoder state, label aliases, remaining legacy encodings and Web IDL conversion. |
| HTML, XML, MIME | Test `html.named_entity_into` for complete names; use `xml` for XML-only inputs. `std.mime` maps extensions. | Our HTML tokenizer controls longest match, missing semicolons and attribute context. Build the tree builder, DOM, media type parsing and content sniffing. XML recovery differs from HTML. |
| CSS and layout | Trial `color` conversions and parsers at well-defined grammar points. | Own tokenization, selectors, specificity, inheritance, cascade, units, layout, stacking and painting. Terminal cell width cannot measure CSS glyph advances. |
| JavaScript | Use `f64`, `std.bigint`, UTF-16 units, typed tables and worklists. `lua` offers an example of metering a Blood VM. | Build the [entire ECMAScript implementation](javascript.md), including source grammar, object model, built-ins, RegExp, GC, Web IDL bindings and jobs. |
| HTTP | Trial `http` byte-level codecs and its stub in isolated service tests. `ClientFetch` buffers; `Client.Reactor` supports streaming. | Authorize one hop at a time. Own Fetch, redirects, filtering, cache validation, credentials and partitioning. No production TLS approval. |
| Compression | `std.compress` offers gzip, deflate and Zstandard. `brotli` accepts a bounded output size. | Limit work, windows, compressed bytes and total output across all stages. The HTTP decoder [does not stream Brotli][decompress]. Advertise only codings that the service can handle within limits. |
| Storage | Start with explicit memory state. Evaluate `kv` or the Blood `bsqlite` engine separately for persistent data. | One service owns each profile. Test recovery, migration, quotas, partitioning, clearing and private-session disposal. Do not link the optional C compatibility shim. |
| Images and SVG | `image` handles PNG, JPEG, GIF, WebP, BMP, QOI and PPM. Trial `svg` for static resources. | Straight RGBA needs an explicit compositing conversion. Test orientation, color, animation and total memory. WebP returns the first animation frame. SVG lacks text, full CSS and filters. |
| Fonts and surfaces | Consider `ui.tokens`, `ui.render_plan`, `gpu` and `color` as pure building blocks. Use the GPU simulator for resource lifetime tests where appropriate. | Blood font, shaping, layout and raster paths; shared display lists; native window/input glue declared in Blood. Enforce the source rule through the entire dependency tree. |
| Verification | Use `std.Tape`, `std.sim` and `verify`. Trial `graph` as an independent comparator for the checker. | Keep the small independent reachability oracle. Check singleton self-edges explicitly. Safe graph algorithms do not compensate for missing compiler edges. |

## What the language changes

### Ownership and representation

- A plain parameter borrows. `mut` grants exclusive access, `move` transfers ownership and
  `view` describes borrowed data. A view into a response cannot outlive its chunk. Pass a
  span into owned storage or move the needed bytes. `Vec.get` and `Map.get` clone; prefer
  indexed reads and `get_view` for scans. Use `linear` for resources consumed exactly once.
- Use `std.SlotMap` for removable entries, `std.arena.Arena<Id, T>` for append-only syntax
  and fragment tables, and `std.mem.Arena` for temporary scratch that cannot escape its scope.
  Keep tree order explicit: removing a slot can move the last dense entry. `std.Worklist`
  deduplicates IDs; use a bounded `std.VecDeque` when repeated tasks are significant.
- Small tagged enums and exhaustive `match` express parser states, completions and errors.
  Static traits, generics and `service`/`layer` cover different implementations. This release
  has no `dyn`, associated types or generic trait methods. Stored functions cannot capture.
  Represent pending work as data. Keep JS closures in the VM heap.
- `requires`, `ensures`, refinement types and `assert` guard internal facts. Use checked
  constructors and typed `fails` outcomes for page input. Integer casts can wrap. Arithmetic,
  invalid string boundaries and violated contracts can trap; traps skip `defer`. Check lengths,
  products and offsets before conversion or allocation. Provide explicit cleanup on failure.
- Avoid unseeded `Map`, `Set` and `cache` for page-controlled keys. Begin with bounded sorted
  or `std.BTreeMap` storage where appropriate. Assess `std.SecureMap.with_key` separately
  for hot paths; `new` needs randomness. Keep web-visible ordering independent of indexing.

### Authorities and scheduling

Blood resolves services at compile time. Use `provide` at application/test roots. Keep
`needs` narrow in services. Browser logic consumes values and returns decisions. A clock
reading, random choice or network response must be an explicit input to a replayable transition.
An omitted `caps` allows all. Even `caps: []` leaves caller-supplied host services possible
in workspace helpers. `std.perf.now_ns()` and `dbg` also need separate checks.

Use `std.tasks` scoped forks for independent service work. A scope joins before returning;
cancellation is cooperative. `Channel.new(0)` is **unbounded**. Use positive capacities,
separate byte accounting, `try_send` and an explicit full/closed outcome. Close or drain
blocked queues before joining. An OS task scheduler cannot define HTML task order.

Use `std.sys.Poll` and sockets behind services. `std.sys.Unix` offers local sockets on
macOS/Linux; Windows and Wasm return `ENOSYS`. A socket pair alone does not launch or
sandbox a renderer. Prototype transport and sandbox control as separate platform concerns.
For same-build messages, `bind.Pack` is positional. Field order and enum order affect the
wire format. Add a versioned envelope, explicit limits and a full-consumption check.
Persisted data needs a migration policy independent of compiler layout.

### Capability and native-code review

Top-level declarations across the 116 catalog manifests, excluding `test_caps` and flags
on nested dependencies:

| Declared `caps` | No local `ffi` | Local `ffi` | Total |
|---|---:|---:|---:|
| Empty | 67 | 13 | 80 |
| Nonempty | 25 | 8 | 33 |
| Omitted | 3 | 0 | 3 |
| Total | 95 | 21 | 116 |

These counts cover local declarations. The resolved dependency graph matters too:

- [`ui`][ui] declares empty capabilities and builds `.m` on macOS and `.c` on Linux/Windows.
  [`ui.app`][uiapp] authorizes it indirectly. `ui.desktop` also builds native sources.
  Exclude these from the all-Blood build. `ui.doc` is a UTF-8 editor model; the DOM has
  different lifetime and string semantics. `ui.authority` concerns controls and routing.
  Neither owns browser permissions. `objc` illustrates direct system declarations in Blood;
  any platform binding still needs a narrowly reviewed symbol list.
- [`http`][httpmanifest] declares Clock, Fs, Net, Process, Random and Scheduler and depends
  on `html`, `schedule`, `tls` and `tls.io`. Even its deterministic test stub belongs behind
  a service boundary. The [cookie jar][cookies] stores SameSite without cross-site filtering
  and lacks a multi-label public suffix list. A generic cache has no HTTP freshness or `Vary`
  policy. Keep both decisions out of transport code.
- Blood's [release warning][release] identifies known ownership-checking gaps and explicitly
  rules out production use of its unaudited crypto and TLS. This affects HTTPS and even
  [WebSocket handshakes][http]. `quic` links foreign libraries. Keep live web access disabled.
  Require independent review of a Blood implementation before handling real credentials.
- `ffv1`, `flac` and `yaml` omit `caps` in this release. A package that looks like a pure
  format reader still needs explicit dependency grants and an audit of the resolved source.

For each addition, review the locked commit, package path, source hash, license, dependencies,
direct and transitive grants, tests, callbacks, native inputs and linked artifacts on every
target. Separate test permissions from production. Compare the closure against an allowlist.
Reject bundled native implementations, prebuilt libraries, language runtimes and process
delegation. Only reviewed system declarations may cross `platform/`. Keep import tools
out of shipped code. The [checker](guardrails.md) enforces the current single-leaf closure.
Add native artifact checks with the first platform target.

## Standard library map

The [standard library][std] includes root modules such as `slot_map`, `worklist`, `soa`,
`utf16`, `unicode`, `mime`, `time`, `simd`, `tasks`, `rand`, `uuid` and `log`. Its 33
subdirectories group the following facilities. These are source paths; public namespaces
can differ. For example, `ws` holds compiler workspace types.

| Source areas | Browser relevance |
|---|---|
| `algebra`, `bit`, `btree`, `heap`, `map`, `patch`, `vec` | Sets, bitmaps, ordered indexes, priority queues, three-state updates, dense vectors and deques |
| `bytes`, `enc`, `json`, `parse`, `text`, `url` | Byte cursors, percent/base encodings, typed and incremental JSON, numeric conversion, Unicode text and addresses |
| `bigint`, `math` | Signed arbitrary precision, floating-point functions and numerical primitives |
| `bind`, `compress`, `crypto` | Bounded positional serialization, content coding and experimental cryptographic primitives |
| `ffi`, `mem`, `os`, `path`, `sys` | ABI types, storage, filesystem, process, socket, polling and machine-service adapters |
| `rt`, `sync`, `hot` | Compiler runtime, bounded channels, locks, atomics and development reload state |
| `cli`, `meta`, `perf`, `sim`, `tape`, `test`, `ws` | CLI derivation, compile-time schemas, budgets, simulation, replay, test doubles and compiler diagnostics |

## Complete first-party inventory

Every catalog name appears once below. † means Blood labels the package *early*. Unmarked
packages still require review. The last column gives the proposed disposition for this project.

| Area | Package names | Disposition |
|---|---|---|
| Web formats | `html`†, `xml` | Test limited parsing primitives |
| Data interchange | `cbor`†, `msgpack`†, `proto`, `proto.gen` | Consider only for an identified wire compatibility need |
| Data processing | `arrow`†, `gguf`†, `parquet`† | No browser dependency planned |
| Developer formats | `config`, `csv`, `md`, `mermaid`, `semver`†, `toml`, `yaml`† | Optional offline tools |
| Portable documents | `pdf` | Inspection and extraction only; defer a viewer |
| Content coding | `brotli` | Test bounded decoding |
| Other compression and archives | `lz4`†, `snappy`†, `tar`, `xz`†, `zip` | Offline corpus handling if needed |
| Local persistence | `bsqlite`, `kv`, `sql`, `sql.sqlite` | Evaluate separately behind storage |
| Other databases | `bsqlite.cabi`, `pg`, `redis`†, `sql.pg` | Exclude |
| HTTP and session security | `http`, `http.tls`, `tls`, `tls.io` | Offline evaluation only |
| HTTP/3 | `http.h3`†, `quic`† | Exclude foreign transport |
| Other network protocols | `grpc`, `jsonrpc`†, `jwt`†, `mcp`†, `mcp.stdio`† | No browser dependency planned |
| Text and search | `ansi`, `diff`, `fuzzy`, `grammar`, `regex`, `syntax`, `tree_sitter` | Developer tooling or local search; keep out of JS parsing |
| Collections | `bitmap`†, `cache`†, `graph`†, `sketch`†, `trie`† | Benchmark specific uses; test graph algorithms independently |
| Service utilities | `pool`, `ratelimit`†, `schedule` | Assess only with explicit limits, time and ownership |
| Math | `blas`†, `blas.cblas`†, `decimal`†, `kmeans`, `math`, `math.tex`, `rational`†, `uint`† | Evaluate vector and matrix operations for geometry; defer the rest |
| Cryptography | `bls`†, `kzg`†, `merkle`†, `secp256k1`† | Exclude |
| Native UI hosts | `ui`, `ui.app`, `ui.desktop`, `ui.terminal`, `ui.android`, `ui.web` | Exclude native implementations and embedded hosts |
| UI components | `ui.authority`, `ui.doc`, `ui.handoff`, `ui.render_plan`, `ui.tokens` | Evaluate pure control, editing and presentation components |
| Completion delivery | `ui.inbox`, `ui.inbox.darwin` | Study cancellation; avoid binding to a removed API |
| Terminal | `tui`, `terminal`, `vt`, `pty` | No browser dependency planned |
| Graphics | `color`, `gpu`, `image`, `svg` | Test as bounded components |
| Graphics extras | `image.cabi`, `materials`, `motion`, `noise`, `shader` | Defer visual effects; exclude native exports |
| Media | `audio`, `audio.sfx`, `ffv1`†, `flac`†, `timeline` | Defer; a full web media pipeline remains separate |
| Civil time | `time` | Zone data via a service; keep JS time injectable |
| Interop and systems | `abi`, `binfmt`, `blood_core`, `jni`†, `objc` | Study OS declarations and artifact inspection only |
| Local development | `git`†, `walk`, `watch`, `watch.cabi` | No runtime use |
| Diagnostics | `log`, `log.otlp`, `metrics`†, `otel`† | Prefer local bounded diagnostics. No remote exports |
| Interpreter reference | `lua`† | Study VM limits, never execute JS through it |
| Verification | `verify` | Existing model dependency |

## Workflow and upgrade decision

- Pin the compiler and lock together. `.Blood` tracks the selected release. Use frozen offline
  checks after fetching dependencies. `blood pkg info` exposes resolved package data;
  `map --all` and `show --callers` expose definitions and references. Keep source, manifest
  and output checks alongside them. `blood lint` advice counts in the local gate.
- Use seeded `std.Tape` test inputs, VM fuzzing, shrinking and `--replay` for small failures.
  `std.sim.SimHost` with its state stores supports virtual clocks, network faults and disk
  crash cuts. Recreate all state per run and use strict replay. Use `--engine vm` for
  deterministic fibers; native deterministic forks can run inline. Exercise actual parallel
  services separately. `verify` offers model exploration, liveness, differential tests,
  implementation conformance, linearizability and mutation checks. Require `.Proved` for a
  finite proof and a matching `.Violated` witness for its deliberately broken variant.
- Use `blood profile` for costs and copies, `bench` for repeatable comparisons and `@budget`
  on test wrappers. A runtime budget trap is unsuitable as normal input handling. Use guarded
  and native sanitizer runs as additional evidence. The toolchain supports native and Wasm
  [targets][targets]; compiling Blood to Wasm does not implement a web Wasm runtime.
- The repository moved to **0.0.28** on 30 December 2026. The library measurements in this file
  and in [the probes](blood-probes.md) were taken on 0.0.25 and have not been repeated.
  [0.0.26][upgrade] changed pattern semantics, `wyhash` and capability names, 0.0.27 keeps
  packages in a shared cache, and 0.0.28 adds eased scrolling for notched wheels. Since 0.0.27 a
  package that others list in `deps` cannot be a program that takes the whole host, which is why
  `tools/check` is separate from `tools/rules`. Both 0.0.25 and 0.0.26 allow access to public
  members of a declared package's child namespaces. Our root-only API rule is stricter.
- The [0.0.26 catalog][next] lists **119** packages, **46** early. It adds `crypto`,
  `crypto.openssl`, `git.config`, `otel.grpc`, `otel.http`, `tls.openssl` and drops
  `log.otlp`, `ui.inbox`, `ui.inbox.darwin`. The OpenSSL bindings use foreign implementations.
  The [URL source][nexturl] still documents omitted checks. Only package visibility was
  tested with 0.0.26. The library measurements here use 0.0.25.

## Primary sources

[Language and effects][guides] · [Package authority][packages] · [Known traps][traps] ·
[Testing][testing] · [Concurrency][tasks] · [Simulation][sim] · [Model checking][verify] ·
[Wire codec][pack] · [Image limits][image] · [SVG subset][svg] · [Database behavior][sqlite]

[release]: https://github.com/anomalyco/blood/tree/427981f4d5a53da52eaa1f70b75170bd23c2de46
[catalog]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/README.md
[std]: https://github.com/anomalyco/blood/tree/427981f4d5a53da52eaa1f70b75170bd23c2de46/std
[guides]: https://github.com/anomalyco/blood/tree/427981f4d5a53da52eaa1f70b75170bd23c2de46/docs/guide
[packages]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/docs/guide/packages.md
[traps]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/docs/guide/traps.md
[testing]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/docs/guide/testing.md
[tasks]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/docs/guide/concurrency.md
[targets]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/docs/targets.md
[sim]: https://github.com/anomalyco/blood/tree/427981f4d5a53da52eaa1f70b75170bd23c2de46/std/sim
[verify]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/verify/README.md
[pack]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/std/bind/pack.blood#L1-L65
[ui]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/ui/package.blood
[uiapp]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/ui/app/package.blood
[httpmanifest]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/http/package.blood
[http]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/http/README.md
[cookies]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/http/client/cookie_jar.blood#L1-L24
[decompress]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/http/client/decompress.blood#L1-L24
[image]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/image/README.md
[svg]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/svg/README.md
[sqlite]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/pkg/bsqlite/README.md
[upgrade]: https://github.com/anomalyco/blood/blob/5e39bf1df33b6f948a10ad29dc8060682bf0233d/releases/pending/v0.0.26.md
[next]: https://github.com/anomalyco/blood/blob/5e39bf1df33b6f948a10ad29dc8060682bf0233d/pkg/README.md
[nexturl]: https://github.com/anomalyco/blood/blob/5e39bf1df33b6f948a10ad29dc8060682bf0233d/std/url.blood#L1-L23
