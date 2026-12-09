---
name: move-card
description: "Step: move a card to another board column, enforcing which moves agents may make, and leave a plain-language note when it goes backward."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — `<card#> <status-key> [reason]`. Keys from `statuses` in
`.claude/story-stick.json`: `backlog`, `ready`, `inProgress`, `inReview`, `uat`, `done`.

## Verdict

`CARD: MOVED #<n> <from> → <to> | ALREADY THERE | REFUSED <why>`

## Allowed moves for agents

| From | To | When |
|---|---|---|
| Ready | In progress | `claim` |
| In progress | In review | PR opened |
| In review | In progress | review sent it back |
| In review | In UAT | `review` merged it and UAT serves the new rc (right after the merge when UAT isn't configured) |
| In UAT | Done | `ship-release finish` after production is live |
| In UAT | Ready | `revert-story`, only when the owner asked for it |

Agents never move a card to **Backlog**, or **Ready** from Backlog (the owner approves work).
Questions don't move cards: they use the `question` label (`record-decision`). Anything outside the
table → `REFUSED`, saying who can make the move.

## Steps

1. Current column: `.claude/scripts/board.sh get <n> Status`. Same as target → `ALREADY THERE`.
2. Check the table. Not allowed → `REFUSED`.
3. `board.sh status <n> <status-key>`.
4. Moving backward needs a reason. Post it (`gh issue comment <n> --body "<plain reason and what
   happens next>"`) and release the claim: `board.sh clear <n> "Claimed by"`.
5. Read the column back and report it.
