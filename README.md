# Story Stick

> In a woodworking shop, a story stick is a board marked with every measurement a project needs,
> so each piece gets cut the same way without re-measuring. Story Stick does that for software:
> one marked-out process that every story follows, whichever agent picks it up.

**Story Stick is a Claude Code skill kit for running a one-person dev team on GitHub.** You write
requirements and make the decisions. Agents plan stories, build them, review each other's work,
and put every finished story in front of you in UAT straight away. Production only changes when
you say the release is ready.

It was built for [Cut Once (C1X)](https://c1x.duffhome.net) and borrows heavily (with credit) from
DevStride's Claude Code plugin and Anthropic's security review.

## What it gives you

- **One place to see everything:** a GitHub Project board where every card is a story, defect or
  decision, and every agent moves cards as it works.
- **Plain-language stories:** `create-story` and `plan` turn rough ideas and requirement docs into
  issues with testable acceptance criteria, and ask before filing anything.
- **Separate build and review:** one session builds, another reviews against the acceptance
  criteria with Claude Code's built-in code review, plus a security review whenever APIs,
  endpoints, auth or config change.
- **Test as you go:** every reviewed story merges into the open `release/x.y.z` branch and deploys
  to UAT as the next release candidate (`rc.1`, `rc.2`, ...). No waiting for a whole epic.
- **Simple production:** a release ships only when every story in it is Accepted. One merge, one
  deploy, one tag, and every card moves to Done.
- **No leftover docs:** requirements and decision records change only through a PR into the open
  release. A hook stops agents editing them anywhere else, and a release won't ship with one pending.
- **Escape hatches:** pull a story back out of a release, or hotfix production without waiting.
- **Writing you can read:** recaps, PR comments and release notes say what changed for a person
  using the site, and every handoff lists exactly what you need to do.

## Commands

| You want to | Run |
|---|---|
| Plan a feature from a requirements doc | `/plan docs/requirements/<file>.md` |
| Change a requirements doc (any release) | `/update-requirements <what to change>` |
| Add one story | `/create-story <what you want>` |
| Report a bug | `/defect <what's wrong>` |
| Open the next release | `/cut-release` |
| Build the next ready story | `/build` |
| Review, merge and send to UAT (fresh session) | `/review` |
| See where everything stands | `/status` |
| Pull a story out of the release | `/revert-story <#>` |
| Ship the release | `/ship-release`, merge the PR, then `/ship-release finish` |
| Fix production right now | `/hotfix <what's broken>` |
| Write release notes | `/release-notes` |

## Install into a project

```bash
git clone <this repo> story-stick
cd your-project && git checkout -b chore/story-stick
../story-stick/install.sh .
```

Then follow **One-time setup** in `docs/story-stick/workflow.md` (installed into your project):
board columns and fields, `.claude/story-stick.json`, the UAT deploy workflow, Playwright.

## Layout

```
kit/                         copied into your project by install.sh
  .claude/story-stick.json   repo, branches, board, checks, UAT and production settings
  .claude/scripts/           board.sh (every board read/write), smoke.mjs (UAT page check),
                             guard-docs.mjs (hook: doc edits only through a PR)
  .claude/skills/            workflows, writers and step skills
  docs/story-stick/          workflow (diagrams + setup), rules, plain-language guide
  docs/decisions/            decision record template
  REVIEW.md                  rules the built-in /code-review follows
templates/deploy-uat.yml     GitHub Actions workflow: release branch → UAT release candidate
install.sh
install-hook.mjs             adds the guard hook to .claude/settings.json (used by install.sh)
tests/                       node --test tests/
THIRD_PARTY_NOTICES.md       DevStride and Anthropic MIT notices
```

## Check before trusting

Written without access to a live board, so treat the first run of each piece as a test:

- `board.sh` was tested against a stand-in for `gh`. Try `.claude/scripts/board.sh get <issue#> Status`
  on a real issue first.
- `board.sh blocked-by` uses GitHub's issue-dependencies REST endpoint. If it errors, set the
  dependency in the issue sidebar instead.
- The check commands in `story-stick.json` are guesses for a C# API with an Angular `web/` folder.
- `templates/deploy-uat.yml` needs your real build and deploy steps. If you copied it before the
  requirements-PR change, add its "Skip doc-only changes" step by hand: `install.sh` never
  overwrites your copy. Without it, a requirements merge just deploys an extra candidate.
- The docs guard hook only sees Claude Code's file edits. Try editing `docs/requirements/` on
  `main` once and check it is refused.
