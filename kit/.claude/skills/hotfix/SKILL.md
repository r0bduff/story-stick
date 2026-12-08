---
name: hotfix
description: "Workflow: for an urgent production bug that can't wait for the next release, fix it on a branch off main, have it reviewed, let Robert merge it to production, then carry the fix into the open release branch."
model: sonnet
effort: high
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.

Arguments: $ARGUMENTS — what is broken in production, or an existing defect issue number.

Use sparingly. Anything that can wait goes through `defect` into the open release.

## Steps

1. **Capture.** No issue yet → `create-story --defect --ready` with Release `hotfix`. Robert approves
   as usual.
2. **Start.** `board.sh set <n> Agent <session>`, `board.sh status <n> inProgress`,
   `branch <n> --hotfix` (off `main`).
3. **Fix** the smallest change that solves it, plus a test that fails without it. No other changes.
4. `run-checks`, then `open-pr <n> --hotfix` (into `main`, with `Closes #<n>`),
   `move-card <n> inReview`.
5. **Review** in a fresh session: `review <pr>`. For a PR into `main`, review stops after
   `review-code` passes and hands it to Robert to merge; agents never merge into `main`.
6. **After Robert merges** (re-run `hotfix <n>` to continue):
   - Confirm the production deploy succeeded for the merge commit and `productionUrl` responds.
   - Tag it `<tagPrefix><last version>.<patch+1>` (e.g. `v0.2.1`) on the merge commit and push the tag.
   - **Carry it into the open release** if there is one: PR `Merge main into release/<version>`,
     `run-checks`, merge, `deploy-uat`, `smoke-check`.

## Recap

```text
Hotfix
- **<what works again> (#<n>)**: <live as v<x.y.z> | waiting for your merge: <PR link>>
- <carried into release/<version> as <rc tag> | no open release>
Steps you must do
- <merge <PR link> | nothing required from you>
```
