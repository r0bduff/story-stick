# Requirement files

The spec every Story Stick workflow builds from. They live in the folder named by `docs.requirements` in
`.claude/story-stick.json` (default `docs/requirements`). Status never lives in these files: it lives
on the board. A project can add its own rules on top in its project rules file (`docs.projectRules`,
default `CLAUDE.md`); where the two differ, the project's rules win.

## Layout

```
<requirements>/
├─ BUILD-ORDER.md        # what to build, in what order (optional; breaks ties on the board)
├─ defects/              # project-wide defect log: DF-NNN_<Name>.md
├─ releases/             # one record per release: REL-<version>.md
└─ EP-<Name>/            # one folder per epic
   ├─ epic.md            # scope, goals and non-goals, story list, target release
   ├─ ST-NN_<Name>.md    # stories
   ├─ CR-NN_<Name>.md    # change requests to stories already built
   ├─ golden-cases.json  # optional: inputs → exact expected outputs, loaded by tests
   └─ decisions.md       # why things are the way they are
```

## IDs

| Thing | Format | Example | Numbered |
|---|---|---|---|
| Epic | `EP-<Name>` | `EP-Checkout` | – |
| Story | `ST-NN_<Name>` | `ST-02_Saved-cards` | per epic, shared with CRs |
| Change request | `CR-NN_<Name>` | `CR-05_Cheaper-shipping` | per epic, shared with stories |
| Acceptance criterion | `<story>.AC<n>` | `ST-02.AC3` | per story |
| Golden case | `<epic key>-GC-NN` | `CK-GC-01` | per epic |
| Decision | `<epic key>-D<n>` | `CK-D4` | per epic |
| Defect | `DF-NNN_<Name>` | `DF-007_Total-off-by-a-cent` | project-wide |
| Release | `REL-<version>` | `REL-1.4.0` | project-wide |

Outside its own epic, qualify an ID: `EP-Checkout/ST-02`. The epic key is a two-letter short form of
the epic's name, listed in `epic.md`.

## Board, not files, for status

Every epic, story, CR and defect is a card (a GitHub issue) on the project board, linking to its file.
Columns: Backlog → Ready → In progress → In review → In UAT → Done (names in `statuses`). Epics are
parent cards; stories and CRs are their sub-issues; dependencies are GitHub "blocked by" links. There
is no blocked column: an agent that can't go on comments its question on the card, adds the
`question` label and stops.

Release records carry the release's own status: `Planned` → `In UAT` → `Approved` → `Released`, or
`Cancelled`. Defect files carry `Open` → `Fixed` → `Verified`, or `Won't Fix` with a reason.

## Branches

- Each release: `release/<version>` from the main branch when the release opens. App code reaches the
  main branch only through a release branch.
- Each story or CR: `story/<EP-Name>/<ST-NN>` from the open release branch, PR back into it. Each
  defect: `fix/DF-NNN`. Requirement edits: `req/<slug>`.
- Requirement and decision files change only through a PR into the open release branch (the main
  branch if none is open), so every release carries the doc changes made while it was open. The docs
  guard hook enforces this.

## Agent rules

1. **Pick up** the first Ready card nothing blocks (`BUILD-ORDER.md` breaks ties); claim it, then
   branch from its release branch.
2. **Read before coding:** the project rules file, the epic's `epic.md` and `decisions.md`, the story,
   its golden cases and the design refs it cites. Nothing else unless the story needs it.
3. **Build only what the story says.** Anything else is a new story or CR.
4. **Never guess on a requirement.** Ambiguous or wrong-looking: ask on the card (`question` label)
   and stop. A detail the story leaves open is yours; note it under `## Implementation notes`.
5. **Tests prove the acceptance criteria,** each test named after the AC it proves
   (`ST02_AC3_…`). Golden cases are loaded from their JSON file, never copied into test code.
6. **Done means:** the project's checks pass, every AC has a test (or, for UI, a stated manual check
   with screenshots), implementation notes filled in, PR into the release branch titled
   `<EP-Name>/<ST-NN>: <title>` with a `Card: #<issue>` line, card in In review.
7. **Never change** requirement text, golden-case expected values or decisions. Only the story's
   `## Implementation notes` and its card are yours. Only the review agent merges, and only story and
   fix PRs into the release branch.
8. **Stay in your lane:** the card's Agent field, as the project rules define the lanes.
9. **UI work is checked at every size in `viewports`,** phone first when one is listed.
10. **Keep usage lean:** the story is the approved design and plan. No brainstorming or plan-writing
    workflows, no subagent per task, one story per session, short command output, no CI polling.

## Story template

```markdown
# ST-NN: <Title>

| Field | Value |
|---|---|
| Epic | EP-<Name> |
| Type | Story · Change request (→ ST-xx) |
| Agent | <lane> |
| Depends on | ST-xx, … (or none) |
| Design refs | <docs or decisions it builds on> |

## Intent
To <what this builds>, so the user can <what it lets them do>, because <why that matters>.

## Definition of done
This story is complete when <one outcome>.

## Verified when
1. <quick check the owner can do without reading code>
2. …
3. …

## Requirements
1. <functional requirement>

## Assumptions
- <what must already be true>

## Acceptance criteria
1. **ST-NN.AC1** Given …, when …, then ….

## Questions
(none)

## Implementation notes
(filled in by the build agent)
```

A **change request** uses the same template with Type `Change request (→ ST-xx)` and a `## What
changes` section after Intent: what the earlier story said and what it says now.

## Defect template

```markdown
# DF-NNN: <Title>

| Field | Value |
|---|---|
| Status | Open |
| Severity | Blocker · Major · Minor |
| Found in | EP-<Name>/ST-NN (or "live") |
| Found in build | <version and commit> |
| Fixed in build | – |
| Found by | <who> |
| Golden case that should have caught it | <id> or "none — add one" |

## Steps to reproduce
## Expected
## Actual
## Fix notes
```

## Release record template

```markdown
# REL-<version>

| Field | Value |
|---|---|
| Version | <version> |
| Status | Planned |
| Branch | `release/<version>` |
| Previous release | <version> |
| Released | – |

## Scope
- EP-<Name> (all stories)

## UAT builds
| Build | Commit | Deployed | Result | Notes |
|---|---|---|---|---|

## Defects found
| Defect | Severity | Found in build | Status |
|---|---|---|---|

## Sign-off
The owner approves build `<version>-rc.<n>` on <date>.
```

Versions are `MAJOR.MINOR.PATCH`: a release that ships epics bumps MINOR, one that only fixes defects
bumps PATCH, and each UAT build is `<version>-rc.<n>`. Tags `v<version>-rc.<n>` and `v<version>`
are never moved or deleted.
