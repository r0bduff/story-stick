---
name: setup
model: opus
effort: high
description: "Workflow: configure Story Stick for this repository. Read the repo (stack, checks, CI, deploy workflows, existing docs), propose .claude/story-stick.json, the project rules and REVIEW.md, and after the owner's yes write them in one PR and set up the GitHub board columns, fields and question label."
---

**Human output.** Read `docs/story-stick/plain-language.md` once per run.

Arguments: $ARGUMENTS — optional answers given up front (e.g. "no UAT", "board 3").

Run once per repository, after `install.sh`. Safe to run again: it shows what would change and
keeps what's already set unless the owner says otherwise.

## Verdict

`SETUP: DONE (PR #<pr>, board <n>) | WAITING <what the owner must do> | BLOCKED <why>`

## Steps (stop at any failure and say why)

### 1. Prerequisites

Check each and list what's missing, with the command to fix it:
- `gh auth status` signed in, with the `project` scope (else `gh auth refresh -s project`).
- `git remote get-url origin` is a GitHub repo; `git status --porcelain` is empty.
- `node` and `python3` on the PATH (scripts and the docs guard hook).
- `claude` on the PATH (the loop runs the Claude Code CLI).
- Linux, or Git Bash on Windows (`uname -s`). Anything else: say the loop isn't supported there.

Missing `gh`, the scope or a clean tree → `BLOCKED`. The others → note them for the recap.

### 2. Read the repo

Nothing is written in this step.
- `gh repo view --json nameWithOwner,defaultBranchRef,owner` → `repo`, `mainBranch`, project owner.
- **Stack and checks:** `package.json` scripts (install, build, lint, test), `*.sln` / `*.csproj`,
  `pyproject.toml` / `requirements*.txt`, `go.mod`, `Cargo.toml`, `Makefile`, and the commands CI
  already runs (`.github/workflows/*.yml`, `run:` steps on pull requests). Propose `checks` in order
  install → build → lint → test, preferring CI's exact commands and quiet output flags.
- **Version:** where the version lives, and `release.versionCommand` to set it with `{version}`
  (e.g. `npm version {version} --no-git-tag-version --allow-same-version`); none found → empty, and
  releases are tags only. Existing tags give `tagPrefix` and the first version.
- **Deploys:** workflows with `workflow_dispatch` or a `push` trigger on `release/**` are UAT deploy
  candidates (`uat.autoDeploy` true when it triggers on push); workflows on the main branch, tags or
  releases are production candidates. Note any health endpoint the code serves.
- **UI:** a front end (HTML, a web framework, `web/` or `src/app`) → keep `viewports`; none → drop the
  phone size and say the smoke check is for UI.
- **Existing docs:** `docs/requirements` or another spec folder, `docs/adr`, `CLAUDE.md`,
  `CHANGELOG.md`, `REVIEW.md`. Use what exists; don't move it.
- **Lanes:** separate back-end and front-end folders → lanes `Back end`, `Front end` with the folders
  each owns; otherwise one lane, `All`.
- **Tools the checks need** in `loop.allowedTools` (e.g. `Bash(go:*)`, `Bash(cargo:*)`,
  `Bash(make:*)`, `Bash(pytest:*)`), next to the defaults.

### 3. Ask what the repo can't answer

At most four questions, each with your proposal:
1. **UAT:** `none` (a merged story waits for the release), `url` (a staging site), or `access` (a
   staging site behind Cloudflare Access). For `url`/`access`: its address and health path, and
   which workflow deploys it.
2. **Production:** its address and health path, and which workflow publishes it (or none).
3. **Board:** an existing GitHub project (`gh project list --owner <owner>`) or a new one.
4. Anything the stack left unclear (e.g. which of two test commands CI really uses).

### 4. Show the proposal and ask once

Show, in full:
- `.claude/story-stick.json`: the template with every value filled in from steps 2–3.
- **Project rules:** a `## Story Stick` section for `docs.projectRules` (default `CLAUDE.md`, created
  if missing): the lanes and the folders each owns, any layer rules the code follows, how tests are
  named and run, and a `### Security` subsection (what the project is, how it's hosted, what a
  security review should examine). Short: it's read by every build.
- `REVIEW.md`: three to six project rules a reviewer should flag, from the code's own conventions.
- **Board changes:** columns `Backlog, Ready, In progress, In review, In UAT, Done` (`In UAT` named
  `Merged` when UAT is `none`), fields `Card type`, `Release`, `Agent`, `Model`, `Size`,
  `Claimed by`, label `question`. On an existing board, list only what's missing, and say that
  replacing the Status options keeps cards only where the names match.

Ask: **"Set it up?"** The owner may edit anything. Nothing is written before yes.

### 5. Write the files (after yes)

Branch `chore/story-stick-setup` from the main branch; write the three files; commit; push;
`gh pr create --base <mainBranch> --title "Set up Story Stick"` with a plain body listing each file
and why. The owner merges it (it changes how agents work, so it's theirs to merge).

### 6. Set up the board

- **Project:** existing → its number. New → `gh project create --owner <owner> --title "<repo name>"`,
  then `gh project link <n> --owner <owner> --repo <repo>`.
- **Status options:** read the field (`gh project field-list <n> --owner <owner> --format json`).
  Missing columns → GraphQL `updateProjectV2Field` with `singleSelectOptions` listing every option
  in order, **passing the `id` of each option that already exists** so cards keep their column.
- **Fields** that don't exist yet: `gh project field-create <n> --owner <owner> --name "<name>"`
  with `--data-type SINGLE_SELECT --single-select-options "<a>,<b>"` (Card type: Epic,Story,CR,Defect;
  Release: the first version; Agent: the lanes; Model: Sonnet,Opus; Size: XS,S,M,L,XL) or
  `--data-type TEXT` (Claimed by). GitHub reserves the name `Type`; that's why it's `Card type`.
- **Label:** `gh label create question --repo <repo> --description "Waiting on the owner"` (exists → fine).
- `git remote set-head origin -a` (security-check compares against `origin/HEAD`).
- **Read back:** after the PR merges, `bash .claude/scripts/board.sh list backlog` runs without error.
  Before it merges, read the board with `gh project field-list` instead.

### 7. Recap

```text
Story Stick is set up for <repo>
- PR #<pr>: story-stick.json, project rules, REVIEW.md (waiting for your merge)
- Board <n>: <columns added>, <fields added>, label question
Steps you must do
1. Merge PR #<pr>.
2. <set the UAT variables named in uat.env | nothing for UAT>
3. <optional: install the ponytail plugin; install Playwright for page screenshots>
4. Run plan with your first feature or epic folder: it writes the stories, files the cards, opens
   the first release and starts the build/review loop.
```
