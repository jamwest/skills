# PR lifecycle: draft, force-push, ready, ticket status

Shared by `/implement`, `/fleet-command` and `/pr-description`. Skip all of it when
`CONTRIBUTING.md` says the repo is trunk-based with no PRs: commit to the base branch instead.

## Open a draft, without asking

As soon as a subtask's checks pass (full suite, lint, typecheck, and its review round), commit,
push and open a **draft** PR with **no reviewers**. Don't ask first: a draft notifies no one, and a
pushed branch is a backup.

- Branch and PR title follow `CONTRIBUTING.md`.
- PR base: the branch the subtask depends on when that hasn't merged yet (a stack), otherwise
  `CONTRIBUTING.md`'s base branch.
- Description: from `/pr-description`, which also captures the evidence.
- Use the code host's draft option from `docs/agents/code-host.md` and
  `.claude/agent-context/code-host.local.md`. GitHub: `gh pr create --draft`. Bitbucket's
  `atlassian-cli bb pr create` has no draft flag: create it through the API instead,
  `atlassian-cli bb api /2.0/repositories/<ws>/<repo>/pullrequests -X POST -d '{"title":…,"draft":true,"source":{"branch":{"name":…}},"destination":{"branch":{"name":…}},"description":…}'`.

## Force-push while it's a draft

While the PR is a draft, force-push our own branches freely with `git push --force-with-lease`,
to keep a readable commit history (fold fix-ups into the commit they fix, restack). Never plain
`--force`. Once the PR is marked ready, ask before any force-push: reviewers may have pulled it or
commented on lines.

Never force-push a branch someone else pushed to.

## Mark ready, after asking once

A PR is ready when all of these hold:

- The pipeline is green.
- Static analysis (Sonar, when the repo has it) shows 0 new issues.
- Evidence is attached, when the change has UI (the user attaches the PDF by hand).
- The questions file (`~/runs/<repo>/<ticket>.questions.md`) has no open entries.
- Every known defect has the user's decision.

When they hold, say the PR is ready, list the checks, and ask once: _"Mark PR <id> ready and add
reviewers?"_ On yes, flip it and add the reviewers named in `docs/agents/code-host.md` or
`.claude/agent-context/code-host.local.md` (else the repo's default reviewers). GitHub: `gh pr ready <id>` then `gh pr edit <id> --add-reviewer ...`.
Bitbucket: `atlassian-cli bb api -X put -d '{"draft":false}' /2.0/repositories/<ws>/<repo>/pullrequests/<id>`
then `atlassian-cli bb pr update <repo> <id> --reviewers <uuid>,...`.

If a check fails, say which, and don't ask.

Once the PR is ready, move the subtask to the in-review status (see *Ticket status*).

## After merge

When you see a subtask's PR merged (a PR state change in `/fleet-command`, or the user says so),
move the subtask to the done status. When every subtask of the parent is done, tell the user and
ask before moving the parent: it may still wait on a release or a product sign-off.

## Ticket status

Move the issue in the tracker when the work changes state:

| When | Issue | Target status |
| --- | --- | --- |
| `/implement` starts building (step 3 done) | the subtask, and its parent | in progress |
| `/fleet-command` dispatches its first subtask | the parent | in progress |
| PR marked ready (not when opened as a draft) | the subtask | in review |
| PR merged | the subtask | done |

The board's statuses in order, which status has each role, and the move command are in a board
file in `~/.claude/agent-context/` (for Jira: `~/.claude/agent-context/jira.md`). It is on this
machine, not in the repo, because one board can hold the work of several repos. Read it before
`docs/agents/issue-tracker.md`. Where the two disagree on statuses or moves, the board file wins.
If the board file is missing, skip this and say so.

- Move by the target status name, never by a hard-coded transition id.
- Never move an issue backwards. An issue already at or past the target stays where it is. An
  issue in a status off the line (such as Blocked) stays too: say so.
- If the move fails, or the workflow doesn't offer it from the current status, report it and carry
  on. Never stop the work over a status.
