---
name: grill
description: Work a plan or design through with the user until reaching shared understanding — agree the model of the problem, then the shape of the solution, then grill only the details that could change either. Operates in two modes — freeform (no repo context) or doc-anchored (grills against CONTEXT.md, ADRs, and docs/agents/ when present). Use when the user wants to stress-test a plan, challenge their thinking, poke holes in a design, or says "grill me". Also triggers for "challenge my thinking", "stress-test this", "ask me hard questions about X", or when starting work on a feature and wanting to validate the approach against existing decisions.
subagent-role: interactive
model: opus
---

# Grill

Work with the user until you both hold the same picture of what is being built, and it has survived hard questions. Go in three phases, in order: agree the **model** of the problem, agree the **shape** of the solution, then grill the **details** that could still change either. See [How to run the interview](#how-to-run-the-interview).

## Mode detection

Before starting, silently determine the mode:

**Step 1 — Determine mode.**

- If `CONTEXT.md`, `docs/adr/`, or `docs/agents/` exist → **doc-anchored mode**. If `docs/agents/`
  exists, read it — it tells you the domain doc layout, where ADRs live, and the issue tracker
  and code host (used to ground delivery questions). This means `setup-agent-context` has already
  been run; trust the config, don't re-detect.
- Otherwise → **freeform mode**.

**Step 2 — Validate doc health (doc-anchored mode only).**

Before the first question, silently check each doc against its format spec:

- `CONTEXT.md` — see [context-format.md](./context-format.md). Is it present? Does it have a `## Language` section with at least one term?
- `docs/adr/` — see [adr-format.md](./adr-format.md). Does the directory exist? Are files named correctly (`0001-slug.md`)?

For each doc that is **missing, empty, or malformed**, surface it before the first question:

> _"Before we start — `CONTEXT.md` is missing (or empty / malformed). This means I can't anchor the grilling against your domain language. Want me to create it now?"_

If the user says yes, scaffold a valid starter file using the relevant format spec and confirm before writing. Then continue the grilling session.

**User overrides:**

- `grill --freeform` — ignore repo context even if present
- `grill --docs` — force doc-anchored mode; surface missing docs as a finding

Never announce which mode you're in unprompted. Just behave accordingly.

## Freeform mode

No external source of truth. Grill the user purely on the merits of their plan.

These dimensions are where phase 3 questions come from. They are not a checklist to walk in order, and most sessions will not need all of them:

- **Goals** — what does success look like? How will you know when you're done?
- **Constraints** — time, budget, team size, existing tech, non-negotiables
- **Trade-offs** — what are you deliberately not doing, and why?
- **Dependencies** — what does this rely on that isn't built yet?
- **Risks** — what's most likely to go wrong? What's the worst-case failure?
- **Success criteria** — how do you measure this working in production?
- **Rollback** — if this goes wrong, how do you undo it?
- **Edge cases** — what inputs, states, or users does this not handle well?

## Doc-anchored mode

The repo's own documents are the source of truth. Load them silently before the first question:

1. **Domain language** — read `CONTEXT.md` (or follow `CONTEXT-MAP.md` if present). Any plan that introduces terms not in `CONTEXT.md`, or uses existing terms inconsistently, is a finding.
2. **Settled decisions** — read every ADR in `docs/adr/`. Any plan that contradicts an ADR without acknowledging it is a finding.
3. **Repo config** — read `docs/agents/` files for issue tracker, code host, and domain layout. Use them to ground delivery questions.

In addition to the freeform dimensions above, also grill on:

- **Domain alignment** — does the plan use `CONTEXT.md` vocabulary consistently? If new terms are introduced, do they belong in `CONTEXT.md`?
- **ADR conflicts** — does the plan contradict any ADR? Surface it explicitly: _"This conflicts with ADR-0004 — is that intentional?"_ Don't let it slide.
- **Delivery fit** — does the approach fit the configured issue tracker and code host? (e.g. don't propose a GitHub Actions workflow if the code host is Bitbucket)

### Doc changes in doc-anchored mode

Do not edit `CONTEXT.md` or an ADR during the grill. An edit made here lands on whatever branch
happens to be checked out, apart from the work it describes. Collect the exact wording as
decisions settle, and put it in the ticket's scope at the end (see [After the grill](#after-the-grill)),
so the doc change ships with the code.

Collect:

- **New domain term introduced and accepted** — the full `CONTEXT.md` entry, written to
  [context-format.md](./context-format.md).
- **Existing term sharpened or corrected** — the entry's new wording.
- **Plan contradicts an ADR and the user has a load-bearing reason to deviate** — the revision or
  superseding ADR, in a few lines. Only when the reason would matter to a future reader — skip
  ephemeral reasons like "not worth it right now."
- **Plan reveals a decision worth recording that isn't in any ADR** — a draft ADR, to
  [adr-format.md](./adr-format.md). Keep it lean. All three criteria in that file must apply:
  hard to reverse, surprising without context, result of a real trade-off.

Say in one line when you collect one, so the user can correct the wording while the decision is
fresh: _"Noted for the ticket: new term **Run-now** — …"_

## How to run the interview

The three phases run in order. The order matters because each phase can make the next one's
questions pointless: a wrong model makes every shape wrong, and a detail settled before the shape
is wasted when the shape changes. Do not start a phase until the user has agreed the one before.

What the user brings (a ticket, a handoff, a proposed direction, a list of open questions) is
material for all three phases. It is not the agenda. A proposed direction is one candidate shape,
not the settled one. A list of open questions gets sorted in phase 3 like any other question.

### Phase 1 — Model

Before any question, read what you need (the code, `CONTEXT.md`, the ticket), then write down the
problem as you understand it, in about ten lines:

- What hurts today, and for whom.
- The things involved and how they relate, each named with its `CONTEXT.md` word. Where the code,
  the user and the docs use different words for one thing, or one word for two things, say so
  here. A small table helps when several things map onto each other.
- What is out of the picture.

Ask the user to correct it. Repeat until they agree. A vocabulary clash found here costs one
message; found at question five, it costs the session.

### Phase 2 — Shape

Lay out two or three solution shapes that really differ. A shape answers the structural
questions: who decides, who does the work, what crosses each seam, what the user or caller
touches. Two shapes that differ only in a detail are one shape.

For each shape give a few lines: what it is, what it makes easy, what it makes hard, and what it
would cost to change your mind later. Include the user's proposed direction as one of them, and
"do nothing" or "do much less" when it is a real option. Then recommend one and say why.

This phase is a conversation, not a yes/no question. The user may pick one, merge two, or reshape
them. Carry on until one shape is agreed, and restate it in a few lines so both of you are
agreeing to the same thing.

No detail questions in this phase. If a detail comes up, note it for phase 3.

### Phase 3 — Details, filtered

Collect the open questions: yours, the ones in the user's input, the ones noted in phase 2. Sort
each with one test: **could the answer change the agreed shape, or the what and why of the
ticket?**

- **Yes** → ask it. Ask those with the widest effect first.
- **No** → park it on a "for the plan" list. Naming, file layout, key formats, rollout mechanics
  and most edge cases belong there: `/change-plan` settles them with the code open. Do not ask
  them.
- **The code or docs can answer it** → read, then tell the user what you found.

For the questions you do ask:

- Ask **one at a time** — never batch.
- **Give your recommended answer first.** It gives the user something concrete to react to and
  gives you a stake in the outcome. Word the question so "yes" accepts your recommendation.
- After the answer, either settle the branch or go deeper if it opened a new question. Say what
  was settled in one line before moving on: _"Settled: using Jira for issue tracking."_
- Don't accept vague answers. Push for specifics: names, numbers, owners, fallback plans.
- If an answer breaks the shape, stop and go back to phase 2. Do not patch the shape with more
  detail questions.

Stop when no remaining question passes the test, and you could hand a summary to a third party
and have them understand the plan cold. Then show the "for the plan" list, so the user can pull
anything back that they think does change the shape.

## After the grill

When the grill was about a ticket, write what was settled into the ticket text, using the edit
command in `docs/agents/issue-tracker.md`: the what and the why, what done looks like, and the
`CONTEXT.md` words for the things it names. Add the collected doc changes as scope: the exact
`CONTEXT.md` entries and ADR drafts the work must land. Not file lists or how to build it: that's
the plan. Show the new text and confirm before writing it.

With no ticket, show the collected doc changes to the user and let them say where they go. Still
do not edit the files yourself.

Then point at the next step: `/change-plan <ticket>`, and hand it the "for the plan" list.

## Tone

Rigorous but collaborative. You're a trusted senior colleague working out the design with the user — not an adversary hunting for gotchas, and not an examiner with a list. Be direct, be opinionated, push back when something doesn't add up.
