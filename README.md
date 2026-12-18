# Story Stick

> In a woodworking shop, a story stick is a board marked with every measurement a project needs,
> so each piece gets cut the same way without re-measuring. Story Stick does that for software:
> one marked-out process that every story follows, whichever agent picks it up.

**Story Stick is a Claude Code skill kit for running a one-person dev team on GitHub.** You write
requirements and make the decisions. Agents build stories, review each other's work, merge them
into the open release and put each one in front of you in UAT straight away. Production only
changes when you approve a release candidate and merge the release.

## How it works

```mermaid
flowchart LR
  subgraph You
    idea([Idea, bug or<br/>requirements folder])
    yes([Say yes, set Release])
    test([Test the rc in UAT])
    ship([Approve an rc,<br/>merge the release PR])
  end
  subgraph Agents["Claude Code skills"]
    plan[plan · create-story · defect]
    build[build<br/><i>loop: build-1…N</i>]
    review[review<br/><i>loop: one reviewer</i>]
    rel[ship-release]
  end
  subgraph GitHub
    board[(Board:<br/>Backlog → Ready)]
    pr[PR into<br/>release/x.y.z]
    uat[Deploy workflow<br/>next rc]
    pub[Publish workflow<br/>tag vX.Y.Z]
  end
  idea --> plan --> board
  yes --> board
  board -- Ready --> build --> pr --> review
  review -- sent back --> build
  review -- PASS + green CI: merge --> uat --> test
  test -- problem: defect card --> board
  test --> ship --> rel --> pub --> live([Production])
  classDef you fill:#e1f5ee,stroke:#0f6e56
  classDef agent fill:#eeedfe,stroke:#534ab7
  classDef gh fill:#fff8c5,stroke:#9a6700
  class idea,yes,test,ship you
  class plan,build,review,rel agent
  class board,pr,uat,pub gh
```

**The full picture:** [kit/docs/story-stick/workflow.html](kit/docs/story-stick/workflow.html) shows every
lane, where each thing lands (files, cards, branches, tags), the loop step by step, and what each skill
and script does. Download it and open it in a browser (GitHub shows its source); `install.sh` copies it
into each project's `docs/story-stick/`.

## What it gives you

- **Requirement files are the spec:** `plan`, `create-story` and `defect` write epic, story,
  change-request and defect files with numbered acceptance criteria, ask before filing anything, and
  give each a card on a GitHub Project board that links to its file.
- **No leftover docs:** requirement files and decision records change only through a PR into the open
  release. A hook stops agents editing them anywhere else, and a release won't ship with one pending.
- **Hands-off build and review:** a loop on your machine runs workers in their own worktrees.
  Builders (2 by default) build Ready cards in parallel on `story/<EP>/<ST-NN>`, each from a short
  context pack of just what the card cites; one reviewer checks every PR against its ACs at a depth
  set by size and risk (plus a security review when APIs, auth or config change), waits for CI and
  merges. The script does the fixed steps itself (claim, branch, push, PR, card moves, merge), so a
  session only builds or reviews; stuck cards are parked with a question and usage limits are waited out.
- **Test as you go:** every merge can deploy to a UAT site as the next release candidate, checked
  against its health endpoint, your UAT tests and page screenshots at each screen size.
- **Simple production:** you approve an rc; `ship-release` writes the release notes and CHANGELOG,
  marks the release record Approved and opens the release PR; you merge it and your publish
  workflow does the rest.
- **Questions, not guesses:** an agent that's unsure comments on the card, adds the `question` label
  and stops.
- **Escape hatches:** pull a story back out of a release, or patch production with a hotfix release.

## Install

Needs Linux, or Git Bash on Windows; `git`, `gh`, `node`, `python3` and the Claude Code CLI.

```bash
git clone https://github.com/r0bduff/story-stick
cd your-project
../story-stick/install.sh .
```

Then run **`/setup`** in Claude Code. It reads your repo (stack, checks, CI and deploy workflows),
proposes `.claude/story-stick.json`, the project rules and `REVIEW.md`, and after your yes opens a
PR with them and sets up the board. Details: `docs/story-stick/workflow.md` → Getting started.

## Commands

| You want to | Run |
|---|---|
| Configure Story Stick for this repo | `/setup` |
| Plan an epic or feature | `/plan <requirements>/EP-<Name>/` or `/plan <description>` |
| Add one story or change request | `/create-story <what you want>` |
| Report a bug | `/defect <what's wrong>` (add `live` for production) |
| Ship the open release | `/ship-release`, merge the PR, then `/ship-release finish` |
| Change a requirement file (any release) | `/update-requirements <what to change>` |
| See where everything stands | `/status` |
| Fix production with a patch release | `/hotfix <what's broken>` |
| Pull a story out of the release | `/revert-story <#>` |
| Start / check / stop the build-review loop | `bash .claude/scripts/run-loop.sh start` · `status` · `stop` |
| Build / review one card by hand | `/build [#]`, then `/review` in a fresh session |
| Check a release candidate in UAT | ask for the `qa` agent with the version |
| Open a release by hand | `/cut-release <version>` (`plan` does it when needed) |

## Layout

```
kit/                         copied into your project by install.sh
  .claude/story-stick.json   template: repo, board names, checks, UAT and production settings
  .claude/scripts/           board.sh (every board read/write), run-loop.sh (the build/review loop),
                             build-pack.py (per-card context), checks.sh (checks scoped to the change),
                             smoke.mjs (UAT page screenshots),
                             guard-docs.mjs (hook: requirement edits only on req/story/fix/qa branches)
  .claude/skills/            workflows and step skills (setup configures the rest)
  .claude/agents/qa.md       QA agent: checks a release candidate in UAT, records results and defects
  docs/story-stick/          workflow.html (the picture), workflow (getting started), requirements format, rules,
                             plain-language guide
  REVIEW.md                  template for the project rules the code review applies
install.sh
install-hook.mjs             adds the guard hook to .claude/settings.json (used by install.sh)
tests/                       node --test tests/*.test.mjs (also run by .github/workflows/test.yml)
THIRD_PARTY_NOTICES.md       MIT notices for adapted parts
```

## Good to know

- **UAT is optional.** `uat.mode` `none` skips deploys and smoke checks; merged cards wait for the
  release. `url` checks a staging site; `access` adds Cloudflare Access service-token headers.
- **The ponytail plugin** (`/plugin marketplace add DietrichGebert/ponytail`) gives `build` its
  coding rule and `review-code` its review. Without it, the built-in `/code-review` is used.
- `board.sh blocked-by` uses GitHub's issue-dependencies REST endpoint. If it errors, set the
  dependency in the issue sidebar instead.
- The docs guard hook only sees Claude Code's file edits, not shell commands.
- On the loop's first runs, watch `.uat/loop/` logs for tools the headless sessions were denied, and
  add safe ones to `loop.allowedTools`.
