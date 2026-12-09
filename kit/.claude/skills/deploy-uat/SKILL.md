---
name: deploy-uat
description: "Step: after a merge into the release branch, make sure the project's UAT deploy workflow runs for it (automatically or by pressing its button), wait for it, and confirm UAT's health endpoint reports the new release candidate."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — the merge commit SHA on the release branch.

## Verdict

`DEPLOY UAT: SERVING <version>-rc.<n> | SKIPPED docs-only | FAILED <why> | NOT CONFIGURED`

## Steps

1. **Config.** `uat.mode` `none`, or no `uat.deployWorkflow` → `NOT CONFIGURED` (the card still moves
   to In UAT: it's merged and waiting for the release). Never deploy some other way.
2. **Docs-only?** If every file the merge changed matches `docs.docsOnlyPaths`
   (`git diff --name-only <sha>^ <sha>`), nothing deploys: `SKIPPED docs-only`.
3. **Find the run.** `uat.autoDeploy` true: the merge started it. Poll up to 2 minutes with
   `gh run list --workflow <deployWorkflow> --branch release/<version> --json databaseId,headSha,status,conclusion --limit 5`
   for `headSha == <sha>`. `autoDeploy` false, or no run appeared: press the button,
   `gh workflow run <deployWorkflow> --ref release/<version>`, and find that run the same way.
4. **Wait.** `gh run watch <id> --exit-status`. Failure → `FAILED`, quoting the failing step from
   `gh run view <id> --log-failed` (last lines only).
5. **Which candidate.** If the workflow tags the commit: `git fetch --tags && git tag --points-at <sha> --list "<tagPrefix><version>-rc.*"`.
6. **UAT serves it** (only when `uat.health` is set). A deploy can take a few minutes to go live. Poll
   `GET <uat.url><uat.health>` every 30 s for up to 10 minutes until it reports the new version.
   With `uat.mode` `access`, send the Access headers from the variables named in `uat.env`
   (`CF-Access-Client-Id` from `$<uat.env.clientId>`, `CF-Access-Client-Secret` from
   `$<uat.env.clientSecret>`; never print them, never `curl -v`). Variables missing → `FAILED`, naming
   them. Still the old version after 10 minutes → `FAILED: UAT still on <old>`.
7. Report the rc, the commit and the URL.
