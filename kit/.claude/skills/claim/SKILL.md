---
name: claim
description: "Step: claim one Ready card in the open release that nothing blocks and that has no open question, for this agent session, so no other agent builds it; find its requirement file; report who holds it."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — a card number, or nothing (pick the next one).

## Verdict

`CLAIM: CLAIMED #<n> <spec path> | ALREADY MINE #<n> | TAKEN #<n> by <session> | NOT READY #<n> <why> | NOTHING READY`

## Steps

1. **Session name.** `$STORY_STICK_AGENT` if set; otherwise make one now,
   `agent-<YYYYMMDD-HHMM>-<4 random letters>`, and use it for the rest of this run.
2. **Open release.** `board.sh release` gives the version. None → `NOTHING READY: no open release
   branch`. Only cards in this release are claimable.
3. **Pick.** With no number, in this order:
   - **Sent back first:** `board.sh list inProgress <version>`, the first card whose `Claimed by`
     (`board.sh get <n> "Claimed by"`) is empty (review returned it; its branch and PR exist).
   - **Then new work:** `board.sh ready <version>` (skips blocked cards and cards labelled
     `question`). Ties go to `docs/requirements/BUILD-ORDER.md` order, then lowest number.
   Neither → `NOTHING READY`.
4. **Check it.** Release must equal the open version; status Ready (or In progress with empty
   `Claimed by`); no `question` label; not blocked. `Claimed by` = this session → `ALREADY MINE`;
   someone else → `TAKEN`. Otherwise → `NOT READY`, naming why.
5. **Find the spec.** The card body's `Spec:` link gives the file (`EP-<Name>/ST-NN_…`, `CR-NN_…`
   or `defects/DF-NNN_…`). It must exist on the release branch
   (`git fetch origin && git cat-file -e origin/release/<version>:<path>`). No link or no file →
   `record-decision <n> "This card has no requirement file on release/<version>. Which file is its spec?"`
   and `NOT READY`.
6. **Claim.**
   - `board.sh set <n> "Claimed by" "<session>"`
   - `board.sh status <n> inProgress`
   - `gh issue edit <n> --add-assignee @me`
   - `gh issue comment <n> --body "Claimed by <session>. Building now."`
7. **Confirm.** Read `Claimed by` again. Not this session → another agent won the race: `TAKEN`,
   don't build, don't undo their claim.

Report the card number, title, spec path, its Agent (Back end / Front end) and Model fields, and
the session name after the verdict.
