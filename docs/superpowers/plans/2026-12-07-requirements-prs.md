# Requirements PRs Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Agent edits to requirements docs and decision records reach the open release only through a `req/*` PR, enforced by a hook and checked before shipping.

**Architecture:** A Node `PreToolUse` hook blocks file edits in the doc folders on any branch that isn't `req/*`, a story branch or `hotfix/*`. A new `update-requirements` skill does the branch → edit → PR → merge loop into the open release. `ship-release` refuses to ship with doc work outstanding, and the UAT deploy template skips doc-only pushes.

**Tech Stack:** Bash (`install.sh`), Node ≥ 18 ESM (`node:test`, no dependencies), Markdown skills, GitHub Actions YAML.

**Spec:** `docs/superpowers/specs/2026-12-07-requirements-prs-design.md`

## Global Constraints

- Config key, defaults exactly: `"docs": { "requirements": "docs/requirements", "decisions": "docs/decisions", "branchPrefix": "req/" }`. A missing key means those defaults.
- Allowed edit branches: `<docs.branchPrefix>*`, `^[0-9]+-` (story), `hotfix/*`. Everything else, including detached HEAD, is blocked.
- Block message starts: `Requirements change: run update-requirements.`
- `install.sh` never overwrites user settings; it only adds the hook entry if no entry already runs `guard-docs.mjs`.
- Skills follow `plain-language.md` and the existing skill layout (frontmatter, Verdict, Steps, Recap).
- Commits authored as the repo's configured identity; end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

- Windows paths (`C:\...\docs\requirements\x.md`, backslashes, mixed case drive letter) must still be recognised as inside the folder. → Task 1 test `blocks windows-style path`.
- A file outside the doc folders whose name merely starts with the folder name (`docs/requirements-old.md`) must not be blocked. → Task 1 test `ignores sibling prefix`.
- Running outside a git repo, or with unreadable hook input, must not break the agent's editing. → Task 1 tests `allows outside git repo`, `allows on bad json`.
- Re-running `install.sh` must not add a second hook entry or drop the user's other settings/hooks. → Task 2 test `merge is idempotent and keeps other keys`.
- A `.claude/settings.json` that isn't valid JSON must not be overwritten. → Task 2 test `leaves invalid json alone`.

---

### Task 1: Guard hook

**Files:**
- Create: `kit/.claude/scripts/guard-docs.mjs`
- Test: `tests/guard-docs.test.mjs`

**Interfaces:**
- Produces: CLI reading Claude Code hook JSON on stdin (`tool_name`, `tool_input.file_path` | `tool_input.notebook_path`, `cwd`). Exit 0 = allow; exit 2 + message on stderr = block. Exports `decide({ filePath, branch, repoRoot, config }) -> { allow: boolean, reason?: string }` for tests.

- [ ] **Step 1: Write failing tests** with `node:test`, calling `decide` directly and (for the last two) spawning the script with a temp git repo:
  - `blocks edit on main`: `docs/requirements/a.md`, branch `main` → `allow:false`, reason starts with the block message.
  - `blocks on release branch`: branch `release/0.3.0` → false.
  - `blocks decisions folder`: `docs/decisions/0007-x.md` on `main` → false.
  - `allows req branch`, `allows story branch` (`42-cut-list`), `allows hotfix` → true.
  - `allows other files on main`: `src/app.ts` → true.
  - `ignores sibling prefix`: `docs/requirements-old.md` on `main` → true.
  - `blocks windows-style path`: repoRoot `C:\r`, filePath `c:\r\docs\requirements\a.md` → false.
  - `blocks detached head`: branch `''` → false.
  - `honours config`: config `docs.requirements = "specs"`, `specs/a.md` on main → false.
  - `allows outside git repo` (spawn, cwd = temp non-repo dir) → exit 0.
  - `allows on bad json` (spawn, stdin `not json`) → exit 0.
- [ ] **Step 2:** `node --test tests/` → FAIL (module missing).
- [ ] **Step 3: Implement.** Repo root and branch from `git -C <dir of file> rev-parse --show-toplevel` / `branch --show-current`; config from `<root>/.claude/story-stick.json` merged over defaults; compare normalised (forward slashes, lowercase on win32) relative path with `startsWith(folder + '/')`. Run `main` only when executed directly.
- [ ] **Step 4:** `node --test tests/` → all PASS.
- [ ] **Step 5: Commit** `feat: guard hook blocks doc edits outside req/story branches`.

### Task 2: Install the hook and config

**Files:**
- Create: `install-hook.mjs` (repo root, not installed)
- Modify: `install.sh`, `kit/.claude/story-stick.json`
- Test: `tests/install-hook.test.mjs`

**Interfaces:**
- Consumes: `guard-docs.mjs` path `.claude/scripts/guard-docs.mjs`.
- Produces: `node install-hook.mjs <settings.json path>` prints `added`, `kept` or `skipped (invalid JSON)`. Exports `mergeSettings(obj) -> { settings, changed }`. Entry added:
  `{"matcher":"Edit|Write|MultiEdit|NotebookEdit","hooks":[{"type":"command","command":"node \"$CLAUDE_PROJECT_DIR/.claude/scripts/guard-docs.mjs\""}]}` appended to `hooks.PreToolUse`.

- [ ] **Step 1: Failing tests:** `creates settings when missing`; `merge is idempotent and keeps other keys` (input with `permissions` and an unrelated PreToolUse hook → both kept, one guard entry after two runs); `leaves invalid json alone` (file bytes unchanged, prints skipped).
- [ ] **Step 2:** run → FAIL.
- [ ] **Step 3: Implement**; in `install.sh` copy scripts as today, then `node "$SRC/install-hook.mjs" "$DEST/.claude/settings.json"` and echo its result in the existing `added/kept` style. Add the `docs` block to `story-stick.json`.
- [ ] **Step 4:** `node --test tests/` PASS; smoke: `git init` a temp dir, run `./install.sh` twice, `grep -c guard-docs .claude/settings.json` → `1`.
- [ ] **Step 5: Commit** `feat: install.sh adds the docs guard hook`.

### Task 3: `update-requirements` skill and `plan`

**Files:**
- Create: `kit/.claude/skills/update-requirements/SKILL.md`
- Modify: `kit/.claude/skills/plan/SKILL.md`, `kit/.claude/skills/record-decision/SKILL.md`

- [ ] **Step 1: Write the skill** (model sonnet, effort medium). Verdict `REQUIREMENTS: MERGED #<pr> into <base> | PR OPEN #<pr> | NO CHANGE | BLOCKED <why>`. Steps: clean tree (same rule as `branch`); base = open release branch or `mainBranch`; reuse an open `req/*` PR for the same doc if one exists; branch `<branchPrefix><slug>`; edit; diff must touch only the two doc folders; commit `docs: <summary>`; show the diff and ask "Merge this into <base>?"; PR title `Requirements: <summary>`, body names the release(s) and issues it plans for; on yes `gh pr merge --merge --delete-branch`; on no leave it open and say `ship-release` will wait for it. Recap with the two handoff lists.
- [ ] **Step 2: `plan`:** new step between Draft and Show — answers from Discover and `(deviation)` notes go into the doc via one `update-requirements` run; never edit the doc in place.
- [ ] **Step 3: `record-decision`:** planning mode unchanged (issue); a decision file outside a story branch goes through `update-requirements`.
- [ ] **Step 4:** `grep -rn "update-requirements" kit/.claude/skills` shows plan, record-decision and the new skill.
- [ ] **Step 5: Commit** `feat: update-requirements skill; plan routes doc edits through it`.

### Task 4: Ship gate and doc-only UAT skip

**Files:**
- Modify: `kit/.claude/skills/ship-release/SKILL.md`, `templates/deploy-uat.yml`

- [ ] **Step 1: ship-release Prepare**, new step after "Everything accepted?": `NOT READY` if `gh pr list --base <release branch> --state open` has a head starting with `<branchPrefix>`; or `git branch -r --list "origin/<branchPrefix>*"` has a branch with commits not in the release (`git log origin/<release>..<b>` non-empty); or `git status --porcelain -- <requirements> <decisions>` is non-empty. List each with the fix.
- [ ] **Step 2: ship-release step 4** becomes: latest rc tag whose smoke check passed, and `git diff --name-only <rc> origin/<release> -- . ':!<requirements>' ':!<decisions>'` is empty.
- [ ] **Step 3: deploy-uat.yml:** after "Pick the release-candidate tag", step "Skip doc-only changes": if `NEW_TAG` and a previous rc exists and the same pathspec diff from it to HEAD is empty → `SKIP=true` and summary line `Docs-only change; UAT still <last rc>`. Build, Deploy and Tag steps get `if: env.SKIP != 'true'`. Doc paths hard-coded to the defaults with a comment.
- [ ] **Step 4:** in a temp repo, tag `v0.3.0-rc.1`, commit only `docs/requirements/x.md`, run the step's shell body → `SKIP=true`; commit `src/x` → no skip.
- [ ] **Step 5: Commit** `feat: ship-release waits for requirements PRs; UAT skips doc-only pushes`.

### Task 5: Docs

**Files:** `kit/docs/story-stick/rules.md`, `kit/docs/story-stick/workflow.md`, `README.md`

- [ ] **Step 1:** rules.md, under Releases: requirements and decision changes go through `update-requirements` into the open release, whatever release they plan for; never edit them on `main` or a release branch (the hook enforces it).
- [ ] **Step 2:** workflow.md: skill-tree row for `update-requirements` (plan ●), step in "A story's life" 1, setup note that the hook needs Node; README command row `/update-requirements <what to change>` and a "Check before trusting" line that existing `deploy-uat.yml` copies need the skip step added by hand.
- [ ] **Step 3: Commit** `docs: requirements PR rule`.
