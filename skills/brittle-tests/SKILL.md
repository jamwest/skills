---
name: brittle-tests
description: Scan test files — from a diff, the whole suite, or a given path/glob — for brittle-test anti-patterns (testing implementation instead of behavior, fragile UI locators, fixed sleeps/waits, hardcoded test data) and blind tests that stay green when the code they cover is removed, and report findings with file:line, why it's brittle, and a suggested fix, ranked by confidence. Use when the user wants to audit test quality/reliability, mentions tests breaking on unrelated refactors, or asks to check for brittle or flaky-adjacent tests.
subagent-role: reviewer
model: sonnet
argument-hint: "fixed point to diff against (default), 'all' to scan the whole test suite, or a file/glob to target specific tests"
---

# Brittle Tests

A **brittle test** fails when the code under test is still correct — usually after a refactor, a styling tweak, or an internal implementation change that doesn't affect user-facing behavior. This is distinct from a **flaky test**, which fails intermittently on completely unchanged code; flaky tests are a timing/isolation problem, not a scope for this skill.

The opposite failure matters as much: a **blind test** passes when the code under test is wrong. It stays green with the line it was written for deleted, so CI can't see a regression.

This skill scans test files for four anti-patterns known to cause brittleness and one that makes tests blind, and reports what it finds — it does not rewrite tests. Fixing is a deliberate follow-up step the user drives.

## Process

### 1. Resolve scope

The argument determines what gets scanned:

- **A git ref** (branch, tag, commit, `main`, `HEAD~5`) — diff since that point: `git diff <fixed-point>...HEAD --name-only`, filtered to test files (see heuristic below). Confirm the ref resolves (`git rev-parse <fixed-point>`) before going further.
- **`all`** — scan every test file in the repo, found via the heuristic below.
- **A path or glob** — scan exactly those files, no filtering.
- **No argument given** — ask the user whether to diff since a fixed point (and which one) or scan the whole suite. Don't guess.

**Test file heuristic:** filenames/paths matching `*.test.*`, `*.spec.*`, `__tests__/`, `test_*.py`, `*_test.py`, `*Test.java`, `*_spec.rb`, `spec/**`, `e2e/**`, `cypress/**`. When scanning a diff, apply this filter to the changed-file list; when scanning `all`, use it to find candidates in the first place.

If no test files are found in scope, say so and stop — don't scan production code.

### 2. Scan against the brittleness baseline

Read each target file and check it against the five categories below. Like `review`'s smell baseline, each is a judgement call, not a hard violation — a test can look like it matches a pattern and still be the right call for that codebase. Flag it anyway and let the user decide; don't silently suppress based on your own guess about intent.

- **Implementation over behavior** — the test asserts *how* the code works instead of *what it returns or does*: exact internal call counts/order, private method invocations, exact query strings, snapshots of internal structures rather than outputs. → Fix: assert on the observable output or effect instead. **Not this category:** asserting the arguments a unit passes across a boundary it doesn't own (the ids sent to the database, the payload sent to an API). That is the unit's behaviour. Never suggest dropping such an assertion. The same holds for a log call checked with `expect.objectContaining({ ...key fields })`. Only an assertion on the exact message text is brittle.
- **Fragile locators** — UI/DOM selectors tied to structure rather than meaning: positional XPath (`/html/body/div[2]/...`), `nth-child` chains, deep CSS descendant chains. → Fix: use semantic selectors — role, label, text, or a dedicated test attribute (e.g. `data-testid`).
- **Fixed waits** — hardcoded sleep/delay instead of waiting on a condition: `waitForTimeout(N)`, `sleep(N)`, `Thread.sleep(N)`, `time.sleep(N)`. → Fix: wait on the actual condition (element visible, request resolved, state changed) instead of a duration.
- **Hardcoded test data assumptions** — the test assumes specific data pre-exists in a shared fixture or database (a literal user ID, email, row) rather than creating and cleaning up its own. → Fix: have the test create its own isolated data (factory, fixture builder) and tear it down (transactional rollback or explicit cleanup).

- **Blind tests** — the test stays green if the code it covers is deleted or inverted. Look for:
  - Test data already in the order the code sorts into, or only one row where the code picks between several. The sort or filter is never exercised.
  - A negative assertion whose matcher can't match the thing it guards against (a regex or text that differs from the real label).
  - A page-wide query (`getByText`, `getAllBy…`) when several rows or items render. It can't tell which item got which value.
  - A fallback or empty-state assertion that also passes while loading, with no wait for the failure or result first.
  - An expected value built by the same constant, template or function the code uses (`expect(msg).toBe(COPY.conflict(names))`). Edit the template and the code and the test change together. Flag it unless the test also asserts the fact the spec cares about as a literal (the clinic name, the number). → Fix: add the literal check, e.g. `toContain("Botany")`.
  - An assertion on the value the test's own mock returns (the mock returns a fixed message, the test looks for that text). It checks plumbing only and can't catch wrong wording. Flag it when the test name promises more ("shows the clash, naming the clinics"). → Fix: name the test for the plumbing, use an arbitrary value (`"msg-1"`), and pin the real wording in a test of the code that produces it.
  - A mock that returns a shape the real dependency never returns (missing `id`, wrong type), so the code path that uses it isn't the one production runs.
  - A test that sets up two cases the code must each handle (one action completed and one archived), where either case alone makes it pass. Narrow the code to drop one case and the test stays green. → Fix: one test per case, each with only that case's data.
  - A bug fix with no test that sets up only the bug's conditions. A test that mixes the bug's conditions with a case that already worked passes on the old code. → Fix: add the test that fails on the old code alone.
  - A behaviour the diff adds (an option, a field on a second query, a second component variant) with no test at all.
  - A test that would still pass if every function it calls returned nothing.

  When the scope is a git ref, run `<skill-dir>/../review/gates.sh mutate --since <fixed-point>` before reading the tests (see [gates.md](../review/gates.md)). Each survivor it reports is a **High** blind-test finding: name the mutated line and the test file that should have caught it. Each uncovered site is the "no test at all" case. If it prints `gates: not installed` or `gates: build failed: <error>`, or the baseline tests fail, say which (with the error line) in the report and scan by reading alone.
  → Fix: change the data or the assertion so the test goes red when the line is removed, and say which line to delete to check it.

### 3. Rate confidence per finding

- **High** — an unambiguous instance: a literal `sleep`/`waitForTimeout` call, a positional XPath, a snapshot of an internal object graph, a blind test where you can name the line whose removal stays green.
- **Medium** — matches the pattern but plausibly intentional (e.g. asserting a mock was called once, which is sometimes exactly the right contract to test).
- **Low** — a judgement call that depends on context the scan can't see (e.g. a hardcoded ID that might be a documented seed-data convention for this repo).

Don't drop Low findings — report them with the confidence label so the user can triage.

### 4. Report

Markdown report, grouped by category, each finding sorted highest-confidence-first within its group:

```
## Implementation over behavior
- **[High]** `path/to/file.ts:42` — asserts the internal SQL string instead of the query result.
  Fix: assert on the returned rows/shape instead.

## Fragile locators
...
```

Close with a one-line summary: total findings per category, and the single most confident finding overall.

## What this skill does not do

- Doesn't touch **flaky** tests (nondeterministic failures on unchanged code) — that's a timing/isolation problem, not brittleness.
- Doesn't auto-fix anything — report only. Fixing is a separate, deliberate step.
- Doesn't do general correctness/security review — that's the host's code-review flow.
- Doesn't verify UI behavior via a live browser — see `ui-evidence` for that.
