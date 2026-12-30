# Test262 offline runner

From the workspace root, point the runner at the Test262 checkout from `references/pins.txt`
(`3bdf15a6e251c469fea90cc613486b84272785a7`). The caller supplies the pinned tree.
The runner reads files directly and does not check Git state.

```sh
blood --frozen run test262.main -- references/src/test262 --check
blood --frozen run test262.main -- references/src/test262 --check --stress
diff -u tools/test262/baseline.md out/test262.md
```

Every run checks the real `assert.js` and `sta.js` against positive and negative controls.
It then traverses every `.js` file except `_FIXTURE` names in the three pinned directories.
Each variant starts a new realm. Harness files and ordered includes run as separate scripts.
Raw input keeps its original bytes. The strict variant prepends `"use strict";` and a newline
as specified in `INTERPRETING.md`. The VM currently lacks strict-mode enforcement, so this
measures observable test outcomes only. `--stress` collects after each instruction.

The initial [baseline](baseline.md) records 701 passing variants of 986 across 501 files:
452/680 in `built-ins/Number`, 65/95 in `language/expressions/addition`, and 184/211 in
`language/types`. The other outcomes were 159 uncaught throws, 26 syntax failures, 94
include syntax failures and 6 unsupported host skips. Each row is an indented Markdown code
line with relative path, mode and status. The runner writes only `out/test262.md`.
Use the diff to review changes before deliberately copying a new baseline.

Without `--check`, a complete measurement exits 0 regardless of pass count. With `--check`,
changed inventory, a lost pass or a new skip exits 1. Incomplete input or failed controls
exit 2. A native crash aborts the run; discard any old output after an incomplete run.

The metadata reader handles the pinned YAML subset (simple scalar lists and negative mappings).
It does not implement general YAML. Async, module, blocking-agent and cross-realm tests are
unsupported. The host check also conservatively skips sources containing `$262.`. Runtime
negative matching supports built-in constructors. Parse negatives rely on the current
parser's syntax diagnostics; unsupported grammar can still produce a generic syntax error.
Resource faults and unsupported tokens cannot satisfy a negative. Timeouts use the VM's
one-million-step limit per script, with no separate wall-clock watchdog.
