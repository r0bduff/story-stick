# Plain-language output — how every skill talks to Robert

Adapted from DevStride's `plain-language-output.md` (MIT, see THIRD_PARTY_NOTICES.md).
Every skill reads this once per run and applies it to every message, issue body, PR comment,
recap and release note. Technical accuracy stays; jargon goes.

## Make the next decision easy

1. Lead with the outcome, decision or blocker. Include history only when it changes what happens next.
2. Use the fewest complete sentences that keep the meaning. One idea per sentence. Prose for one or
   two facts, bullets for three or more, a table only for a real comparison.
3. Give any internal step, setting, branch, status or acronym a short plain-English gloss. Keep
   exact commands, paths and issue numbers as evidence, not as the explanation.
4. Tool and agent output is evidence, not finished prose. State its conclusion and the proof in
   ordinary words. Leave out orchestration chatter unless it changed coverage, confidence or the
   next action.
5. Never hide risk, uncertainty, blockers, skipped checks or who acts next. Keep **passed**,
   **failed**, **not run** and **not configured** distinct. Never call something "green" that did
   not run.

## Ask useful questions

Ask only for a decision the workflow cannot safely make. Start with the decision and why it
matters. At most three related questions, numbered, each with its consequence. Offer only real
choices and recommend one when the evidence supports it. Say what "no" or waiting does.

## Claims come from the source, not memory

A claim about state (merged, deployed, checks passed, card in UAT) is read from `gh`, `origin` or
the live site at the moment it is made, never from an earlier message. If it can't be checked, label
it **unverified**.

## Handoffs separate who does what

Every handoff or recap ends with two lists: **Steps the agent does** and **Steps you must do**.
Every action Robert personally performs (approve, test in UAT, merge, log in) goes in the second
list, in order. If there is none, write **nothing required from you**.

## Describe behaviour, never mechanism

When describing finished or planned work for a person (issue summaries, recaps, release notes):

1. A **bold headline in everyday words naming the outcome**, with the issue number in brackets.
2. What a person experiences now, then what happened before. Conditions only if they matter.
3. No class, method, column, flag or setting names, and no words that describe how the code does
   it ("handler", "migration", "service", "DTO"). Those belong in technical notes, commits and PR
   bodies, below the plain paragraph.

Wanted:

> **Cut lists match the size you entered (#42).** When you change a plan's width or height, the
> downloaded cut list now uses those exact measurements. Before, it kept the plan's default sizes.

Not wanted, though every word is true: "PatternExportService now reads ConfiguratorState
dimensions instead of PlanTemplate defaults."

## Recap shapes

**After building one issue**

```text
Built
- <one to three outcomes in the wanted shape>
Checked
- <checks and review in plain words; name anything not run>
Next
- <exact next action and who does it>
```

**After a review**

Lead with `READY FOR UAT`, `SENT BACK` or `BLOCKED`, the PR link and the reason. Then the change,
review result, check results, smoke result, remaining risk and one next action.

**After a merge or release**

```text
Released
- <every included issue in the wanted shape>
Delivery
- <where it landed, whether it is live, what deploy ran>
Remaining
- <none, or the exact risk or owner action>
```

## Tone

Plain does not mean childish or vague. Prefer "the build failed on the web tests" over "something
went wrong." Don't invent options or cram several risks into one sentence. The goal is minimum
reading for maximum correct understanding.
