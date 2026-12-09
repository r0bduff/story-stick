---
name: smoke-check
description: "Step: run the project's UAT checks against the new release candidate and load the changed pages at every configured screen size, record errors and screenshots, and post the result on the PR."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — the PR number and the rc version (e.g. `1.4.0-rc.4`).

## Verdict

`SMOKE: PASS | FAIL [<what>] | NOT RUN <why>`

## What this is, and isn't

A quick "is it obviously broken?" check before the owner spends UAT time. It doesn't prove the story
is right; the owner does that against the "Verified when" checks.

## Steps

1. **Configured?** `uat.mode` `none` → `NOT RUN: no UAT configured`. Otherwise the base URL is
   `uat.url` (or the variable named in `uat.env.url`, if set). With `uat.mode` `access`, check the
   Access variables named in `uat.env` are set, without printing values:
   `for v in <uat.env.clientId> <uat.env.clientSecret>; do [ -n "${!v}" ] && echo "$v is set" || echo "$v is MISSING"; done`.
   Missing → `NOT RUN`, naming them.
2. **UAT checks** (when `uat.smokeCommand` is set). Run it with `{rc}` replaced by the rc version.
   Failure → `FAIL` with the failing test names. Write the command so it starts with an allowed tool
   (see `loop.allowedTools`): pass the version as an argument or option the tool takes, not as a
   `VAR=… command` prefix.
3. **Pages.** `uat.pages` from config (slash-free: `.` is home), plus any route the PR adds or
   changes (read the diff). Run `node .claude/scripts/smoke.mjs "<base url>" .uat/pr-<pr> <path> ...`
   (it loads each page at every size in `viewports`). Write each path **without the leading slash**,
   `.` for the home page (`. about`): Git Bash on Windows rewrites `/about` into a Windows path. The
   script sends the Access token to the UAT site only. Playwright missing → pages `NOT RUN` with the
   install command from `docs/story-stick/workflow.md`; step 2's result still stands.
4. **Look at the screenshots** yourself (read the PNGs). Flag anything visibly broken even if the
   script passed: blank page, overlapping layout, missing content, unstyled pages, hover-only controls.
5. **Post one PR comment:**
   ```text
   Smoke check of <rc> on <base url>: PASS | FAIL
   UAT tests: passed (<k>) | failed: <names> | none configured
   | Page | <size> | <size> |
   |---|---|---|
   | / | passed | passed |
   Console errors: none | <list>
   Looked at screenshots: <what you saw>
   Screenshots saved in .uat/pr-<pr>/ on the agent's machine (not uploaded).
   ```
