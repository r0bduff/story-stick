---
name: record-decision
description: "Step: when an agent hits a choice that is the owner's to make, ask it on the card with the question label and stop, instead of guessing. Once the owner answers, record real decisions in the epic's decisions.md (or an ADR) through update-requirements."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.

Arguments: $ARGUMENTS — the card number and the question.

## Verdict

`QUESTION: ASKED #<n> | RECORDED <decision id> in <file>`

## When to use it

- The story is ambiguous and two reasonable readings build different things.
- A choice changes scope, cost, data, URLs, how the product looks, or a later feature.
- A golden-case value, requirement or decision looks wrong (agents never change them).
- Something irreversible or security-related needs a yes.
- Not for things the agent can settle from the story, the code or the conventions. Decide those
  and write them in the story's `## Implementation notes`.

## Ask

1. **Comment on the card** (`gh issue comment <n> --body-file <file>`), answerable from a phone:
   the question in one sentence; 2–3 real options with what each means; your recommendation and
   what's uncertain.
2. **Label it:** `gh issue edit <n> --add-label question`. The card stays in its column; the loop
   skips labelled cards.
3. **Stop work on this card.** Do not continue on the recommended option. Release the claim
   (`board.sh clear <n> "Claimed by"`).

The owner answers on the card and removes the label.

## Record (after the owner answers)

If the answer is a decision someone will need later (it changes what gets built, or why), add it
to the epic's `decisions.md` as the next `<KEY>-D<n>` (question, decision, why, date, "the owner"), or
draft an ADR in `docs.decisions` for an architectural one, through `update-requirements`. A story's
wording that the answer changes is updated in the same PR. Never write these files on the main branch or a
release branch (a hook blocks it).
