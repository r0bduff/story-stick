---
name: smoke-check
description: "Step: load the changed pages on UAT at desktop and mobile size, record errors and screenshots, and post the result on the PR."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — the PR number (merged or open) and the rc tag being checked.

## Verdict

`SMOKE: PASS <pages> | FAIL [<page: problem>] | NOT RUN <why>`

## What this is, and isn't

A quick "is it obviously broken?" check before Robert spends UAT time. It proves pages load
without errors. It does **not** prove the feature is right. Robert's UAT does that.

## Steps

1. **Pages.** `uat.pages` from config, plus any route the PR adds or changes (read the diff:
   Angular routes, new components on existing pages). List them.
2. **Run.** `node .claude/scripts/smoke.mjs <uat.url> .uat/pr-<pr> <path> <path> ...`
   Playwright missing → `NOT RUN`, with the install command from `docs/story-stick/workflow.md`.
3. **Look at the screenshots** yourself (read the PNGs). Flag anything visibly broken even if the
   script passed: blank page, overlapping layout, missing 3D canvas, unstyled content.
4. **Configurator pages:** if the PR touches the configurator, also change one dimension in the UI
   and confirm the model and any shown measurements update. Say exactly what you tried.
5. **Post one PR comment:**
   ```text
   Smoke check of <rc tag> on <uat.url>: PASS | FAIL
   | Page | Desktop | Mobile |
   |---|---|---|
   | / | passed | passed |
   Console errors: none | <list>
   Looked at screenshots: <what you saw>
   Screenshots saved in .uat/pr-<pr>/ on the agent's machine (not uploaded).
   ```
