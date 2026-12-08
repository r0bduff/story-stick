---
name: branch
description: "Step: create (or reuse) the branch for a claimed card off the open release branch: story/<EP-Name>/<ST-NN> for stories and change requests, fix/DF-NNN for defects."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — the card number and its spec path (from `claim`).

## Verdict

`BRANCH: CREATED <name> from <base> | REUSED <name> | BLOCKED <why>`

## Steps

1. **Clean tree first.** `git status --porcelain` must be empty. Otherwise `BLOCKED`: name the
   changed files and stop. Never stash or discard someone's work.
2. `git fetch origin`.
3. **Base.** The open release branch, `release/<board.sh release>`. The card's Release must equal
   that version; otherwise `BLOCKED`, naming both. No open release → `BLOCKED`.
4. **Name** from the spec path:
   - `docs/requirements/EP-<Name>/ST-NN_…` or `CR-NN_…` → `story/EP-<Name>/ST-NN` (or `…/CR-NN`).
   - `docs/requirements/defects/DF-NNN_…` → `fix/DF-NNN`.
5. **Already there?** `git ls-remote --heads origin <name>` or `gh issue develop <n> --list`. If it
   exists, check it out, pull it, report `REUSED`.
6. **Create.** `gh issue develop <n> --base <base> --name <name> --checkout` (links the branch to the
   card).
7. Confirm `git branch --show-current` equals the name and
   `git merge-base --is-ancestor origin/<base> HEAD`.
