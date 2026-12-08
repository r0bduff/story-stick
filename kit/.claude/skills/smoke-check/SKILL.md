---
name: smoke-check
description: "Step: run C1X's UAT checks against the new release candidate and load the changed pages at phone and desktop size, record errors and screenshots, and post the result on the PR."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — the PR number and the rc version (e.g. `0.3.0-rc.4`).

## Verdict

`SMOKE: PASS | FAIL [<what>] | NOT RUN <why>`

## What this is, and isn't

A quick "is it obviously broken?" check before Robert spends UAT time. It doesn't prove the story
is right; Robert (or the QA agent, when he asks for it) does that against the "Verified when" checks.

## Steps

1. **Environment.** `C1X_UAT_URL`, `C1X_UAT_CF_ACCESS_CLIENT_ID`, `C1X_UAT_CF_ACCESS_CLIENT_SECRET` set?
   Check without printing values:
   `for v in C1X_UAT_URL C1X_UAT_CF_ACCESS_CLIENT_ID C1X_UAT_CF_ACCESS_CLIENT_SECRET; do [ -n "${!v}" ] && echo "$v is set" || echo "$v is MISSING"; done`.
   Missing → `NOT RUN`, naming them and `docs/qa/README.md`.
2. **UAT checks.** `<uat.smokeCommand> -e C1X_EXPECTED_VERSION=<rc>`
   (`dotnet test tests/Plans.Uat.Tests -e C1X_EXPECTED_VERSION=0.3.0-rc.5`): health, environment and
   version, the plans API. Failure → `FAIL` with the failing test names. `-e` is `dotnet test`'s
   option for setting a variable in the test run; use it rather than a `C1X_EXPECTED_VERSION=… dotnet test`
   prefix, because the loop's permission rules allow commands that start with `dotnet`. (If
   `uat.smokeCommand` ever stops being a `dotnet test` command, set the variable its own way.)
3. **Pages.** `uat.pages` from config (already slash-free: `.` is home), plus any route the PR adds or changes (read the diff). Run
   `node .claude/scripts/smoke.mjs "$C1X_UAT_URL" .uat/pr-<pr> <path> ...` (phone 375×812 with touch,
   desktop 1280×800). Write each path **without the leading slash**, `.` for the home page
   (`. tote-wall`): Git Bash rewrites `/tote-wall` into a Windows path. The script sends the Access
   token to the UAT site only. Playwright missing → pages `NOT RUN` with the install command from
   `docs/story-stick/workflow.md`; step 2's result still stands.
4. **Look at the screenshots** yourself (read the PNGs). Flag anything visibly broken even if the
   script passed: blank page, overlapping layout, missing 3D canvas, unstyled content, hover-only controls.
5. **Post one PR comment:**
   ```text
   Smoke check of <rc> on <uat.url>: PASS | FAIL
   UAT tests: passed (<k>) | failed: <names>
   | Page | Phone | Desktop |
   |---|---|---|
   | / | passed | passed |
   Console errors: none | <list>
   Looked at screenshots: <what you saw>
   Screenshots saved in .uat/pr-<pr>/ on the agent's machine (not uploaded).
   ```
