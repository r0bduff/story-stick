# Story Stick workflow

How work moves from an idea to production, who does what, and which skill runs each part, on GitHub
Issues, a GitHub Project board and release branches. The file format is in `requirements.md`; the
rules every skill follows are in `rules.md`; this repo's settings are in `.claude/story-stick.json`.

**The short version:** you plan and approve. Every Ready card is built, reviewed and merged into the
open release branch by agents, and lands in UAT on its own (when the project has one). You test as
the release builds up, approve a release candidate, and merge the release PR. Production changes
only then.

## Branches

```mermaid
gitGraph
  commit id: "v1.3.0"
  branch release/1.4.0
  checkout release/1.4.0
  commit id: "set version → rc.1"
  branch story/EP-Checkout/ST-01
  commit id: "ST-01 work"
  checkout release/1.4.0
  merge story/EP-Checkout/ST-01 id: "rc.2 → UAT"
  branch req/checkout-answers
  commit id: "docs"
  checkout release/1.4.0
  merge req/checkout-answers id: "docs: no deploy"
  branch fix/DF-004
  commit id: "DF-004 fix"
  checkout release/1.4.0
  merge fix/DF-004 id: "rc.3 → UAT"
  checkout main
  merge release/1.4.0 id: "v1.4.0 live"
```

- **One open release at a time**, `release/<version>`, cut from the main branch by `cut-release`
  (which `plan` runs when needed). A patch release for a live defect may be open alongside it.
- **Story and fix branches** (`story/<EP>/<ST-NN>`, `fix/DF-NNN`) start from the release branch and
  merge back into it after review. **The review agent merges them.**
- **Requirement changes** go through `req/<slug>` PRs into the release branch, even when they plan a
  later release. Docs-only merges don't deploy.
- **Each code merge deploys UAT** as the next release candidate (`1.4.0-rc.N`), by the project's
  deploy workflow (`uat.deployWorkflow`): on its own when it runs on push (`uat.autoDeploy`), or
  `deploy-uat` presses its button. With `uat.mode` `none`, merged cards wait for the release.
- **Shipping:** you approve an rc, `ship-release` opens `release/<version>` → the main branch, you
  merge it, and the publish workflow (`production.workflow`) deploys.

## The board

```mermaid
flowchart TD
  B["Backlog<br/><i>plan / create-story / defect: agent drafts, you approve</i>"]:::agent
  R["Ready<br/><i>approved, release set, unblocked</i>"]:::neutral
  P["In progress<br/><i>build: claim, branch, code, PR</i>"]:::agent
  V["In review<br/><i>review: code + security, merge to release</i>"]:::agent
  U["In UAT<br/><i>you test the release candidate</i>"]:::you
  D["Done<br/><i>release live in production</i>"]:::neutral
  B --> R --> P --> V --> U --> D
  V -- "sent back" --> P
  U -- "problem → defect card" --> R
  classDef agent fill:#EEEDFE,stroke:#534AB7,color:#3C3489
  classDef you fill:#E1F5EE,stroke:#0F6E56,color:#085041
  classDef neutral fill:#F1EFE8,stroke:#5F5E5A,color:#444441
```

| Column | Meaning | Who moves it there |
|---|---|---|
| Backlog | Written, not approved to build | `plan`, `create-story`, `defect` |
| Ready | Approved and marked for a release | The owner (or `plan` / `create-story` with their yes) |
| In progress | An agent is building it | `build` (claim) |
| In review | PR open into the release branch | `build` |
| In UAT | Merged (and deployed to UAT as an rc) | `review` |
| Done | Its release is live | `ship-release finish` |

Column names come from `statuses` in `.claude/story-stick.json`; `setup` creates them.

**Questions** don't have a column: the agent comments on the card, adds the `question` label and
stops. You answer on the card and remove the label. Blocked cards show GitHub's Blocked icon.

**Fields:** Card type (Epic / Story / CR / Defect), Release (single select, e.g. `1.4.0`), Agent
(the lanes from the project rules: which folders a build may touch), Model (Sonnet / Opus: which
model builds it), Size (XS–XL), Claimed by (text: which agent session holds it). Epics are parent
cards.

Board settings (Project → Settings → Workflows): **Auto-add to project** with filter `is:issue`.
Leave **Item closed → Done** on. Leave **Pull request merged** off: story PRs merge into the release
branch long before they're live.

## Who starts what

| You run | It runs on its own |
|---|---|
| `setup` (once per repo) | — |
| `plan` (an epic or feature) | `cut-release` when it files Ready work and no release is open |
| `create-story`, `defect` | `update-requirements` to land the files; `file-issue` for the card |
| — | `build` → `review` for every Ready card: the loop (`.claude/scripts/run-loop.sh`) |
| `ship-release` (approve an rc, then merge the PR) | `ship-release finish` work: Released record, cards, branch cleanup |

Also there when you need them: `status`, `hotfix`, `revert-story`, `update-requirements`.

## The loop

`plan`, `create-story`, `defect` and `cut-release` start it when there's Ready work; starting it
again is harmless (running workers are left alone). It runs **workers**, each in its own worktree
under `.uat/loop/<worker>/`, so they never touch your checkout. Each step is a **fresh headless
Claude Code session** (`claude -p`):

- **`build-1` … `build-N`** (`loop.builders`, default 2) build in parallel: a sent-back card
  (In progress, no `Claimed by`) first, then the first **Ready** card (not blocked, no `question`
  label) that no other worker holds. `/build` runs on the card's **Model** field, at effort medium
  for an XS/S card, high otherwise.
- **`review`** (one) reviews every **In review** card, one at a time, so merges never race. It picks
  a tier per PR (below) and merges; each merge deploys UAT (on its own with `uat.autoDeploy`, otherwise `review` runs `deploy-uat`). It keeps waiting while
  builders run, and builds sent-back cards itself once they've stopped.

| Review tier | When | Model, effort | Depth |
|---|---|---|---|
| light | Size XS/S, diff only in `web/` or docs | sonnet, medium | ACs + reading the diff |
| standard | everything else | sonnet, medium | ACs + ponytail review |
| full | Opus card, L/XL, or API, config, workflows, deploy, `.claude/` touched | opus, high | ACs + ponytail review |

Every tier runs `security-check` when its triggers match, and relies on CI instead of rebuilding
locally. The smoke check and the deep whole-release review run once, in `ship-release`.

**Parallel work and blockers:** a card blocked by another card becomes buildable once the blocker is
merged. Only mark "blocked by" for a real code dependency (`create-story` step 2); two stories that
merely touch the same area build side by side, and review updates the branch on a conflict. A chain
A → B → C still builds one at a time.

A worker stops when nothing is left, when you run `stop`, or after 30 steps (`loop.maxSteps`). A card
whose step comes up twice in a row without progress is parked (`question` label and a comment) and
the worker carries on with other cards.

**Usage limit:** when a session hits Claude's limit, the loop waits until the reset time in the
message (15 minutes if it gives none) and picks up where it left off; `stop` still works while it
waits. If a build ends early (limit or crash) with its card still In progress and claimed by that
session, the loop releases the claim, so that card is the next one built.

```bash
bash .claude/scripts/run-loop.sh start    # all workers, in the background
bash .claude/scripts/run-loop.sh status   # which workers run, on which card; last lines of the log
bash .claude/scripts/run-loop.sh stop     # every worker stops after its current step
```

Moved a card to Ready by hand? Run `start` (or any of the four skills will). Logs: `.uat/loop/loop.log`
and one file per session beside it. Headless sessions can only use the tools in `loop.allowedTools`;
anything else is denied, so a denied tool shows up in that session's log: add it there if it's safe.

## Skill tree

Workflows are what you run (or the loop runs). Step skills are single-job pieces they share.

| Step skill | plan | create-story | defect | build | review | ship-release | hotfix | revert-story |
|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| `update-requirements` | ● | ● | ● | | | ● | | |
| `file-issue` | ● | ● | ● | | | | | |
| `cut-release` | ● | | | | | | ● | |
| `claim` | | | | ● | | | | |
| `branch` | | | | ● | | | | |
| `run-checks` | | | | ● | | ● | | ● |
| `open-pr` | | | | ● | | | | |
| `move-card` | | | | ● | ● | ● | | ● |
| `review-code` (ACs + `/ponytail-review`) | | | | | ● | | | |
| `security-check` (APIs, auth, config, deploy) | | | | | ● | ● | | |
| `deploy-uat` | | | | | | ● | | ● |
| `smoke-check` | | | | | | ● | | ● |
| `record-decision` (question label) | any workflow, whenever a question comes up | | | | | | | |

## A story's life

1. **Planned.** `plan` or `create-story` writes `EP-<Name>/ST-NN_<Name>.md` from the story template,
   shows it to you, lands it through a `req/` PR into the open release, and files its card.
2. **Started.** `build` claims the first Ready card in the open release (BUILD-ORDER breaks ties),
   branches `story/<EP>/<ST-NN>` off `release/<version>`.
3. **PR.** `build` follows the agent rules, fills the story's Implementation notes, opens the PR
   `<EP>/<ST-NN>: <title>` with `Card: #<n>`, and moves the card to In review.
4. **Reviewed and merged.** `review`, in a fresh session, checks the ACs, runs the code review its
   tier calls for and a security review when APIs, auth or config change, waits for CI and merges
   into the release branch. The merge deploys UAT as the next rc.
5. **Tested.** You try the "Verified when" checks in UAT on your phone and desktop (or ask the QA
   agent). A problem becomes a defect card in the same release, or `revert-story` pulls the story out.
6. **Shipped.** `ship-release` asks which rc you approve, writes the release notes and CHANGELOG,
   marks the REL record Approved and opens the release PR. You merge it; production deploys; the
   cards go to Done.

## Models

`setup`, `plan`, `create-story`, `defect` and `ship-release` set `model: opus` in frontmatter;
`cut-release`, `revert-story`, `hotfix`, `update-requirements`: sonnet; `status`: haiku. `build` and
`review` set no model or effort: the loop passes both (`build`: the card's **Model** field, effort by
Size; `review`: by tier, above), and a hand-started run uses your session's. A model or effort in a
skill's frontmatter overrides the session's, which is why those two leave it out. Step skills run on
the calling workflow's model. `review` runs in a fresh session,
not a forked subagent, because `security-check` starts subagents of its own.

## Getting started

1. **Install** into your repo (Linux, or Git Bash on Windows): `path/to/story-stick/install.sh .`
2. **Claude Code CLI** for the loop (the desktop app alone isn't enough): install it from
   https://claude.com/claude-code, sign in once with `claude`, and make sure it's on the PATH.
3. **Ponytail plugin** (optional, for `build` and `review-code`): in Claude Code,
   `/plugin marketplace add DietrichGebert/ponytail`, then `/plugin install ponytail@ponytail`.
   Without it, `build` follows the same rule from its own text and `review-code` falls back to the
   built-in `/code-review`.
4. **Run `/setup`** in Claude Code. It reads the repo, proposes `.claude/story-stick.json`, the
   project rules and `REVIEW.md`, and after your yes opens a PR with them and sets up the board
   columns, fields and the `question` label. Merge its PR.
5. **UAT access** (only with `uat.mode` `access`): set the variables named in `uat.env` in your
   user environment; the loop inherits them. Never commit them.
6. **Page screenshots** (optional, for `smoke-check`):
   `npm i -D playwright && npx playwright install chromium`.
7. `git remote set-head origin -a` once, so a hand-run `security-check` with no base can use `origin/HEAD`.
8. **Plan your first work:** `/plan <a feature>` or `/plan <requirements>/EP-<Name>/`. It files the
   cards, opens the first release and starts the loop.

The docs guard hook `install.sh` adds to `.claude/settings.json` is a `PreToolUse` hook running
`node "$CLAUDE_PROJECT_DIR/.claude/scripts/guard-docs.mjs"` on Edit, Write, MultiEdit and
NotebookEdit. If `install.sh` reported your settings file as invalid JSON, add it by hand.
