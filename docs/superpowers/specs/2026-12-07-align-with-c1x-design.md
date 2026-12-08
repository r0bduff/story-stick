# Align Story Stick with how C1X works

## Why

Story Stick was written without seeing C1X. C1X already has its own requirements system, release
records, release gate, UAT/publish workflows and a planned CR-06 that automates UAT deploys and
card moves. Installed as-is, the kit would fight all of that (wait for deploys that never start,
re-tag releases, keep specs in the wrong place). Robert wants the kit to work the way C1X does,
plus the two things decided in this session: requirements changes go through a PR into the open
release, and the build → review loop runs on its own with the review agent merging.

Sources read: C1X `CLAUDE.md`, `docs/requirements/README.md`, `releases/README.md`, `REL-0.3.0.md`,
`EP-Release-Pipeline/CR-06`, `.github/workflows/{deploy-uat,publish,release-gate,ci}.yml`, and the
live board (project 1, "c1x KanBan").

## Goals

- Every kit skill reads and writes C1X's real artifacts: story/CR/defect files, `epic.md`,
  `decisions.md`, `docs/adr/`, `REL-<version>.md`, `CHANGELOG.md`, `Directory.Build.props`.
- Robert runs `plan`, `create-story`, `defect`, `ship-release`. Everything between a card reaching
  Ready and the release PR runs without him (the loop itself is the next piece of work, not this one).
- The kit never duplicates what C1X workflows do (rc tags, `v` tags, GitHub Release, CR-06 card moves).

## Non-goals

- Building CR-06 itself (it's a C1X story in release 0.3.0).
- The PC runner for build → review (next design, after this lands).
- Keeping the kit generic for other projects. It is C1X's kit; paths and names stay in config.

## Decisions (Robert, this session)

- **Agent merges** story PRs into the release branch after review passes. Robert merges only the
  release PR into `main`. C1X's README rule 7 and per-story workflow step 5 change to match.
- **Requirements changes go through a PR into the open release** (`update-requirements`),
  replacing C1X's "docs-only may go straight to main". The guard hook covers `docs/requirements/`
  and `docs/adr/`.
- **Run myself:** plan, create-story, defect, ship-release. `cut-release` is done by `plan` when
  needed; `ship-release finish` is folded in or automated.

## Approaches considered

- **A. Rewrite the kit around C1X's conventions (picked).** Skills write C1X's files and follow its
  board, branch and release rules; config holds paths and names.
- B. Keep the kit's model (spec in the issue body, Accepted column) and change C1X to fit. Rejected:
  throws away C1X's requirements system, which is the part Robert cares about most.
- C. Make the kit pluggable for both. Rejected: one user, one project; YAGNI.

## Design

### Specs and cards
- The story file is the spec. `plan`, `create-story`, `defect` write `EP-<Name>/ST-NN_<Name>.md`,
  `CR-NN_…`, `defects/DF-NNN_…` with C1X's templates (README "Story template", "Defect template"),
  numbered from the files that exist (shared ST/CR sequence per epic; DF site-wide). New epics get
  `epic.md` and `decisions.md`.
- The files land through one `update-requirements` PR per run; then each gets a card whose body is a
  short summary plus a link to the file. Cards: Type, Release, Agent, Model, Size; parent = epic card;
  blocked-by links.
- `update-issue` (rewrite issue body as built) is replaced by the build agent filling the story's
  `## Implementation notes` (the only part of a requirement file a build agent may edit).

### Board
- Columns: Backlog, Ready, In progress, In review, In UAT, Done (no Accepted, no Needs Robert).
  Config maps keys to the board's exact names ("In progress", "In review").
- Fields: Type (Epic / Story / CR / Defect), Release (single select), Agent (Back end / Front end),
  Model (Sonnet / Opus), Size (existing XS–XL).
- Questions: comment on the card, add the `question` label, stop; the card stays put. Replaces
  `record-decision`'s Needs Robert move. Answers that are real decisions go into the epic's
  `decisions.md` (or an ADR) via `update-requirements`.
- In UAT and Done: CR-06's workflows move cards. Until CR-06 ships, `review` moves its card to
  In UAT after the deploy, and `ship-release` finish moves the release's cards to Done. Once
  `.github/board.json` exists in C1X (CR-06's marker), the skills leave those moves to the workflows.
- One-time setup (README/workflow.md): add In UAT column, the four fields, `question` label;
  `gh auth refresh -s project`.

### Branches and PRs
- `story/<EP-Name>/<ST-NN>` (also CRs), `fix/DF-NNN`, off `release/<version>`.
- PR title `<EP-Name>/<ST-NN>: <title>`, body has `Card: #<n>`, each AC and how it's proven, and
  screenshots at phone and desktop for front-end stories. No `Closes` lines (CR-06 closes on release).
- Build follows C1X README agent rules 1–10 (read set, AC-named tests, phone-first, lean usage).
- Agent field gates folders: Back end stays out of `web/`; Front end works in `web/`.
- Model field picks the build model (used by the runner later; `build` reports a mismatch).

### Review and UAT
- `review` (fresh session, opus) checks ACs, runs `/code-review` and `security-check`, then
  **merges** into the release branch.
- UAT: if `deploy-uat.yml` triggers on push (CR-06 shipped), wait for that run; otherwise press
  *Deploy to UAT* (`gh workflow run deploy-uat.yml --ref release/<version>`). Confirm
  `https://c1x-uat.duffhome.net/api/v1/health` reports the new `<version>-rc.<n>` (the VM pulls
  every ~5 min: wait up to 10). Then the smoke check (C1X's QA agent / smoke script at 375×812 and
  1280×800). Record the build in `REL-<version>.md`'s UAT table through `update-requirements`.

### Releases
- `cut-release` (called by `plan` when it files Ready work for a version with no open release, or
  typed): create `REL-<version>.md` (Planned) via `update-requirements` on `main`, branch
  `release/<version>` from `main`, set `<VersionPrefix>` in `Directory.Build.props` on it
  (a version-bump PR into the release branch).
- `ship-release` (Robert): checks the release's cards are all In UAT and nothing for it is open;
  the requirements-leftover gate from today; `main` merged in if it moved; writes release notes into
  the REL record and the `CHANGELOG.md` `## [<version>]` section; asks Robert which rc he approves
  (must be the branch head, else redeploy); sets REL `Approved`; opens PR `release/<version>` →
  `main`; Robert merges. Release gate checks it.
- `ship-release finish`: confirm `publish.yml` succeeded and `https://c1x.duffhome.net/api/v1/health`
  reports `<version>`; set REL `Released` (date, commit); cards to Done if CR-06 isn't live; merge
  `main` into any other open release branch; delete the release branch. No tagging (publish does it).
- `hotfix` becomes a patch release (`release/0.x.1` from `main`), per C1X; `revert-story` stays.

### Requirements guard
- Hook folders: `docs/requirements` and `docs/adr`. Allowed branches: `req/*`, `story/*`, `fix/*`,
  `hotfix/*` and the version-bump/record branches the release skills use (`req/*`).

### Config (`.claude/story-stick.json`, C1X values)
- repo `r0bduff/c1x`; project owner `r0bduff`, number 1; status names as on the board; fields;
  `docs.requirements` `docs/requirements`, `docs.decisions` `docs/adr`; `uat.url`
  `https://c1x-uat.duffhome.net`, health `/api/v1/health`; production `https://c1x.duffhome.net`,
  workflow `publish.yml`; checks: `dotnet build --nologo -warnaserror`,
  `dotnet test --verbosity quiet`, `npm --prefix web run build`, `npm --prefix web test -- --watch=false`.
- `templates/deploy-uat.yml` is dropped (C1X has its own).

### C1X doc changes (shipped as a requirements PR into release/0.3.0 when the kit is installed)
- README agent rule 7 and CLAUDE.md per-story step 5: the review agent merges after review passes.
- README Branches / releases README: requirements and ADR changes go through a PR into the open
  release, not straight to `main`.
- Board column table: In UAT/Done moved by review/ship-release until CR-06 ships.

## Left to the builder

Exact skill wording; how `board.sh` maps single-select names; whether smoke uses C1X's QA agent or
the kit's `smoke.mjs` (prefer the QA agent if it's runnable headless, else `smoke.mjs`).
