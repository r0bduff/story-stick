# Align Story Stick with C1X Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Every kit skill reads and writes C1X's real requirement files, board, branches and release artifacts, with the review agent merging into the release.

**Architecture:** Config carries C1X's names and paths; `board.sh` and `guard-docs.mjs` stay generic; skills are rewritten around C1X's story files (the spec), card links, `question` label, REL records and its own UAT/publish workflows. Kit pieces that duplicate C1X workflows are removed.

**Tech Stack:** Markdown skills, Bash (`board.sh`, `install.sh`), Node ESM (`guard-docs.mjs`, `node:test`).

**Spec:** `docs/superpowers/specs/2026-12-07-align-with-c1x-design.md`

## Global Constraints

- Board status names exactly: `Backlog`, `Ready`, `In progress`, `In review`, `In UAT`, `Done`. Keys: `backlog`, `ready`, `inProgress`, `inReview`, `uat`, `done`. No Accepted, no Needs Robert.
- Fields: `Card type` (Epic / Story / CR / Defect), `Release` (single select), `Agent` (Back end / Front end), `Model` (Sonnet / Opus), `Size` (XS–XL), `Claimed by` (text).
- Branches: `story/<EP-Name>/<ST-NN>` (stories and CRs), `fix/DF-NNN`, `req/<slug>`, `qa/REL-<version>`, `release/<version>`.
- PR title `<EP-Name>/<ST-NN>: <title>` (defects `DF-NNN: <title>`); body line `Card: #<n>`. No `Closes` lines in story PRs.
- UAT `https://c1x-uat.duffhome.net`, production `https://c1x.duffhome.net`, health `/api/v1/health`. Access env vars `C1X_UAT_URL`, `C1X_UAT_CF_ACCESS_CLIENT_ID`, `C1X_UAT_CF_ACCESS_CLIENT_SECRET`; never printed.
- UAT smoke: `C1X_EXPECTED_VERSION=<version>-rc.<n> dotnet test tests/Plans.Uat.Tests`.
- Viewports: phone 375×812 (touch), desktop 1280×800.
- CR-06 marker: `.github/board.json` exists on the release branch → workflows move cards to In UAT/Done; skills don't.
- Guarded folders: `docs/requirements`, `docs/adr`. Edit branches: `req/`, `story/`, `fix/`, `qa/`.

## Review Focus

- A card whose body has no link to a requirement file: build must stop with a question, not guess the spec. → Task 3 skill text (claim/branch step).
- Two agents claiming the same card: second must see `Claimed by` set and back off. → Task 3 claim step 5 (re-read).
- A release branch whose head is newer than the last rc (doc-only merges): ship-release must accept it only if the diff since the rc is docs-only, matching RP-D10 (`docs/`, `prototypes/`, `*.md`). → Task 4 ship step.
- Guard on a `qa/REL-0.3.0` branch editing `docs/requirements/releases/REL-0.3.0.md`: allowed. On `release/0.3.0`: blocked. → Task 1 tests.
- `deploy-uat` before CR-06 (no push trigger): must press the button, not wait forever. → Task 3 deploy-uat step.

---

### Task 1: Config, board script, guard

**Files:** `kit/.claude/story-stick.json`, `kit/.claude/scripts/board.sh`, `kit/.claude/scripts/guard-docs.mjs`, `tests/guard-docs.test.mjs`, delete `templates/deploy-uat.yml`.

**Interfaces:**
- Produces: config keys `statuses.*` (Global Constraints), `fields.{type,size,agent,model,release,claim}`, `docs.{requirements,decisions,editBranches}`, `uat.{url,health,smokeCommand}`, `production.{url,health,workflow}`, `cr06Marker`, `viewports`. `guard-docs.decide()` reads `docs.editBranches` (default `["req/","story/","fix/","qa/"]`).

- [ ] Step 1: Update tests: replace `allows story branch` (`42-cut-list`) with `story/EP-Tote-Wall/ST-02`; add `allows fix branch` (`fix/DF-003`), `allows qa branch` editing `docs/requirements/releases/REL-0.3.0.md`, `blocks adr on release branch` (`docs/adr/0013-x.md` on `release/0.3.0`), `blocks old numeric story branch` (`42-x` → false). Run → new ones FAIL.
- [ ] Step 2: `decide` uses `docs.editBranches` prefixes; default decisions folder `docs/adr`. Run → PASS.
- [ ] Step 3: Config with C1X values; `board.sh` `ready` also skips cards with label `question`; comment header updated. Delete deploy template; install.sh drops its `keep` line.
- [ ] Step 4: `node --test tests/` all pass; `bash -n kit/.claude/scripts/board.sh`.
- [ ] Step 5: Commit `feat: C1X config, guard branches and board names`.

### Task 2: Requirements-writing skills

**Files:** `create-story`, `plan`, `defect`, `file-issue`, `record-decision` (→ asks via `question` label), `update-requirements` SKILL.md files.

- [ ] Step 1: `create-story` writes `EP-<Name>/ST-NN_<Name>.md` or `CR-NN_…` from C1X's story template (README "Story template"), numbering from existing files; front-end stories must say phone behaviour; then a card via `file-issue`. Files go in through `update-requirements` (one PR) before the card is filed.
- [ ] Step 2: `plan`: epic folder (`epic.md`, `decisions.md`, stories), `BUILD-ORDER.md` line when a new epic; fields Type/Release/Agent/Model/Size per story; if no release is open for the first version it files Ready work for → `cut-release <version>`.
- [ ] Step 3: `defect`: `defects/DF-NNN_<Name>.md` from the defect template (found-in build from health), card Type Defect in the open release (UAT) or patch release (live → `hotfix`).
- [ ] Step 4: `file-issue`: body = summary + link to the file on the release branch; sets the fields; parent and blocked-by.
- [ ] Step 5: `record-decision` → comment, `question` label, stop; card stays; answered decisions go into `decisions.md`/ADR via `update-requirements`. `update-requirements` guards `docs/requirements` + `docs/adr`.
- [ ] Step 6: `grep -rn "Needs Robert\|needsRobert\|accepted\|docs/decisions" kit/.claude/skills` → no hits in these files.
- [ ] Step 7: Commit `feat: requirement skills write C1X story, CR and defect files`.

### Task 3: Build and review path

**Files:** `claim`, `branch`, `build`, `open-pr`, `move-card`, `review`, `review-code`, `deploy-uat`, `smoke-check`, `run-checks` (unchanged unless needed); delete `update-issue`.

- [ ] Step 1: `claim`: Ready cards in the open release without `question` label; `Claimed by` field for the session; Agent field is the lane; card must link a requirement file else question + stop.
- [ ] Step 2: `branch`: `story/<EP>/<ST-NN>` or `fix/DF-NNN` from the linked file, off `release/<version>`.
- [ ] Step 3: `build`: C1X agent rules 1–10 (read set, AC-named tests, Agent lane folders, phone-first, lean), fills the story's `## Implementation notes`; reports if session model ≠ card Model.
- [ ] Step 4: `open-pr`: title/body per Global Constraints, ACs with proof, screenshots both sizes for front end.
- [ ] Step 5: `move-card`: table for the six columns; agents never set Done; In UAT only by `review` and only without the CR-06 marker.
- [ ] Step 6: `review`/`review-code`: ACs from the story file; merge `--squash --delete-branch` into the release; `deploy-uat` (push-triggered run if `deploy-uat.yml` has `push:`, else `gh workflow run deploy-uat.yml --ref release/<v>`), wait for health to report the new rc (≤10 min, Access headers); `smoke-check` = UAT test command + `smoke.mjs` screenshots at both viewports; move to In UAT unless CR-06 marker. Failures → defect card + question.
- [ ] Step 7: `smoke.mjs`: viewports 375×812 (touch) and 1280×800; read `C1X_UAT_CF_ACCESS_CLIENT_ID/SECRET` (fallback old names).
- [ ] Step 8: grep as Task 2; commit `feat: build and review follow C1X branches, PRs and UAT`.

### Task 4: Release skills

**Files:** `cut-release`, `ship-release`, `hotfix`, `revert-story`, `status`, `read-board`; delete `release-notes`.

- [ ] Step 1: `cut-release`: `REL-<version>.md` (Planned) via `update-requirements` on `main`; `release/<version>` from `main`; `VersionPrefix` bump via PR `chore/version-<version>` merged into it; patch versions allowed.
- [ ] Step 2: `ship-release`: every release card In UAT (else list); requirements gate; `main` merged in if moved; head == latest rc or diff since it docs-only (`docs/`, `prototypes/`, `*.md`); write REL release notes + `CHANGELOG.md` `## [<version>]` on `req/release-<version>`; ask which rc Robert approves; set REL Approved; merge that PR; open release PR; Robert merges.
- [ ] Step 3: `finish`: `publish.yml` run for the merge succeeded, production health reports `<version>`; REL Released (date, commit) via `update-requirements` (main, no release open after delete? → do it before deleting branch: PR into `main`); cards to Done + close if no CR-06 marker; merge `main` into other open release branches; delete branch. No tags.
- [ ] Step 4: `hotfix` = patch release: `cut-release 0.x.(y+1)` from `main`, `defect` fix through build/review, `ship-release`. `revert-story` finds PR by `Card: #<n>`. `status`/`read-board`: six columns, `question` label as "needs you".
- [ ] Step 5: Commit `feat: release skills use C1X REL records and workflows`.

### Task 5: Docs and verification

**Files:** `kit/docs/story-stick/{rules,workflow}.md`, `README.md`, `kit/REVIEW.md` (check), `install.sh`.

- [ ] Step 1: rules.md and workflow.md rewritten to C1X flow (columns, branches, question label, agent merges, REL, CR-06 note, setup: In UAT column, fields, `question` label, `gh auth refresh -s project`, `C1X_UAT_*` vars).
- [ ] Step 2: README commands and layout; list of C1X doc lines to change on install.
- [ ] Step 3: `grep -rniE "needs robert|accepted|update-issue|release-notes|deploy-uat.yml template|docs/decisions" kit README.md` → only intended hits. `node --test tests/`; `bash -n` scripts; install into temp repo.
- [ ] Step 4: Commit, push `main`.
