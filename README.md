# browser-blood

An independent browser planned in [Blood](https://github.com/anomalyco/blood), including
its JavaScript engine. The macOS shell follows [Cra](docs/shell.md). The web engine,
script VM and shell will share no executable code with the reference browsers.

**Current stage: architecture and development tools.** There is no browser executable yet.
The first proposed integration is an [offline HTML document](docs/first-page.md) whose
script changes the DOM, queues microtasks and changes the rendered output.

| Start here | What to look for |
|---|---|
| [Architecture](docs/architecture.md) | Ownership, package graph, navigation, resource limits and implementation order |
| [Blood inventory](docs/blood.md) and [measurements](docs/blood-probes.md) | Standard library, all 116 catalog packages, reuse decisions and conformance gaps |
| [JavaScript](docs/javascript.md) | Standalone interpreter, garbage collection, bindings and Test262 |
| [Desktop shell](docs/shell.md) | Cra layout, shortcuts, session semantics and regression cases |
| [References](references/README.md) | Local specifications, WPT, Test262, Cra, Firefox, Chromium, V8, WebKit and Ladybird |
| [Guardrails](docs/guardrails.md) | Development workflow, compiler comparison, negative controls and limits |

## Check a change

Use Git and [Blood 0.0.25](https://github.com/anomalyco/blood/releases/tag/v0.0.25).
From the repository root, set up the hooks and fetch the one locked tool dependency once:

```sh
export PATH="$HOME/.blood/bin:$PATH"
git config --local core.hooksPath .githooks
blood pkg fetch --frozen
```

Run the same gate locally and in CI. The research checkouts are optional.

```sh
BLOOD_OFFLINE=1 BLOOD_JOBS=2 BLOOD_THREADS=2 nice -n 15 blood --frozen run check.main
```

Use `blood --frozen run check.main -- --graph` for the active package list and
`blood --frozen run check.main -- --quick` for the pre-commit policy and compiler checks.
See [AGENTS.md](AGENTS.md) for working conventions and [NOTICE.md](NOTICE.md) for attribution.

## Look something up

```sh
blood --frozen run refs.main -- --fetch --only specs
blood --frozen run refs.main -- --spec dom
blood --frozen run refs.main -- --fetch --only cra
git -C references/src/cra grep -n 'struct SidebarPresentation' -- Packages
blood --frozen run refs.main -- --fetch --only wpt
BLOOD_OFFLINE=1 nice -n 15 blood --frozen run refs.main -- --probe-url
```

`--fetch` without `--only` populates all 92 checkouts. `--verify` checks the installed
revisions offline. See the [source map](references/README.md#implementation-map) for
paths by subsystem and how to read additional files at the pinned commit.

`--probe-url` compares Blood's URL parser with five pinned WPT datasets. Success means the
[measured results](docs/blood-probes.md) are unchanged, including **207 hostnames accepted
in error**. Live navigation stays disabled.
