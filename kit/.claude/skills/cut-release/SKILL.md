---
name: cut-release
description: "Workflow: open the next release the C1X way: write its REL record (Planned), cut release/<version> from main, and set VersionPrefix on it. Run by plan when it files Ready work for a version with no open release, by hotfix for a patch, or by Robert."
model: sonnet
effort: medium
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
C1X's own rules: `docs/requirements/releases/README.md` ("Version numbers", "Branch flow" step 1).

Arguments: $ARGUMENTS — a version like `0.3.0` or `0.3.1`, or nothing for the next minor version.

## Verdict

`CUT RELEASE: OPENED release/<version> | ALREADY OPEN release/<version> | BLOCKED <why>`

## Steps

1. **Only one open.** `board.sh release`. A release is already open → `ALREADY OPEN`: say which and
   how many of its cards are in each column. Exception: a **patch** release for a live defect may be
   opened alongside (C1X allows it; CR-06 deploys only the newest branch on push, so say that UAT
   deploys of the patch use the button).
2. **Version.** Given, or the next minor after the latest production tag
   (`git fetch --tags; git tag --list "v*" --sort=-v:refname | grep -v -- -rc | head -1`). It must not
   exist as a tag, a branch, or a `Released` record.
3. **Scope.** Cards with Release = this version, by column. None → ask Robert whether to continue.
4. **Record.** `REL-<version>.md` doesn't exist → write it from the releases README template
   (Status Planned, Branch `release/<version>`, Previous release + rollback image, Scope from the
   cards' epics/CRs/defects) and add its row to the README's Releases table, through
   `update-requirements` (no release open → it lands on `main`). Exists → read it; status must be
   Planned.
5. **Cut.** `git fetch origin && git push origin origin/main:refs/heads/release/<version>`.
6. **Version bump.** Branch `chore/version-<version>` from the release branch: set
   `<VersionPrefix><version></VersionPrefix>` in `Directory.Build.props`, commit, PR into
   `release/<version>` titled `Release <version>: set version`,
   `run-checks`, merge (`--squash --delete-branch`). This merge deploys `<version>-rc.1` once CR-06
   is live; before that, run `deploy-uat`.
7. **Start the loop** if any card for this version is Ready: `bash .claude/scripts/run-loop.sh start`.
8. **Read back.** `board.sh release` returns the new version; `Directory.Build.props` on the branch
   says it.

## Recap

```text
Release <version> is open
- record REL-<version> (Planned); branch release/<version>; version set
- <k> cards planned: <Ready count> ready to build, <Backlog count> in backlog
Steps the agent does
- the build/review loop (started) builds Ready cards for <version>
Steps you must do
- <move backlog cards for <version> to Ready when they're approved | nothing required from you>
```
