---
name: create-story
model: opus
effort: high
description: "Write one story or change request as a requirement file (EP-<Name>/ST-NN or CR-NN) in plain language with numbered acceptance criteria, show it to the owner, and after their yes land it through a requirements PR and file its card. Also used by plan, defect and review to write follow-ups."
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run and
apply them to every message and to the file itself.

Arguments: $ARGUMENTS — free text describing the work. Optional: `--epic EP-<Name>`,
`--cr ST-NN` (a change request to that story), `--ready` (the owner already approved it),
`--no-pr` (called by `plan`, which lands all its files in one PR). Agents' follow-ups don't come
here: they're note cards (`docs/story-stick/rules.md`, Follow-ups) until the owner asks for a story.

## Goal

The **story file is the spec**. The card on the board only links to it. Write a file a build agent
with **no memory of this conversation** can build from, and that the owner can check
in UAT without asking what "done" means.

## Steps

### 0. Enough to act on?

Need: what someone should be able to do (or what changes), and why. A fragment like "fix the menu"
→ ask. At most three numbered questions, each saying why it matters. Never guess.

### 1. Read before writing

`docs/story-stick/requirements.md` (templates, IDs), the project rules (`docs.projectRules`), `BUILD-ORDER.md`, and for the
epic: `epic.md`, `decisions.md`, its existing stories and `golden-cases.json`. Read them **on the open
release branch** (`git fetch origin && git show origin/release/<version>:<path>`), since that's where
the newest requirements are. No release open → the main branch.

### 2. Placement, asked up front

- **Epic.** Which `EP-<Name>` folder. Suggest the best fit; a new epic is `plan`'s job.
- **Story or change request.** Changing something an earlier story built → CR naming that story
  (`→ ST-02`) and a `## What changes` section.
- **Number.** Stories and CRs share one sequence per epic: one above the highest `ST-NN` / `CR-NN`
  file in the folder.
- **Card fields.** Release (default for Ready work: the open release, `board.sh release`; Backlog may
  have none), Agent (Back end / Front end), Model (Sonnet, or Opus for hard or large work), Size
  (XS / S / M / L / XL; L or bigger → suggest splitting; Size also sets build effort and review depth,
  so an XS/S web-only change gets the light review). Column Backlog, or Ready with `--ready` or when
  the owner says so.
- **Depends on** (becomes the card's "blocked by", which stops the loop building it until the blocker
  is merged). List a story only for a **real code dependency**: this one calls, extends or tests code
  that story adds. Not for touching the same page, files or area: those build side by side, and
  review updates the branch if they conflict. Not for reading order or "feels related". A true chain
  (A → B → C) still builds one at a time; that's correct. Say in one line why each dependency is real.

### 3. Draft the file

Use the **Story template** from `docs/story-stick/requirements.md` exactly (Intent "To … so the user can
… because …", Definition of done, Verified when (3 checks), Requirements, Assumptions, Acceptance
criteria numbered `ST-NN.AC<n>`, Questions, Implementation notes). Filename
`ST-NN_<Short-Name>.md` (or `CR-NN_…`), title case words joined by `-`.

**Quality bar:** every AC is a concrete test (Given/when/then), references golden-case IDs where the
epic has them, and is checkable at every size in `viewports` for a UI story. A UI story that
doesn't say how it behaves at each of those sizes isn't Ready. Never
invent golden-case values; if one is needed and the owner hasn't given it, add it to Questions.

### 4. Show it and ask once

Show the file, its path and the card fields. Ask one question: **"File this?"** the owner may edit.
**Nothing is written to the repo or the board before they say yes.**

### 5. Land the file

Unless `--no-pr`: run `update-requirements` with the new file (and the epic's `epic.md` story list
row). It opens one PR into the open release (or the main branch) and merges it after the owner's yes from step 4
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

- Never edit a requirement file on the main branch or a release branch; files land only through
  `update-requirements` (a hook enforces this).
- Never put code names in the Intent or Definition of done.
- Never file without the owner's yes.
