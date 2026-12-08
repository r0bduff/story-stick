---
name: branch
description: "Step: create (or reuse) the story branch linked to an issue, off the open release branch (or main for a hotfix), and check it out."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — the issue number, and `--hotfix` for a hotfix.

## Verdict

`BRANCH: CREATED <name> from <base> | REUSED <name> | BLOCKED <why>`

## Steps

1. **Clean tree first.** `git status --porcelain` must be empty. Otherwise `BLOCKED`: name the
   changed files and stop. Never stash or discard someone's work.
2. `git fetch origin`.
3. **Base.**
   - Story: the open release branch, `<release.branchPrefix><board.sh release>` (e.g. `release/0.3.0`).
     No open release → `BLOCKED: no open release branch; Robert runs cut-release`.
     The issue's `Release` field (`board.sh get <n> Release`) must equal that version; otherwise
     `BLOCKED`, naming both versions.
   - `--hotfix`: `mainBranch` from config.
4. **Name.** `<n>-<slug>`: the issue title, lowercase, words joined by `-`, at most 5 words
   (e.g. `42-cut-list-uses-entered-size`). Hotfix: `hotfix/<n>-<slug>`.
5. **Already linked?** `gh issue develop <n> --list`. If a branch is listed, check it out, pull it,
   and report `REUSED`.
6. **Create.** `gh issue develop <n> --base <base> --name <name> --checkout`. This links the branch
   to the issue so it shows in the issue's sidebar.
7. Confirm `git branch --show-current` equals the name and `git merge-base --is-ancestor origin/<base> HEAD`.
