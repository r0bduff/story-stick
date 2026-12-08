---
name: read-board
description: "Step: read the live board and return a compact snapshot of every column, which cards wait on a question to Robert, what is blocked, and what finished recently."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md`.

Arguments: $ARGUMENTS — optional "since <date>" for the recently-done window (default 7 days).

## Verdict

`BOARD: READ at <time>`

## Steps

1. For each column key in `statuses` (except `done`): `.claude/scripts/board.sh list <key>`, then
   `gh issue view <n> --json number,title,url,updatedAt` for each. Read `Agent` for In Progress.
2. **Release:** `board.sh release`; every issue with that Release and its column; whether all are
   In UAT; the REL record's status (`docs/requirements/releases/REL-<version>.md` on the release
   branch); the latest rc tag (`git fetch --tags; git tag --list "<tagPrefix><version>-rc.*" --sort=-v:refname | head -1`).
   For In UAT cards, the rc tag they first appeared in.
3. **Questions:** open cards labelled `question` (`gh issue list --label question --state open --json number,title`),
   with the latest comment on each (the question).
4. **Blocked:** `gh issue list --search "is:open is:blocked" --json number,title`, with what blocks each.
5. **Stale:** In Progress or In Review with no update for 2+ days.
6. **Recently done:** `gh issue list --state closed --search "closed:>=<date>" --json number,title,closedAt`.
7. Return the data as one fenced JSON block (`release`, `columns`, `questions`, `blocked`,
   `stale`, `recentlyDone`, `readAt`). The `status` workflow turns it into words.
