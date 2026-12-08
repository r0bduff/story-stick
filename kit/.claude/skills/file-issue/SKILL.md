---
name: file-issue
description: "Step: create one GitHub issue from an already-written title and body, put it on the board with Type, Size and Status, and link its parent and blockers. Mechanics only; create-story writes the words."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — title, body file, type (Epic / Story / Defect / Chore / Decision), size
(S / M / L, optional), status key (`backlog` default, or `ready`), release version (optional,
e.g. `0.3.0`), parent issue number (optional), blocked-by issue numbers (optional).

## Verdict

`ISSUE: FILED #<n> | EXISTS #<n> | FAILED <why>`

## Steps

1. **No duplicates.** `gh issue list --repo <repo> --state open --search "in:title \"<title>\"" --json number,title`.
   An exact title match → `EXISTS #<n>`, change nothing, and say so.
2. **Create.** `gh issue create --repo <repo> --title "<title>" --body-file <file>`. Take the number
   from the URL it prints. That number is the only one used from here on.
3. **Board.**
   - `.claude/scripts/board.sh add <n>`
   - `board.sh set <n> Type <type>`
   - `board.sh set <n> Size <size>` (if given)
   - `board.sh set <n> Release <version>` (if given). Ready requires a release.
   - `board.sh status <n> <status-key>`. Only `backlog` or `ready`. Ready only when acceptance
     criteria exist and Robert approved it.
4. **Links.**
   - Parent: `board.sh parent <n> <parent>`.
   - Each blocker: `board.sh blocked-by <n> <blocker>`.
5. **Read back** `gh issue view <n> --json number,title,url` and `board.sh get <n> Status`.
   Report number, title, column, release, parent and blockers.
