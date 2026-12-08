---
name: create-story
model: opus
effort: high
description: "Write one story or change request as a C1X requirement file (EP-<Name>/ST-NN or CR-NN) in plain language with numbered acceptance criteria, show it to Robert, and after his yes land it through a requirements PR and file its card. Also used by plan, defect and review to write follow-ups."
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run and
apply them to every message and to the file itself.
Adapted from DevStride's `create-story` and its spec-writing bar (MIT).

Arguments: $ARGUMENTS — free text describing the work. Optional: `--epic EP-<Name>`,
`--cr ST-NN` (a change request to that story), `--ready` (Robert already approved it),
`deferred #<n>` (a follow-up from card #n, filed straight to Backlog), `--no-pr` (called by `plan`,
which lands all its files in one PR).

## Goal

The **story file is the spec**. The card on the board only links to it. Write a file a build agent
with **no memory of this conversation** can build from, and that Robert (or the QA agent) can check
in UAT without asking what "done" means.

## Steps

### 0. Enough to act on?

Need: what someone should be able to do (or what changes), and why. A fragment like "fix the tabs"
→ ask. At most three numbered questions, each saying why it matters. Never guess.

### 1. Read before writing

`docs/requirements/README.md` (templates, IDs, phone-first rules), `BUILD-ORDER.md`, and for the
epic: `epic.md`, `decisions.md`, its existing stories and `golden-cases.json`. Read them **on the open
release branch** (`git fetch origin && git show origin/release/<version>:<path>`), since that's where
the newest requirements are. No release open → `main`.

### 2. Placement, asked up front

- **Epic.** Which `EP-<Name>` folder. Suggest the best fit; a new epic is `plan`'s job.
- **Story or change request.** Changing something an earlier story built → CR naming that story
  (`→ ST-02`) and a `## What changes` section.
- **Number.** Stories and CRs share one sequence per epic: one above the highest `ST-NN` / `CR-NN`
  file in the folder.
- **Card fields.** Release (default for Ready work: the open release, `board.sh release`; Backlog may
  have none), Agent (Back end / Front end), Model (Sonnet, or Opus for hard or large work), Size
  (XS / S / M / L / XL; L or bigger → suggest splitting). Column Backlog, or Ready with `--ready` or
  when Robert says so.

### 3. Draft the file

Use the **Story template** from `docs/requirements/README.md` exactly (Intent "To … so the user can
… because …", Definition of done, Verified when (3 checks), Requirements, Assumptions, Acceptance
criteria numbered `ST-NN.AC<n>`, Questions, Implementation notes). Filename
`ST-NN_<Short-Name>.md` (or `CR-NN_…`), title case words joined by `-`.

**Quality bar:** every AC is a concrete test (Given/when/then), references golden-case IDs where the
epic has them, and is checkable at both phone (375×812, touch) and desktop (1280×800) for a
front-end story. A front-end story that doesn't say how it behaves on a phone isn't Ready. Never
invent golden-case values; if one is needed and Robert hasn't given it, add it to Questions.

### 4. Show it and ask once

Show the file, its path and the card fields. Ask one question: **"File this?"** Robert may edit.
**Nothing is written to the repo or the board before he says yes.**

Exception, `deferred #<n>`: follow-ups raised by agents during review are filed without asking:
column Backlog, no release, Intent line ends with "(follow-up from #<n>)", same epic as #<n>.

### 5. Land the file

Unless `--no-pr`: run `update-requirements` with the new file (and the epic's `epic.md` story list
row). It opens one PR into the open release (or `main`) and merges it after Robert's yes from step 4
(don't ask twice).

### 6. File the card

`file-issue` with: title `EP-<Name>/ST-NN: <title>`, the file path, Card type (Story or CR), Release,
Agent, Model, Size, column, parent = the epic's card, blockers from **Depends on** (card numbers,
looked up with `gh issue list --search "in:title EP-<Name>/ST-NN"`). Use only the number it returns.

### 7. Start the loop

Filed Ready in the open release → `bash .claude/scripts/run-loop.sh start`. Backlog → nothing to start.

### 8. Report

```text
Filed
- **<Title> (#<n>)**: <path>, <column>, release <version or "not set">, <Agent>, <Model>, size <S>.
Steps the agent does
- <the loop is building it now | the loop picks it up once it is Ready>
Steps you must do
- <move it to Ready when you're happy with it | nothing required from you>
```

## Floors

- Never edit a requirement file on `main` or a release branch; files land only through
  `update-requirements` (a hook enforces this).
- Never put code names in the Intent or Definition of done.
- Never file without Robert's yes, except `deferred` follow-ups (always Backlog).
