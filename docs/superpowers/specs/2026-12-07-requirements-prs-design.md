# Requirements changes go through a PR into the open release

## Why

Agents edit `docs/requirements/` (and decision records) wherever they happen to be checked out.
Nothing commits those edits into a release, so after shipping 0.2.0 there were doc changes left
over that the release didn't include. Planning also runs ahead of building: while 0.3.0 is open,
Robert is already planning 0.4.0.

## Goals

- Every agent change to a requirements doc or decision record lands through a PR.
- Each release carries every doc change made while it was open. Nothing is left over after a ship.
- Agents can't skip this: a hook blocks the edit, not just a rule in a skill.

## Non-goals

- No board card for a requirements change. 0.4.0's stories are still planned as Ready cards
  with Release 0.4.0, as today.
- No per-release planning branches.
- Robert's own hand edits outside Claude Code aren't policed (the hook only sees agents).

## Approaches considered

- **A. PR into whichever release is open (picked).** Doc changes for any future release ride
  along with the open one. Docs don't change the site, so shipping 0.4.0 plans inside 0.3.0 is
  harmless, and nothing can be left behind.
- B. PR straight to `main`. Rejected: every doc PR puts `main` ahead of the release branch and
  triggers `ship-release`'s merge-main-back-and-retest step.
- C. A planning branch per future release. Rejected: a second long-lived branch to keep in sync.

## Design

1. **New skill `update-requirements`** (workflow you can type, also called by `plan`):
   clean tree check → base = open release branch (`main` if no release is open) → branch
   `req/<slug>` → make the doc edits → show Robert the diff and ask "Merge this?" → open PR
   `Requirements: <summary>` into the base, body says which release(s) and issues it plans for →
   after Robert's yes, merge it. The PR may only touch the requirements and decisions folders;
   anything else → stop. No review session: there's no code.
2. **`plan` uses it.** Answers from the Discover step and any `(deviation)` notes are written into
   the doc through one `update-requirements` PR per plan run, before filing stories.
3. **Guard hook.** `.claude/scripts/guard-docs.mjs` as a `PreToolUse` hook on Edit, Write,
   MultiEdit and NotebookEdit. A file under the requirements or decisions folders may only be
   edited on a `req/*` branch, a story branch (`<n>-…`) or `hotfix/*`. Anywhere else (`main`,
   `release/*`) it blocks with: "Requirements change: run update-requirements." Node, because
   `smoke.mjs` already needs it and it runs the same on Windows. Shell redirects (`echo >`)
   aren't caught; the rule in `rules.md` covers those.
4. **`install.sh`** adds the hook to `.claude/settings.json`: creates the file if missing, or adds
   the hook entry to an existing file without touching anything else (skips if already there).
5. **UAT deploys skip doc-only pushes.** `deploy-uat.yml` gets a step that compares the push with
   the last rc tag and skips build, deploy and tagging when only the doc folders changed, so a
   requirements merge doesn't cut a new rc. (Not `paths-ignore`: that could also stop the
   first deploy when `cut-release` pushes a branch identical to `main`.) `ship-release` step 4 then checks that the latest
   passing rc contains everything on the branch except doc folders, instead of requiring an rc
   tag on the branch head.
6. **`ship-release` gate (prepare step).** `NOT READY` if any PR into the release branch from a
   `req/*` branch is still open, or a `req/*` branch has commits not in the release, or the local
   tree has uncommitted changes in the doc folders. Each listed with what to do.
7. **Config.** `story-stick.json` gets
   `"docs": { "requirements": "docs/requirements", "decisions": "docs/decisions", "branchPrefix": "req/" }`.
8. **Docs.** `rules.md` (new rule under Releases), `workflow.md` (skill tree + a line in "A
   story's life"), README command table: `/update-requirements <what to change>`.

## Left to the builder

Exact hook message wording, slug rules (same as `branch`), and how `install.sh` merges JSON
(node one-liner).
