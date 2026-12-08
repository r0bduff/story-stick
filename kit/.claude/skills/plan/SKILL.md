---
name: plan
model: opus
effort: high
description: "Workflow: turn a feature or an epic folder in docs/requirements/ into an epic with ordered stories (C1X requirement files), review the breakdown with Robert, land the files through one requirements PR, file the cards, and open the release if none is open."
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
Adapted from DevStride's `plan` workflow (MIT): orient → discover → draft → sign off → create and wire → hand off.

Arguments: $ARGUMENTS — an epic folder (`docs/requirements/EP-<Name>/`), a requirements file, or a
plain description of a new feature.

## Steps (stop at any failure and say why)

1. **Orient.** Read `docs/requirements/README.md`, `BUILD-ORDER.md`, `releases/README.md` and the
   release records, the epic folder if it exists (`epic.md`, `decisions.md`, stories,
   `golden-cases.json`), and open cards (`gh issue list --state open --limit 200`), so nothing is
   planned twice or against a decision. Read requirement files from the open release branch
   (`git show origin/release/<version>:<path>`), else `main`.
   **Files without cards.** Stories, CRs and defects that already exist as files but have no card
   (search `gh issue list --state all --search "in:title <EP>/<ST-NN>"`) are part of this plan:
   list them in the breakdown as "existing, needs a card", with Release/Agent/Model/Size proposed
   from the file, the epic's `epic.md` table and its REL record. Their status today comes from the
   `epic.md` table (Done stories get no card). Once every open story has a card, the `epic.md`
   status columns are removed (C1X README "Statuses") in the same requirements PR.
2. **Discover.** List what's unclear that would change what gets built. Ask Robert at most three
   questions at a time. Answers that are decisions become `<KEY>-D<n>` entries in the epic's
   `decisions.md`; architectural ones an ADR draft in `docs/adr/`.
3. **Draft**, as files (nothing written yet):
   - New epic: `EP-<Name>/epic.md` (scope, goals/non-goals, story list, release) and `decisions.md`,
     with the epic key added to README's key list and a line in `BUILD-ORDER.md`.
   - Stories and CRs with the `create-story` template (steps 1–3 only), each about a day of work or
     less, in build order, numbered in the epic's ST/CR sequence. For each: Agent, Model, Size,
     Release, Depends on.
   - **Releases:** a release is what ships to production together, so each must be complete and
     useful on its own. Big epics may split across releases at natural stopping points. The first
     release defaults to the open one (`board.sh release`), or the next minor version if none is open.
     A release that doesn't exist yet gets a `REL-<version>.md` draft (status Planned) from the
     releases README template.
   - Departures from what Robert said are marked `(deviation)` with a one-line reason.
4. **Show the breakdown.**
   ```text
   EP-<Name>: <title>
   | ID | Story | Agent | Model | Release | Size | Depends on |
   |---|---|---|---|---|---|---|
   | ST-01 | <title> | Back end | Sonnet | 0.3.0 | S | none |
   | ST-02 | <title> | Front end | Opus | 0.3.0 | M | ST-01 |
   ```
   Then each file in full (or the diff, for files that exist). Ask: **"File these?"** Robert may
   edit, merge, split or drop. Nothing is written before yes.
5. **Land the files.** One `update-requirements` run with every file from step 3 (Robert's yes
   covers it; don't ask again). It opens one PR into the open release (or `main` if none) and merges it.
6. **File the cards, in order.** The epic card first (`file-issue`, Card type Epic, column Backlog, title
   `EP-<Name>: <title>`, file `epic.md`). Then each story with `file-issue`: parent = the epic card,
   column Ready (Robert approved them), its Release, Agent, Model, Size, and blockers = the numbers
   `file-issue` returned for the stories it depends on. Never write a number you didn't get back.
7. **Open the release if needed.** If stories were filed Ready for a version and no release branch
   is open (`board.sh release` is empty), run `cut-release <that version>`. A release already open
   for a different version → leave it; the later stories wait in Ready.
8. **Start the loop.** If any card is Ready in the open release: `bash .claude/scripts/run-loop.sh start` (it
   builds and reviews them in fresh sessions; one loop at a time, so this is safe to repeat).
9. **Hand off.**
   ```text
   Planned
   - **EP-<Name> (#<n>)**: <k> stories across <releases>; <first> is ready to build.
   - Requirements PR #<pr> merged into <base>.
   Steps the agent does
   - the build/review loop (started) takes stories in order as blockers clear; `run-loop.sh status` shows it.
   Steps you must do
   - <answer the question on #<n> | nothing required from you>
   ```
