---
name: pr-review
description: Review someone else's open pull request on the code host. Treat the user's stated concerns as claims to check against the code. Check reuse of shared packages, naming against the domain glossary, and duplication the PR puts off. Give make it work / make it right / make it fast verdicts. Draft Conventional Comments anchored to file and line, then post them only after the user approves. Use when the user says "review PR 123", "do a review on this PR", or names a PR with concerns to check. Not for your own branch before you push — that is /review.
subagent-role: reviewer
model: opus
argument-hint: "PR id or URL, then optional concerns as free text (e.g. '660 naming of form-cards; raw html vs @hcp/ui')"
---

# PR Review

Review a teammate's open PR the way a senior reviewer would. Start from the user's concerns, check each one against the code, add the checks below, and give a verdict in three phases: make it work, make it right, make it fast. Then draft comments for the host. Nothing is posted until the user approves.

Work alone in one context. Don't spawn subagents. The value comes from holding the user's concerns and the code together.

## Process

### 1. Fetch the PR

Read `docs/agents/code-host.md`. If the host is not Bitbucket, stop and tell the user that only Bitbucket is supported. Otherwise follow [host-bitbucket.md](./host-bitbucket.md) to get:

- the PR title, description, author, source and destination branches
- the existing comments (bot and human)
- the source branch, fetched locally, and the diff against the merge-base with the destination

Read the PR description closely. Note anything the author says they put off on purpose ("left alone to keep this PR additive", "worth extracting later"). Step 3 checks those.

### 1b. Set the review tier

Read `.claude/agent-context/critical-code.local.md`. It is gitignored, so in a worktree read it from the main checkout. If it is missing, skip this step and say so in one line in the summary.

Set the tier from that file, using the whole diff. Count changed lines and files without tests, fixtures and evals. Judge by what the code does, not only by the listed paths. For a critical tier, list the files and line ranges the user must read, and what to check in each. If the PR carries a risk that no area in the file covers, name it, so the user can add it to the list.

The tier only tells the user what to check themselves. It changes nothing that is posted: not the findings, their labels, the verdict, the draft comments or the recommended review status. Never mention it on the PR.

### 1c. Find unconfirmed product decisions

A product decision is a choice that changes what an end user sees, or what stops happening for them: what is included, the order, the wording, who can do it, when a message is sent.

Read `docs/agents/issue-tracker.md` and the `.claude/agent-context/issue-tracker.local.md` it points to. Fetch the PR's ticket, its parent, and any ticket either one names for the behaviour in this PR. Read the description, comments, creator and status of each. If there is no ticket, or it can't be read, say so in one line in the summary and skip this step.

List each choice of this kind in the diff, then look for where it was decided. Compare with the parent, not only the subtask: a subtask can state as settled what its parent leaves open. Report only these:

- **Still open:** the parent or a linked ticket marks it TBC or lists it as a question, and no later reply from someone else settles it. A comment that announces a default ("until then, we do X") is not an answer.
- **Only in the subtask:** the parent doesn't mention it. Say who created the subtask, and whether they also wrote the PR.
- **Only in the code:** no ticket mentions it.

Leave out a choice that follows an existing pattern in the app or a rule in `CONTEXT.md` or an ADR that was there before this PR. An entry the PR itself adds is not a confirmation. Reusing a pattern for a new kind of thing is still a choice, so report it: letting a patient end a medicine the way they end a walking goal is one. Put the choices most costly to reverse first, and show at most five. Give the count of the rest.

Say "no record of this being decided", never "this wasn't decided": chat and meetings can't be seen from here. Quote the ticket line that leaves it open.

Like the tier, this only tells the user what to check. It changes nothing that is posted, and is never mentioned on the PR unless the user asks for it.

### 2. Check the user's concerns

Split the free-text concerns into separate claims. For each one, find the evidence in the diff and the code around it, then mark it **confirmed**, **partly confirmed**, or **refuted**, with file:line. A concern can be refuted. Say so plainly when it is. Don't stretch weak evidence to agree with the user.

### 3. Run the standard checks

Run all of these, even when the user gave concerns:

- **Shared-package reuse.** For each new component, helper or style block, look in the repo's shared packages (the ones AGENTS.md lists) for an existing equivalent. If you find one, read its props or API before claiming it fits. Some shared components look similar but are tied to context the PR doesn't have, such as a form library. A raw element that copies the existing pattern next to it is consistent. Flag the shared pattern as a candidate to move into the package, not as a defect in this PR.
- **Naming.** Compare new names with `CONTEXT.md`: the terms it defines and its _Avoid_ lists, including entries the PR itself adds. Grep for names that already exist elsewhere in the repo (types, components, folders) that a new name would shadow or make ambiguous.
- **Deferred duplication.** For each refactor the PR description puts off, check whether the two copies are already in the diff. If they are, ask for the extraction now, as its own commit before the feature commit.
- **Look-back: would a refactor first have made this change easier?** For each existing module the PR bends to serve a new caller, ask whether a seam built first would have made the feature change smaller and cleaner. Signs:
  - a new `mode`/`variant`/boolean prop, or `if (mode === …)` branches, that switch off behaviour the new caller doesn't want
  - props or callbacks made optional (`onSaved?`) so a second caller can skip them
  - a child's state copied up to the parent through an effect (`onStateChange`), or a parent reaching in through `useImperativeHandle`
  - the component still building things the new caller never uses (a mutation, dialogs, a save bar)
  - new copies of a rule that already lives in another module

  When you find one, name the seam: what splits from what, and what each caller then composes. Ask for it as its own `refactor` commit before the feature commit, and mark it **blocking**. The point is to teach how to build for the next caller, not just to approve this one. Leave it non-blocking only when the module has exactly one caller and no second one is planned.
- **New case, old readers: is a reader that doesn't know about it safe?** Run this on every review. When the PR adds a new case of something that already exists (a state, kind, role, category, actor or channel), ask what a reader that doesn't know about it does. Apply item (m) of [change-checklist.md](../review/change-checklist.md). Grep the readers of the existing concept, and count how many the PR patches and how many it misses. Signs:
  - the same guard added in several places (`isNull(x)`, `!x`, `!== "new"`)
  - a sibling reader of the same status, kind or role without that guard
  - notes in the PR description about edge cases of the new case ("moving the date does not clear it")

  If any reader is missed, or the right behaviour depends on each reader remembering the guard, ask for a model where unaware readers are safe: a new status or enum value instead of a side field, an allowlist instead of a denylist, one shared check instead of one per reader. Name the guards it lets the author delete. Post one comment on the model, with the missed readers listed in it, not one comment per reader. Mark it **blocking** when a missed reader is in a critical area (step 1b, clinical safety, permissions or patient data), or when nothing builds on it yet. A new case is fine when every reader's default is already right.
- **Rethink the approach: is each fix a new rule for the same gap?** Run this on every review, and always on a re-review. A PR can pass each round of review and still be on the wrong approach, when every fix adds a rule for the case a reviewer found and the next round finds another. Look for these signs:
  - two or more fix commits on the same function since the last review (`git log -L` or `git log -- <file>` since the reviewed head)
  - review threads that go "resolved, but one gap remains", round after round
  - a list of known limits in the PR description that grows with each push
  - code that rebuilds information an earlier step threw away, such as searching the input for free text a model or caller wrote, when that step could have returned an id, a position or a structured field
  - code that reads meaning with patterns, such as negation, sentence ends or headings in free text
  - a new gap you can find with a few probes after several fix rounds

  When the first three signs show up together with either of the next two, stop judging the rules one by one. On a first review there are no fix rounds yet, so one sign is enough: two or more sibling paths that miss the same new rule. Treat that the same way. Ask who held the information first, and whether they could hand it over directly. Name the other approach: what produces the information, what code it lets the author delete, and what switching costs now compared with after merge or after a second PR builds on it. Give the evidence: the count of fix commits, and a probe that still fails. Mark it **blocking** when the gaps fail silently in a critical area (the critical areas from step 1b, or clinical safety, permissions or patient data), or when nothing that depends on it has shipped yet. Otherwise make it a non-blocking `thought`. A known limit that the PR description records does not exempt this check: a growing list of limits is one of the signs.
- **Brittle and useless tests.** For each test file the diff adds or changes, apply [/brittle-tests](../brittle-tests/SKILL.md) to the added tests. Flag a test that:
  - only restates a literal value the code or stylesheet already states (a CSS token, a colour, a radius, a class name, a copy string) with no behaviour behind it
  - asserts a call order, mock call count or internal function shape instead of what the user sees or what the function returns
  - would stay green if the behaviour it names were removed (ask: does deleting the guarded line turn it red?)
  - locks in an implementation detail that a refactor of the same behaviour would break

  Keep a test that guards a rule someone could delete by mistake (a `:empty` hide, an access check, a query filter). For each flagged test, name the behaviour it should check, or ask for it to be deleted. Mark it **non-blocking** unless the test is the only check of a security or data rule, in which case it's **blocking**. Put it under the non-blocking cap in step 3b. Deleting a useless test is a valid ask, so don't require a replacement.
- **Smell baseline.** Apply the smells in step 3 of [/review](../review/SKILL.md), and the three checks beside them (library checks, settings that repeat another, new domain terms), with its rules: the repo's own standards override, and each smell is a judgement call.
- **Repo standards.** Apply `CONTRIBUTING.md`'s coding standards and the memory or steering rules that cover this area (coverage allowlists, comment policy, package boundaries).
- **Code comments.** Read the Comments section of `CONTRIBUTING.md`. Then list every comment line the diff adds, including `/** */` doc comments on functions and types. Judge each one on its own:
  - **Keep** a comment that says something the code cannot: a domain rule, a constraint from outside the codebase, or a deliberate choice that someone would "simplify" and break.
  - **Remove** a comment that says again what the name, signature or return type already says. A doc comment that only puts the function name into a sentence is one of these.
  - When two comments are stacked on one declaration, judge each separately. Don't treat them as one block.

  Put all the removals in one comment, anchored on the first one, and list the others by function name and file.
- **Existing comments.** Don't repeat a point a bot or reviewer already made. If you have something to add, reply in their thread. If a commit seems to fix an existing comment, say whether you checked it. Don't post that you agree with a thread that is already settled ("confirms the bot on X"). Tell the user in the summary instead.
- **Already in the description.** Don't raise a point the PR description already records as a known defect, a step after deploy, or something left with a reason. Comment only when you disagree with the reason, and say why. The exception is a list of limits that keeps growing: see "Rethink the approach".

### 3b. Filter before drafting

First, group the findings by cause. When three or more findings share one cause (the same missed guard, the same model, the same lost information), replace them with one finding on the cause and list the symptoms in it. Ask what change to the cause would fix them all. If you can't name one, keep them separate.

Then drop a finding, or keep it for the user's summary only, when:

- **It asks for a test that cannot fail for the right reason.** Don't ask for a test that something is absent ("nothing adds a manifest link"), or for CSS-only behaviour a test runner cannot see (media queries, layout). Apply the rules in [/brittle-tests](../brittle-tests/SKILL.md). Ask for a test only when it would go red if the behaviour broke, and name that behaviour. When a test is missing because there is no harness, suggest moving the decision into a unit that has tests (see [/implement tests.md](../implement/tests.md)), not building a harness.
- **It can only be checked after deploy.** A check that needs a real browser or a deployed environment is not a finding against the PR. Check that the description or a named ticket records it as a step after deploy. Comment only if nothing does.
- **It is a list of what you didn't check.** Don't post a "not checked" or "not verified" section. It gives the author nothing to act on. A bug you suspect but couldn't prove, or a part where you're not sure how it works, becomes a `question` comment on the line. Give the scenario and ask the author to check it and fix it, or show proof that it works. Anything else you didn't check, leave out.
- **The author would decline it.** Sort each finding with [review-asks.md](./review-asks.md). Mark a comment **blocking** only when its class is Blocking. A non-blocking ask that the test there would decline goes in the summary, not on the PR.
- **Nothing goes wrong if it's ignored.** Each non-blocking comment says what goes wrong if the author ignores it. If you can't name it, drop the comment. Keep at most three non-blocking comments beyond the user's concerns. Put the rest in the summary for the user, not on the PR.

### 4. Summarise

Reply in this shape:

- **Review tier:** first line of the reply. The tier, the reason in one line, and for a critical tier the line ranges to read.
- **Unconfirmed product decisions:** from step 1c, straight after the tier. One line each: what the end user sees, its kind (still open, only in the subtask, only in the code), the ticket evidence, and who could confirm it when the ticket names them. If there are none, say so in one line.
- A short opening line on whether the user's concerns hold, then one paragraph on what the PR does and what it doesn't wire up yet.
- One subsection per concern: the verdict, then the evidence. Use a table when you compare "PR does" with "should use".
- **Make it work:** ✅, ⚠️ or ❌. Is the logic correct and tested? Is it reachable yet? Which external sign-offs are still open?
- **Make it right:** ✅ or ❌. A numbered list of design problems, worst first. Lead with any rethink-the-approach finding, then any look-back finding.
- **Make it fast:** n/a unless there is a stated performance requirement or an obvious hotspot. One line either way.
- **Verdict:** approve, approve with comments, or request changes, and the points it depends on.

### 5. Draft the comments

Write the drafts straight after the summary. Don't ask first. Follow [comment-format.md](./comment-format.md). Number each draft and give its anchor (path:line on the PR's source side). Put the top-level summary comment last. Start with a line naming the audience, e.g. "Written for: <author> and the other reviewers."

Then stop and wait. The user may approve, edit, drop or relabel comments.

### 6. Post

Post nothing until the user approves the drafts. Then, before posting, ask the user what to do with the PR's review status: approve, request changes, or just post the comments. Recommend the option that matches your verdict from step 4. Skip the question if the user already said.

Then post each comment with the command in [host-bitbucket.md](./host-bitbucket.md), using the wording the user approved. Set the review status the user chose, after the comments are posted. Report a table: number, anchor, label, and whether it posted, then the review status you set. Show any failure in full.
