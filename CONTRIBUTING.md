# Contributing

Thanks for looking. Sangbird is young, so please open an issue before a large change.

## Check a change

```sh
export PATH="$HOME/.blood/bin:$PATH"
git config --local core.hooksPath .githooks
blood pkg fetch
blood --frozen run check.main
```

`blood --frozen run check.main -- --quick` checks the rules and compiler. Use `--fast`
instead to include lint, as the quick CI job does. The full run leaves out our experimental
engine; add `-- --engine` to check that instead when you change it.
Use `blood --frozen run check.main -- --flaky --base main` to repeat tests in changed
files. Omit `--base main` for local edits since HEAD. Pull requests run both checks
and the full gate. See the [guardrail guide](docs/guardrails.md) for limits.

- Fix a bug with a test that fails without the fix.
- Match Cra and Arc for anything visible, and show both in the pull request.
- State what you measured and what you did not test.
- Fix engine bugs in Ladybird itself where you can. Carry a patch here only while it waits.
- Name the source, revision and licence of adapted code in [NOTICE.md](NOTICE.md).
  Ladybird, Chromium and Cra allow it. Read Firefox and WebKit for ideas and write your own version.
  Do not copy from GPL projects.

By contributing you agree that your work is under the [BSD 2-Clause licence](LICENSE).

Report security problems as described in [SECURITY.md](SECURITY.md), not in a public issue.
