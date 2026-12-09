# Story Stick

> In a woodworking shop, a story stick is a board marked with every measurement a project needs,
> so each piece gets cut the same way without re-measuring. Story Stick does that for software:
> one marked-out process that every story follows, whichever agent picks it up.

**Story Stick is a Claude Code skill kit for running a one-person dev team on GitHub.** You write
requirements and make the decisions. Agents build stories, review each other's work, merge them
into the open release and put each one in front of you in UAT straight away. Production only
changes when you approve a release candidate and merge the release.

## What it gives you

- **Requirement files are the spec:** `plan`, `create-story` and `defect` write epic, story,
  change-request and defect files with numbered acceptance criteria, ask before filing anything, and
  give each a card on a GitHub Project board that links to its file.
- **No leftover docs:** requirement files and decision records change only through a PR into the open
  release. A hook stops agents editing them anywhere else, and a release won't ship with one pending.
- **Hands-off build and review:** a loop on your machine starts fresh headless sessions: one builds
  a Ready card on `story/<EP>/<ST-NN>` (the smallest change that fully solves it), another reviews it
  against the ACs (plus a security review when APIs, auth or config change) and merges it into the
  release branch.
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
| Open a release by hand | `/cut-release <version>` (`plan` does it when needed) |

## Layout

```
kit/                         copied into your project by install.sh
  .claude/story-stick.json   template: repo, board names, checks, UAT and production settings
  .claude/scripts/           board.sh (every board read/write), run-loop.sh (the build/review loop),
                             smoke.mjs (UAT page screenshots),
                             guard-docs.mjs (hook: requirement edits only on req/story/fix/qa branches)
  .claude/skills/            workflows and step skills (setup configures the rest)
  docs/story-stick/          workflow (diagrams + getting started), requirements format, rules,
                             plain-language guide
  REVIEW.md                  template for the project rules the code review applies
install.sh
install-hook.mjs             adds the guard hook to .claude/settings.json (used by install.sh)
tests/                       node --test tests/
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
