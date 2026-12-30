# Building on Ladybird

Decision · 30 December 2026 · Ladybird 2026.52.1 (`20fa4e74ebbca7b0db7c9ecd9ccc37f28756c649`)

**Sangbird uses Ladybird's engine for the web and writes its own browser around it in Blood.**
Our from-scratch engine stays in this repository as an experiment and testbed.

Ladybird already loads real websites, separates sites into sandboxed processes and runs
extensions. Reaching that alone would take years. Its engine is mostly Rust, so translating
it into Blood would not by itself make it faster or safer.

## Who owns what

| Part | Owner | Why |
|---|---|---|
| Window, tabs, spaces, command bar, settings | Sangbird, in Blood | This is the product |
| Session, history, shortcuts, rules for suggestions | Sangbird, in Blood | Already written as pure packages |
| Bridge between the two | Sangbird, thin C++ and a C interface | Ladybird's view interface is C++ |
| Hub: tabs, cookies, permissions, starting processes | Ladybird, a later candidate for Blood | It is not sandboxed yet, and Blood makes authority visible |
| Page rendering, JavaScript, network, media | Ladybird | Mature, tested and hard to split |

## The order

1. **Build** the pinned Ladybird on GitHub's Macs and keep the result for everyone.
2. **Bridge**: open one website inside the Sangbird window. Pixels, size, scrolling, keyboard,
   mouse, title, address, loading state, back and forward.
3. **Daily use**: many tabs, downloads, permission prompts, dialogs, find, zoom, sign-in and
   session restore. Cra's list of what a page asks its browser is the checklist.
4. **Extensions**: buttons, popups and prompts in our window on top of Ladybird's support.
5. **Blood inside**: replace a part only when it has a clean boundary, passes the same tests
   and brings a measured gain in safety or speed.

Step 2 decides the project. If it fails, we have lost little.

## Rules for the bridge

- One Blood service describes what the window needs from an engine. Ladybird and our own engine
  are two layers of it, chosen at the entry point. Tests use a third, scripted one.
- The bridge moves messages and holds no browser policy. Give every handle an owner and an end.
- Page titles, addresses, sizes and messages are untrusted input, even when Ladybird sends them.
- C++ and Rust stay in the bridge directory. The checker refuses them everywhere else.
- Keep changes to Ladybird as small numbered patches, each with a reason and an upstream link.
- Move the pin on purpose, at least for each Ladybird security release, with the tests rerun.
- Ship under our own name and icon. Ladybird's name and logo belong to Ladybird.

## Building the engine

[engine.yml](../.github/workflows/engine.yml) builds the pinned commit. GitHub's free Mac runners have
3 cores, 7 GB of memory and a limit of 6 hours, far less than Ladybird's own builders. Each
run therefore saves its compiler caches, and the next one continues from them. Start it by hand
from the Actions tab until a run succeeds.

## Open questions

- Does a full build fit in the memory and disk of a free runner?
- How do frames cross from Ladybird's compositor into a Blood window without a copy?
- Which parts of Ladybird's own interface code depend on Qt, and what replaces them?
- Can the window process be sandboxed once the Hub does the work with files and network?
