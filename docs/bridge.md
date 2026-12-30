# One Ladybird page in a Blood window

Design for 4C. Evidence below uses [the pin](../bridge/ladybird.pin),
20fa4e74ebbca7b0db7c9ecd9ccc37f28756c649. `H` means `Services/Hub`, `Q` means
`UI/Qt`, `L` means `Libraries`. All proposed behavior still needs a Mac build.

## Risks, in test order

1. **Can the UI run without Qt?** On the 4A builder link a dylib with one generated
   Hub client, inspect `otool -L` recursively, then initialize a disposable profile,
   create a view, load local HTML and close it. Require exit of Hub and helpers.
   Log the first missing runtime initializer or unexpected prompt. No live URL yet.
2. **Will macOS deliver backing stores?** Omit the optional page host, request a
   320 × 200 pixel red/blue page and record install, present, accept and release.
   If only a remote layer arrives, test a small upstream change to select backing
   stores explicitly. A remote layer handle cannot be treated as an IOSurface.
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
backlog. On loss revoke routes; stop accepting work before joining and reaping.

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
