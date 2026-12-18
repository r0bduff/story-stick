---
name: run-checks
description: "Step: run the configured build and test commands once on the current commit and produce a receipt; reuse a receipt only when nothing changed."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — none, or `all` to run every check whatever changed.

## Verdict

`CHECKS: PASS <count> | FAIL [<names>] | NOT CONFIGURED`

## Steps

**Run `bash .claude/scripts/checks.sh` (or `... checks.sh all`).** It does steps 3 to 7 below: it prints
one line per check and the receipt block, writes the receipt, and on a failure names the check, its full log
under `.uat/checks/` and the error lines. Open that log only for the lines you need. The steps below say
what it does, and are the fallback if the script can't run.

1. **Commands come from config, never memory**: `checks` in `.claude/story-stick.json`, in order.
   Empty or missing → `NOT CONFIGURED`. Say so plainly; never call that a pass.
2. **Commit first.** Uncommitted changes mean the receipt would prove nothing. If
   `git status --porcelain` shows changes, commit them (or stop and say why).
3. **Reuse only when identical.** Tree = `git rev-parse HEAD^{tree}`. If
   `.uat/receipts/<tree>.json` exists, every result in it is `pass`, and its command list matches
   config exactly, reuse it and say "reused receipt for this exact code." Otherwise run.
4. **Scope.** On a `story/` or `fix/` branch without `all`: changed files =
   `git diff --name-only origin/release/<board.sh release>...HEAD`. Skip a check whose `paths` regex
   (in config) matches none of them, and record it as **skipped (no changes under its paths)**: CI
   still runs every check on the PR. Any other branch, `all`, or a check with no `paths` → run it.
   **api client failed** = the change altered the API the web app calls. Run
   `npm --prefix web run api:generate`, commit `web/src/app/api/`, and run `run-checks` again: the web
   checks now run too, because `web/` changed. That's how a back-end change gets its front-end check.
5. **Run** each remaining command in order. Record command, pass/fail, a count if the tool prints one (tests
   passed, warnings), and the last 40 lines of output for any failure. **Stop at the first
   failure** → `FAIL`, naming the check and quoting the error lines that matter.
6. **Write the receipt** to `.uat/receipts/<tree>.json` (`.uat/` is gitignored):
   ```json
   {"head": "<sha>", "tree": "<tree sha>", "createdAt": "<ISO time>",
    "results": [{"name": "tests", "command": "npm test", "status": "pass", "count": "48 tests"}]}
   ```
7. **Hand back a receipt block** the caller pastes into the PR:
   ```text
   Checks on <short sha>
   - build: passed
   - tests: passed (48 tests)
   - lint: failed (see below)
   ```
   Fix-and-rerun is the caller's job. Never edit tests or config to make a check pass.
