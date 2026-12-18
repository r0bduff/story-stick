---
name: ship-release
description: "Workflow: when the owner asks, check the open release is complete and tested in UAT, write its release notes and CHANGELOG section, record the owner's approval of a specific rc in the REL record, and open the release PR into the main branch for them to merge; after they merge, confirm production is live, mark the release Released and close it out."
model: sonnet
effort: high
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
Release records and versions: `docs/story-stick/requirements.md`.

Arguments: $ARGUMENTS — nothing to prepare the release PR, or `finish` after the owner merged it.

## Verdict

`SHIP: PR OPEN #<pr> | NOT READY <what> | LIVE <version> | NOT LIVE <why> | NOTHING OPEN`

## Prepare (no argument)

1. **Which release.** `board.sh release`. None → `NOTHING OPEN`.
2. **Everything in UAT?** Every card with Release = this version must be **In UAT**.
   - Not merged yet (Backlog, Ready, In progress, In review, or labelled `question`): list them and
     ask the owner whether to move them to the next release (`board.sh set <n> Release <next>`; they
     aren't in the branch, so nothing to undo).
   - Anything left → `NOT READY`, each with its column, and stop.
3. **No requirements left over.** `git fetch --prune origin`. `NOT READY` if: an open PR into the
   release branch from `req/` or `qa/`; a remote `req/*` branch with commits not in the release; or
   uncommitted changes under `docs.requirements` or `docs.decisions`. List each with what to do
   (merge it, run `update-requirements`, or the owner discards it). These ship with this release
   whatever release they plan for.
4. **Main moved?** `git merge-base --is-ancestor origin/<mainBranch> origin/release/<version>` fails →
   PR `Merge <mainBranch> into release/<version>`, `run-checks`, merge, `deploy-uat`, `smoke-check`,
   and ask the owner to re-check UAT. Stop until they confirm.
5. **Tested what ships** (when UAT is configured). Latest rc:
   `git tag --list "<tagPrefix><version>-rc.*" --sort=-v:refname | head -1`. It must be on the branch
   head, or everything after it must be docs-only (`git diff --name-only <rc> origin/release/<version>`
   lists only `docs.docsOnlyPaths`). Otherwise `deploy-uat` the head first. Then `smoke-check` the
   latest rc (story reviews don't smoke-check; this is the one run per release).
   **Whole-release review** (the deep check story reviews skip), once per release head:
   `/ponytail-review` (or `/code-review high`) on the diff `origin/<mainBranch>...origin/release/<version>`,
   and `security-check origin/<mainBranch>` if any story touched APIs, auth, config or deploy. Must-fix
   findings become `defect` cards in this release and the release is `NOT READY` until they're fixed;
   the rest go in step 6's message. Re-run only on what changed since the last run, unless the owner asks.
6. **Ask which build the owner approves.** Show the latest rc (or the branch head, with no UAT), what's
   in it (the cards), and any defects in the REL record that aren't Fixed or Verified. Ask:
   **"Approve <version>-rc.<n> for release?"** Not yet → stop.
7. **Write the release files** on branch `req/release-<version>` from the release branch, one PR
   into it:
   - `REL-<version>.md`: Status `Approved`; Sign-off "the owner approves build `<version>-rc.<n>` on
     <date>"; **Release notes** (short, user-facing: what a person can do now, one bold line per
     story or fix, no code names).
   - `release.changelog` (when set): a `## [<version>]` section with the same notes, above the
     previous version.
   Show the notes with the diff in step 6's message if you can; otherwise show them now and ask once.
   Merge after the owner's yes (`--merge --delete-branch`). Both files are docs, so UAT doesn't redeploy.
8. **Open the release PR** `release/<version>` → `<mainBranch>`, title `Release <version>`:
   ```markdown
   Ships <version> (approved in UAT as <version>-rc.<n>).

   ## What's new
   <the release notes>

   ## Cards
   - #a <title>
   - #b <title>
   ```
   No `Closes` lines (`finish` closes the cards). If the repo has its own release checks on the PR,
   report exactly what any failing one says.
9. Recap with the owner's step: **merge it with "Create a merge commit"**, then `ship-release finish`.

## Finish (`finish`)

1. **Merged?** `gh pr view <release PR> --json state,mergeCommit`. Not merged → say so and stop.
2. **Published?** When `production.workflow` is set: `gh run list --workflow <production.workflow> --commit <merge sha> --json conclusion,status`
   shows `success`. If that workflow tags the release, never tag it yourself; with no workflow, tag
   it: `git tag <tagPrefix><version> <merge sha> && git push origin <tagPrefix><version>`.
3. **Live?** When `production.health` is set: `GET <production.url><production.health>` reports
   `<version>`; a deploy can take a few minutes, so poll up to 10. Otherwise → `NOT LIVE`, what was
   checked; stop.
4. **Record.** `REL-<version>.md`: Status `Released`, Released "<date>, <short sha>". Through
   `update-requirements` into the main branch **after** step 6 deletes the branch (no release is open
   then), or into the next open release branch if one exists.
5. **Cards.** `board.sh list uat <version>`: for each card still In UAT, `move-card <n> done`, then
   `gh issue close <n> --comment "Released in <tagPrefix><version>"`. Any `board.sh` error (no board
   access) → `CARDS NOT MOVED`, list them; never report the release closed out with cards left In UAT.
6. **Close the branch.** Merge the main branch into any other open release branch (PR, checks,
   merge). Then `git push origin --delete release/<version>`.

## Recap

```text
Released <version>
- <every included card, one plain line each>
Delivery
- live at <production.url> (health reports <version>); publish run <link>; tag <tagPrefix><version>
Remaining
- <none | cards not closed | next release: <version>, <k> cards>
Steps you must do
- <nothing required from you | plan the next release>
```
