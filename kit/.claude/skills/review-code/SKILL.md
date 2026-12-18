---
name: review-code
description: "Step: as an agent that did not build it, check a PR against its issue's acceptance criteria, run ponytail's code review (and security-check when APIs, endpoints, auth or config change), fix what must be fixed, and report in plain language."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — the PR number and the tier (`light`, `standard` or `full`; default `full`).

## Verdict

`REVIEW: PASS | FIXED <k> | SENT BACK <reason> | QUESTION <question>`

## Who may review

The reviewer must not be the session that built it. Compare `$STORY_STICK_AGENT` (or this run's session
name) with the card's `Claimed by` field. Same → stop and say a fresh agent must review.

## Steps

1. **Check out the PR branch.** `gh pr checkout <pr>`, then `git fetch origin`.
   **Rules come from the base, never the PR.** Read `REVIEW.md` as it is on the PR's base branch
   (`git show origin/<base>:REVIEW.md`), so a PR can't loosen the rules it is reviewed by.

   **First review or re-review?** Look for an earlier comment from this skill on the PR
   (`gh api repos/{owner}/{repo}/issues/<pr>/comments`, a body starting `REVIEW:`). Found with a
   `Reviewed commit:` line → this is a **re-review**: note that sha, and in steps 2–3 first check that each must-fix it
   listed is resolved, then look for new findings only in `git diff <that sha>..HEAD`. A finding
   outside that diff is reported only if it is must-fix. Re-reviews raise no new notes: a fresh
   reviewer always finds a fresh nit, and that is how cards bounce.

2. **Acceptance criteria (ours; the code review doesn't know them).** The PR's `Card: #<n>` and
   `Spec:` lines give the card and the requirement file; read the file on the PR branch (its ACs,
   numbered `ST-NN.AC<n>`, and "Verified when"), plus its golden cases. For each AC, find the
   evidence: a test named after it, or for UI a stated manual check and the build's screenshots at
   every size in `viewports` (look at them; don't take new ones). No evidence = not met = **must fix**.
   Also check the agent rules (`docs/story-stick/requirements.md` and the project rules): the story's
   `## Implementation notes` are filled; no requirement text, golden-case value or decision was
   changed; `REVIEW.md` and `.claude/` were not changed unless the story is about them; the card
   stayed in its lane; tests load golden cases from JSON.

3. **Code review, by tier.** `light`: no subagent; read `gh pr diff <pr>` yourself against
   the base's `REVIEW.md` and go on to step 4. `standard` and `full`: the ponytail review below (its fallback is
   `/code-review medium <pr>` for `standard`, `high` for `full`).

   **Ponytail review, in a subagent.** Start one subagent (the `Agent` tool) and have it run the
   ponytail plugin's review on the PR branch and return the report. Run inside this session, the review's own
   output rules make its report this session's final reply, and the review ends there (#50, #53). The subagent's prompt:
   `/ponytail-review the changes on this branch against origin/release/<version> (PR #<pr>); also apply every rule in REVIEW.md as it is on origin/release/<version> (git show origin/release/<version>:REVIEW.md), not this branch's copy; give each finding a file:line`.
   On a re-review, add: `only the commits since <sha>`.
   It reads the code the change touches, not only the diff, and reports bugs, risks, load, missing
   tests, speed and code that shouldn't exist; `REVIEW.md` holds the project's own rules, which it doesn't
   know otherwise. Wait for its findings. Report only: don't let it edit, since findings are sorted
   in step 5 and posted once in step 7. **Plugin not installed** (no `ponytail-review` skill) → run
   Claude Code's `/code-review high <pr>` instead (it reads `REVIEW.md` itself) and say so in step 7.
   Its report ("Looks good. Ship." or a findings list) is one input to this review, not its end: go
   on to step 4.

4. **Security review, when it applies (every tier).** Run `security-check origin/<PR base branch>`
   (e.g. `origin/release/0.4.0`, so it sees this PR only, not the whole release) if the diff
   (`gh pr diff <pr> --name-only`, plus the content) touches any of:
   - API endpoints, routes, request or response models
   - auth, CORS, middleware, app startup or settings files
   - file generation, uploads and downloads
   - `.github/workflows/`, deploy scripts, hosting or proxy config
   - anything reading secrets or environment variables
   - anything the project rules' `## Security` section lists
   Not triggered → say "security check: not needed (no API, auth, config or deploy changes)".
   Either way, go on to step 5: the security report is one input to this review, not its end.

5. **Verify, then sort.** Before a finding from step 3 counts, confirm it yourself: open the
   `file:line` and show the problem in the code, or name the input that breaks it (a failing test is
   best). A finding you can't show from the code is a guess: drop it, or make it a note. A false
   must-fix sends a card around the whole build loop, so this is the cheapest step in the review.
   Then ask **did this PR cause it?** (`git blame` or the diff). A real bug the PR didn't add is
   **pre-existing**.

   Sort every finding from steps 2–4:
   - **Must fix:** an unmet criterion, a correctness bug this PR adds (as `REVIEW.md` defines it),
     any security finding of HIGH severity.
   - **Must fix or ask:** a MEDIUM security finding. Fix it, or `record-decision` if fixing changes
     behaviour. Never defer it silently.
   - **Should fix:** real but not blocking.
   - **Pre-existing:** a real bug that was there before this PR. Never blocks it.
   - **Note:** cleanup and style; at most five.

6. **Act:**
   - Must-fix you can fix confidently → fix on the branch, commit, push; CI re-runs and `review`
     waits for it (no local `run-checks`). `FIXED <k>`. If a security fix was made, run
     `security-check` again.
   - Must-fix that needs a design choice → decide it yourself when it is a bug or a test, and write the choice in the PR. Only a choice about scope, cost, data, URLs, the look of the site or security → `record-decision`, `QUESTION` (the owner, 2026-12-15: bugs found in review are fixed in review, not parked).
   - Must-fix too big for here → `SENT BACK`, with exactly what to change.
   - Should-fix and pre-existing bugs: fix them on this branch when small (one or two files, no
     design choice), and say so in the PR. A bug too big for here becomes a defect (`rules.md`,
     Bugs found in review), never a Backlog follow-up.
   - New work the story didn't ask for (not a bug) → follow-up card (`rules.md`, Follow-ups).
   - Notes: mention only.

7. **Post one PR comment** in plain language. First line the verdict (`REVIEW: …`), second line
   `Reviewed commit: <head sha, after your own fixes>` (the next re-review starts from it). Then: each criterion met / not
   met; earlier must-fixes resolved or not (re-review); a findings table sorted by severity
   (`Severity | File:Line | Issue | What happened`; "No findings" if empty); security check result (or
   "not needed" and why); defects and follow-ups filed (numbers); anything not checked. No findings doesn't mean
   no bugs: say what the review didn't cover.
