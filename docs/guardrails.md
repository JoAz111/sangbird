# How the repository checks itself

[Setup](../README.md#check-a-change) · [Architecture](architecture.md) · [Active policy](../tools/rules/policy.blood)

The development gate is `blood --frozen run check.main`. It runs from a Git working tree
with the selected compiler and the locked `verify` dependency already available. A successful
run covers Sangbird, the packages it shares with the engine, and the development tools.
`-- --engine` covers the other half: `engine/`, whatever uses it and whatever only it uses,
with the page goldens. The edges in the policy table decide
([experiment.blood](../tools/rules/experiment.blood)), so every package is in exactly one half.
Our rules and lint read the whole repository in both, and CI runs both.

## Two graphs

1. The [proposed packages](architecture.md#package-dependencies) describe where product code
   would go. The marked text block has one `path → dependencies` row per package. Continue
   a long row after a comma. Write `standard library only` for a leaf. The checker resolves
   every path and checks the graph for cycles and forbidden directions. The interpreter and
   DOM may each depend only on `engine/text`. The shell reads the session and protocol values.
2. The [workspace](../workspace.blood) contains the packages that exist. A policy row grants
   an exact path, package name, entry-point convention, dependency list and set of host
   capabilities. Current product edges must fit within the proposed graph. Adding a row to
   the proposal cannot grant a capability or make a package part of the build.

To add a package, settle its inputs, outputs, resource limits and test cases first. Review the
proposed edges. Add the first implementation and test, workspace member, manifest and policy
row together. Keep helpers under a named subject; callers outside a package can use only its
root API. A file in a folder keeps the package namespace or extends it by every folder name;
either way other packages cannot use it. Keep `caps: []` explicit on pure packages
and grants. Review each new external dependency separately.

## What runs

| Step | What makes it fail |
|---|---|
| Git inventory | A non-regular file, file over 1 MiB, disallowed source, a picture outside `assets/` and `docs/images/` or with camera notes inside, private data pattern, unowned source, wrong namespace, missing manifest, unexpected grant or stale exception. The inventory includes untracked, non-ignored files. |
| Source rules | A Blood line over 100 characters, function over 70 lines, file over 400 lines, unstated loop termination, self-call, combined assertion, discarded error, prohibited host API in pure code or insufficient assertions. See [the rules](../tools/rules/rules.blood). |
| Architecture and authority | A bad proposal, dependency cycle, forbidden layer, unexpected toolchain, manifest or lock. Compiler `pkg info` must agree with workspace policy. `tools/models` is the sole permitted consumer of the pinned, capability-free `verify` leaf. |
| Compiler | `blood check` must succeed. `map --all --json` must cover the working source files and the locked package. Direct `show --callers --kind all` reports must match the requested names, files, kinds and counts. Undeclared references, cross-package access to private namespaces and cyclic function references fail. |
| Lint, tests and catalog | Any lint finding, including advice, failed test or malformed reference catalog. The checkout test builds a miniature local Git repository. The catalog step never downloads a checkout. |
| [Goldens](../goldens/check/) | Unknown suite or sample type, empty suite, unpaired file or any byte difference, including the final newline. Answers are hand-written. |
| [Model](../tools/models/main.blood) | An inconclusive search, wrong result, incomplete graph coverage or failure to find the deliberate defect. |
| [Scenarios](../tools/scenarios/) | A real hook accepts a broken fixture, reports the wrong rule or line, rejects the repair or fails to detect a staged file changed on disk. Runs in a disposable repository. |

The quick hook stops after compiler and repository policy checks. The commit-message hook
checks the proposed message, including the optional local word list in Git's common
`info/private-words` file. Keep each private word on its own line. Findings print the location
and rule, without the matched text. The full gate is configured for macOS and Linux in CI.
The independent Linux job uses `--fast` to add lint to the quick hook checks.

### Repeat changed tests

`blood --frozen run check.main -- --flaky --base HEAD^1` compares the working tree with
the first parent (the base of a GitHub pull request merge). The default is HEAD. Untracked
sources count too. A helper edit can affect every test in its file, so the compiler map
selects the entire file, including inline tests. Changes in other files are not traced.
Use `--file app/desktop/desktop_tests.blood` instead of `--base` to check one file.

Each test runs ten times alone and ten with one busy CPU worker. Seeded tests use seeds
0 through 19. Tests in `tools/isolation` first build the page processes they launch.
Every run requires one execution and zero cached verdicts in Blood's JSON.
Mixed outcomes mean flaky; any failure, timeout or incomplete check fails the command.
The limits are 120 seconds and 1 MiB per stream per attempt, and 20 minutes for repeats
after discovery and builds. The PR step has a 30 minute limit including setup.
Passing a sample cannot rule out a race. Check the Mac result separately: a dropped
runner means the Mac tests did not run.

Use `// Ends: …` immediately above a `while` or `loop` to explain progress and its bound.
For `browser/`, `engine/` and `protocol/`, average at least two internal assertions or contracts
per non-predicate function in each package. Test assertions cannot contribute. Check bad page
input explicitly before asserting internal facts. Review the *meaning* of the assertions,
the termination argument and resource ceilings. Passing a textual check proves none of those.

An [exception](../tools/rules/exceptions.txt) names a specific allowed rule, one path and a
reason of at least three words. Only line, function or file size, short names and assertion
density can be waived. The exception must still match a finding. Dependency, authority,
recursion, privacy and test integrity findings cannot be waived.

## Evidence behind the graph checks

- The production cycle detector uses iterative strongly connected components. The independent
  model checks whether every vertex has a return path of one, two or three edges on every
  directed graph of three vertices. This covers self-edges, disconnected components and paths
  leading into cycles. The full exploration has **512 states, 2,304 transitions, depth 9**.
  A second run deliberately clears the answer for vertex zero; adding edge bit zero must
  produce a counterexample. That diagnostic is expected.
- The [compiler scenario](../tools/scenarios/compiler.blood) creates compiling definitions
  in an isolated repository. It checks a direct self-call, then a cycle separated by 128
  intervening definitions, a receiver method cycle, a cycle through a stored function and
  a generic trait call back into its implementation. A second implementation calls into the
  cycle without being part of it. A type bound alone must never create a call. A service
  layer that calls the function installing its bundle forms a cycle. A wrapping layer that
  delegates to the next provider remains valid. The same scenario covers a private type
  used in a derived structure, a stored private function, an undeclared constant, an
  undeclared type and an undeclared use of `verify`. It requires the specific findings and
  the complete count. The repaired version must pass the same hook.
- [Metadata tests](../tools/rules/resolved_tests.blood) substitute a binding, repeat or omit
  a target, lose a caller, supply an unknown definition kind, change scope, disagree with
  the file inventory, or change a dependency's origin revision, digest, host access,
  native permission or dependency list.
  A successful child exit alone is insufficient.
- [Reference tests](../tools/refs/checkout_tests.blood) cover absent, incomplete, modified,
  sparse, wrong-origin and wrong-revision checkouts and an untracked entry file. A failed
  request to populate an existing checkout must preserve local edits. The URL experiment reads
  committed blobs with a 1 MiB capture limit per stream. The fixture checks an exact fit, an
  overrun, a missing object and a working copy that differs from the committed data.

## Compiler comparison

On macOS ARM64, compare [0.0.25][old] and [0.0.26][new] in separate scratch workspaces.
The downloaded 0.0.26 release archive matched SHA-256
`d057a989731a975d68da322a5cee546b72dff5a0553ae9a7df0bf3cdbe2bf028`.
Use `blood check --all-errors` with each matching workspace pin. Define `leaf.value`,
`leaf.Star` and `leaf.Star.weight`, an optional `middle` depending on `leaf`, and a
`caller`. All have `caps: []`. Change only the relevant edge, source path or use.

| Experiment | 0.0.25 | 0.0.26 |
|---|---|---|
| Declared direct call or method | Accepted | Accepted |
| Undeclared `leaf.value()` or `leaf.Star` field | Accepted | `undeclared_dep` |
| Reach `leaf.value()` through a dependency on `middle` alone | Accepted | `undeclared_dep` |
| Assign an undeclared `leaf.value` to a `fn() -> u64` variable | Accepted | `undeclared_dep` |
| Construct a `leaf.Star` and call `.weight()` without the dependency | `dot_call` | `undeclared_dep` |
| Outside caller lists package `team/internal/leaf` | Accepted | Rejected by package discovery |
| Caller inside `team/` lists the same package | Accepted | Accepted |
| Call a declared package's public `leaf.details` or `leaf.internal` helper | Accepted | Accepted |

An `internal/` **package** and a child namespace are different boundaries. When changing
releases, update the workspace, authority checks, lock, CI and metadata fixtures together.
Rerun the [library comparisons](blood-probes.md).

## Limits of the evidence

- The pinned compiler's [reference graph][graph] discards edges from a definition to itself.
  The [source check](../tools/rules/self_calls.blood) covers common direct calls, including
  receiver syntax. It is conservative for methods with the same name. The compiler can report
  multiple candidate targets for a dot call. Function values count as potential calls even
  when they are only stored. For local traits, the checker cross-checks `--kind calls` against
  `--kind all` and connects dispatches to matching implementation headers. Each implementation
  is a single symbol, including generated ones. This can overestimate which receiver or
  method is called. The checker follows explicit layer and bundle references, without trying
  to infer which layer a service call reaches at runtime. Implicit providers, calls inside one
  implementation and arbitrary runtime callback chains still need review.
- Compiler queries are fresh, separate processes. This avoids relying on an unavailable
  read-only catalog after `blood run` in 0.0.25. Run against a stable working tree. File
  coverage and consistent metadata cannot prove that a compiler emitted every possible edge.
- The dependency check pins the entire current external closure to one reviewed leaf and
  denies foreign source files in code directories. It does not audit a future OS binding,
  independently rebuild the compiler, or examine future product link outputs. Keep those
  checks as acceptance requirements for a platform port.
- Source layout, termination, assert counts, host API names and sensitive-data detection are
  heuristics. A hook can be bypassed. Run the full gate on a clean checkout and review
  changes to policy, tooling and exceptions alongside the code.

[old]: https://github.com/anomalyco/blood/tree/427981f4d5a53da52eaa1f70b75170bd23c2de46
[new]: https://github.com/anomalyco/blood/tree/5e39bf1df33b6f948a10ad29dc8060682bf0233d
[graph]: https://github.com/anomalyco/blood/blob/427981f4d5a53da52eaa1f70b75170bd23c2de46/compiler/drive/read/graph_map.blood#L5-L32
