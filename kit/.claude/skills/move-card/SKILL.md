---
name: move-card
description: "Step: move an issue to another board column, enforcing which moves agents may make, and leave a plain-language note when it goes backward or to Needs Robert."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — `<issue#> <status-key> [reason]`. Status keys come from `statuses` in
`.claude/story-stick.json`: `backlog`, `ready`, `inProgress`, `inReview`, `uat`, `accepted`,
`needsRobert`, `done`.

## Verdict

`CARD: MOVED #<n> <from> → <to> | ALREADY THERE | REFUSED <why>`

## Allowed moves for agents

| From | To | When |
|---|---|---|
| Ready | In Progress | `claim` |
| In Progress | In Review | PR opened |
| In Review | In Progress | review sent it back |
| In Review | In UAT | merged into the release branch and deployed |
| any | Needs Robert | a question or decision |
| In UAT, Accepted | Ready | `revert-story`, only when Robert asked for it |

Agents never move a card to **Accepted** (Robert's acceptance after UAT), **Done** (happens when
the release reaches production and the issue closes), or **Backlog**. Anything outside the table →
`REFUSED`, saying who can make the move.

## Steps

1. Read the current column: `.claude/scripts/board.sh get <n> Status`. Same as target →
   `ALREADY THERE`.
2. Check the table. Not allowed → `REFUSED`.
3. `board.sh status <n> <status-key>`.
4. Moving backward or to Needs Robert needs a reason. Post it:
   `gh issue comment <n> --body "<plain-language reason and what happens next>"`, and release the
   claim so the next agent can pick it up: `board.sh clear <n> Agent`.
5. Read the column back and report it.
