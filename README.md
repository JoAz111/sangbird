# Sangbird

A Mac browser with an Arc-style sidebar, written in [Blood](https://github.com/anomalyco/blood)
and built on the engine of [Ladybird](https://ladybird.org).

> **Early development.** Sangbird cannot open websites yet. The window works with local pages.
> Do not use it for anything private.

| Part | State |
|---|---|
| **Window**, in Blood | Sidebar, spaces, command bar and page toolbar, modelled on [Cra](docs/shell.md) |
| **Ladybird engine** | [Planned connection](docs/ladybird.md). It will load and run real websites |
| **Our own engine**, in Blood | An experiment that draws local pages in sandboxed processes. It stays as a testbed |

Sangbird is an independent project. It is not affiliated with Ladybird, Arc or Cra.

## Run it

You need a Mac with Apple silicon, Git and
[Blood 0.0.25](https://github.com/anomalyco/blood/releases/tag/v0.0.25).

```sh
git clone https://github.com/JoAz111/sangbird.git
cd sangbird
export PATH="$HOME/.blood/bin:$PATH"
blood pkg fetch --frozen
blood --frozen build renderer.main -o out/renderer
blood --frozen build desktop.main -o out/desktop
./out/desktop
```

Open a local page with `./out/desktop --input page.html`. Try ⌘T for the command bar,
⇧⌘D for the page toolbar and ⌘S for the sidebar.

## Change it

[CONTRIBUTING.md](CONTRIBUTING.md) explains the checks. Good places to start reading:

| Document | What it covers |
|---|---|
| [Building on Ladybird](docs/ladybird.md) | What we use, what we write in Blood and in which order |
| [Shell](docs/shell.md) | Layout, shortcuts, motion and how we compare with Cra |
| [Isolation](docs/isolation.md) | What a page process may do and how that is tested |
| [Architecture](docs/architecture.md) | Packages and boundaries of our own engine |
| [Work log](docs/waves.md) | What was built, measured, rejected and left open |
| [References](references/README.md) | Specifications, tests and other browsers to look things up in |

## Licence

[BSD 2-Clause](LICENSE), like Ladybird. [NOTICE.md](NOTICE.md) lists the work we adapted
and the few files under other licences.
