---
name: pr-rework
description: Work through the review comments on your own open pull request. Checks each reviewer claim against the code, sorts every open thread (blocking, take it, decline, follow-up ticket, nit) using the shared review-asks table, and finds every doc, comment, test name and PR description line that states the behaviour a fix changes. Pauses once for the user to approve the triage, then fixes red-first, runs one /review and /brittle-tests round when non-test code changed, pushes, and replies on each thread with the commit and the test that pins it. Use when the user says "fix up PR 123", "address the review comments", "rework my PR", or their PR has changes requested. Not for reviewing someone else's PR — that is /pr-review.
subagent-role: worker
model: opus
argument-hint: "PR id or URL"
---

# PR Rework

Answer the review on the user's own PR without churn. Churn has two causes, and this skill guards against both. A fix breaks something new: the checks and review round in step 6 catch it. A fix leaves an old statement behind (a doc line, a code comment, a test name, the PR description): the ripple list in step 4 catches it.

## Process

### 1. Fetch the PR and its open threads

Read `docs/agents/code-host.md`, then use the fetch commands in [/pr-review host-bitbucket.md](../pr-review/host-bitbucket.md). The typed `pr comments` command drops thread state, so also read `bb api "/2.0/repositories/<workspace>/<repo>/pullrequests/<id>/comments?pagelen=100"` (and later pages). It gives `resolution` and `deleted`.

A thread is **open** when it is not resolved or deleted, and the PR author has not replied after the latest reviewer comment in it. Bot replies that start "Fixed:" or "Withdrawn:" close their thread. Read the reviewers' top-level summary comments too: they often list the blocking items and the order to do them in.

Work in the PR branch's worktree. Fetch first. If the local branch and `origin` differ, read both before you start: the local one may hold newer work that was never pushed.

### 2. Check each claim

For each open thread, read the whole comment, then the code, doc or line it cites. Mark the claim:

- **confirmed**: the code does what the comment says. For a bug, prove it with a test that fails now (keep that test for step 5).
- **refuted**: the code does not do that. Note the evidence (file:line, a test, a command you ran).
- **misread risk**: the comment cites a doc or PR line as support, not as a defect. For example, "The PR description says the same" can mean the description agrees with the reviewer. Read which side the citation is on before you plan a change to it.

### 3. Sort each thread

Sort each thread with [review-asks.md](../pr-review/review-asks.md): blocking, take it, decline, follow-up ticket or nit. Answer its three questions for every thread that is not blocking, before you pick the class. A confirmed claim still has to be worth fixing. A refuted claim is not a class. It gets a reply with the evidence. When two reviewers ask for the same thing, sort it once and reply on both threads.

Before you plan a fix, check whether it would be a new rule for the same gap. Run `git log` on the function the fix touches. If this PR already has two or more fix commits on it from earlier review rounds, and this fix adds another special case, don't plan a third rule yet. Ask who held the information first, and whether they could hand it over directly (an id, a position, a structured field from the model or caller), so the rules can be deleted. Put that option in the triage next to the rule-by-rule fix, with what each costs, and let the user choose in step 5. Do the same when the fix would add a line to a list of known limits in the PR description.

### 4. List the ripple of each fix

For each fix, list every place that states the behaviour or name it changes, so they all change in the same commit:

- grep the identifiers the fix touches, and the old wording, across `docs/`, `CONTEXT.md`, the ADRs, code comments and test names
- the PR description (fetched in step 1)
- other open PRs stacked on this branch, when the fix changes something they use

Put the ripple sites in the triage. A site that already says the new thing is not a ripple site.

### 5. Show the triage and wait

Show one table: number, reviewer, anchor, claim (confirmed / refuted / misread risk), class, why it is worth it, planned action, ripple sites. "Why it is worth it" is one line: what goes wrong without the fix, and who would notice. If you can't write a strong line, the thread is a decline. Under the table, draft each decline reply in full, following review-asks.md. Then stop and wait for the user to say go, or to change a call.

### 6. Fix, then review

For each fix:

- A behaviour fix starts with the test from step 2 that fails on the old code. Then fix the code.
- Update every ripple site in the same commit.
- One commit per concern, in the format `CONTRIBUTING.md` gives. Don't rewrite commits that are already pushed unless the PR is a draft.

Run the repo's checks (lint, typecheck, tests, docs check). When the rework changed only tests, docs or comments, stop there: prove each new test fails when the line it pins is broken, and say in the report that you skipped the review round. When it changed any other file, run `/review` and `/brittle-tests` against the head the rework started from, without asking. Fix what they find. Run a second round only if the first found a bug or a wrong plan answer. Check that no fix brought back a point an earlier thread raised.

### 7. Push and reply

Push. Stop any older pipelines still running on the branch. Check the PR has no open Sonar issues (`/review` step 4b).

Reply on each open thread with the reply command in host-bitbucket.md:

- **Fixed:** "Fixed in `<sha>`:" then what changed and the test that would go red without it.
- **Refuted:** the evidence from step 2.
- **Decline:** the reply the user approved in step 5.
- **Follow-up ticket:** the ticket key and one line on its scope.
- **Nit ignored:** no reply.

Then reply on each reviewer's summary comment with one line per item. Write in short sentences with no idioms. Don't resolve threads: the reviewer resolves them. Don't change the review status.

If a ripple site is in the PR description, update the description with the same change.

### 8. Report

Report: threads answered by class, commits pushed, the review round's findings and what you did about each, the pipeline state, and anything left for the user (a decline they may want to reword, a reviewer to re-request).
