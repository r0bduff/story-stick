---
name: cut-release
description: "Workflow: when Robert asks, open the next release branch off main so stories planned for it can be built and land in UAT. Only one release is open at a time."
model: sonnet
effort: medium
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.

Arguments: $ARGUMENTS — a version like `0.3.0`, or nothing for the next minor version.

## Verdict

`CUT RELEASE: OPENED release/<version> | ALREADY OPEN release/<version> | BLOCKED <why>`

## Steps

1. **Only one open.** `board.sh release`. A release is already open → `ALREADY OPEN`: say which, how
   many of its stories are Accepted, and that `ship-release` comes first.
2. **Version.** Given, or the next minor after the latest production tag
   (`git fetch --tags; git tag --list "<tagPrefix>*" --sort=-v:refname | grep -v -- -rc | head -1`;
   no tags → `0.1.0`). Confirm it doesn't exist as a tag or branch.
3. **Scope.** List every issue with `Release` = this version, by column. None → say so and ask
   Robert whether to continue (an empty release is allowed, but usually means planning isn't done).
4. **Cut.** `git fetch origin && git push origin origin/<mainBranch>:refs/heads/<branchPrefix><version>`.
   Creating the branch starts the UAT deploy workflow, so rc.1 is a copy of production. Leave it.
5. **Read back.** `board.sh release` returns the new version.

## Recap

```text
Release <version> is open
- <k> stories planned: <Ready count> ready to build, <Backlog count> in backlog
- UAT will show this release; first candidate is a copy of production
Steps the agent does
- build picks up Ready stories for <version>
Steps you must do
- <move backlog stories for <version> to Ready when they're approved | nothing required from you>
```
