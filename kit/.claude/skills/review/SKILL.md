---
name: review
description: "Workflow: in a fresh session, review the next In review PR against its story's acceptance criteria at the depth its tier calls for, fix or send it back, wait for CI, and merge it into the release branch. The merge deploys UAT (on its own with `uat.autoDeploy`, otherwise via deploy-uat); the whole-release review and smoke check run once, in ship-release."
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
Review first, merge once, people keep their decisions.

Arguments: $ARGUMENTS — a card number or a PR number (GitHub numbers issues and PRs in one sequence, so
`gh issue view <n>` tells which), then optionally the tier (`light`, `standard`, `full`; default `full`),
or nothing for the oldest card in In review. A card number: review that card's PR, found by its
`Card: #<n>` line below. The loop always passes the card it chose and its tier.

**Batch PR** (more than one `Card:` line, built together; `build`, Batches): review every card's
acceptance criteria, and make step 2's send-back move and step 6's move for every card on it.

**Run this in a different session from the one that built it** (a fresh session, not a forked
subagent: `security-check` starts subagents of its own).

## Tiers

The loop picks the tier, model and effort before the session starts (`review_tier` in
`.claude/scripts/run-loop.sh`). Spend only what the tier allows.

| Tier | When | Model, effort | Code review |
|---|---|---|---|
| `light` | Size XS/S, diff only in `web/` or docs | sonnet, medium | none: read the diff yourself |
| `standard` | everything else | sonnet, medium | ponytail review subagent |
| `full` | Opus card, Size L/XL, or `loop.fullPaths`, config, workflows, deploy, `.claude/` touched | opus, high | ponytail review subagent |

Every tier checks the acceptance criteria, and `security-check` still runs whenever review-code's
triggers match. No tier builds locally, deploys or smoke-checks: CI proves the build, each merge
deploys UAT on its own, and `ship-release` runs the whole-release review and smoke check once.

## Steps

| # | Step | On result |
|---|---|---|
| 1 | Pick the PR | none in In review → report and stop |
| 2 | `review-code <pr> <tier>` | SENT BACK → `move-card <n> inProgress "<fix list>"`, stop. QUESTION → stop |
| 3 | CI on the head commit | FAIL → see below |
| 4 | Defects | for each bug too big to fix here, a defect file on this branch; its Ready card after step 5 (`rules.md`, Bugs found in review) |
| 5 | Merge into the release branch | conflict or base moved → see below |
| 6 | `deploy-uat <merge sha>`, only when `uat.autoDeploy` is false (otherwise the merge deploys) | FAILED → `record-decision <n>` with the failure, stop |
| 7 | `move-card <n> uat` | report |
| 8 | Recap | — |

### 1. Pick the PR

With no argument: `board.sh list inReview <open release>`, oldest first, skipping cards labelled
`question` (they wait on the owner). Find its PR by the
`Card: #<n>` line (`gh pr list --state open --base release/<version> --limit 500 --json number,body,headRefName`).
Its base must be the open release branch; otherwise stop and say so.

**Already merged?** If no open PR has the card's line, look among merged ones
(`gh pr list --state merged --base release/<version> --limit 500 --json number,body`). A merged PR
means an earlier review stopped after step 5: don't review it again, go to step 6. Only when neither
an open nor a merged PR has the card's line, report "nothing to review" and stop.

### 3. CI

`gh pr checks <pr> --watch --fail-fast`: one blocking command, no polling loops. Passed on the head
commit is the receipt (quote the check names). Failed → if your own fix in step 2 broke it, fix and
push once more; otherwise `move-card <n> inProgress` with the failing check and its error lines, stop.

**A red check is a bug, never a question for the owner.** If the failing check also fails on the release branch tip (not this PR's doing) and the fix is small, fix it on this PR's branch in the same review (a test that assumes one of something, a selector, a fixture) and say so in the PR. If it is big, write it up as a defect (`rules.md`, Bugs found in review) and move this card to In progress with a pointer to it; do not add the `question` label. The `question` label is only for a scope or product choice (see `rules.md`, Questions).

### 5. Merge into the release branch

The review agent merges story and fix PRs into the release branch ;
The owner merges only the release PR into `main`. Only with review PASS or FIXED and CI green on the
final commit.
- `gh pr merge <pr> --squash --delete-branch`. Keep the `Card: #<n>` line in the squash body
  (`revert-story` and review find the card by it).
- Conflict, or the release branch moved: update the branch from the release branch, push, wait for
  CI again (step 3), then merge. GitHub enforces this: `release/*` requires the branch to be up to date and
  `CI passed` green, so a merge on a CI run older than the release tip is refused (DF-002). Still conflicting → `move-card <n> inProgress` with what conflicts.
- Never merge into `main`.

### 7. Recap

```text
MERGED into release/<version>: UAT deploys it as the next rc on its own
- **<Outcome headline> (<EP>/<ST-NN>, #<n>).** <now / before>
Review (<tier>)
- <first review or re-review; ACs met k of k; code review findings and what happened to each; security check: passed / findings / not needed; bugs fixed here; defects and follow-ups filed (pre-existing bugs marked): #...>
CI
- <each check: passed / failed>
Steps the agent does
- nothing further for this story; the loop builds the next one
Steps you must do
1. Once the card shows In UAT, open <uat.url> at each screen size that matters and try each "Verified when" check.
2. Problem → run defect with what's wrong (it goes into this release), or revert-story #<n> to pull it out.
```
