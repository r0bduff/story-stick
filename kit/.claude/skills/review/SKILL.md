---
name: review
description: "Workflow: in a fresh session, review the next In review PR against its story's acceptance criteria, fix or send it back, merge it into the release branch, confirm UAT serves the new release candidate and smoke-check it, then hand the story to the owner in UAT."
model: opus
effort: high
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
Review first, merge once, people keep their decisions.

Arguments: $ARGUMENTS — a PR number, or nothing for the oldest card in In review.

**Run this in a different session from the one that built it** (a fresh session, not a forked
subagent: `security-check` starts subagents of its own).

## Steps

| # | Step | On result |
|---|---|---|
| 1 | Pick the PR | none in In review → report and stop |
| 2 | `review-code` | SENT BACK → `move-card <n> inProgress "<fix list>"`, stop. QUESTION → stop |
| 3 | `run-checks` (if review changed code) | FAIL → `move-card <n> inProgress`, stop |
| 4 | Follow-ups | `create-story deferred #<n>` for each should-fix not fixed |
| 5 | Merge into the release branch | conflict or base moved → see below |
| 6 | `deploy-uat <merge sha>` | FAILED → `record-decision <n>` with the failure, stop |
| 7 | `smoke-check <pr> <rc>` | FAIL → see below |
| 8 | `move-card <n> uat` | report |
| 9 | Recap | — |

### 1. Pick the PR

With no argument: `board.sh list inReview <open release>`, oldest first. Find its PR by the
`Card: #<n>` line (`gh pr list --state open --base release/<version> --limit 500 --json number,body,headRefName`).
Its base must be the open release branch; otherwise stop and say so.

**Already merged?** If no open PR has the card's line, look among merged ones
(`gh pr list --state merged --base release/<version> --limit 500 --json number,body,mergeCommit`).
A merged PR means an earlier review stopped after step 5 (for example, UAT couldn't be reached).
Don't review it again: take its merge commit and go on from step 6, with one shortcut when
`uat.health` is set. Read the version UAT serves now (`GET <uat.url><uat.health>`, with the Access
headers when `uat.mode` is `access`; its `version`), then `git fetch -q --tags origin` and
`git merge-base --is-ancestor <merge sha> <tagPrefix><that version>`. If that
rc contains the merge, skip the deploy and go to step 7 with **that** rc (the one UAT serves, not an
older one that also contains it). Only when neither an open nor a merged PR has the card's line,
report "nothing to review" and stop.

### 5. Merge into the release branch

The review agent merges story and fix PRs into the release branch; the owner merges only the
release PR into the main branch. Only with review PASS or FIXED and checks passed on
the final commit.
- `gh pr merge <pr> --squash --delete-branch`. Keep the `Card: #<n>` line in the squash body
  (`revert-story` and review find the card by it).
- Merge commit: `gh pr view <pr> --json mergeCommit --jq .mergeCommit.oid`.
- Conflict, or the release branch moved: update the branch from the release branch, `run-checks`
  again, then merge. Still conflicting → `move-card <n> inProgress` with what conflicts.
- Never merge into the main branch.

### 7. Smoke check failed

The story is already in the release branch. File the problem with `defect` (found in this rc,
found by the review agent; the owner's approval isn't needed to file a defect against an rc, but it
goes to Backlog unless it's a Blocker), then `record-decision <n> "Merged into <version> but UAT
smoke failed: <what>. Fix is DF-NNN (#<m>). Fix forward, or pull it out with revert-story?"` and stop.

### 9. Recap

```text
IN UAT: <version>-rc.<n> at <uat.url>   (no UAT configured: MERGED into release/<version>)
- **<Outcome headline> (<EP>/<ST-NN>, #<n>).** <now / before>
Review
- <ACs met k of k; code review findings and what happened to each; security check: passed / findings / not needed; follow-ups filed: #...>
Checks
- <passed / failed / not run / not configured, each>
Smoke
- <UAT tests passed; pages and sizes checked; anything you noticed in screenshots>
Steps the agent does
- nothing further for this story; the loop builds the next one
Steps you must do
1. Open <uat.url> (at each screen size that matters) and try each "Verified when" check.
2. Problem → run defect with what's wrong (it goes into this release), or revert-story #<n> to pull it out.
```
