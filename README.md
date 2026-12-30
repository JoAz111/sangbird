<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/icon-dark.png">
    <img src="assets/icon-light.png" width="128" alt="Sangbird's icon: an ampersand in blue and coral, woven into the shape of a bird">
  </picture>
</p>

<h1 align="center">Sangbird</h1>

<p align="center">
  A calm, native browser for your Mac.<br>
  Named after <em>sang</em>, the French word for blood.
</p>

<p align="center">
  <a href="#get-started">Get started</a> ·
  <a href="#keys">Keys</a> ·
  <a href="#how-it-is-made">How it is made</a> ·
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/window-dark.jpg">
  <img src="docs/images/window-light.jpg" alt="Sangbird's window, with tabs and folders in a sidebar on the left and a page on the right">
</picture>

<p align="center"><sub>An invented page, drawn by our own experimental engine.</sub></p>

Sangbird puts your tabs in a sidebar and gives the rest of the window to the page, in the spirit of
Arc and [Cra](https://github.com/crabrowser/cra). The window is written in
[Blood](https://github.com/anomalyco/blood). Web pages run on the engine of
[Ladybird](https://ladybird.org), an independent browser that is not based on Chrome, Safari or
Firefox.

> [!IMPORTANT]
> Sangbird is a few days old. The window can open websites with a matching installed Ladybird.
> Use test pages only. Downloads and site permissions are blocked.

## What it does

- **Sidebar:** pinned tabs and folders on top, and today's tabs below
- **Spaces:** separate sets of tabs, each with its own colors
- **Command bar:** open tabs, pages you visited and commands in one place, with ⌘ T
- **Split view:** two pages side by side
- **Second thoughts:** bring back a closed tab, or undo clearing them all
- **Web pages:** each window starts its own Ladybird Hub with a temporary profile
- **Offline mode:** the experimental renderer runs local pages in sandboxed processes

Not there yet: saving downloads, passwords, extensions and an installer.

## Get started

You need a Mac with Apple silicon. For websites, install [the pinned Ladybird release](bridge/ladybird.pin)
at `/Applications/Ladybird.app` or set `SANGBIRD_LADYBIRD` to the absolute path of the app bundle.

1. [Install Blood](https://github.com/anomalyco/blood#get-started), version 0.0.28.
2. Get Sangbird and start it. The first build can take a few minutes:

   ```sh
   git clone https://github.com/JoAz111/sangbird.git
   cd sangbird
   blood pkg fetch
   blood --frozen build renderer.main -o out/renderer
   blood --frozen build desktop.main -o out/desktop
   ./out/desktop
   ```

Run from the repository root. Try `./out/desktop --input https://example.com/`. Without Ladybird,
use `./out/desktop --offline`. To open a local page, use `./out/desktop --input page.html`.

## Keys

| Key | What it does |
| --- | --- |
| ⌘ T | New tab |
| ⌘ L | Change the address |
| ⌘ F | Find in a web page |
| ⌘ =, ⌘ −, ⌘ 0 | Zoom in, zoom out, reset zoom |
| ⌘ W | Close the tab |
| ⇧ ⌘ T | Bring back the last closed tab |
| ⌘ S | Hide or show the sidebar |
| ⇧ ⌘ D | Hide or show the page's toolbar |
| ⌃ ⇧ = | Split the view |
| ⌃ Tab | The tab you used before |
| ⌥ ⌘ ↑ and ⌥ ⌘ ↓ | Previous or next tab |
| ⌥ ⌘ ← and ⌥ ⌘ → | Previous or next space |
| ⌘ [ and ⌘ ] | Back or forward |
| ⇧ ⌘ K | Clear today's tabs |
| ⌘ Z | Undo |

## How it is made

| Part | Where it comes from | Today |
| --- | --- | --- |
| **The window:** tabs, spaces, command bar | Ours, in Blood | Displays web and local pages |
| **The engine:** pages, scripts, video | [Ladybird](docs/ladybird.md) | [Installed Hub connection](docs/bridge.md) |
| **An engine from scratch** | Ours, in Blood | An experiment, and what you see above |

Ladybird stays a separate part that we update, so its fixes keep reaching Sangbird. Blood takes over
from the outside in: first the window, then one piece at a time, and only where it makes the browser
measurably safer or faster. [The plan](docs/ladybird.md) has the order and the reasons.

## Your data

Sangbird has no server and collects nothing. The websites you open see your visit, as in any browser.
Each window forgets its cookies and tabs when you close it. Please don't trust it with anything private
yet. If you find a security problem, [tell us in
private](SECURITY.md).

## Work on it

```sh
git config core.hooksPath .githooks
blood --frozen run check.main
```

The second command runs every rule and test. [CONTRIBUTING.md](CONTRIBUTING.md) explains them, and
these are good places to start reading:

- [The window](docs/shell.md): layout, keys, motion, and how it compares with Cra
- [Isolation](docs/isolation.md): what a page may do, and how we test that
- [Our own engine](docs/architecture.md): its packages and their boundaries
- [The work log](docs/waves.md): what was built, measured, rejected and left open

## License

[BSD 2-Clause](LICENSE), like Ladybird, with parts from [other projects](NOTICE.md). Sangbird is not
made or endorsed by Ladybird, Arc or Cra.
