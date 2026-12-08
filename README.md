# Story Stick

> In a woodworking shop, a story stick is a board marked with every measurement a project needs,
> so each piece gets cut the same way without re-measuring. Story Stick does that for software:
> one marked-out process that every story follows, whichever agent picks it up.

**Story Stick is a Claude Code skill kit for running a one-person dev team on GitHub.** You write
requirements and make the decisions. Agents build stories, review each other's work, merge them
into the open release and put each one in front of you in UAT straight away. Production only
changes when you approve a release candidate and merge the release.

It is built for [Cut Once (C1X)](https://c1x.duffhome.net) and carries out C1X's own process: its
requirement files, release records, release gate and UAT/publish workflows. It borrows heavily
(with credit) from DevStride's Claude Code plugin and Anthropic's security review.

## What it gives you

- **Requirement files are the spec:** `plan`, `create-story` and `defect` write C1X's epic, story,
  change-request and defect files with numbered acceptance criteria, ask before filing anything, and
  give each a card on the board that links to its file.
- **No leftover docs:** requirement files and ADRs change only through a PR into the open release.
  A hook stops agents editing them anywhere else, and a release won't ship with one pending.
- **Hands-off build and review:** a loop on your PC starts fresh headless sessions: one builds a
  Ready card on `story/<EP>/<ST-NN>` the ponytail way (the smallest change that fully solves it),
  another reviews it against the ACs with `/ponytail-review` (plus a security review when APIs, auth
  or config change) and merges it into the release branch. Needs the ponytail plugin (setup step 7).
- **Test as you go:** every merge deploys UAT as the next release candidate, checked against
  `c1x-uat.duffhome.net/api/v1/health` and the UAT tests at phone and desktop size.
- **Simple production:** you approve an rc; `ship-release` writes the release notes and CHANGELOG,
  marks the REL record Approved and opens the release PR; you merge it and `publish.yml` does the rest.
- **Questions, not guesses:** an agent that's unsure comments on the card, adds the `question` label
  and stops.
- **Escape hatches:** pull a story back out of a release, or patch production with a hotfix release.

## Commands

| You want to | Run |
|---|---|
| Plan an epic or feature | `/plan docs/requirements/EP-<Name>/` or `/plan <description>` |
| Add one story or change request | `/create-story <what you want>` |
| Report a bug | `/defect <what's wrong>` (add `live` for production) |
| Ship the open release | `/ship-release`, merge the PR, then `/ship-release finish` |
| Change a requirement file (any release) | `/update-requirements <what to change>` |
| See where everything stands | `/status` |
| Fix production with a patch release | `/hotfix <what's broken>` |
| Pull a story out of the release | `/revert-story <#>` |
| Start / check / stop the build-review loop | `bash .claude/scripts/run-loop.sh start` · `status` · `stop` |
| Build / review one card by hand | `/build [#]`, then `/review` in a fresh session |
| Open a release by hand | `/cut-release <version>` (`plan` does it when needed) |

## Install into C1X

```bash
git clone https://github.com/r0bduff/story-stick
cd c1x && git checkout -b chore/story-stick origin/release/<open version>
../story-stick/install.sh .
```

Then follow **One-time setup** in `docs/story-stick/workflow.md` (installed into C1X): board column
and fields, the `question` label, UAT access variables, Playwright.

**C1X doc lines to change in the same PR** (they describe the old rules):
- `docs/requirements/README.md` → Agent rules 6–7 and the Board columns table: the review agent
  merges story and fix PRs into the release branch; In UAT / Done are moved by `review` /
  `ship-release finish` until CR-06 ships.
- `docs/requirements/README.md` → Branches, `releases/README.md` → Branch flow, `CLAUDE.md` §1a:
  requirement and ADR changes go through a PR into the open release (not straight to `main`).
- `CLAUDE.md` per-story workflow step 5: the review agent merges; Robert merges the release PR.

## Layout

```
kit/                         copied into C1X by install.sh
  .claude/story-stick.json   repo, board names, checks, UAT and production settings
  .claude/scripts/           board.sh (every board read/write), run-loop.sh (the build/review loop),
                             smoke.mjs (UAT page screenshots),
                             guard-docs.mjs (hook: requirement edits only on req/story/fix/qa branches)
  .claude/skills/            workflows and step skills
  docs/story-stick/          workflow (diagrams + setup), rules, plain-language guide
  REVIEW.md                  C1X rules /ponytail-review applies in review-code
install.sh
install-hook.mjs             adds the guard hook to .claude/settings.json (used by install.sh)
tests/                       node --test tests/
THIRD_PARTY_NOTICES.md       DevStride and Anthropic MIT notices
```

## Check before trusting

The skills were written against C1X's files and live board but haven't run on it yet, so treat the
first run of each piece as a test:

- Try `.claude/scripts/board.sh get <card#> Status` on a real card first, after the setup fields exist.
- `board.sh blocked-by` uses GitHub's issue-dependencies REST endpoint. If it errors, set the
  dependency in the issue sidebar instead.
- The docs guard hook only sees Claude Code's file edits. Try editing `docs/requirements/` on
  `main` once and check it is refused.
- The loop's first runs: watch `.uat/loop/` logs for tools the headless sessions were denied, and
  add safe ones to `loop.allowedTools`. It needs the Claude Code CLI, not just the desktop app.
- Until CR-06 ships, `deploy-uat` presses Deploy to UAT itself and `review` moves cards to In UAT.
