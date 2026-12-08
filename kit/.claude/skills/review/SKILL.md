---
name: review
description: "Workflow: in a fresh session, review the next In Review PR, fix or send it back, merge it into the release branch, confirm the automatic UAT deploy and smoke-check the new release candidate, then hand the story to Robert in UAT."
model: opus
effort: high
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
Adapted from DevStride's review gate (MIT): review first, merge once, people keep their decisions.

Arguments: $ARGUMENTS — a PR number, or nothing for the oldest card in In Review.

**Run this in a different session from the one that built it.**

## Steps

| # | Step | On result |
|---|---|---|
| 1 | Pick the PR | none in In Review → report and stop |
| 2 | `review-code` | SENT BACK → `move-card <n> inProgress "<fix list>"`, stop. NEEDS ROBERT → stop |
| 3 | `run-checks` (if review changed code) | FAIL → `move-card <n> inProgress`, stop |
| 4 | Follow-ups | `create-story deferred #<n>` for each should-fix not fixed |
| 5 | Merge into the release branch | conflict or base moved → see below |
| 6 | `deploy-uat <merge sha>` | FAILED → `move-card <n> needsRobert`, stop |
| 7 | `smoke-check <pr>` | FAIL → see below |
| 8 | `move-card <n> uat` | — |
| 9 | Recap | — |

### 1. Pick the PR

With no argument: `board.sh list inReview <open release>`, oldest first. Find its PR by branch name
(`gh pr list --state open --json number,headRefName,baseRefName`, `headRefName` starting with `<n>-`).
Its base must be the open release branch; otherwise stop and say so.

**Hotfix exception:** a PR into `main` (only from `hotfix`) runs steps 2–3 only. Then `gh pr ready <pr>`
and `move-card <n> needsRobert "Hotfix reviewed and ready: merge <PR link> into main, then re-run hotfix <n>"`.
Agents never merge into `main`.

### 5. Merge into the release branch

Only with review PASS or FIXED and checks passed on the final commit.
- `gh pr ready <pr>`, then `gh pr merge <pr> --squash --delete-branch`.
- Read the merge commit: `gh pr view <pr> --json mergeCommit --jq .mergeCommit.oid`.
- Conflict, or the release branch moved and checks need re-running: update the branch from the
  release branch, run `run-checks` again, then merge. Still conflicting → `move-card <n> inProgress`
  with what conflicts.

### 7. Smoke check failed

The story is already in the release branch, so it can't simply go back. File the problem with
`create-story --defect --ready`, Release = this release, describing what broke and linking #<n>.
Then `move-card <n> needsRobert "Merged into <version> but UAT smoke failed: <what>. Fix is #<m>.
Fix forward, or revert with revert-story?"` and stop.

### 9. Recap

```text
IN UAT: <rc tag> at <uat.url>
- **<Outcome headline> (#<n>).** <now / before>
Review
- <criteria met k of k; code review findings and what happened to each; security check: passed / findings / not needed; follow-ups filed: #...>
Checks
- <passed / failed / not run / not configured, each>
Smoke
- <pages and viewports passed; anything you noticed in screenshots>
Steps the agent does
- nothing further for this story
Steps you must do
1. Open <uat.url> and test each acceptance criterion on desktop and mobile.
2. Works: move the card to Accepted.
3. Doesn't: run defect with what's wrong (it goes into this release), or revert-story #<n> to pull it out.
```
