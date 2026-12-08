---
name: update-issue
description: "Step: make the issue describe what was actually built — keep the original spec in a comment, record deviations, and rewrite the body as built."
---

Step skill. If not already read this run, read `docs/story-stick/rules.md` and `docs/story-stick/plain-language.md`.
Adapted from DevStride's as-built reconciliation (MIT).

Arguments: $ARGUMENTS — the issue number and PR number.

## Verdict

`ISSUE: AS-BUILT #<n> (<k> deviations) | MATCHES SPEC #<n>`

## Why

The issue, not the PR or chat, is the lasting record. Later planning reads issues. If the work
shipped differently from the plan, the issue must say so, or the next agent builds on a fiction.

## Steps

1. Read the body: `gh issue view <n> --json body,title`. Compare it with what the PR actually does
   (`gh pr diff <pr>`, the PR's acceptance-criteria list).
2. **Matches** → append one line to the body: `As built: matches this spec. See #<pr>.` Report
   `MATCHES SPEC`.
3. **Differs:**
   - Post the current body verbatim as a comment headed
     `Original spec (as planned), replaced by the description above`.
   - Rewrite the body:
     ```markdown
     _As built in #<pr>. The original plan is in the comments._

     **<Plain outcome headline>**
     <What a person experiences, in the wanted shape from plain-language.md>

     ## Deviations
     - <what changed from the plan> — <one-line reason>

     ## Acceptance criteria (as shipped)
     - [x] ...

     ## Not done
     - <anything dropped, with the follow-up issue number if one was filed>
     ```
   - `gh issue edit <n> --body-file <file>`.
4. Say what was built, never that it is live. It has not reached production yet.
