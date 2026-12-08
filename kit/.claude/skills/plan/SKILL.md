---
name: plan
model: opus
effort: high
description: "Workflow: turn a requirements doc in docs/requirements/ into an epic and ordered stories with dependencies, review the breakdown with Robert, then file them on the board."
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
Adapted from DevStride's `plan` workflow (MIT): orient → discover → draft → sign off → create and wire → hand off.

Arguments: $ARGUMENTS — path to a requirements doc (e.g. `docs/requirements/folder-tabs.md`).

## Steps (stop at any failure and say why)

1. **Orient.** Read the doc in full. Read open issues (`gh issue list --state open --limit 200`) and
   accepted records in `docs/decisions/` so nothing is planned twice or against a decision.
2. **Discover.** List what the doc leaves unclear that would change what gets built. Ask Robert at
   most three questions at a time. Record answers; anything Robert defers becomes a Decision issue
   (`record-decision`, planning mode).
3. **Draft.** One **epic** (the feature, in plain words) and its **stories**, each about a day of
   work or less, in build order. **Releases:** a release is what ships to production together, so
   each release must be complete and useful on its own. If the epic is big, propose splitting it
   across releases at natural stopping points (e.g. 0.3.0: one plan, fixed sizes; 0.4.0:
   adjustable sizes). The first release defaults to the open one (`board.sh release`), or the next
   version if none is open. Write every story with the `create-story` template (step 2 only, no
   filing). For each: size, and blocked-by by draft title. If you depart from the doc, mark it
   `(deviation)` with a one-line reason.
   **Never edit the requirements doc in place.** Answers from Discover and `(deviation)` notes that
   belong in the doc are collected and written in step 5.
4. **Show the breakdown.**
   ```text
   Epic: <title>
   | # | Story | Release | Size | Blocked by |
   |---|---|---|---|---|
   | 1 | <title> | 0.3.0 | S | none |
   | 2 | <title> | 0.3.0 | M | 1 |
   | 3 | <title> | 0.4.0 | M | 2 |
   ```
   Then each story's full body. Ask: **"File these?"** Robert may edit, merge, split or drop.
   Nothing is created before yes.
5. **Update the doc.** If Discover answers or deviations should be written into the doc, run
   `update-requirements` once with all of them, as part of the same yes (show the doc diff alongside
   the breakdown in step 4). It opens one PR into the open release (or `main`) and merges it. Nothing to
   write → skip.
6. **File, in order.** The epic first (`file-issue`, Type Epic, column Backlog). Then each story with
   `file-issue`: parent = the epic, column Ready (Robert approved them), release = its version,
   blockers = the numbers
   `file-issue` returned for earlier stories. Never write a number you didn't get back from GitHub.
7. **Hand off.**
   ```text
   Planned
   - **<Epic> (#<n>)**: <k> stories across <releases>; <first> is ready to build.
   Steps the agent does
   - build takes stories in order as blockers clear.
   Steps you must do
   - <merge requirements PR #<n> if you held it back | run cut-release <version> if no release is open | answer Decision #<n> | nothing required from you>
   ```
