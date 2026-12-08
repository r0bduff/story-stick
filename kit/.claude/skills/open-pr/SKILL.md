---
name: open-pr
description: "Step: open (or update) the draft pull request for the current story branch into the open release branch (or main for a hotfix), linked to its issue, with a plain-language summary and the check receipt."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — the issue number, the receipt block from `run-checks`, and `--hotfix` for a hotfix.

## Verdict

`PR: OPENED #<pr> into <base> | UPDATED #<pr> | BLOCKED <why>`

## Steps

1. **Base.** Story: the open release branch (`release/<board.sh release>`). `--hotfix`: `mainBranch`.
2. `git push -u origin HEAD`.
3. **Already open?** `gh pr list --head <branch> --state open --json number,url,baseRefName`. If yes,
   confirm its base is right (wrong base → `BLOCKED`), update its body (`gh pr edit <pr> --body-file`),
   report `UPDATED`.
4. **Write the body** in this order:
   ```markdown
   Story #<n> · Release <version>

   ## What changes for someone using the site
   **<Bold outcome headline> (#<n>).** <What a person experiences now. What happened before.>

   ## Acceptance criteria
   - [x] <criterion>: <where it is met: file, test, or page>
   - [ ] <criterion not met>: <why>

   ## Technical notes
   <files and approach, for an engineer reading on purpose>

   ## Checks
   <receipt block from run-checks, verbatim>

   ## Risk and not done
   <anything skipped, uncertain or deferred; "none" if none>
   ```
   Story PRs say `Story #<n>`, **not** `Closes #<n>`: the issue stays open until the release reaches
   production, and the release PR closes it. A hotfix PR into `main` does use `Closes #<n>`.
5. **Create as draft**: `gh pr create --draft --base <base> --title "<issue title> (#<n>)" --body-file <file>`.
6. Read back with `gh pr view <pr> --json number,url,isDraft,baseRefName` and report the link.
