# Story Stick workflow

How C1X work moves from an idea to production, who does what, and which skill runs each part.
It carries out C1X's own process (`docs/requirements/README.md`, `docs/requirements/releases/README.md`)
on GitHub Issues, a GitHub Project board and release branches, with ideas borrowed from DevStride's
delivery loop.

**The short version:** you plan and approve. Every Ready card is built, reviewed and merged into the
open release branch by agents, and lands in UAT on its own. You test as the release builds up, approve
a release candidate, and merge the release PR. Production changes only then.

## Branches

```mermaid
gitGraph
  commit id: "v0.2.0"
  branch release/0.3.0
  checkout release/0.3.0
  commit id: "set version → rc.1"
  branch story/EP-Tote-Wall/ST-01
  commit id: "ST-01 work"
  checkout release/0.3.0
  merge story/EP-Tote-Wall/ST-01 id: "rc.2 → UAT"
  branch req/tote-wall-answers
  commit id: "docs"
  checkout release/0.3.0
  merge req/tote-wall-answers id: "docs: no deploy"
  branch fix/DF-004
  commit id: "DF-004 fix"
  checkout release/0.3.0
  merge fix/DF-004 id: "rc.3 → UAT"
  checkout main
  merge release/0.3.0 id: "v0.3.0 live"
```

- **One open release at a time**, `release/<version>`, cut from `main` by `cut-release` (which `plan`
  runs when needed). A patch release for a live defect may be open alongside it.
- **Story and fix branches** (`story/<EP>/<ST-NN>`, `fix/DF-NNN`) start from the release branch and
  merge back into it after review. **The review agent merges them** (Robert, 2026-12-07).
- **Requirement changes** go through `req/<slug>` PRs into the release branch (Robert, 2026-12-07),
  even when they plan a later release. Docs-only merges don't deploy.
- **Each code merge deploys UAT** as the next release candidate (`0.3.0-rc.N`): automatically once
  CR-06 ships, by the Deploy to UAT button (pressed by `deploy-uat`) until then.
- **Shipping:** you approve an rc, `ship-release` opens `release/<version>` → `main`, you merge it,
  `publish.yml` tags `v<version>` and deploys.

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
| Ready | Approved and marked for a release | Robert (or `plan` / `create-story` with his yes) |
| In progress | An agent is building it | `build` (claim) |
| In review | PR open into the release branch | `build` |
| In UAT | Merged and deployed to UAT as an rc | CR-06's deploy workflow (`review` until CR-06 ships) |
| Done | Its release is live | CR-06's publish workflow (`ship-release finish` until then) |

**Questions** don't have a column: the agent comments on the card, adds the `question` label and
stops. You answer on the card and remove the label. Blocked cards show GitHub's Blocked icon.

**Fields:** Card type (Epic / Story / CR / Defect), Release (single select, e.g. `0.3.0`), Agent
(Back end / Front end: which folders a build may touch), Model (Sonnet / Opus: which model builds
it), Size (XS–XL), Claimed by (text: which agent session holds it). Epics are parent cards.

Board settings (Project → Settings → Workflows): **Auto-add to project** with filter `is:issue`.
Leave **Item closed → Done** on. Leave **Pull request merged** off: story PRs merge into the release
branch long before they're live.

## Who starts what

| You run | It runs on its own |
|---|---|
| `plan` (an epic or feature) | `cut-release` when it files Ready work and no release is open |
| `create-story`, `defect` | `update-requirements` to land the files; `file-issue` for the card |
| — | `build` → `review` for every Ready card: the loop (`.claude/scripts/run-loop.sh`) |
| `ship-release` (approve an rc, then merge the PR) | `ship-release finish` work: Released record, cards, branch cleanup |

Also there when you need them: `status`, `hotfix`, `revert-story`, `update-requirements`.

## The loop

`plan`, `create-story`, `defect` and `cut-release` start it when there's Ready work; one runs at a
time, so starting it again is harmless. Each step is a **fresh headless Claude Code session**
(`claude -p`) in the loop's own worktree (`.uat/loop/worktree`), so it never touches your checkout:

1. A card **In review** (no `question` label) → `/review` on opus.
2. A card **In progress** with no `Claimed by` (review sent it back) → `/build <n>`.
3. The first **Ready** card (not blocked, no `question` label) → `/build <n>`.

`/build` runs on the card's **Model** field (Sonnet or Opus). After each step it looks again, so a
story goes build → review → UAT, then the next one starts. It stops when nothing is left, when you
run `stop`, after 30 steps (`loop.maxSteps`), or when the same step on the same card comes up twice
in a row (no progress: check that card and its log).

**Usage limit:** when a session hits Claude's limit, the loop waits until the reset time in the
message (15 minutes if it gives none) and picks up where it left off; `stop` still works while it
waits. If a build ends early (limit or crash) with its card still In progress and claimed by that
session, the loop releases the claim, so that card is the next one built.

```bash
bash .claude/scripts/run-loop.sh start    # in the background
bash .claude/scripts/run-loop.sh status   # running? last lines of the log
bash .claude/scripts/run-loop.sh stop     # stop after the current step
```

Moved a card to Ready by hand? Run `start` (or any of the four skills will). Logs: `.uat/loop/loop.log`
and one file per session beside it. Headless sessions can only use the tools in `loop.allowedTools`
(`.claude/story-stick.json`); anything else is denied, so a denied tool shows up in that session's
log: add it there if it's safe.

## Skill tree

Workflows are what you run (or the loop runs). Step skills are single-job pieces they share.

| Step skill | plan | create-story | defect | build | review | ship-release | hotfix | revert-story |
|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| `update-requirements` | ● | ● | ● | | | ● | | |
| `file-issue` | ● | ● | ● | | | | | |
| `cut-release` | ● | | | | | | ● | |
| `claim` | | | | ● | | | | |
| `branch` | | | | ● | | | | |
| `run-checks` | | | | ● | ● | ● | | ● |
| `open-pr` | | | | ● | | | | |
| `move-card` | | | | ● | ● | ● | | ● |
| `review-code` (ACs + `/ponytail-review`) | | | | | ● | | | |
| `security-check` (APIs, auth, config, deploy) | | | | | ● | | | |
| `deploy-uat` | | | | | ● | ● | | ● |
| `smoke-check` | | | | | ● | ● | | ● |
| `record-decision` (question label) | any workflow, whenever a question comes up | | | | | | | |

## A story's life

1. **Planned.** `plan` or `create-story` writes `EP-<Name>/ST-NN_<Name>.md` with C1X's template,
   shows it to you, lands it through a `req/` PR into the open release, and files its card.
2. **Started.** `build` claims the first Ready card in the open release (BUILD-ORDER breaks ties),
   branches `story/<EP>/<ST-NN>` off `release/<version>`.
3. **PR.** `build` follows C1X's agent rules, fills the story's Implementation notes, opens the PR
   `<EP>/<ST-NN>: <title>` with `Card: #<n>`, and moves the card to In review.
4. **Reviewed and merged.** `review`, in a fresh session, checks the ACs, runs Claude Code's built-in
   code review and a security review when APIs, auth or config change, merges into the release
   branch, confirms UAT serves the new rc and runs the UAT checks.
5. **Tested.** You try the "Verified when" checks in UAT on your phone and desktop (or ask the QA
   agent). A problem becomes a defect card in the same release, or `revert-story` pulls the story out.
6. **Shipped.** `ship-release` asks which rc you approve, writes the release notes and CHANGELOG,
   marks the REL record Approved and opens the release PR. You merge it; production deploys; the
   cards go to Done.

## Models

Workflows set their model in frontmatter: `plan`, `create-story`, `defect`, `review`: opus;
`build`, `cut-release`, `ship-release`, `revert-story`, `hotfix`, `update-requirements`: sonnet;
`status`: haiku. A card's **Model** field overrides `build`'s model for that card (the loop starts
each build on it). Step skills run on the calling workflow's model. `review` runs in a fresh session,
not a forked subagent, because `security-check` starts subagents of its own.

## One-time setup

1. `gh auth refresh -s project` so `gh` can edit the board.
2. Board (project 1): add the **In UAT** column between In review and Done; add fields **Card type**
   (single select: Epic, Story, CR, Defect), **Release** (single select: one option per version, e.g.
   0.3.0, 0.4.0), **Agent** (single select: Back end, Front end), **Model** (single select: Sonnet,
   Opus), **Claimed by** (text). Size exists (XS–XL).
3. Repo label `question`: `gh label create question --repo r0bduff/c1x --description "Waiting on Robert"`.
4. Check `.claude/story-stick.json` matches the board's exact names.
5. UAT access for agents: set `C1X_UAT_URL`, `C1X_UAT_CF_ACCESS_CLIENT_ID`,
   `C1X_UAT_CF_ACCESS_CLIENT_SECRET` as in C1X's `docs/qa/README.md`.
6. **Claude Code CLI** for the loop (the desktop app alone isn't enough): install it from
   https://claude.com/claude-code (Windows: the PowerShell installer), sign in once with `claude`,
   then open a new terminal so it's on the PATH. The loop runs under Git Bash and inherits your user
   environment, including the `C1X_UAT_*` variables from step 5.
7. **Ponytail plugin** (for `build` and `review-code`): in Claude Code, `/plugin marketplace add
   DietrichGebert/ponytail`, then `/plugin install ponytail@ponytail`. It's installed for your whole
   PC, so the loop's sessions get it too. Leave its level at `full`. Without it, `build` follows the
   same rule from its own text and `review-code` falls back to the built-in `/code-review`.
8. `npm i -D playwright && npx playwright install chromium` for the page screenshots in `smoke-check`.
   Node also runs the docs guard hook `install.sh` adds to `.claude/settings.json` (a `PreToolUse`
   hook running `node "$CLAUDE_PROJECT_DIR/.claude/scripts/guard-docs.mjs"` on Edit, Write, MultiEdit
   and NotebookEdit). If `install.sh` reported your settings file as invalid JSON, add it by hand.
9. `git remote set-head origin -a` once, so `security-check` can compare against `origin/HEAD`.
10. Land the kit and the C1X doc changes listed in the Story Stick README through a PR into the open
   release (or `main` if none is open). `review-code` has `/ponytail-review` apply `REVIEW.md`.
11. **Cards for existing stories.** C1X's stories exist as files but have no cards yet. Run
   `plan docs/requirements/EP-<Name>/` for each epic in the next releases (0.3.0: EP-Tote-Wall,
   EP-Model-Viewer, EP-Release-Pipeline CR-06, EP-Plan-Engine CR-09). It proposes the cards from
   the files and their `epic.md` tables, files them after your yes, and opens release 0.3.0.
