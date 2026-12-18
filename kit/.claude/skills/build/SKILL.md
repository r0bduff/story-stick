---
name: build
description: "Workflow: take the next Ready card in the open release (or a sent-back one), build its story file on story/<EP>/<ST-NN> or fix/DF-NNN per the agent rules, run checks, fill in the story's implementation notes, open the PR into the release branch, and move the card to In review."
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
Start → build → hand to review.

Arguments: $ARGUMENTS — a card number, or nothing for the next one in the open release. The loop may
pass up to 3 numbers: a **batch** (see below).

## Batches

Cards in the same epic that carry the same `batch:<name>` label (set by the owner or a senior-dev
review, for tight clusters that touch the same files) can be built together as one PR. The loop
picks the batch: the first card plus up to 2 Ready, unblocked mates. With several numbers:
- `claim` each card (one that comes back TAKEN or NOT READY drops out; the rest go ahead).
- One branch, named for the first card (`branch <first>`), and one PR for all of them.
- Read and build the cards one at a time, in the order given: **one commit per card**, each ending
  `Card: #<n>`, and each card's own implementation notes.
- `open-pr` with every card; `move-card <n> inReview` for each.
- Sent back: the PR's review comment covers every card on it.

**The agent rules apply in full:** `docs/story-stick/requirements.md` → "Agent rules" (1–10), plus
The project rules file (`docs.projectRules`). This skill is how they're carried out; where they
differ, the project rules win.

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

Exactly agent rule 2's read set: the project rules file, the epic's `epic.md` and `decisions.md`, the story (or
CR, or defect) file, its golden cases, and the design-doc sections it cites. For a CR, also the
story it changes. **Sent back** (a PR already exists): also the latest review comment on the PR;
its fix list is the work. Nothing else unless the story needs it.

### 5. Implement

- Build only what the story says. Anything else is a follow-up card (`rules.md`, Follow-ups).
- **Code the ponytail way** (the ponytail plugin, level `full`; its startup hook turns it on). Not
  loaded? Follow its rule anyway: the smallest change that fully solves the story; reuse what the
  codebase, standard library or an installed package already has before writing new code; no options,
  layers or "for later" code nobody asked for; never cut validation, error handling, security or
  accessibility.
- **Lane:** the card's Agent field, as the project rules define the lanes. Respect any layer or
  folder rules there.
- **Tests prove the ACs:** each AC gets a test named after it (`ST02_AC3_…`, `DF007_…`); golden cases
  are loaded from `golden-cases.json`, never copied. UI stories add browser tests at every size in
  `viewports` and take screenshots of every screen touched, at each size.
- A defect fix adds a test that fails without it, and the golden case the defect file asks for.
- Never change requirement text, golden-case expected values or decisions. If one looks wrong:
  `record-decision`, stop.
- Commit in small steps; messages say what changed and end with `Card: #<n>`.
- Keep usage lean (agent rule 10): no brainstorming or plan-writing skills, no subagents per task,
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
- review: acceptance criteria, code review at the card's tier, security check if needed, merge into release/<version>; the merge deploys UAT
Steps you must do
- nothing required from you
```
