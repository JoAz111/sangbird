# Desktop shell: match Cra for macOS

The window lives in `app/desktop`: `window/` draws the frame and its controls, `sidebar/` the
rows, `palette/` the command bar, and `web/` drives Ladybird. Decisions that need no window stay
in `browser/shell` and `browser/session`. The measurements below were taken with our own engine
in the cards, before the window moved to Ladybird alone.

## Page icon reply requested from 3G.4

The page process chooses a supported `<link rel="icon">`, falling back to `/favicon.ico`
only where the existing resource grant permits it. Decode and downsample in that process.
Send one optional `Icon` reply per committed document, on its authenticated renderer route,
with the document generation, a square side of 1–32 pixels, and exactly `4 × side × side`
bytes of tightly packed, straight-alpha sRGB RGBA8. Check the length before allocation.
No URL, file name, image container, stride or browser-chosen identity comes from the child.
Omit the reply on failure. No new file or network grants are required.

After validating the sender and route, the broker should queue the pixels for the next window
lease and call `accept_icon` in `app/desktop/sidebar/icons.blood`. It checks the tab, its committed
address and the size again before upload. Invalidate the window on acceptance.
The window owns up to 64 textures; the oldest is released on eviction. Until the reply is
available, only synthetic runner fixtures supply icons.

The target for the desktop UI and interaction model is **[Cra at `d0fc6914`][cra]**.
Use the pinned defaults, measurements, and regression cases. Reproduce them in Blood.
The comparison below uses pinned source measurements and the Blood Metal runner. A live
side-by-side comparison with Cra remains outstanding.

The [reference checkout](../references/README.md) includes the complete revision. In this
document `UI/` means `Sources/Cra/UI/`, `Core/` means `Packages/CraCore/Sources/CraCore/`,
and scenario names resolve under `Tests/Scenarios/` with the `.scenario` extension.
All three live under `references/src/cra/`. The [MIT notice](../NOTICE.md) applies to
adaptations. Use our own product identity. Check the provenance of icons, fonts, screenshots
and other third-party assets separately before any redistribution.

## 3I.4 measurements and remaining differences

The sandboxed page integration at `0ed0d26` passed 439 tests. The final gate passed
450 tests (177 executed, 273 cached), including the pointer, keyboard and idle cases.
For the captures, run `blood --frozen test app/desktop --engine native` with
`BLOOD_PALETTE_OUT` pointing to an existing directory containing a 512×512 straight
RGBA8 `photo.rgba` test texture. This run used the system Dahlia flower image. Keep the
texture and captures local. Each pair below is `out/<name>-light.png` and
`out/<name>-dark.png`, 2560×1600 pixels at 2×. `out/review.png` shows them in table order.

| Pair | Cra d0fc6914 reference and Blood measurement | Remaining differences |
| --- | --- | --- |
| `bar` | `CommandBarTones.swift`, `CommandBarTonesTests.swift`: dark panel target 26–47, default selection (70,77,219) ±8. At (1440,524) the three `material-*.png` probes read (26,26,26), (47,47,47) and (42,30,27) over black, white and photo. At (1440,754) selection reads (68,76,223) dark, (159,164,255) light. `SpaceListView.swift:798,949,1009,1041` transfers selection to New Tab. | Metal blur uses a calibrated linear tint in place of AppKit HUD material. Light uses white at 0.94. Reduce Transparency or missing Glass uses opaque paper. |
| `toolbar` | `PaneBar.swift:8`, `PaneToolbarView.swift:778–818`, `ToolbarColor.swift:57–61`: 32 pt reserved, 26 pt controls, radius 7, mean of 2×12 top-right pixels. The process viewport loses exactly 32 pt. | 8 pt horizontal padding versus 5 pt trailing inset. Compact panes hide reload. Inactive pane history buttons are enabled until focused. |
| `icons` | Synthetic 32 px source displayed at 16 pt in rows, 20 pt on favorites, 16 pt in results and 22 pt in the query. See `SidebarRowViews.swift` and `CommandBarView.swift`. | No renderer reply yet. Only the synthetic test populates the texture cache. |
| `movement` | `SidebarMotion.swift:9–11`: 260 ms (0.32,0.72,0,1); `LibrarySwipe.swift:22`: 205 ms response. The pair shows settled results after the timing sequence. | `SpaceListView.swift:3892–3897` uses 220 ms (0.2,0.9,0.25,1) and a 125 ms drag gap. `ClearGlass.swift:235–238` uses 165 ms (0.23,1,0.32,1). Blood uses UI's inherited motion springs for rows and selection, a drop highlight and a fade for `CommandBarController.swift:794` utility-window appearance. Swipe switches at a threshold without interactive tracking. |
| `sidebar` | `SidebarRowViews.swift`: 40 pt rows, 1 pt gap. Runner drag (90,355) to (90,396) swaps Today rows. Escape and closing during drag cancel. Dragging from x=327 to 360 changes 328 pt to 361 pt; Escape restores 328. | In-window menu supports rename, duplicate and close. Control-click covers hosts without right-button delivery. Shift-Command-R is a local rename shortcut. Progress marks load stages, not byte counts. Folder drops, tooltips and menu delivery lack native pointer verification. |
| `window` | `MainWindowController.swift:266`: 640×420 pt minimum. Stored frame test restores x=−800 and height 420. `SpaceTheme.swift` supplies the default dark pair #2C273B / #32263A. | `CraWindow.swift:8,382–394` sets a 24 pt traffic-light center and hides buttons with the sidebar. Blood's unified host owns the native buttons and exposes no equivalent placement control. Headless captures omit them. Fullscreen shortcut dispatch was tested; native green-button state and transitions were not. System appearance refreshes on activation for the default gradient. Frame restore requires a regular saved session and host origin support. |

### Motion timing

`movement_tests.blood` fills each space with 200 tabs, keeps the sandboxed renderer
running and forces 32 Metal runner turns per action. Each turn includes reconciliation
and process service. The 120 Hz target is 8.333 ms; the last column counts turns over
budget, excluding pacing sleep. These timings include settled turns and do not measure
physical display presentation. The shared Mac missed the target on most turns.

| Action | Median ms | p95 ms | Over budget / 32 |
| --- | ---: | ---: | ---: |
| Hide | 7.845 | 33.050 | 13 |
| Show | 18.697 | 28.931 | 32 |
| Insert | 19.255 | 28.774 | 32 |
| Remove | 19.217 | 28.874 | 32 |
| Reorder | 18.959 | 22.673 | 32 |
| Select | 18.768 | 25.241 | 32 |
| Swipe | 34.344 | 66.850 | 32 |
| Switch | 19.370 | 33.428 | 32 |
| Command bar | 23.124 | 28.188 | 32 |

With no input or pending document timers, the settled page presented **zero frames in
five seconds**. The test compares `Scene.shown_ns` across the interval because
`pkg/ui/step.blood:1527–1530` increments `frames` even on idle steps. Reduce Motion
selects `.Instant` and skips the sidebar and space animation clocks.

## What opens

Start with one themed window. One continuous space background shows through the sidebar,
card margins and gaps between panes. Each visible page occupies its own rounded card.
Window controls and navigation share the top of the sidebar. Keep the space switcher and
Library anchored at the bottom as the tab list scrolls.

```text
┌─────────────────────────────┬──────────────────────────────────────────┐
│ ● ● ●    Toggle   ‹  ›  ↻   │                                          │
│ [ Site  example.test  Copy ]│   ┌──────────────────────────────────┐   │
│                             │   │                                  │   │
│ [ F1 ] [ F2 ] [ F3 ] [ F4 ] │   │                                  │   │
│                             │   │                                  │   │
│ Work                      … │   │                                  │   │
│   Inbox                     │   │         Focused page card        │   │
│ ▾ Research                  │   │                                  │   │
│     Standards               │   │                                  │   │
│ ───────────────────── Clear │   │                                  │   │
│ + New Tab                   │   │                                  │   │
│   Today tab                 │   │                                  │   │
│                             │   │                                  │   │
│ Library    ◦  ◉  ◦       +  │   └──────────────────────────────────┘   │
└─────────────────────────────┴──────────────────────────────────────────┘
```

The diagram describes order. Use the dimensions below for layout. [Cra's overview image][shot]
shows the optional toolbar and a customized width. A fresh profile has `showToolbar = false`,
the address in the sidebar, `newTabOpens = .commandBar` and the New Tab row above Today.
An empty window keeps the themed card. Opening the command bar alone creates no history entry.

### Measured geometry and appearance

Use logical points throughout the shell. Convert to device pixels once at the output boundary.
Page CSS pixels and zoom belong to the renderer. The values below come from the pinned code.

| Surface | Baseline | Source of truth |
|---|---|---|
| Sidebar | Left, docked, 328 pt. Clamp to 164–500. Round the resting edge; follow a swipe continuously. Double-click the divider for 236 pt. | `Core/SidebarModel.swift`, `SidebarWidth.swift`, `SidebarResize.swift` |
| Frame | Page inset 10 on the three free edges, 6 pt corner. Docked divider hit area 8 centered on the edge. Hidden: inset on all four sides. Floating: 5 pt margin, 12 pt corner over the unchanged card. | [ShellView][frame], `Core/PageMargin.swift`, `FloatingSidebarGeometry.swift` |
| Header | Control center line 24 pt down. Standard toggle box starts 77 pt in. Optional page toolbar 32 pt, developer toolbar 40 pt. | [CraMetrics][metrics], `Core/SidebarHeaderLayout.swift`, `PaneBar.swift` |
| Tab rows | Height 40, gap 1, text 14, horizontal fill inset 8, leading inset 10, favicon 16, gap to label 10, nesting step 16. Missing icon: 14 pt gray square with 3 pt corner. | [CraMetrics][metrics], `Core/SidebarDensity.swift`, `SidebarRowLook.swift` |
| Favorites | Default target four per row, tile height 47, gap 8. Use Cra's packing at narrow widths, on partial rows and while dragging. | `Core/FavoritesLayout.swift`, `UI/Sidebar/List/SpaceColumnView.swift` |
| Tone | Over a light space, URL pill and favorite fill use black at 4.5%, 9% on hover. Over dark, white at 9.5%, 14.5% on hover. Preserve distinct focused, picked, hovered, pressed and inactive states. | `Core/SidebarTones.swift`, `SidebarRowShadow.swift`, `SidebarRowPicks.swift` |
| Motion | Control hover 150 ms, tab row button 100 ms, space dock 250 ms. Resolve Reduce Motion, Reduce Transparency and increased contrast before drawing. | `Core/SidebarHoverTiming.swift`, `Design/Design.swift`, `UI/ReduceMotion.swift` |
| Command bar | Base width 766. Top 168.5 above window midpoint. Grow downward, keep the field fixed. Five visible rows, 15 query results by default. Anchor to a focused split pane with an 80 pt window inset when it fits. | `Core/CommandBarPlacement.swift`, `CommandBarRowWindow.swift`, `UI/CommandBar/CommandBarController.swift` |
| Split | Gap 10, minimum pane length 220, divider hit area extends 4 either side of the gap, snap distance 12. Four panes by default. The extra-pane setting raises the cap to eight. | `Core/SplitPaneLayout.swift`, `SplitPaneLimit.swift`, `SplitStackLayout.swift` |
| Peek | Start at 80% width, vertical inset 12, corner 8, bar 32. Keep the source card visible behind a veil. | `Core/PeekLayout.swift`, `PeekVeil.swift`, `UI/Windows/PeekChrome.swift` |

**First geometry oracle.** In a 1440 × 900 content area, using a top-left origin, the docked
card is `(328, 10, 1102, 880)` and the divider hit region starts at x = 324. Hiding the
sidebar gives `(10, 10, 1420, 880)`. Reveal by hover: the card stays put; the sidebar overlays
at `(5, 5, 328, 890)`. A centered full-width command bar starts at `(337, 281.5)`. At 2×
the top is exactly 563 physical pixels. Two equal side-by-side docked cards are 546 pt wide.
Compare these before testing fonts, blur or animations. A detached sidebar must never trigger
reflow just because the pointer crossed the edge.

## Interaction contract

| Input | Observable result | Swift reference in `Core/` |
|---|---|---|
| ⌘S, pointer at edge, last tab closed | Save docked/hidden per window. Hover slides over a hidden page. A newly blank window holds the sidebar out until a tab is selected or explicitly hidden. A folder preview prevents retraction. In page fullscreen toggle only the overlay. | `SidebarPresentation`, `FloatingSidebarKeepOut`, `FloatingSidebarGeometry` |
| Swipe, space dock, ⌃1…9 | Switch space and restore its selection, scroll and theme. Keep Favorites, Pinned, folders and Today ordered. Favorites start per space; optional sharing uses the profile. Keep a private window separate. | `SpaceDock`, `SpacePagerWindow`, `FavoritesSharing`, `SidebarModel` |
| ⌘T, ⌘L, arrows, Return, Escape | New destination versus edit current address. Rank actions, open tabs, spaces, addresses and search. Default search scope is the current space. Scroll one row past the visible range, wrap at either end. Cancel restores focus. Honor composition before interpreting Return. | `CommandBarOpening`, `CommandBarRanking`, `CommandBarRowWindow`, `CommandBarComposing` |
| ⌘D, drag, rename, navigate | Keep item identity, saved destination and live destination separate. Moving a pin while away preserves the original URL. Typing another host into a pin opens a Today tab. Same-host navigation stays in the pin. | `PinnedNavigation`, `SidebarModel`, `SidebarLinkDrop` |
| ⌘W or row close | A current or navigated-away pin offers a minus: unload and keep the pinned destination. A background pin at home normally offers archive. Today closes into the archive. For an active Today split the close controls act per pane. | [SidebarClose][close], `CloseSuccessor` |
| ⌘⇧K, ⌘⇧T, time | Clear eligible Today items as one undoable change. Restore the last eligible closed item. Auto-archive defaults to 12 hours for ordinary tabs and six hours for Little Windows. Test exceptions and profile overrides with input time. | `AutoArchiveTimes`, `ArchiveRecent`, `ProfileAutoArchive`, `LittleWindowArchive` |
| Shift-click or a link leaving a pin | Eligible links open Peek. An ordinary link inside Peek navigates it. ⌘L edits the Peek; ⌘T belongs to the underlying browser. Close returns focus to the source if still alive. | [PeekTrigger][peek], `PeekPresence`, `CommandBarOpening` |
| ⌥⌘N, open in space | A Little Window has independent placement, address editing and ownership. Promote into a destination space through the session; ask before moving across profiles. | `LittleWindowPlacement`, `LittleWindowTarget`, `ProfileMove` |
| ⌃⇧=, pane-edge drop, divider drag | Preview split or replacement before commit. Retain the focused pane by ID through reordering. Escape cancels. Reject overflow and preserve every original tab. Support stacked panes, swapping and keyboard focus. | `SplitDropProposal`, `SplitPaneMove`, `SplitPaneFocus`, `SplitPaneLayout` |
| ⌃Tab, ⌘1…9, application shortcuts | Show recent tabs, support ordered selection, give text editing its keys and dispatch unreserved actions to the page according to Cra's priority rules. | `ShortcutPriority`, `PinnedTabShortcut`, `UI/TabSwitcher/`, `Sources/Cra/App/KeyBindings.swift` |

Use the same action IDs for menus, keyboard shortcuts, command results and accessibility.
Follow the [upstream design catalog][design] for popovers, menus, site controls, dialogs,
find, Library, downloads, media, archive, settings, private mode and onboarding. Treat the
rest of `UI/` and `Tests/Scenarios/` as part of the parity backlog, including alternate
layouts and accessibility modes. Show a control as available only when its underlying
operation exists. Service integrations and extension support need separate designs.

## Translating the shell into Blood

| Owner | State and decisions |
|---|---|
| `browser/session` | Profile, space, sidebar tree, favorites membership, item IDs, saved addresses, open tabs, pane groups, selection per window, archive, undo and restore. Validate every move before changing ownership. |
| `browser/shell` | From a read-only session snapshot and input, compute local interaction state, geometry, hit tests, focus chain, accessibility nodes, display commands and session intents. Organize internally by sidebar, commands, panes, overlays and appearance. |
| `browser/navigation` and `browser/policy` | Decide whether the requested operation is legal, assign routes and choose the effective destination. A cross-host Peek rule is a UI preference; origin, opener and permission checks still apply. |
| `app/desktop` and `platform/window` | Supply events, content bounds, scale, keyboard layout, marked text, accessibility preferences and time. Apply window commands and present surfaces. No Swift framework, Chromium view or third-party renderer in the build. |
| `services/compositor` | Clip each page surface to its allocated region. Composite trusted chrome and overlays last. Ignore a stale surface after pane removal, reparenting or profile switch. |

Keep **saved item**, **live tab**, **document**, **pane** and **window** IDs distinct. A pin
can survive unloading; a live tab can outlast its current placement. Resolve events against
the snapshot revision that drew the hit target. During a drag, record the source IDs, proposed
destination, pointer capture and originating revision locally. Commit a single session request
on release. If the source disappeared or the destination changed profile, revalidate first.
Never move a live document, its cookies or its execution state into another profile.

The shell paints its own controls in Blood. Use pinned test fonts, scale and a known backdrop
for deterministic comparisons. Treat system input, accessibility and surface presentation as
the OS boundary. Cra's private backdrop mechanisms and native page embedding require different
implementation here. Record any visual difference that remains on a real display.

## Acceptance cases to port first

Read the Swift tests and scenario files as data. Translate the preconditions and observable
answers into small Blood tests with synthetic profiles. Never execute upstream test scripts
as part of this repository's checks.

| Cra scenario | Local assertion |
|---|---|
| `sidebar-arc-row-pixels`, `sidebar-row-names-1x` | Check icon fallback, gaps, toggle and label baseline at 1× and 2×. |
| `sidebar-empty-held-open`, `floating-sidebar-empty-release` | Check blank-window hold, explicit hide, selection and window deactivation as separate transitions. |
| `pinned-tab-dragged-keeps-page` | Pin A, navigate to B, reorder, save and restore. The pin still points to A. A late title for B cannot overwrite A. |
| `sidebar-pick-folders`, `tab-move-other-profile-asks` | Move a range and a folder atomically. Cancel a profile prompt and compare the entire tree with its initial state. |
| `command-bar-empty-window`, `command-bar-space-first` | Escape from the empty bar leaves no tab. A matching space wins according to the ranking rules. Reject stale search results. |
| `split-swap-slides`, `split-pane-bar-height` | Reorder while retaining focus and geometry. Compare the visible bar and hit coordinates to the same revision. |
| `clear-today-floating-undo`, `clear-archive-asks` | Undo restores order. Canceling the destructive prompt preserves all archive entries. |
| `reduce-motion-overlays` | Same final geometry and focus, with motion suppressed. |

For each case, save inputs, semantic state, accessibility tree, rectangles and then pixels.
Start with static light and dark windows at 1× and 2×; add resize, inactive, fullscreen,
narrow, contrast and motion cases. Compare stable regions exactly. Record a reason and a
reviewed tolerance for any variable pixels. A screenshot alone cannot verify behavior.

[cra]: https://github.com/crabrowser/cra/tree/d0fc691479ad3d6c2ceb5092e66f97aae8c3f6ea
[shot]: https://github.com/crabrowser/cra/blob/d0fc691479ad3d6c2ceb5092e66f97aae8c3f6ea/docs/screenshots/cra.jpg
[frame]: https://github.com/crabrowser/cra/blob/d0fc691479ad3d6c2ceb5092e66f97aae8c3f6ea/Sources/Cra/UI/ShellView.swift#L1646-L1692
[metrics]: https://github.com/crabrowser/cra/blob/d0fc691479ad3d6c2ceb5092e66f97aae8c3f6ea/Sources/Cra/UI/Theme.swift#L1108-L1147
[design]: https://github.com/crabrowser/cra/blob/d0fc691479ad3d6c2ceb5092e66f97aae8c3f6ea/docs/design-system.md
[close]: https://github.com/crabrowser/cra/blob/d0fc691479ad3d6c2ceb5092e66f97aae8c3f6ea/Packages/CraCore/Sources/CraCore/SidebarClose.swift#L26-L48
[peek]: https://github.com/crabrowser/cra/blob/d0fc691479ad3d6c2ceb5092e66f97aae8c3f6ea/Packages/CraCore/Sources/CraCore/PeekTrigger.swift#L10-L20
