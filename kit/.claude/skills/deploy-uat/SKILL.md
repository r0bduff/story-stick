---
name: deploy-uat
description: "Step: after a story merges into the release branch, wait for the automatic UAT deploy of that commit, confirm the release candidate is serving, and fall back to the Deploy to UAT button only if no run started."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — the merge commit SHA on the release branch.

## Verdict

`DEPLOY UAT: SERVING <rc tag> at <url> | FAILED <why> | NOT CONFIGURED`

## Steps

1. **Config.** `uat.deployWorkflow` and `uat.url` from `.claude/story-stick.json`. Missing →
   `NOT CONFIGURED`. Never deploy some other way.
2. **Find the automatic run.** Merging into `release/*` starts it. Poll for up to 2 minutes:
   `gh run list --workflow <deployWorkflow> --commit <sha> --json databaseId,status,conclusion --limit 1`.
3. **No run started** (automation not set up yet, or it was skipped): press the button yourself,
   `gh workflow run <deployWorkflow> --ref <release branch>`, then find that run the same way. Say
   that the automatic trigger didn't fire.
4. **Wait for it.** `gh run watch <id> --exit-status`. Failure → `FAILED`, quoting the failing step
   from `gh run view <id> --log-failed` (last lines only).
5. **Which candidate?** The run tags the commit `vX.Y.Z-rc.N`. Read it back:
   `git fetch --tags && git tag --points-at <sha> --list "<tagPrefix>*-rc.*"`.
6. **Confirm it serves.** Request `uat.url` and expect a 2xx/3xx response. With Cloudflare Access in
   front, send the `CF-Access-Client-Id` / `CF-Access-Client-Secret` headers from the environment.
   Not serving within 2 minutes → `FAILED`.
7. Report the rc tag, the URL and the commit.

UAT always shows the whole release branch, so every story already merged is in this candidate too.
