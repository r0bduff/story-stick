---
name: open-pr
description: "Step: open (or update) the PR for the current story or fix branch into the open release branch, titled and laid out the way the agent rules require, with its Card line, each acceptance criterion and its proof, and the check receipt."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — the card number, the spec path, and the receipt block from `run-checks`.
A batch (`build`, Batches) passes every card and spec: title from the first card with
` (+ <EP-Name>/<ST-NN>, …)`, one `Card: #<n>` line per card at the top, and the acceptance
criteria grouped under each card's ID.

## Verdict

`PR: OPENED #<pr> into <base> | UPDATED #<pr> | BLOCKED <why>`

## Steps

1. **Base.** The open release branch (`release/<board.sh release>`).
2. `git push -u origin HEAD`.
3. **Already open?** `gh pr list --head <branch> --state open --json number,url,baseRefName`. If yes,
   its base must be the release branch (wrong base → `BLOCKED`); update its body
   (`gh pr edit <pr> --body-file`), report `UPDATED`.
4. **Title:** `<EP-Name>/<ST-NN>: <story title>` (CR: `<EP-Name>/CR-NN: …`; defect: `DF-NNN: <title>`).
5. **Body**, in this order:
   ```markdown
   Card: #<n>
   Spec: <path> · Release <version>

   ## What changes for someone using it
   **<Bold outcome headline>.** <What a person experiences now. What happened before.>

   ## Acceptance criteria
   - [x] **ST-NN.AC1** <criterion>: <how it's proven: test name, or the stated manual check>
   - [ ] **ST-NN.AC2** <criterion not met>: <why>

   ## Screenshots
   <UI stories: every screen touched, at every size in `viewports`; "no UI, none" otherwise>

   ## Technical notes
   <files and approach, for an engineer reading on purpose>

   ## Checks
   <receipt block from run-checks, verbatim>

   ## Risk and not done
   <anything skipped, uncertain or deferred; "none" if none>
   ```
   The `Card: #<n>` line is required: review and revert find the card by it, and so can a project's
   own workflows. Never write `Closes #<n>`: the card closes when the release goes live.
6. **Create:** `gh pr create --base <base> --title "<title>" --body-file <file>` (ready for review,
   not draft: the review agent merges it).
7. Read back with `gh pr view <pr> --json number,url,baseRefName` and report the link.
