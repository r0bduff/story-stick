---
name: ship-release
description: "Workflow: when Robert asks, check every story in the open release is Accepted in UAT, open the release PR into main that closes them all, and after Robert merges it confirm production is live, tag the version and close out the release."
model: sonnet
effort: high
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
Release recap adapted from DevStride (MIT).

Arguments: $ARGUMENTS — nothing to prepare the release PR, or `finish` after Robert merged it.

## Verdict

`SHIP: PR OPEN #<pr> | NOT READY <issues> | LIVE <tag> | NOT LIVE <why> | NOTHING OPEN`

## Prepare (no argument)

1. **Which release.** `board.sh release`. None → `NOTHING OPEN`.
2. **Everything accepted?** Every issue with `Release` = this version must be **Accepted**.
   - Not merged yet (Ready, In Progress, In Review, Needs Robert): list them and ask Robert whether to
     move them to the next release. If yes: `board.sh set <n> Release <next version>`. They aren't in
     the branch, so nothing to undo.
   - Merged but not Accepted (In UAT): list them. Robert accepts them, or runs `revert-story`.
   Anything left → `NOT READY`, listing each with its column, and stop.
3. **Main moved?** If `main` has commits the release branch lacks (a hotfix):
   `git merge-base --is-ancestor origin/<mainBranch> origin/<release branch>` fails → merge main into
   the release branch through a PR (`Merge main into release/<version>`), `run-checks`, merge it, then
   `deploy-uat` and `smoke-check`, and ask Robert to re-check UAT. Stop until he confirms.
4. **Tested what ships.** The release branch head must carry an rc tag
   (`git tag --points-at origin/<release branch> --list "*-rc.*"`) whose smoke check passed. If not,
   `deploy-uat` and `smoke-check` it first.
5. **Open the release PR** into `main`, title `Release <version>`:
   ```markdown
   Ships <version> (tested in UAT as <rc tag>).

   ## What's new for visitors
   **<Headline> (#n).** <now / before>
   ...

   Closes #a
   Closes #b
   ...
   ```
   One `Closes` line per story and defect in the release. Merging into `main` closes them, which moves
   their cards to Done.
6. Recap with Robert's step: **merge with "Create a merge commit"** (not squash, so `main` keeps the
   release history and later hotfix merges stay clean). Then run `ship-release finish`.

## Finish (`finish`)

1. **Merged?** `gh pr view <release PR> --json state,mergeCommit`. Not merged → say so and stop.
2. **Live?** `gh run list --workflow <productionDeployWorkflow> --commit <merge sha> --json conclusion,status`
   shows `success`, and `productionUrl` responds. Otherwise → `NOT LIVE`: what was checked; stop.
3. **Tag.** `git tag -a <tagPrefix><version> <merge sha> -m "Release <version>" && git push origin <tagPrefix><version>`.
4. **Cards.** Every issue in the release is closed and in Done. Any still open → list them; don't
   close them yourself.
5. **Close the branch.** `git push origin --delete <release branch>`, only after steps 2–4 passed.
6. Offer `release-notes` for this version. Don't write them unasked.

## Recap

```text
Released <version>
- <every included issue, in the wanted shape>
Delivery
- live at <productionUrl>; deploy run <link>; tag <tag>
Remaining
- <none | open issues | next release planned: <version>, <k> stories>
Steps you must do
- <say "release notes" if you want them | cut-release when you're ready for the next one>
```
