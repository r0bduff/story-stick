---
name: build
model: sonnet
effort: high
description: "Workflow: take the next Ready card in the open release (or a sent-back one), build its story file on story/<EP>/<ST-NN> or fix/DF-NNN per C1X's agent rules, run checks, fill in the story's implementation notes, open the PR into the release branch, and move the card to In review."
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
Adapted from DevStride's Build workflow (MIT): start → build → hand to review.

Arguments: $ARGUMENTS — a card number, or nothing for the next one in the open release.

**C1X's agent rules apply in full:** `docs/requirements/README.md` → "Agent rules" (1–10) and
"Phones first". This skill is how they're carried out; where they differ, the README wins.

## Steps

| # | Step | On failure |
|---|---|---|
| 1 | `claim` | NOTHING READY / TAKEN / NOT READY → report and stop |
| 2 | Model check | report only |
| 3 | `branch` | stop; report what blocks it |
| 4 | Read the work | unclear → `record-decision`, stop |
| 5 | Implement | needs a choice → `record-decision`, stop |
| 6 | `run-checks` | fix and re-run up to 3 times; still failing → `record-decision` with the failure, stop |
| 7 | Implementation notes | — |
| 8 | `open-pr` | stop; report |
| 9 | `move-card <n> inReview` | report |
| 10 | Recap | — |

### 2. Model check

The card's **Model** field (Sonnet / Opus) says which model should build it. If this session runs a
different one, say so in the recap (the loop starts each build on the card's model; a hand-started
build just reports it).

### 4. Read the work

Exactly the README's read set: `CLAUDE.md`, the epic's `epic.md` and `decisions.md`, the story (or
CR, or defect) file, its golden cases, and the design-doc sections it cites. For a CR, also the
story it changes. **Sent back** (a PR already exists): also the latest review comment on the PR;
its fix list is the work. Nothing else unless the story needs it.

### 5. Implement

- Build only what the story says. Anything else is a follow-up (`create-story deferred #<n>`).
- **Code the ponytail way** (the ponytail plugin, level `full`; its startup hook turns it on). Not
  loaded? Follow its rule anyway: the smallest change that fully solves the story; reuse what the
  codebase, standard library or an installed package already has before writing new code; no options,
  layers or "for later" code nobody asked for; never cut validation, error handling, security or
  accessibility.
- **Lane:** the card's Agent field. Back end stays out of `web/` (unless the story names a `web/`
  file); Front end works in `web/`. Respect the layer rules in `CLAUDE.md`.
- **Tests prove the ACs:** each AC gets a test named after it (`ST02_AC3_…`, `DF007_…`); golden cases
  are loaded from `golden-cases.json`, never copied. Front-end stories add Playwright tests at phone
  (375×812, touch) and desktop (1280×800) and take screenshots of every screen touched, both sizes.
- A defect fix adds a test that fails without it, and the golden case the defect file asks for.
- Never change requirement text, golden-case expected values or decisions. If one looks wrong:
  `record-decision`, stop.
- Commit in small steps; messages say what changed and end with `Card: #<n>`.
- Keep usage lean (README rule 10): no brainstorming or plan-writing skills, no subagents per task,
  quiet test output, don't poll CI.

### 7. Implementation notes

Fill the story file's `## Implementation notes` on this branch (the only part of a requirement file
a build agent edits): what was built, decisions you made that the story left open, anything not
done and why, and the tests that prove each AC. A defect: fill `## Fix notes` and set
`Fixed in build` to "pending UAT".

### 10. Recap

```text
Built
- **<Outcome headline> (<EP>/<ST-NN>, #<n>).** <now / before>
Checked
- <each check: passed / failed / not run / not configured>
Next
- Review runs in a separate session. PR: <link> into release/<version>
Steps the agent does
- review: code and security review, merge into release/<version>, UAT deploy, smoke check
Steps you must do
- nothing required from you
```
