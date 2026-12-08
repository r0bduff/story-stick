---
name: build
model: sonnet
effort: high
description: "Workflow: take the next Ready issue in the open release (or a sent-back one), build it on a linked branch, run checks, open a draft PR, record what was built, and move the card to In Review."
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
Adapted from DevStride's Build workflow (MIT): start → build → hand to review.

Arguments: $ARGUMENTS — an issue number, or nothing for the next one in the open release.

## Steps

| # | Step | On failure |
|---|---|---|
| 1 | `claim` | NOTHING READY / TAKEN / NOT READY → report and stop |
| 2 | `branch` | stop; report what blocks it |
| 3 | Read the work | unclear → `record-decision`, stop |
| 4 | Implement | needs a choice → `record-decision`, stop |
| 5 | `run-checks` | fix and re-run up to 3 times; still failing → `move-card needsRobert`, stop |
| 6 | `open-pr` | stop; report |
| 7 | `update-issue` | report, continue |
| 8 | `move-card <n> inReview` | report |
| 9 | Recap | — |

### 3. Read the work

The issue body, every comment, linked decision records (Accepted only), the parent epic, and
blocking issues that are done. **Sent back** (a PR already exists): also read the latest review
comment; the fix list there is the work.

### 4. Implement

- Build exactly what the acceptance criteria say. Anything extra is a follow-up
  (`create-story deferred #<n>`), not scope creep.
- Write or update tests that would fail if a criterion broke.
- Commit in small steps; messages say what changed and end with `Refs #<n>`.
- **Robert-writes parts.** If the technical notes say `Robert writes: <part>`, build everything
  around it (setup, wiring, types, tests), leave that part as a clear stub with a TODO describing
  inputs, outputs and the tests it must pass, open the PR, and move the card to Needs Robert with
  "Ready for you to write <part>". Don't write it for him.

### 9. Recap

```text
Built
- **<Outcome headline> (#<n>).** <now / before>
Checked
- <each check: passed / failed / not run / not configured>
Next
- Review runs in a separate session. PR: <link> into release/<version>
Steps the agent does
- review: code and security review, merge into release/<version>, UAT deploy, smoke check
Steps you must do
- nothing required from you
```
