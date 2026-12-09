---
name: cut-release
description: "Workflow: open the next release: write its REL record (Planned), cut release/<version> from the main branch, and set the version on it. Run by plan when it files Ready work for a version with no open release, by hotfix for a patch, or by the owner."
model: sonnet
effort: medium
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
Version numbers and the release record template: `docs/story-stick/requirements.md`.

Arguments: $ARGUMENTS — a version like `1.4.0` or `1.4.1`, or nothing for the next minor version.

## Verdict

`CUT RELEASE: OPENED release/<version> | ALREADY OPEN release/<version> | BLOCKED <why>`

## Steps

1. **Only one open.** `board.sh release`. A release is already open → `ALREADY OPEN`: say which and
   how many of its cards are in each column. Exception: a **patch** release for a live defect may be
   opened alongside (say that its UAT deploys may need the deploy button; `deploy-uat` handles it).
2. **Version.** Given, or the next minor after the latest production tag
   (`git fetch --tags; git tag --list "<tagPrefix>*" --sort=-v:refname | grep -v -- -rc | head -1`; no
   tags yet → `0.1.0`). It must not exist as a tag, a branch, or a `Released` record.
3. **Scope.** Cards with Release = this version, by column. None → ask the owner whether to continue.
4. **Record.** `<recordDir>/REL-<version>.md` doesn't exist → write it from the release record
   template (Status Planned, Branch `release/<version>`, Previous release, Scope from the cards'
   epics/CRs/defects), through `update-requirements` (no release open → it lands on the main branch).
   Exists → read it; status must be Planned.
5. **Cut.** `git fetch origin && git push origin origin/<mainBranch>:refs/heads/release/<version>`.
6. **Version bump** (only when `release.versionCommand` is set). Branch `chore/version-<version>` from
   the release branch: run the command with `{version}` replaced, commit, PR into
   `release/<version>` titled `Release <version>: set version`, `run-checks`, merge
   (`--squash --delete-branch`), then `deploy-uat` on the merge commit.
7. **Start the loop** if any card for this version is Ready: `bash .claude/scripts/run-loop.sh start`.
8. **Read back.** `board.sh release` returns the new version.

## Recap

```text
Release <version> is open
- record REL-<version> (Planned); branch release/<version>; <version set | no version file>
- <k> cards planned: <Ready count> ready to build, <Backlog count> in backlog
Steps the agent does
- the build/review loop (started) builds Ready cards for <version>
Steps you must do
- <move backlog cards for <version> to Ready when they're approved | nothing required from you>
```
