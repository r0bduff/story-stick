---
name: review-code
description: "Step: as an agent that did not build it, check a PR against its issue's acceptance criteria, run Claude Code's built-in code review (and security-check when APIs, endpoints, auth or config change), fix what must be fixed, and report in plain language."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — the PR number.

## Verdict

`REVIEW: PASS | FIXED <k> | SENT BACK <reason> | QUESTION <question>`

## Who may review

The reviewer must not be the session that built it. Compare `$STORY_STICK_AGENT` (or this run's session
name) with the card's `Claimed by` field. Same → stop and say a fresh agent must review.

## Steps

1. **Check out the PR branch.** `gh pr checkout <pr>`, then `git fetch origin`.

2. **Acceptance criteria (ours; the built-in review doesn't know them).** The PR's `Card: #<n>` and
   `Spec:` lines give the card and the requirement file; read the file on the PR branch (its ACs,
   numbered `ST-NN.AC<n>`, and "Verified when"), plus its golden cases. For each AC, find the
   evidence: a test named after it, or for UI a stated manual check and screenshots at phone and
   desktop. No evidence = not met = **must fix**. Also check C1X's agent rules: the story's
   `## Implementation notes` are filled; no requirement text, golden-case value or decision was
   changed; a Back end card stayed out of `web/`; tests load golden cases from JSON.

3. **Code review (built in).** Run Claude Code's bundled `code-review` skill on the PR:
   `/code-review high <pr>`. It reports correctness bugs and follows the repo's `REVIEW.md`. Wait for
   its findings before continuing. Don't pass `--fix` or `--comment`: findings are sorted in step 5
   and posted once in step 7.

4. **Security review, when it applies.** Run the `security-check` skill if the diff
   (`gh pr diff <pr> --name-only`, plus the content) touches any of:
   - API endpoints: controllers, `[Http*]` attributes, minimal API `Map*` calls, request/response models
   - auth, CORS, middleware, `Program.cs`, `appsettings*.json`
   - pattern or file generation and downloads
   - `.github/workflows/`, deploy scripts, Cloudflare or Proxmox config
   - anything reading secrets or environment variables
   Not triggered → say "security check: not needed (no API, auth, config or deploy changes)".
   Either way, go on to step 5: the security report is one input to this review, not its end.

5. **Sort every finding** from steps 2–4:
   - **Must fix:** an unmet criterion, a correctness bug, any security finding of HIGH severity.
   - **Must fix or ask:** a MEDIUM security finding. Fix it, or `record-decision` if fixing changes
     behaviour. Never defer it silently.
   - **Should fix:** real but not blocking.
   - **Note:** cleanup and style.

6. **Act:**
   - Must-fix you can fix confidently → fix on the branch, commit, run `run-checks`. `FIXED <k>`.
     If a security fix was made, run `security-check` again.
   - Must-fix that needs a design choice → `record-decision`, `QUESTION`.
   - Must-fix too big for here → `SENT BACK`, with exactly what to change.
   - Should-fix: fix if small; otherwise `create-story deferred #<n>`.
   - Notes: mention only.

7. **Post one PR comment** in plain language: the verdict; each criterion met / not met; code
   review findings and what happened to each; security check result (or "not needed" and why);
   what was fixed; follow-ups filed (numbers); anything not checked.
