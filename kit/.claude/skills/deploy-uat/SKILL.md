---
name: deploy-uat
description: "Step: after a merge into the release branch, make sure C1X's Deploy to UAT workflow runs for it (automatic once CR-06 ships, the button before that), wait for it, and confirm UAT's health endpoint reports the new release candidate."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — the merge commit SHA on the release branch.

## Verdict

`DEPLOY UAT: SERVING <version>-rc.<n> | SKIPPED docs-only | FAILED <why> | NOT CONFIGURED`

## Steps

1. **Config.** `uat.deployWorkflow`, `uat.url`, `uat.health`. Missing → `NOT CONFIGURED`. Never
   deploy some other way.
2. **Docs-only?** If every file the merge changed is under `docs/`, `prototypes/` or is `*.md`
   (`git diff --name-only <sha>^ <sha>`), C1X doesn't deploy it (RP-D10): `SKIPPED docs-only`.
3. **Automatic or button?** If `.github/workflows/<deployWorkflow>` on the release branch has a
   `push:` trigger (CR-06 shipped), find the run it started: poll up to 2 minutes with
   `gh run list --workflow <deployWorkflow> --branch release/<version> --json databaseId,headSha,status,conclusion --limit 5`
   for `headSha == <sha>`. No `push:` trigger (before CR-06), or no run appeared: press the button,
   `gh workflow run <deployWorkflow> --ref release/<version>`, and find that run the same way.
4. **Wait.** `gh run watch <id> --exit-status`. Failure → `FAILED`, quoting the failing step from
   `gh run view <id> --log-failed` (last lines only).
5. **Which candidate.** The run tags the commit: `git fetch --tags && git tag --points-at <sha> --list "v<version>-rc.*"`.
6. **UAT serves it.** The VM pulls `:uat` every ~5 minutes. Poll `GET <uat.url><uat.health>` every
   30 s for up to 10 minutes, sending the Access headers from the environment
   (`CF-Access-Client-Id: $C1X_UAT_CF_ACCESS_CLIENT_ID`, `CF-Access-Client-Secret: $C1X_UAT_CF_ACCESS_CLIENT_SECRET`;
   never print them, never `curl -v`). Done when it reports version `<version>-rc.<n>`. Env vars
   missing → `FAILED`, pointing to `docs/qa/README.md`. Still the old version after 10 minutes →
   `FAILED: UAT still on <old>; check the VM's update timer`.
7. Report the rc, the commit and the URL.
