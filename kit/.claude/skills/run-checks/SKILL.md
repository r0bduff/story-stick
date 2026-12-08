---
name: run-checks
description: "Step: run the configured build and test commands once on the current commit and produce a receipt; reuse a receipt only when nothing changed."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.
Receipt idea adapted from DevStride's `verification-receipts.md` (MIT).

Arguments: $ARGUMENTS — none.

## Verdict

`CHECKS: PASS <count> | FAIL [<names>] | NOT CONFIGURED`

## Steps

1. **Commands come from config, never memory**: `checks` in `.claude/story-stick.json`, in order.
   Empty or missing → `NOT CONFIGURED`. Say so plainly; never call that a pass.
2. **Commit first.** Uncommitted changes mean the receipt would prove nothing. If
   `git status --porcelain` shows changes, commit them (or stop and say why).
3. **Reuse only when identical.** Tree = `git rev-parse HEAD^{tree}`. If
   `.uat/receipts/<tree>.json` exists, every result in it is `pass`, and its command list matches
   config exactly, reuse it and say "reused receipt for this exact code." Otherwise run.
4. **Run** each command in order. Record command, pass/fail, a count if the tool prints one (tests
   passed, warnings), and the last 40 lines of output for any failure. **Stop at the first
   failure** → `FAIL`, naming the check and quoting the error lines that matter.
5. **Write the receipt** to `.uat/receipts/<tree>.json` (`.uat/` is gitignored):
   ```json
   {"head": "<sha>", "tree": "<tree sha>", "createdAt": "<ISO time>",
    "results": [{"name": "api tests", "command": "dotnet test --nologo", "status": "pass", "count": "48 tests"}]}
   ```
6. **Hand back a receipt block** the caller pastes into the PR:
   ```text
   Checks on <short sha>
   - api build: passed
   - api tests: passed (48 tests)
   - web build: failed (see below)
   ```
   Fix-and-rerun is the caller's job. Never edit tests or config to make a check pass.
