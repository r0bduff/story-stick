---
name: file-issue
description: "Step: create one card (GitHub issue) for a requirement file that already exists, put it on the board with Type, Release, Agent, Model, Size and Status, and link its parent and blockers. Mechanics only; create-story, plan and defect write the words."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — title (`EP-<Name>/ST-NN: <title>`, `EP-<Name>: <title>` for an epic,
`DF-NNN: <title>` for a defect), the requirement file path, type (Epic / Story / CR / Defect),
status key (`backlog` default, or `ready`), and optional release, agent, model, size, parent card
number, blocked-by card numbers.

## Verdict

`ISSUE: FILED #<n> | EXISTS #<n> | FAILED <why>`

## Steps

1. **No duplicates.** `gh issue list --repo <repo> --state all --search "in:title \"<ID part of the title>\"" --json number,title`.
   A match on the ID (e.g. `EP-Checkout/ST-03`) → `EXISTS #<n>`, change nothing, say so.
2. **Body.** The card is a pointer, not the spec:
   ```markdown
   <One plain sentence: the story's Intent.>

   Spec: [<path>](https://github.com/<repo>/blob/<branch the file is on>/<path>)
   ```
   Branch = the open release branch if the file landed there, else `mainBranch`.
3. **Create.** `gh issue create --repo <repo> --title "<title>" --body-file <file>`. Take the number
   from the URL it prints. That number is the only one used from here on.
4. **Board.**
   - `.claude/scripts/board.sh add <n>`
   - `board.sh set <n> "Card type" <type>`, and when given: `Release`, `Agent`, `Model`, `Size`.
   - `board.sh status <n> <status-key>`. Only `backlog` or `ready`. Ready needs a Release and
     the owner's approval.
5. **Links.** Parent: `board.sh parent <n> <parent>`. Each blocker: `board.sh blocked-by <n> <blocker>`.
6. **Read back** `gh issue view <n> --json number,title,url` and `board.sh get <n> Status`.
   Report number, title, column, release, parent and blockers.
