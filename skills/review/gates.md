# Quality gates

Three tools measure what the skills otherwise judge by reading. They are installed once per
machine by the skills repo's `scripts/install-gates.sh`, not per repo, and nothing is added to the
repo under review. All skills reach them through [gates.sh](./gates.sh).

```
gates.sh <crap|dry|mutate> [--since <ref>] [-- <tool args>...]
```

| Gate | Tool | Reports | Exit code |
|---|---|---|---|
| `mutate` | [mutator](https://github.com/unclebob/mutator) | Mutants the tests don't kill, and sites no test runs | 3 when a mutant survives, 2 when the baseline tests fail |
| `dry` | [dryer](https://github.com/unclebob/dryer) | Pairs of functions with the same structure | always 0 |
| `crap` | [crapper](https://github.com/unclebob/crapper) | Complexity × missing coverage, per function | 2 when a function is over the threshold |

## Rules

- **Not installed is not a failure.** `gates: not installed` (exit 0) means do the skill's manual
  step, and say **Gates not installed** in the report so the reader knows nothing was measured.
- **Use `--since`, not the tools' `--changed`.** `--changed` reads `git status`, so it sees
  nothing once work is committed. `--since <ref>` covers commits, the working tree and untracked
  files, and drops test files.
- **`dry --since` scans the whole tree** and keeps pairs with at least one side in the change.
  That is how it finds a new copy of code that already existed.
- **Give `mutate` the test command** the skill already ran: `-- --test-command "<command>"`. Its
  default for TypeScript is `npm test` in the nearest `package.json`, which is wrong for most
  monorepos. The baseline must pass before any mutant runs.
- **In an npm workspace, give `mutate --since` no test command.** Each mutant runs in a copy of
  the repo where most files are links, so turbo, `--root` and commands that run several packages
  fail there. `gates.sh` runs each changed file in a Vitest package on its own, with
  `cd <package> && npx vitest related --run <file>`. If you do pass a command, it must `cd` into
  the one package that owns every file in the run.
- **Integration tests run only with a throwaway database.** A package's default Vitest config
  often excludes `*.integration.test.*`, so `vitest related` finds nothing for a module tested
  only that way. When the package has `vitest.integration.config.*`, `gates.sh` adds the file's
  integration tests: the sibling `<stem>.integration.test.*`, or when there is none, the
  integration tests that import it by a relative path. Not `vitest related`, which pulls in every integration test
  that reaches the file through a composition module. Those tests run with one worker, after
  `gates_integration_up` from `~/runs/<repo>/gates.env` has exported the env for a throwaway
  database. `gates_integration_down` drops it on exit. The `crap` and `mutate` coverage step
  runs the same tests and merges their LCOV into the package report.
- **No hook means not measured.** `gates: integration tests not run for <file>` means the
  repo's `gates.env` has no working `gates_integration_up`. Mutants those tests would kill
  read as survivors and the file scores lower coverage. Say **Integration tests not run** in
  the report, and mutate the decision lines by hand.
- **A composition module gets no integration run.** When a file has no sibling and more than
  `INTEGRATION_MAX_TESTS` (default 5, set it in `gates.env`) integration tests import it,
  `gates.sh` prints `gates: integration tests not run for <file>: <n> import it`
  and runs only its unit tests. A run over the whole integration suite per mutant takes too long.
- **Only the selected integration tests count.** A line that only another module's test runs
  reads as uncovered, and a mutant only that test would kill reads as a survivor. Check for that
  before you call it a gap.
- **Gate failed to build is not "not installed".** `gates: build failed: <error>` means mutator
  could not run the unmutated tests in its copy, and nothing was measured. Say **Gate failed to
  build** in the report with that error line, then do the manual step. Don't call it "can't
  build" or leave it out: the next run needs the error to find the cause.
- **`mutate` is slow the first time** (one suite run per mutant) and cheap after: it reruns only
  survivors and functions whose text changed. Add `-- --scan` to list sites without running
  tests.
- **`crap` runs the repo's coverage command** and replaces the last coverage report. Add
  `-- --no-coverage` for complexity only, or `-- --use-existing-coverage` to read a report
  already on disk.
- **In an npm workspace, `gates.sh` writes the coverage itself.** For `crap` and `mutate` it runs
  Vitest with LCOV in each changed package that has a `vitest.config.*`, then passes
  `--use-existing-coverage`. Left to themselves, the tools miss the hoisted coverage provider, run
  `npm install` inside the package (which moves the whole tree away from the lockfile), and score
  everything 0%. When every site still reads 0% or "uncovered", don't trust the gate: say so, and
  run `npm ci` if anything installed packages.
- **In a Cargo workspace, give `mutate` the workspace test command.** Its default for Rust is
  `cargo test` in the nearest `Cargo.toml`, so a file that is only tested from another crate
  reads as all survivors. Pass `-- --test-command "cargo test --workspace --locked"`. Rust
  coverage needs `cargo-llvm-cov`, which the install script adds when `cargo` is on PATH.
- **A file whose tests changed gets every mutant re-run.** mutator's snapshot in
  `.metrics/mutate` keys on the function's text, so a mutant killed before would stay KILLED
  after its test is weakened or deleted. `mutate --since` adds `--mutate-all` for a changed file
  when its sibling test (`foo.test.*`, `foo.spec.*`, `foo_test.*`, `test_foo.*`, `__tests__/foo.*`)
  changed or was deleted since the ref, or when the diff touches a Rust file's `#[cfg(test)]`
  part. A changed test that matches no changed file (a `tests/` directory, a shared helper)
  re-runs every changed file in its package or crate. Each prints
  `gates: killed mutants re-run for <file>: tests changed (<which>)`. Other files keep the
  differential run. Without `--since` nothing is forced: add `-- --mutate-all` yourself.
- **A result is a candidate.** A duplicate pair can be two things that only look alike. A survivor
  can be an equivalent mutant (the change makes no observable difference). Read the code before
  acting, and say which you dismissed and why.

## What the tools cover

TypeScript, Go, Rust, Python, Java, Clojure and Swift. `crap` and `mutate` also read `.js`,
`.jsx`, `.mjs` and `.cjs`. `dry` reads only `.ts` and `.tsx` on the JavaScript side.

## Thresholds

CRAP 10 and duplicate score 0.82. To change them for one repo, write
`~/runs/<repo>/gates.env` (`<repo>` as in [run-format.md](../change-plan/run-format.md)):

```
CRAP_THRESHOLD=15
DRY_THRESHOLD=0.9
```

The same file holds the integration database hooks, `gates_integration_up` and
`gates_integration_down`. `gates.sh` sources it from the repo root.

## Files the tools write

`.metrics/`, `target/mutation-workers/` and `target/coverage/` in the repo. The install script
adds all three to the global gitignore. Never commit them.
