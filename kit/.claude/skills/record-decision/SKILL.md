---
name: record-decision
description: "Step: when an agent hits a choice that is Robert's to make, write a short decision record, link it to the issue, and move the card to Needs Robert instead of guessing."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — the issue number and the question.

## Verdict

`DECISION: RECORDED <file or issue> → #<n> in Needs Robert`

## When to use it

- The spec is ambiguous and two reasonable readings build different things.
- A choice changes scope, cost, data, URLs, the look of the site, or a later feature.
- Something irreversible or security-related needs a yes.
- Not for things the agent can settle from the spec, the code or the conventions. Decide those
  and say what was decided in the PR.

## Steps

1. **Write it** from `docs/decisions/0000-template.md`, status **Proposed**: the question, 2–3 real
   options with consequences, a recommendation and what is uncertain. Plain language; Robert should
   be able to answer from his phone.
2. **Where it goes:**
   - On a story branch (build or review): `docs/decisions/<NNNN>-<slug>.md`, numbered one above the
     highest existing file. Commit and push it on the branch.
   - No branch (planning): file it as an issue instead with `file-issue`, Type **Decision**, the
     record as its body, status `backlog`.
   - Never write a decision file on `main` or a release branch (a hook blocks it). If Robert wants
     an answered planning decision kept as a file, write it with `update-requirements`.
3. **Link it.** Comment on issue #<n>: the question in one sentence, the recommendation, and a link
   to the record.
4. **Park the card.** `move-card <n> needsRobert "<the question in one sentence>"`. Stop work on
   this issue. Do not continue on the recommended option.

When Robert answers, he fills in **Decision**, sets status **Accepted**, and moves the card back to
Ready. The next agent reads the record before building.
