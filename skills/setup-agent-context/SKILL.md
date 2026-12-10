---
name: setup-agent-context
description: Sets up an `## Agent skills` block in AGENTS.md/CLAUDE.md, `docs/agents/`, and `CONTRIBUTING.md` so skills know this repo's issue tracker (GitHub, Jira, or local markdown), code host (GitHub, Bitbucket, GitLab, etc.), workflow conventions (branch naming, commit format, merge strategy, PR title format), coding standards (style, lint, architectural patterns), and domain doc layout. Run before first use of `change-plan`, `implement`, `deepen`, `wayfinder`, or `fleet-command` — or if those skills appear to be missing context about the issue tracker, code host, or domain docs.
disable-model-invocation: true
subagent-role: interactive
model: sonnet
---

# Setup Agent Docs

Scaffold the per-repo configuration that the engineering skills assume:

- **Issue tracker** — where issues live (local markdown by default; GitHub Issues and Jira are also supported out of the box)
- **Code host** — where the repository lives and how to open PRs/MRs (detected from `git remote`)
- **Workflow conventions** — branch naming, commit message format, merge strategy, and PR title format (detected from config files and git history), captured in `CONTRIBUTING.md`
- **Coding standards** — style, lint rules, and architectural patterns (detected from linter/formatter config where they exist), also captured in `CONTRIBUTING.md`
- **Domain docs** — where `CONTEXT.md` and ADRs live, and the consumer rules for reading them

This is a prompt-driven skill, not a deterministic script. Explore, present what you found, confirm with the user, then write.

## Process

### 1. Explore

Look at the current repo to understand its starting state. Read whatever exists; don't assume:

- `git remote -v` and `.git/config` — is this a GitHub repo? Bitbucket repo? GitLab? Which host?
- `AGENTS.md` and `CLAUDE.md` at the repo root — does either exist? Is there already an `## Agent skills` section in either?
- `CONTRIBUTING.md` (and `.github/CONTRIBUTING.md`) at the repo root — does it already exist? Any existing content stays; new sections get appended, never overwritten.
- `.eslintrc*`, `.prettierrc*`, `.editorconfig`, and similar linter/formatter config — signals for the Coding standards section.
- `CONTEXT.md` and `CONTEXT-MAP.md` at the repo root
- `docs/adr/` and any `src/*/docs/adr/` directories
- `docs/agents/` — does this skill's prior output already exist?
- `.claude/agent-context/issue-tracker.local.md` and `.claude/agent-context/code-host.local.md` — this machine's commands for the tracker and host. Check `git check-ignore -q .claude/agent-context/issue-tracker.local.md` too.
- `~/.claude/agent-context/` — board files shared by every repo on this machine (for Jira: `jira.md`, with the board's statuses and when to move an issue)
- `.claude/scratch/` — sign that a local-markdown issue tracker convention is already in use

### 2. Present findings and ask

Summarise what's present and what's missing.

If `docs/agents/` is already set up and only this machine's `.local.md` files are missing (a new developer on the repo), skip the five sections. Ask how this machine reaches the tracker and host (see "This machine" below), then go to step 3 with just the local files.

Otherwise walk the user through the five decisions **one at a time** — present a section, get the user's answer, then move to the next. Don't dump them all at once.

Assume the user does not know what these terms mean. Each section starts with a short explainer (what it is, why these skills need it, what changes if they pick differently). Then show the choices and the default.

**Section A — Issue tracker.**

> Explainer: The "issue tracker" is where issues live for this repo. Skills like `fleet-command`, `change-plan`, and `wayfinder` read from and write to it — they need to know whether to call `gh issue create`, use Jira via `atlassian-cli`, write a markdown file under `.claude/scratch/`, or follow some other workflow you describe. Pick the place you actually track work for this repo.

Default posture: local markdown unless the user says otherwise. If a `git remote` points at GitHub and the user seems to be tracking work there, surface GitHub Issues as a suggestion. If a Jira domain is discoverable (from environment variables, a `.jira` config file, or the user mentions it), surface Jira as a suggestion. Always confirm before writing.

- **Local markdown** (default) — issues live as files under `.claude/scratch/<feature>/`, gitignored (good for solo projects or repos without a remote)
- **GitHub** — issues live in the repo's GitHub Issues (uses the `gh` CLI)
- **Jira** — issues live in a Jira Cloud project (uses `atlassian-cli`). If picked, also fill the template's site values: project key, board ID, story points field ID, and subtask type name — run the discovery commands in [issue-tracker-jira.local.md](./issue-tracker-jira.local.md) and confirm the results with the user. If `~/.claude/agent-context/jira.md` doesn't exist, offer to create it: the board's statuses in order, which one is in progress, in review and done, when to move an issue, and the move command. It is on this machine, not committed, and shared by every repo on the board. Skills read it to move ticket status. Don't put statuses in `docs/agents/issue-tracker.md`
- **Other** (Linear, Bitbucket Issues, etc.) — ask the user to describe the workflow in one paragraph; the skill will record it as freeform prose

**This machine.** For GitHub, Jira, or Other, also ask how this developer's machine reaches the tracker. Default to the CLI in the matching `.local.md` template. If they use something else (an MCP, a different CLI), write the local file from their description instead. Shared facts go in `docs/agents/issue-tracker.md`, which is committed. Commands go in `.claude/agent-context/issue-tracker.local.md`, which is not — tools differ from one developer's machine to the next.

**Section B — Code host.**

> Explainer: The "code host" is where the repository lives. This is separate from the issue tracker — it affects how skills open pull requests or merge requests, navigate branches, and fetch CI status. Skills like `review` and `fleet-command` need to know this to call the right CLI.

Detect from `git remote -v` and propose the match. If no remote is present or the host is ambiguous, ask.

- **GitHub** — code lives on GitHub or GitHub Enterprise (uses the `gh` CLI)
- **Bitbucket** — code lives on Bitbucket Cloud (uses `atlassian-cli bb`)
- **GitLab** — code lives on GitLab.com or a self-hosted instance (uses the `glab` CLI)
- **No remote / other** — ask the user to describe; the skill will record it as freeform prose

**This machine.** Same split as the tracker: ask how this machine reaches the host (default: the CLI in the matching `.local.md` template). Shared facts go in `docs/agents/code-host.md`, commands in `.claude/agent-context/code-host.local.md`.

**Section C — Workflow conventions.**

> Explainer: "Workflow conventions" are the team rules for branching, committing, and merging. Skills that create branches, write commits, or open pull requests read `CONTRIBUTING.md` to match your team's standards — so they don't open PRs with the wrong title format or name branches in a way that breaks your CI or review process. `CONTRIBUTING.md` is the canonical doc here, not a stub pointing elsewhere — humans get the same file skills read.

Detect first, then confirm, then fill gaps:

- Scan for `.commitlintrc`, `commitlint.config.js`, `commitlint.config.ts`, `.commitlintrc.json`, `.commitlintrc.yml`, and the `commitlint` key in `package.json` — these reveal the commit message format.
- Check `CONTRIBUTING.md` and `.github/CONTRIBUTING.md` for branch naming rules, PR conventions, or merge strategy guidance.
- Sample `git log --oneline -20` and `git branch -a` to infer patterns already in use (e.g. `feat/`, `fix/`, `username/description`).
- Present what you found as a proposed draft, then ask the user to confirm or correct each field.
- Merge strategy **always requires an explicit answer** — it's a code host setting, not stored in the filesystem. Propose squash-and-delete-branch as the default.

Capture all five fields as freeform prose (not a fixed enum):

- **Base branch** — the default PR target; detect from `git symbolic-ref refs/remotes/origin/HEAD` or assume `main`. Note any other long-lived branches (e.g. `develop`, `release/*`) but don't try to describe the full release flow — that's a fleet concern.
- **Branch naming** — e.g. `feat/<slug>`, `fix/<slug>`, `<username>/<description>`, or no convention
- **Commit message format** — e.g. Conventional Commits `<type>(<scope>): <description>`, gitmoji, or freeform. Also confirm whether ticket numbers belong in the commit message — the default is no (redundant with the branch name/PR), so only record a deviation if the user wants tickets repeated there.
- **Merge strategy** — squash / rebase / merge commit; note whether to delete the branch after merge
- **PR title format** — e.g. mirrors commit message format, `PROJ-1234 | <description>`, or freeform

**Section D — Coding standards.**

> Explainer: "Coding standards" are this repo's actual code-level conventions — style, lint rules, architectural patterns. Skills that write or review code (`implement`, `review`) read this to match how the codebase already works, and both are expected to offer updates to it as new patterns get established — it's a living doc, not a one-time snapshot. Also captured in `CONTRIBUTING.md`, in a section separate from workflow conventions.

Detect first, then confirm:

- Read linter/formatter config found in step 1 (ESLint, Prettier, `.editorconfig`) and summarise the concrete rules that would surprise someone unfamiliar with the codebase — not a dump of every rule the linter enforces.
- Check `CONTRIBUTING.md` (if it already existed) for any style/architecture guidance already written down.
- If nothing is discoverable, don't invent rules — record the section as empty and let `implement`/`review` fill it in over time as real patterns get established. An empty section is correct, not incomplete.

**Section E — Domain docs.**

> Explainer: Some skills (`deepen`, `implement`) read a `CONTEXT.md` file to learn the project's domain language, and `docs/adr/` for past architectural decisions. They need to know whether the repo has one global context or multiple (e.g. a monorepo with separate frontend/backend contexts) so they look in the right place.

Confirm the layout:

- **Single-context** — one `CONTEXT.md` + `docs/adr/` at the repo root. Most repos are this.
- **Multi-context** — `CONTEXT-MAP.md` at the root pointing to per-context `CONTEXT.md` files (typically a monorepo).

### 3. Confirm and edit

Show the user a draft of:

- The `## Agent skills` block to add to whichever of `CLAUDE.md` / `AGENTS.md` is being edited (see step 4 for selection rules)
- The contents of `docs/agents/issue-tracker.md`, `docs/agents/code-host.md`, and `docs/agents/domain.md`
- The contents of `.claude/agent-context/issue-tracker.local.md` and `.claude/agent-context/code-host.local.md` (not for a local-markdown tracker or a host with no remote)
- The `## Workflow` and `## Coding standards` sections to add to `CONTRIBUTING.md`

Let them edit before writing.

### 4. Write

**Pick the file to edit:**

- If `CLAUDE.md` exists, edit it.
- Else if `AGENTS.md` exists, edit it.
- If neither exists, ask the user which one to create — don't pick for them.

Never create `AGENTS.md` when `CLAUDE.md` already exists (or vice versa) — always edit the one that's already there.

If an `## Agent skills` block already exists in the chosen file, update its contents in-place rather than appending a duplicate. Don't overwrite user edits to the surrounding sections.

The block:

```markdown
## Agent skills

### Issue tracker

[one-line summary of where issues are tracked]. See `docs/agents/issue-tracker.md`.

### Code host

[one-line summary of code host — e.g. "GitHub" or "Bitbucket"]. See `docs/agents/code-host.md`.

### Workflow conventions

[one-line summary — e.g. "Conventional Commits, feat/* branches, squash merge"]. See `CONTRIBUTING.md`.

### Coding standards

[one-line summary, or "Not yet established" if the section came up empty]. See `CONTRIBUTING.md`.

### Domain docs

[one-line summary of layout — "single-context" or "multi-context"]. See `docs/agents/domain.md`.
```

**Pick the CONTRIBUTING.md path:**

- If `CONTRIBUTING.md` doesn't exist, create it with `## Workflow` and `## Coding standards` sections using [workflow.md](./workflow.md) and [coding-standards.md](./coding-standards.md) as templates. Open the file with a short human-first intro — what the doc covers and why a contributor should read it — before the sections. Mention that the agent skills follow the same conventions in one trailing sentence, not as the lead framing; a human reader should never feel like the primary audience is the tooling.
- If it already exists, append `## Workflow` and `## Coding standards` sections (or update them in-place if they're already there from a prior run) — never overwrite unrelated existing content, same rule as `AGENTS.md`/`CLAUDE.md` above.

Then write the remaining docs files using the seed templates in this skill folder as a starting point. Each tracker and host with a CLI has two templates: the shared facts, written to `docs/agents/`, and this machine's commands, written to `.claude/agent-context/<name>.local.md`.

| Choice | `docs/agents/` (committed) | `.claude/agent-context/` (local) |
| --- | --- | --- |
| GitHub issue tracker | [issue-tracker-github.md](./issue-tracker-github.md) | [issue-tracker-github.local.md](./issue-tracker-github.local.md) |
| Jira issue tracker | [issue-tracker-jira.md](./issue-tracker-jira.md) | [issue-tracker-jira.local.md](./issue-tracker-jira.local.md) |
| Local-markdown issue tracker | [issue-tracker-local.md](./issue-tracker-local.md) | none |
| GitHub code host | [code-host-github.md](./code-host-github.md) | [code-host-github.local.md](./code-host-github.local.md) |
| Bitbucket code host | [code-host-bitbucket.md](./code-host-bitbucket.md) | [code-host-bitbucket.local.md](./code-host-bitbucket.local.md) |
| GitLab code host | [code-host-gitlab.md](./code-host-gitlab.md) | [code-host-gitlab.local.md](./code-host-gitlab.local.md) |
| Domain docs | [domain.md](./domain.md) | none |

Keep tool names and commands out of the committed files. If the developer doesn't use the template's CLI, write the local file from their description.

For "other" issue trackers or code hosts, write both files from scratch using the user's description, with the same split and the same "How your machine talks to …" pointer section as the templates.

Before writing any `.local.md` file, check it will stay out of git: `git check-ignore -q .claude/agent-context/issue-tracker.local.md`. If it isn't ignored, add `.claude/agent-context/` to `.gitignore`. Don't put these files in `.claude/agents/` — Claude Code loads every `.md` there as a subagent definition.

### 5. Done

Tell the user the setup is complete and which engineering skills will now read from these files. Mention that other developers on the repo can run this skill to write just their own `.local.md` files. Mention they can edit `docs/agents/*.md`, `.claude/agent-context/*.local.md`, or `CONTRIBUTING.md` directly later — re-running this skill is only necessary if they want to switch issue trackers, change code host, change workflow conventions, or restart from scratch.
