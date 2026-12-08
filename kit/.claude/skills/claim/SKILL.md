---
name: claim
description: "Step: claim one Ready, unblocked issue in the open release for this agent session so no other agent builds it; report who holds it."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — an issue number, or nothing (pick the next one).

## Verdict

`CLAIM: CLAIMED #<n> | ALREADY MINE #<n> | TAKEN #<n> by <agent> | NOT READY #<n> | NOTHING READY`

## Steps

1. **Session name.** Use `$STORY_STICK_AGENT` if set; otherwise make one now, `agent-<YYYYMMDD-HHMM>-<4 random letters>`,
   and use the same name for the rest of this run.
2. **Open release.** `board.sh release` gives the version (e.g. `0.3.0`). None →
   `NOTHING READY: no open release branch; Robert runs cut-release`. Only stories in this release
   are claimable.
   **Pick.** With no number, take work in this order:
   - **Sent back first:** `.claude/scripts/board.sh list inProgress <version>`, the first issue whose
     `board.sh get <n> Agent` is empty (review returned it; its branch and PR already exist).
   - **Then new work:** `board.sh ready <version>`, the first number.
   Neither → `NOTHING READY`, stop.
3. **Check it is claimable.** `board.sh get <n> Release` must equal the open version. Status must
   be Ready, or In Progress with an empty Agent, and
   `board.sh get <n> Agent` must be empty. Agent equals this session → `ALREADY MINE`. Agent is
   someone else → `TAKEN`. Any other status, or the issue appears in
   `gh issue list --search "is:open is:blocked"` → `NOT READY`, naming why.
4. **Claim.**
   - `board.sh set <n> Agent "<session>"`
   - `board.sh status <n> inProgress`
   - `gh issue edit <n> --add-assignee @me`
   - `gh issue comment <n> --body "Claimed by <session>. Building now."`
5. **Confirm.** Read `board.sh get <n> Agent` again. If it is not this session, another agent won
   the race: say `TAKEN` and do not build. Do not undo the other agent's claim.

Report the issue number, title and session name after the verdict.
