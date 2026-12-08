# Build/review loop on Robert's PC

## Why

Robert runs only `plan`, `create-story`, `defect` and `ship-release`. Everything between a card
reaching Ready and the release PR has to run without him. Review needs a fresh session, which a skill
can't start, so something outside the skills starts each session. Agreed: it runs on his PC ("if my PC
isn't on, Claude Code isn't running anyway").

## Design

- **`.claude/scripts/run-loop.sh`** (bash, Git Bash on Windows): `start` (background), `run`
  (foreground), `stop`, `status`.
- **Each step is a fresh headless session:** `claude -p "/build <n>" --model <card's Model>` or
  `claude -p "/review" --model opus`. Fresh process = fresh session, so review is never the builder.
- **Order each round:** In review cards first (oldest), then sent-back In progress cards with no
  `Claimed by`, then the first Ready card (`board.sh ready`, which skips blocked and `question` cards).
  Cards labelled `question` are skipped everywhere. Nothing left → the loop exits.
- **Own worktree** at `.uat/loop/worktree` (gitignored), so the loop never switches branches in
  Robert's checkout. Each step starts from a clean detached `origin/release/<version>`.
- **One loop at a time:** a lock directory with the PID; a stale lock (dead PID) is cleared.
- **Stops when:** nothing to do; `run-loop.sh stop`; the same step on the same card twice in a row
  with no change (no progress); 30 steps (`loop.maxSteps`); the worktree isn't clean.
- **Permissions:** headless sessions use `--permission-mode acceptEdits` and an allow-list from
  `loop.allowedTools` in config (git, gh, dotnet, npm, npx, node, board.sh, curl, file tools, Skill,
  subagents for `/code-review`). Anything else is denied, never bypassed.
- **Logs:** `.uat/loop/loop.log` (one line per step) and one log per step session.
- **Started by:** `plan`, `create-story` (Ready), `defect` (Ready) and `cut-release` finish with
  `bash .claude/scripts/run-loop.sh start`. `status` shows whether it's running.

## Not in this

Scheduling, notifications, parallel builds. One card at a time keeps UAT deploys in order.
