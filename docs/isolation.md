# Renderer isolation on macOS

> This describes the page processes of our own experimental engine. Sangbird's window used them
> until 30 December 2026 and now shows pages with [Ladybird](ladybird.md) alone. `app/renderer`
> is still the page process and `tools/isolation` still launches it, with a hostile stand-in.
> Measurements and test names under `app/desktop` below are a record of that earlier window.

The desktop host uses one restricted child per mounted document. Keep public navigation
disabled. The host resolves `renderer` next to its own executable using `proc_pidpath`.
The installation directory must be trusted. The desktop has no page engine fallback.

## Policy and startup order

`sandbox.Policy.PipesOnly` grants command input and reply output. It grants no paths,
network destinations, processes or additional system services. Both launcher and child use
`sandbox.Guard`; every port must pass the same paired checks below. `sandbox.Missing`
returns `Unsupported` at both stages. The macOS layer also refuses other targets.

1. The parent checks support before spawn. `renderers.prepare` replaces the entire environment
   with an empty list. The caller must supply a trusted helper path and own both pipe ends.
   Only the development tool launches a control binary. Never select a program from page data.
2. At the start of `renderer.main`, before reading any command, the macOS layer enumerates
   descriptors with `proc_pidinfo(PROC_PIDLISTFDS)`. It rejects an incomplete record or a full
   4,096-entry buffer. It closes everything above 1, including stderr, then checks that exactly
   two entries remain, numbered 0 and 1 and both `PROX_FDTYPE_PIPE`. Startup requires a
   single-threaded helper with no concurrent opens. An enumeration or close failure is fatal.
3. The child installs a fixed Seatbelt profile:
   `(version 1)(deny default (with no-report))(deny process-info*)(deny dynamic-code-generation)`.
   Installation must return zero. The profile is independent of the page and parent path.
   A second call to the entry interface must fail, including when descriptor enumeration
   itself is already forbidden. The SDK also specifies that a second sandbox cannot replace
   the first.
4. The child writes one startup byte: 1 ready, 2 unsupported, 3 refused. On failure it exits
   before reading. The parent sends no HTML until ready. Unsupported maps to `Failure.Unsupported`;
   refusal, EOF, invalid or extra startup bytes give `Failure.Policy`. Transport errors also
   stop delivery. The parent never retries without restrictions. The byte synchronizes startup;
   it cannot authenticate a substituted executable.

After startup the parent accepts a single complete, ordered paint per command on the expected
route and checks its viewport. The channel preflights nested lengths before copying and validates
the display list. The compositor independently validates before allocating a surface.
Version 2 carries font attributes and image clipping. Its 7 MiB packet limit includes
up to 85 extra bytes per text run. Other limits: 1,048,576 pixels, 16,777,216 pixel writes,
16,384 fills, 8,192 text runs, 256 KiB of text, 64 images and 4 MiB of source pixels.
An invalid frame is discarded. `tools/isolation/frame_tests.blood` tests maximal integers
in wire coordinates, dimensions, counts and nested sizes, clipped boundary values, and
the exact write budget followed by one excess pixel. It exercises direct raster rejection too.

## Desktop lifecycle

The window owns textures, the driver owns linear process handles, and the renderer owns
the parser, DOM and timers. A fresh navigation number separates different incarnations of
the same tab. A resize keeps its route. The driver polls each child for at most 16 I/O steps
per turn. Only one paint can be outstanding. Within an input barrier the queue sums scroll
deltas and replaces pending sizes and ticks. Overflow at 32 entries retires the page.
Removing a pane drops the route; reopening a cold tab creates a fresh process.

During load the child can suspend on a numbered script, stylesheet or image demand. The
browser retains the final main-document URL after redirects. `policy.asset` checks that
base and the requested reference before `files.read`. Local files require a stable fixture
tree. The existing loopback test host grants no file access. Each reply is bounded to 4 MiB,
with 32 MiB and 1,024 requests per document. The original reference indexes image bytes
inside the renderer. A single validated paint carries the title, next timer deadline and
optional link; only a response to input may contain a link. Browser navigation resolves
fragments and links against the committed address.

The parent samples `PROC_PIDTASKINFO` and elapsed time on turns. Above 256 MiB resident
or after five seconds without a complete response it revokes the route, signals the owned
child and polls for exit. Quit aborts and reaps remaining handles. Sampling can overshoot;
it depends on the host continuing to turn. File reads and the original loopback main-document
fetch remain synchronous. The existing reload control and Command-R can request a fresh page.
The final profile refuses a 16 KiB anonymous `MAP_JIT` mapping with protection 7 and
flags `0x1802` on the tested host. The same development tool succeeds outside
the policy. No code is written or executed. No additional signing step was needed.

## Window engine service

`services/views` has no host grants. `drive` selects `views.Isolated` for both interactive
and screenshot paths. UI callbacks stage up to 32 commands per card; `views.send`
validates them and asks the layer for work. The host alone handles process launch,
ordered writes, font and resource requests, budgets and retirement. Browser navigation
still authorizes the main document before open. Back, forward and reload use the
browser writer and a fresh route when needed. The experimental engine itself reports
unsupported for URL navigation, traversal, reload, stop, focus, visibility, non-click
mouse events, horizontal or phased scroll, keys, IME and device scaling. The compositor
still applies Retina text scaling.

Each window admits at most 64 events, draining at most 32 per turn including stale
events. A full inbox refuses the next item; an undeliverable renderer paint retires
its sender. A pending resize suppresses older stop-and-wait replies. The window checks
the viewport generation and both dimensions again after raster. Engine-reported URLs
are descriptive only; the browser writer retains the committed address. Native frame
tokens, cursor, loading and history reports are staged for 4C, without native binding.

The former `app/desktop/view_tests.blood` selected `views.Scripted`, supplied explicit completions
and used the desktop pump without a helper or window server. Deliberate local mutations
failed the split, late delivery, flood, metadata and frame tests: crash both panes,
route by renderer alone, send unmatched events to pane zero, drain 64, accept a 65th,
omit the title limit, accept a relative URL, omit the size check, ignore viewport
generation or ignore width. All mutations were removed.

## Evidence and reproduction

From the repository root, using the pinned compiler:

```sh
export PATH="$HOME/.blood/bin:$PATH"
export BLOOD_OFFLINE=1 BLOOD_JOBS=1 BLOOD_THREADS=1
mkdir -p out
nice -n 15 blood --frozen build renderer.main -o out/renderer
nice -n 15 blood --frozen build isolation.main -o out/isolation
nice -n 15 ./out/isolation --failures
nice -n 15 ./out/isolation --latency
nice -n 15 ./out/isolation --policy
nice -n 15 ./out/isolation goldens/page/*.html ../../probes/*.html
nice -n 15 ./out/isolation --timing
nice -n 15 blood --frozen test tools/isolation
nice -n 15 blood --frozen test services/renderers
nice -n 15 blood --frozen test platform/sandbox
nice -n 15 blood --frozen run check.main -- --engine
```

`../../probes` denotes the external test set in the worker checkout. On macOS 27.2.1 arm64
the three goldens and 58 probes matched after load, scroll, resize, click and timer tick.
The differential harness refuses external demands on both sides. A separate desktop screenshot
used a file document with external CSS, JS changing the title, and a PNG.
The parent rejected three malformed replies (invalid flag, truncated record, oversized length).
Redirecting the helper's input from `/dev/null` produced refusal byte 3.

`--policy` starts a local TCP listener on an ephemeral loopback port and a Unix listener in a
temporary directory. Its two children run the same operations. The parent gives each a fresh
duplicate of a synthetic file, deliberately inheritable, and proposes a synthetic environment
marker. Only the restricted launch runs `renderers.prepare` and enters the renderer policy.
The restricted run goes first so an exclusive create cannot fail due to the control's file.
The child also checks the refusal of a second entry. A child error fails the test.

```text
fd env open create list tcp unix signal spawn MAP_JIT
control=1111111111 restricted=0000000000
```

The bits mean: read the inherited sentinel, see the marker, open the fixture, create a file,
list its directory, connect to each listener, send signal zero to the parent, run `/usr/bin/true`.
The spawn check requires a permission error for denial and a successful exit for the control.
The last check requires `mmap` failure under Seatbelt and successful mapping and unmapping
in the control.
The environment and inherited descriptor checks measure launcher and startup hygiene together
with Seatbelt. Seatbelt alone cannot erase data already inherited.

`--failures` checks the pipe supervisor and a sibling process, including PID disappearance.
`--latency` uses 50 launches per size with one scroll each. It measures from before launch
or queue submission through receipt and validation of the paint, excluding presentation.
The driver polls until the event or deadline. One shared-host run:

| Rows | Launch to paint median / p95 µs | Scroll to paint median / p95 µs |
|---:|---:|---:|
| 16 | 11,523 / 15,630 | 60 / 81 |
| 256 | 13,366 / 18,204 | 85 / 118 |
| 512 | 16,861 / 25,995 | 140 / 186 |
| 1,024 | 24,677 / 33,533 | 233 / 311 |

## Desktop regression map

Build both `out/renderer` and `out/isolation` before running the desktop tests. The tests
use those exact binaries. The application locates only the sibling renderer. Each original
test keeps its name. The table abbreviates the names and lists files under `app/desktop`.

| Original behavior | Current file |
|---|---|
| Plain loopback on a socket and in memory, plus painting the socket body | desktop_tests.blood |
| Only literal HTTP loopback | desktop_tests.blood |
| Restart, split, selection, pins, history and private writes | desktop_tests.blood |
| Image bytes, resolved URL and missing-image error | desktop_tests.blood |
| Stylesheet, blocking, inline and deferred script order | desktop_tests.blood |
| File link, traversal, reload and failure history | desktop_tests.blood |
| Initial Work space | desktop_tests.blood |
| Live tile hit and gold repaint | desktop_tests.blood |
| Wheel, below-fold pixels and scrolled link hit | desktop_tests.blood |
| Welcome, gradient, composition and green checkpoint | desktop_tests.blood |
| Sidebar, composition, archive and Space actions | desktop_tests.blood |
| Showcase guest mutation and positioned accent | runner_tests.blood |
| Split backdrop gap and focus | desktop_tests.blood |
| Card timer age, coalescing and repaint | desktop_tests.blood |
| Listener mutation controls repaint | desktop_tests.blood |
| Three-field theme restoration and flat pixel | appearance_tests.blood |
| New lavender windows | appearance_tests.blood |
| Ink space and blank tile | appearance_tests.blood |
| Native history and dock hit targets | appearance_tests.blood |
| Five favorites and half-point hit grid | appearance_tests.blood |
| Selected row shadow and fill | appearance_tests.blood |
| Flat theme and gradient round trip | appearance_tests.blood |
| Hover and close hit | appearance_tests.blood |

`failure_tests.blood` uses the native headless Metal runner, forces a redraw on each of
100 turns and times input, runner, upload and process polling. Pixel readback is outside
the timed interval. With three panes, median/p95 were 9,493/12,373 µs for the control and
10,005/12,591 µs with `while(true){}` and repeated array growth in separate children.
Both loads were pending for 14 turns, including the sibling's red-to-blue scroll. These
figures describe a single run, not a latency guarantee or a physical display measurement.

The same test file replays 15 hostile cases against a split, checks sibling pixels and
document identity, verifies PID disappearance and reloads through the real renderer.
Cases include startup exit, truncated and oversized replies, silence, flood, stale document,
forged navigation, outside-folder request, extra bytes after close, memory pressure and
exit after paint, input or close. A separate test checks 50 rapid closes before shutdown
and quits with ten submitted loads awaiting their first paint. The shell mounts at most
four panes; the latter test retains all ten handles in the driver's pool until quit.

The earlier 3G.2 `--timing` measurement rotated three modes for 50 launches each at
320 × 240. Monotonic time starts just before spawn and stops on receipt of the final frame
byte, before comparison and shutdown. Each frame must match the same oracle. The first two
rows use the same test executable, empty environment, pipes, load and paint path. Only the
second applies the child policy. The last row measures the actual renderer.

| Executable and mode | Median µs | p95 µs |
|---|---:|---:|
| Test control | 7,227 | 12,636 |
| Test restricted | 22,021 | 29,350 |
| Shipped renderer | 22,035 | 33,075 |

These are shared-machine observations, including scheduler delays. The difference of the
paired modes' medians was 14,794 µs. This measures descriptor cleanup and Seatbelt together.

## Review and limitations

Native declarations in `platform/sandbox_macos`:

- `getpid`, `proc_pidinfo`, `close`: snapshot, close and recheck inherited descriptors.
- `sandbox_init`, `sandbox_free_error`: install the profile and free an error string.
- `proc_pidpath`, `proc_pidinfo`, `kill`: helper discovery, accounting and termination.
- `dup`, `read`, `getppid`, `kill`, `mmap`, `munmap`: test-only `Controls` service.
  The production root never provides it or dispatches probes. No C source, callbacks or
  extra linker inputs. `otool -L out/renderer` showed only `/usr/lib/libSystem.B.dylib`.

Apple's `sandbox.h` deprecates `sandbox_init` and reserves flags other than `SANDBOX_NAMED`.
The raw profile with flags zero works on the tested system but is an unsupported ABI.
Recheck every supported OS build. Applications distributed with App Sandbox need separate
packaging review. No compatibility fallback is provided.

Design references at the pins in `references/pins.txt`:

- Ladybird `3009d5e4`: `Libraries/LibWebView/WebContentClient.cpp` routes process death
  to `ViewImplementation.cpp::handle_web_content_process_crash`. Here the browser owns
  the tab and reload control even after discarding the child and its texture.
- Chromium `68e9406e`: `docs/process_model_and_site_isolation.md` and
  `content/browser/renderer_host/render_frame_host_impl.cc` check file and URL authority
  through `CanReadFile` and `CanCommitURL`. Our host binds the file grant and navigation
  writer to the browser's route and never accepts a renderer-supplied origin.

- Ladybird `3009d5e4`: `Services/RendererSandboxPolicy.h::sandbox_policy`,
  `Services/RendererSandboxMacOS.cpp::apply_sandbox`, `Libraries/LibSandbox/Sandbox.cpp`
  (`prepare_launch`, `apply_macos_sandbox`) and `Tests/LibSandbox/TestSeatbelt.cpp`.
  We follow the shared policy and early helper enforcement. Ladybird uses
  `sandbox_init_with_parameters` and needs fonts, shared surfaces and runtime resources.
  Our software renderer needs none of those grants.
- Chromium `68e9406e`: `sandbox/mac/seatbelt_sandbox_design.md`, `sandbox/mac/seatbelt.cc`
  (`Seatbelt::Init`, `InitWithParams`, `ApplyCompiledProfile`). V2 removed the unsandboxed
  framework warmup and applies a profile early. We use a constant profile with no parameters.
  Blood runtime and dynamic loader initialization still precede `main`.
- WebKit `b543a040`: `Source/WebKit/WebProcess/com.apple.WebProcess.sb.in` and
  `Source/WebKit/Shared/mac/AuxiliaryProcessMac.mm::initializeSandbox` use service-specific
  rules and compiled profile application. Those system integrations exceed our requirements.

A compromised page can inspect its own process, consume CPU and memory, stall or exit,
write arbitrary pipe bytes, return deceptive content within the viewport and observe timing.
The tests cover specific operations, not every kernel interface. There is no explicit syscall
allowlist or proof concerning all Mach rights, pre-main runtime state, side channels or OS bugs.
The trusted parent must independently authorize every future request. Site assignment and
other executable memory mechanisms remain open. The unrestricted control belongs only in
development builds.

## 3G.4 installed fonts

The browser lists installed faces before starting the driver. The 646-face directory took
15.2 ms to list and 1.36 ms to pack in one run (165 ms to list in another). Compact names,
generic choices, fallback order and metadata use 264,436 bytes versus 1,966,298 raw bytes.
Packing just Times or STHeiti Light used 2,486 or 1,386 bytes respectively. Those are
collection-size estimates for on-demand delivery; a family lookup protocol would also
need matching and fallback exchanges. We share the compact full directory at startup.

Each page maps the browser's unlinked 256 MiB sparse file read-only before closing
descriptors above stdout. `out/isolation --policy` returned fourteen ones for the writable
control and fourteen zeros for the restricted case. Shared writable mmap, mprotect,
extension and a second mprotect after confinement failed; the mapped sentinel remained
readable. Every page can observe all published metrics, including other tabs' choices.
No paths, document bytes or private fonts belong in this file.

Two browser workers append layout tables in separate 120 MiB regions and rasterize
from the trusted originals. Each can cache a projection independently. Exhaustion refuses
the request. The page's owning API copies only projected tables (8 MiB maximum per face).
Times shrank from 899,600 to 33,624 bytes and STHeiti Light from 55,775,164 to 735,642.
Reading the latter took 122 ms on a worker; projection took 337 µs. Empty, Hello and
Heiti pages used 6.83, 7.31 and 8.08 MB resident after paint; scrolling added zero requests.
The browser charges original sizes (80 MiB/file, 96 MiB/page) and limits each route to
32 distinct attempts. Paint accepts only zero or IDs granted on that route.

With `FONT_PROBES=../../probes`, the desktop system-font comparison passed 58/58 HTML
files at both densities and 3/3 default fixtures. The isolation oracle follows headless
system registration using complete files and the desktop viewport. Both sides use the
same compositor at each density. The comparison includes every pre-chrome surface pixel.
