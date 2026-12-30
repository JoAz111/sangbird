# One Ladybird page in a Blood window

## Installed Hub: step 1 (macOS arm64)

`blood --frozen run hub.main` starts a separate 2026.52.1 Hub in a temporary
absolute `--profile-path` (LibWebView/Application.cpp:533). Set `SANGBIRD_LADYBIRD`
to the absolute app bundle or use `/Applications/Ladybird.app`. The probe refuses
a missing or different version. It reads `bridge/page.html` into `view_load_html`,
then sends `view_load` for example.com and Wikipedia's Web browser article.
Outputs: `out/hub-local.png`, `out/hub-example.png`, `out/hub-wikipedia.png`.
These network captures are observations, not reproducible goldens.

The native Blood client follows UI/Qt/Application.cpp:605–740. It checks the
bootstrap audit PID against its own child, sends the pair of rights, then
receives initialize and create replies interleaved with asynchronous events.
Regenerate with `blood --frozen run hubgen.main -- /absolute/path/to/ladybird`.
The generator counts response IDs, hashes endpoint names and emits selected
request encoders and client routing prefixes. Nested types and frame payloads
are reviewed by hand. See LibIPC/Rust/src/{mach,wire}.rs and LibIPC/Encoder.cpp:149–154.

No page host: visibility after the viewport was essential. Installation alone
produced no frame. HubClient.ipc:511–518 supplies IDs and IOSurface send rights;
RemoteView.cpp:269–297 returns the previous front on present. Wikipedia required
incremental additions. Eight batches per installation, eight images per batch;
exhaustion fails the probe. Mach owns skipped attachments through message destruction.
One 960×640 run copied twelve BGRA frames in 0.533–8.328 ms each including
lookup, lock, allocation and unlock, excluding PNG encoding. All three loads
finished. Hub exited 0; an invalid destination warning during teardown remains.
The initial article capture showed a blank thumbnail. A repeat with the final
client showed both images and took 0.501–9.091 ms per copy across twelve frames.
A process-table check found only
the pre-existing Ladybird tree. No Qt UI, C++ wrapper or local engine build.

## Step 2: installed desktop

`blood --frozen run desktop.main -- --private-window --input https://example.com/`
uses one Hub per window. Every launch and screenshot does. Without the pinned
Ladybird, the app names the release it needs and exits with 2. The window opens
HTTP and HTTPS addresses and its built-in pages, never local files. `--session-file`
restores tabs, not Ladybird's state. The native runner and
headless screenshots use the same card reconciliation and image upload.
Verified example.com at 1× and Wikipedia at 2× (`out/web-card.png` and
`out/web-retina.png`), with title and address in the existing sidebar.

One outstanding create, eight resident views, four displayed panes. A ninth
evicts a hidden view and loses its in-memory page state. The UI polls at 16 ms,
handles at most 32 packets per turn and returns stale-sized fronts without
displaying them. Keyboard and wheel records follow LibWebCommon/Page/InputEvent.ipc.
Wheel targeting currently uses the center of the page. The navigation arrows
send history deltas; their enabled state still needs the complete ViewState decoder.
Real multi-tab gestures and crash recovery need interactive verification.

## Step 3: input and request handling

The focused page receives named keys, marked text and committed UTF-16.
⌘F opens the find field; Return and Shift-Return move through matches, Escape
ends the search. ⌘=, ⌘− and ⌘0 control zoom. ⌘C requests a selection from that
view and accepts one response within 1.5 seconds. ⌘V commits up to 2,000 bytes
of plain text; the application never answers page clipboard reads with host data.
One click permits one new tab within a second. Ordinary links use a fresh GET;
prepared POST requests are excluded. Hub-created views are adopted or destroyed
(UI/Qt/HubConnection.cpp:203–209). Background and new-window requests currently
use a foreground tab.

`platform/hub_macos/refuse.blood` sends explicit negative answers to asynchronous
requests, including prompts, pickers, external applications and credentials.
Download destinations are declined and newly reported downloads cancelled.
Permissions are blocked. Both show a dismissible notice. There is no file chooser,
permission grant UI, rich clipboard, or IME candidate-window positioning yet.
Unknown event IDs are discarded with all their rights. A changed release requires
reviewing the asynchronous request list even when no synchronous client method exists.

From the repo root:

```sh
SANGBIRD_TEST_HUB=1 BLOOD_NO_VERDICT_CACHE=1 blood --frozen test tools/hub --show-output
```

A missing matching bundle or absent opt-in reports a test skip.
The test uses a local document: confirm cancellation,
click, committing 日, Enter and wheel each produced their expected title changes.
It created two simultaneous views, sent find and zoom commands to the second
and observed the page report a 2× scale after resize.
The byte tests include the negative replies. They do not exercise every facility
in the installed browser. Tests in `app/desktop` need no Ladybird: they answer the
window's commands with scripted pages.

## Earlier 4C proposal (superseded for the installed-app path)

Evidence below uses [the pin](../bridge/ladybird.pin),
20fa4e74ebbca7b0db7c9ecd9ccc37f28756c649. `H` means `Services/Hub`, `Q` means
`UI/Qt`, `L` means `Libraries`. All proposed behavior still needs a Mac build.

## Risks, in test order

1. **Can the UI run without Qt?** On the 4A builder link a dylib with one generated
   Hub client, inspect `otool -L` recursively, then initialize a disposable profile,
   create a view, load local HTML and close it. Require exit of Hub and helpers.
   Log the first missing runtime initializer or unexpected prompt. No live URL yet.
2. **Which Mac presentation path wins?** Run the probe below with and without
   a page host. Record install, present, accept and release or remote context.
   Prefer direct hosting if it passes clipping, overlay and timing tests. A
   remote layer handle cannot be treated as an IOSurface.
3. **Can frames be recycled safely?** Alternate solid red/blue at 2×, delay Metal
   completion by two frames, resize to 1× and close mid-draw. Compare readback,
   IDs and one release per returned lease. Start with one copy. Enable direct
   binding only with evidence of the last GPU read, including on window close.
4. **Which document sent this?** Delay A's title and paint until B commits in
   the same view, including A→B→A. Trace both ends. The existing view-only
   notifications cannot prove provenance. Require a Hub-stamped generation
   carried from the originating document or use fresh views for replacement;
   prove traversal separately before enabling it. Never stamp at dequeue.
5. **Responsiveness and confinement.** Stall initialization, flood input, kill one
   WebContent then Hub. Check typing in the command bar, sibling pixels, bounded
   queues, teardown and idle CPU. Inspect signed helper paths, loaded resources,
   sandbox denials and profile separation before a network trial. Hub is trusted
   and unsandboxed; our pipes-only renderer guarantees do not transfer.

## Verified: process boundary

`Documentation/ProcessArchitecture.md:24–56,62–86,112–124` assigns UI the window,
history and input. Hub starts Compositor, WebContent, per-site RequestServer and
ImageDecoder, media helpers as needed and the macOS reaper. Workers run in renderer
threads. Hub tracks documents and permissions. UI and Hub share fate; only UI can
wait for replies. Headless mode replaces UI and therefore skips our target path.

`H/View.h:15,63`, `H/View.cpp:31–75,121–129` put `WebView::ViewImplementation`
and backing-store forwarding inside Hub. `Q/HubConnection.cpp:36–72,109–179`
uses `IPC::ConnectionToServer<HubClientEndpoint, HubServerEndpoint>` and handles
connection death. `Q/CMakeLists.txt:36–37,46,102,196` links the Qt event adapter,
widgets and platform integrations. `Q/Application.cpp:1198,1246` installs the
Qt event loop. `Q/RemoteView.cpp:270–306,770–815` combines frame bookkeeping
with Qt actions. The pinned UI tree has only the Qt frontend.

**Proposal:** implement one concrete connection (generated client handlers plus
`die`), a plain record per view and a process owner. Reuse `WebView::PageBackingStores`
where its release timing permits. No Qt widget, RemoteView, WebView application
subclass or renderer-side view in our window. Implement every required endpoint;
route unsupported requests requiring replies to explicit cancellation supplied
by Blood, never leave a prompt waiting. Keep downloads, permissions UI, dialogs,
find, zoom, popups and extensions for 4E/F. Cra d0fc6914 `docs/chromium-engine.md:54–64`
and `Sources/CraEngine/include/CraEngine.h:325–327,706–713` separate runtime readiness,
view hosting and shutdown; Chromium owns their loop. Use `docs/web-features.md`
as the later scenario list. No Cra source incorporated.

## Verified: startup and dispatch

`Q/Application.cpp:538,545–562,658–690,705–731,765–787` finds an executable
`ladybird-hub`, encodes UI info, passes `--ui-info`, `--ui-pid`, `--ui-mach-server`,
starts a Mach bootstrap listener on a separate thread, makes two port pairs,
spawns and registers the child's ports by PID, then tries `initialize`.
`H/main.cpp:111–120` enters the Hub runtime. `Q/main.cpp:245–247` sends
`ui_did_start` after window requests. `L/LibWebCommon/WebView/Utilities.cpp:94–114`,
`L/LibWebView/Application.cpp:304–310`, `UI/CMakeLists.txt:62,232–237`
locate Mac helpers beside the executable in Contents/MacOS.

`L/LibCore/EventLoop.cpp:25,46,80–96` has thread-local loops and a nonwaiting
pump. Blood 0.0.25 `pkg/ui/mac/shell_mac.m:1974,3125,3476` pumps AppKit itself.
**Proposal:** Blood owns the main thread. One bridge worker owns Core's loop,
connection and synchronous startup/create calls; retain the independent bootstrap
listener. Wake the worker on commands; wake the window on empty→nonempty via
an AppKit event, never a callback into borrowed Blood state. Test Core main-thread
assumptions and the wake path before committing to this split. Bound outstanding
requests, drain at most 32 notifications per turn and schedule another turn on
backlog. Eight live views is a milestone cap. `sb_open` returns NULL for the ninth;
leave its tab cold. Choose a later cap from measured per-view resident and GPU
bytes, pressure, switch latency and wakeups with dozens of tabs.

**Shutdown proposal:** revoke routes, destroy views and disconnect. An independent
supervisor waits at most two seconds, kills the still-owned Hub, then polls reap
and worker completion for one more second. Never join a blocked thread. On timeout
return LOST and require process exit without unloading the dylib. The supervisor
owns Hub cleanup; Hub owns normal child teardown. Its separate reaper watches the
pipe and kills remaining helpers by audit token (`L/LibWebView/ProcessReaper.cpp:22–55`,
`Services/ProcessReaper/main.cpp:17–25,130–161`). Its two-second wait restarts
on helper exits. `L/LibWebView/Process.cpp:280–307` only warns on reaper startup
or registration failure. Require independent helper registration at spawn and
refuse untracked launches. The supervisor must verify exits before reporting success;
test stopped Hub and reaper separately. Strict simultaneous exit remains unproven.

## Verified: pixels

`H/HubClient.ipc:511–523` has install/add/retire, present (page, bitmap, pixel size,
device ratio), accept (damage rectangle), backup/clear and a separate remote-layer
path. `L/LibWebView/PageBackingStores.cpp:57–62,134–149` imports shared images and
swaps front on present. `Q/RemoteView.cpp:270–306,328–331` returns the replaced
ID (or rejected incoming ID), then signals paint on acceptance. `Q/BackingStoreRelease.h:23–50`
illustrates waiting for both readers. `H/HubServer.ipc:316–317` carries release by
page and bitmap and display refresh timestamps.

`L/LibGfx/SharedImage.cpp:17–29,68–75` uses Mach rights on Mac; the other path
includes shared bitmaps and Linux DMA buffers. `L/LibGfx/SharedImageBuffer.cpp:18–28,81–83,96–106`
imports IOSurfaces. `L/LibCore/IOSurface.cpp:86–105,132–137` sets SDR BGRA,
4 bytes, sRGB; HDR RGhA uses 8. `Services/Compositor/BackingStoreFactory.cpp:25,168`
uses premultiplied BGRA8888 for those painting surfaces. Verify alpha on actual frames.

**Proposal:** admit SDR only. Check IDs, plane, format, dimensions, actual stride,
allocation, finite scale and clipped damage before reading. Keep at most one
pending accepted frame per view. Drop superseded frames, finish every reader
before returning its store and retain the original page ID through teardown.
Redraw the whole clipped card initially. Reject a mismatched viewport generation
even if dimensions match again. Send display refresh from the host while active.

Blood `pkg/ui/gpu/abi.blood:630–648`, `ui/window/shell.blood:1048–1058` (under
`pkg/`) expose 64 external slots, `ImageId.external` and `Window.bind_external`
with `MacUnsafeHost`. `pkg/ui/mac/metal_mac.m:1955–2006` wraps an IOSurface
as a texture and retains it. Retention alone gives no producer fence. Initially
blit once into a bridge-owned Metal texture, bind that texture after completion,
and release the source lease. Use a fresh destination until previous reads finish.
Direct binding needs a completion signal from the host. `Window.upload_external`
assumes tight rows; avoid a second staging copy for padded buffers. The pure
`pkg/gpu/service.blood:24–37` texture API supplies no Mac handle import there.

### Remote layer alternative

`Q/PageHost.cpp:49–54`, `Q/PageHostMac.mm:52–68,195–234,413–448,522–523`
probe `CALayerHost` dynamically, assign a context ID and mask oversized frames.
`H/Operations.cpp:811–835` reports remote contexts and selects the shown view.
`L/LibWebView/PageHost.cpp:69–79,121–142` allows creation to return no layer.
Blood `pkg/ui/mac/shell_mac.m:3564–3617` mounts an overlay Metal view above
siblings; `pkg/ui/window/shell.blood:1200–1235` stages overlay hit rectangles.

**Proposal:** native per-pane clipping layer between base Metal and transparent
overlay, 6 pt radius, `masksToBounds`, no implicit animation. Put floating sidebar,
command bar, menus and trusted indicators on the overlay with matching hit regions.
Move clip and page together each docked sidebar tick; floating reveal leaves the
page fixed. Compare synchronized resize (`Q/PageHostMac.mm:104–190`) with clipping
until the next matching frame. This saves the blit but needs native host access,
runtime API checks and separate screenshot capture. The texture path keeps Blood's
existing draw order and clipping. Compare missed frames and input-to-display p95
at 1×/2× while scrolling under moving chrome; reject any page covering controls.

## Verified: messages and proposed mapping

* `H/HubServer.ipc:149,157–158,211,311–322,328,346,350–351` provides create/destroy,
  load, traverse by ±1, reload, stop, viewport in device pixels plus ratio,
  visibility and system focus. Send size before input. Translate card-relative
  points once, reserve shell shortcuts first, assign input IDs and bound the
  pending table until finish/release (`H/HubClient.ipc:525–528`).
* `Q/WebContentView.cpp:642–654,1245–1258,1305–1338` translates mouse and phased
  wheel motion. Send wheel as `Web::MouseEvent`, keys as `Web::KeyEvent`.
  `Q/WebContentView.cpp:965–983`, `H/HubServer.ipc:387–388`,
  `H/HubClient.ipc:132–140,378,545` connect marked text and committed UTF-16
  with replacement offsets and pushed input state. Keep composition with the
  focused pane; test dead keys, candidate placement and Return without double insertion.
* `H/HubClient.ipc:350–378,529–545,592–594` gives view state, history flags,
  title, URL, load, commit, cursor and renderer crash. Validate before updating
  the matching card. A displayed URL grants no authority. Distinguish Hub death.

## Build proposal

`H/CMakeLists.txt:6–15,29–33` generates both endpoint headers and builds `hubipc`;
`UI/CMakeLists.txt:209` lists UI libraries. Add a shared CMake target in the
same pinned CI build, depend on hubipc, include generated build root and Services,
link hubipc, LibIPC, LibCore, LibGfx, LibURL, LibWebView and required transitive
libraries. Package dylib, matching helpers, resources and dependent libraries,
fix install names and sign together. A standalone app artifact lacks a guaranteed
C++ SDK. Export only [ABI v1](../bridge/include/sangbird_engine.h).

Per `blood guide ffi` (0.0.25), declare an `extern service` in a future bridge
package with enumerated symbols, macOS Link libs/lib_dirs and
`-Wl,-rpath,@loader_path/lib`. Grant `allow_ffi` only at the host. Use private
transparent handles, flat `@repr(C)` records and `@ptr` slices with explicit
lengths. Compare generated C layouts in CI. Keep leases and native objects in
the host; pass only checked IDs and values through the window service.

### First CI experiment (planned)

1. Register `sangbird_probe` beside the dylib in the 4A CMake tree. After the
   ladybird target, build just that executable there. Stage in a disposable bundle
   copy beside Hub, preserve resources and signing, check linked libraries for Qt.
2. Start Core and the Mach handshake above with `--profile-path` pointing to a
   fresh absolute directory (`L/LibWebView/Application.cpp:533`). Encode UIInfo
   per `Q/Application.cpp:565–605`, disable unavailable facilities. No headless flag.
3. Initialize, create one private tab at 1×, 60 Hz, no host, theme from
   `themes/Default.ini` (`L/LibWebView/Application.cpp:4000–4001`,
   `H/HubServer.ipc:140–152`). Require nonzero ID. Set visible, viewport 320×200,
   send `view_load_html` with title Probe and equal red/blue vertical halves,
   then `ui_did_start`. Drive refresh and return replaced stores.
4. After title, load finish and matching presentation, request snapshot 1
   (`H/Operations.cpp:871–878`, `Q/RemoteView.cpp:309–319`). Require that view
   and request, 320×200, red at (80,100), blue at (240,100). Save RGB PPM
   and event trace. Fail on empty snapshot, crash or 15 s deadline. Destroy and
   verify shutdown. Repeat with `page_host_create` before create, host ID set,
   then `page_host_show_view`; record which presentation path actually ran.
