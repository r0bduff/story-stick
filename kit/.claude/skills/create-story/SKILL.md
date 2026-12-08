---
name: create-story
model: opus
effort: high
description: "Write one backlog item (story or defect) in plain language with testable acceptance criteria, show it to Robert, and file it on the board after he says yes. Also used by plan, defect and review to write follow-ups."
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run and
apply them to every message and to the issue text itself.
Adapted from DevStride's `create-story` and its spec-writing bar (MIT).

Arguments: $ARGUMENTS — free text describing the work. Optional:
`--parent #<epic>`, `--defect` (a bug, not new work), `--ready` (Robert already approved it),
`deferred #<n>` (a follow-up from issue #n, filed straight to Backlog).

## Goal

Turn a rough idea into an issue that a builder with **no memory of this conversation** could build
from, and that Robert can test in UAT without asking what "done" means. Plain words first,
technical notes second.

## Steps

### 0. Enough to act on?

Need: what someone should be able to do (or what is broken), and why it matters. A fragment like
"fix the tabs" → ask. At most three numbered questions, each saying why it matters. Never guess.

### 1. Placement, asked up front

- **Parent epic.** List open epics (`gh project item-list <project> --owner <owner> --query "type:Epic is:open" --format json`)
  and suggest the best fit, or "none."
- **Column.** Backlog by default. Ready only with `--ready` or when Robert says so.
- **Release.** Which release it ships in. Default for Ready work: the open release
  (`board.sh release`). A defect found in UAT always goes into the open release. Backlog items may
  have none yet.
- **Size.** Your estimate: S (under half a day), M (about a day), L (more, so suggest splitting
  into an epic with smaller stories).

### 2. Draft

**Title:** the outcome in everyday words, 8 words or fewer, no code names.
Good: "Cut list uses the size you entered". Bad: "Fix PatternExportService dimensions".

**Body for a story:**

```markdown
## What and why
<2–3 sentences: who, what they can now do, why it matters. Wanted shape from plain-language.md.>

## Acceptance criteria
- [ ] When I <do something>, I see <result>.
- [ ] <Each one testable by Robert in UAT, on desktop and on mobile where it matters.>

## Not in this story
- <Explicit scope decisions, e.g. "Metric units are a separate story.">

## Technical notes
<Files, endpoints, data, or "Builder decides." Robert-writes parts go here as "Robert writes: <part>".>

## Dependencies
- Blocked by: #<n> <why> | none
```

**Body for a defect (`--defect`):**

```markdown
## What happens
## What should happen
## Steps to reproduce
1. ...
## Where
<page, desktop/mobile, browser>
## Acceptance criteria
- [ ] Following the steps above, I see <the right result>.
- [ ] <A test that would have caught this exists.>
```

**Quality bar (implementation-ready):** criteria are concrete and testable, scope edges are
explicit, and nothing about "done" is left to guesswork. A short story is fine. A vague one is not,
at any length.

### 3. Show it and ask once

Show the title, body, parent, column, release and size. Ask one question: **"File this?"** Robert may edit.
**Nothing is created before he says yes.**

Exception, `deferred #<n>`: follow-ups raised by agents during review are filed without asking.
Column is always Backlog with no release, body starts with `Follow-up from #<n>.`, parent is
#<n>'s parent. Robert
approves them later by moving them to Ready.

### 4. File it

Write the body to a temp file and run `file-issue` with title, body file, type (Story or Defect),
size, column, release, parent and blockers. Use only the number it returns.

### 5. Report

```text
Filed
- **<Title> (#<n>)** in <column>, release <version or "not set">, under <epic or "no epic">, size <S/M/L>.
Steps the agent does
- <nothing further | build picks it up once it is Ready>
Steps you must do
- <move it to Ready when you're happy with it | nothing required from you>
```

## Floors

- Never invent history or details the requester didn't give. Write the real request honestly.
- Never put code names in the title or the "What and why" section.
- Never file without Robert's yes, except `deferred` follow-ups (always Backlog).
