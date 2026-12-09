---
name: revert-story
description: "Workflow: when the owner asks, pull one story back out of the open release branch by reverting its merge, redeploy UAT, and return the card to Ready for a later release."
model: sonnet
effort: medium
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.

Arguments: $ARGUMENTS — the issue number, and optionally the release to move it to (`to 1.5.0`).

Only when the owner asks. This is the escape hatch for a story that isn't working out, so the rest of
the release can still ship.

## Verdict

`REVERT: DONE #<n> | NOT MERGED #<n> | BLOCKED <why>`

## Steps

1. **Find the merge.** On the open release branch:
   `gh pr list --state merged --base <release branch> --json number,body,headRefName,mergeCommit`, the PR
   whose body has `Card: #<n>`. None → `NOT MERGED` (nothing to revert; just change its
   Release field if the owner wants).
2. **Other stories built on it?** Look for later merged PRs whose issues are blocked by #<n>, or that
   touch the same files. If any, list them and ask the owner before going on: reverting may break them.
3. **Revert on a branch.** From the release branch: `git switch -c fix/revert-<n> origin/<release branch>`,
   `git revert --no-edit <merge sha>`. Conflicts → abort, `record-decision <n>` naming the
   conflicting files, stop.
4. `run-checks`. Failure → stop and report.
5. **PR and merge.** `gh pr create --base <release branch> --title "Revert: <issue title> (#<n>)"`
   with a plain body (why, per the owner, and `Card: #<n>`), then `gh pr merge --squash --delete-branch`.
6. `deploy-uat <merge sha>` and `smoke-check`.
7. **The card.** `move-card <n> ready "Pulled out of <version> at the owner's request: <why>. The
   original work is in PR #<old pr> if it's picked up again."` Then `board.sh set <n> Release <to>`
   if given, otherwise `board.sh clear <n> Release`.

## Recap

```text
Pulled out
- **<title> (#<n>)** is no longer in <version>; UAT is now <rc tag> without it.
Steps you must do
- re-check anything in UAT that touched the same pages
```
