---
name: update-requirements
model: sonnet
effort: medium
description: "Workflow: change requirement files (stories, epics, defects, release records, decisions) or ADRs through a PR into the open release branch (the main branch if none is open), show the owner the diff, and merge it after they say yes, so every doc change ships with a release and nothing is left over. Also used by plan, create-story, defect and the release skills."
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.

Arguments: $ARGUMENTS — what to change, in plain words, and which doc if known. Called by `plan`,
`create-story`, `defect`, `record-decision`, `cut-release` and `ship-release` with the files to write.

Folders come from `docs` in `.claude/story-stick.json` (`docs.requirements` and `docs.decisions`).
Below, **doc folders** means those two folders. Branches are `req/<slug>`.

## Verdict

`REQUIREMENTS: MERGED #<pr> into <base> | PR OPEN #<pr> | NO CHANGE | BLOCKED <why>`

## Why this exists

Requirements and decision records only change through this skill (or on a story or hotfix
branch, as part of that story). A hook blocks edits to the doc folders anywhere else. The PR goes
into whichever release is open, **whatever release the change plans for**: notes for 0.4.0 written
while 0.3.0 is open ship with 0.3.0. Docs don't change the product, so that's harmless, and it means
every release carries every doc change made while it was open.

## Steps (stop at any failure and say why)

1. **Clean tree.** `git status --porcelain` must be empty. Otherwise `BLOCKED`: name the changed
   files and stop. Never stash or discard someone's work.
2. **Base.** `git fetch origin`. The open release branch (`<release.branchPrefix><board.sh release>`),
   or `mainBranch` if no release is open. Say which.
3. **Already open?** `gh pr list --base <base> --state open --json number,headRefName,title,files`.
   An open PR from a `<branchPrefix>` branch touching the same doc → check that branch out, pull it
   and continue there instead of starting a second PR.
4. **Branch.** `<branchPrefix><slug>`: the change in at most 5 words, lowercase, joined by `-`
   (e.g. `req/tabs-mobile-answers`). `git switch -c <name> origin/<base>`.
5. **Edit.** Make exactly the change asked for. Plain language; keep the doc's existing structure.
   Planning ahead is fine: say in the doc which release a section is for when it isn't obvious.
6. **Only docs.** `git add -A`, then `git diff --cached --name-only origin/<base>` must list only
   files in the doc folders (new files included). Anything else → unstage and undo those files and
   `BLOCKED`: code changes belong in a story. No diff at all → delete the branch and report
   `NO CHANGE`.
7. **Commit and push.** `git commit -m "docs: <summary>"`, then `git push -u origin HEAD`.
8. **PR.** `gh pr create --base <base> --title "Requirements: <summary>" --body-file <file>`:
   ```markdown
   Requirements change · into <base>

   ## What changed
   <one or two sentences per doc, in plain words>

   ## Plans for
   <release(s) and issue numbers this affects, or "no issues yet">
   ```
9. **Ask once.** Show the diff (or a faithful summary if it's long, with the file list) and ask, with the PR link:
   **"Merge this into <base>?"** Called by another workflow after the owner already said yes to these
   exact files → don't ask again; go straight to merge.
10. **Merge on yes.** `gh pr merge <pr> --merge --delete-branch`, then switch back to the branch
    you started on. A docs-only merge into a release branch doesn't deploy UAT (`deploy-uat`
    skips docs-only changes). **On no or not yet:** leave the PR open and say that `ship-release` won't
    ship until it's merged or closed.

## Recap

```text
Requirements
- **<Doc> (#<pr>)**: <what changed, plain words>. <Merged into <base> | Waiting for your yes>.
Steps the agent does
- <nothing further | plan files the stories next>
Steps you must do
- <nothing required from you | say "merge" or close PR #<pr>>
```
