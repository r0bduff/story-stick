# Story Stick workflow

How work moves from an idea to production, who does what, and which skill runs each part.
Built on GitHub Issues, a GitHub Project board and release branches, with ideas borrowed from
DevStride's delivery loop.

**The short version:** every story lands in UAT as soon as it's reviewed and merged into the open
release branch. You test as the release builds up. Production changes only when you ship the
whole release.

## Branches

```mermaid
gitGraph
  commit id: "v0.2.0"
  branch release/0.3.0
  checkout release/0.3.0
  branch 41-folder-tabs
  commit id: "#41 work"
  checkout release/0.3.0
  merge 41-folder-tabs id: "rc.1 → UAT"
  branch 42-cut-list-size
  commit id: "#42 work"
  checkout release/0.3.0
  merge 42-cut-list-size id: "rc.2 → UAT"
  branch 43-fix-tabs-mobile
  commit id: "#43 UAT fix"
  checkout release/0.3.0
  merge 43-fix-tabs-mobile id: "rc.3 → UAT"
  checkout main
  merge release/0.3.0 id: "v0.3.0 live"
```

- **One open release at a time**, `release/x.y.z`, cut from `main` by `cut-release`.
- **Story branches** start from the release branch and merge back into it after review.
- **Each merge deploys UAT automatically** as the next release candidate (`v0.3.0-rc.N`).
- **Shipping** merges the release into `main` (`ship-release`). Production deploys, every story
  in it closes, and the version is tagged.
- **Escape hatches:** `revert-story` pulls a merged story back out of the release;
  `hotfix` fixes urgent production bugs off `main` and carries the fix into the open release.

## The board

```mermaid
flowchart TD
  B["Backlog<br/><i>create-story / plan: agent drafts, you approve</i>"]:::agent
  R["Ready<br/><i>spec'd, release set, unblocked</i>"]:::neutral
  P["In Progress<br/><i>build: claim, branch, code, PR</i>"]:::agent
  V["In Review<br/><i>review: code + security, merge to release</i>"]:::agent
  U["In UAT<br/><i>you test the release candidate</i>"]:::you
  A["Accepted<br/><i>you're happy with it</i>"]:::you
  D["Done<br/><i>release shipped to production</i>"]:::neutral
  N["Needs Robert<br/><i>decisions, questions</i>"]:::you
  B --> R --> P --> V --> U --> A --> D
  V -- fails --> P
  U -- "problem → new defect card" --> R
  P -.-> N
  V -.-> N
  N -.-> R
  classDef agent fill:#EEEDFE,stroke:#534AB7,color:#3C3489
  classDef you fill:#E1F5EE,stroke:#0F6E56,color:#085041
  classDef neutral fill:#F1EFE8,stroke:#5F5E5A,color:#444441
```

| Column | Meaning | Who moves it out |
|---|---|---|
| Backlog | Captured, not yet approved, may have no release | Robert (to Ready) |
| Ready | Acceptance criteria written, release set, nothing blocking | `build` (claims it) |
| In Progress | An agent is building it on a story branch | `build` (to In Review) |
| In Review | Draft PR into the release branch, reviewed in a separate session | `review` (to In UAT, or back) |
| In UAT | Merged and deployed to UAT as a release candidate | Robert (to Accepted) |
| Accepted | Robert tested it in UAT and is happy | `ship-release` (Done, via the release PR) |
| Needs Robert | A decision or question is waiting | Robert (answers, moves back) |
| Done | Live in production; the issue closed itself | nobody |

Board settings (Project → Settings → Workflows): **Auto-add to project** with filter `is:issue`,
and **Item closed → Done**. Leave **Pull request merged** off: story PRs merge into the release
branch long before they're live. Blocked issues show a Blocked icon; there is no Blocked column.

Fields: **Status** (columns above), **Type** (Epic / Story / Defect / Chore / Decision),
**Size** (S / M / L), **Release** (text, e.g. `0.3.0`, or `hotfix`), **Agent** (text: which
session claimed it).

## Skill tree

Workflows are what you run. Step skills are small, single-job pieces the workflows share.

| Step skill | plan | build | review | defect | hotfix | revert-story | ship-release |
|---|:-:|:-:|:-:|:-:|:-:|:-:|:-:|
| `create-story` (writer) | ● | | ● | ● | ● | | |
| `file-issue` | ● | | | ● | ● | | |
| `claim` | | ● | | | | | |
| `move-card` | | ● | ● | | ● | ● | |
| `branch` | | ● | | | ● | | |
| `run-checks` | | ● | ● | | ● | ● | ● |
| `open-pr` | | ● | | | ● | | |
| `update-issue` | | ● | | | ● | | |
| `review-code` (acceptance criteria + built-in `/code-review`) | | | ● | | ● | | |
| `security-check` (APIs, auth, config, deploy) | | | ● | | ● | | |
| `deploy-uat` | | | ● | | ● | ● | ● |
| `smoke-check` | | | ● | | ● | ● | ● |
| `record-decision` | any workflow, whenever a question comes up | | | | | | |
| `update-requirements` | ● | | | | | | |

`update-requirements` is also a workflow you can type: it changes a requirements doc or decision
record through a PR into the open release (or `main`). `ship-release` won't ship while one of
those PRs, a `req/` branch or an uncommitted doc change is outstanding.

Also: `cut-release` (open the next release), `status` (uses `read-board`), and `release-notes`
(only when you ask).

## A story's life

1. **Planned.** `plan` (from a doc in `docs/requirements/`) or `create-story` writes the issue in
   plain language, sets its release, shows it to you, and files it after you approve. Anything
   that changes the requirements doc goes in through a `req/` PR into the open release
   (`update-requirements`), even when it's planning a later release.
2. **Started.** `build` takes the lowest-numbered Ready story in the open release that isn't
   blocked, claims it, and branches off `release/<version>`.
3. **PR.** `build` opens a draft PR into the release branch, attaches check output, rewrites the
   issue to say what was actually built, and moves the card to In Review.
4. **Reviewed and merged.** `review`, in a fresh session, checks the acceptance criteria, runs
   Claude Code's built-in code review, adds a security review when APIs, endpoints, auth or config
   change, merges into the release branch, waits for the automatic UAT deploy, smoke-checks the
   new release candidate and moves the card to In UAT.
5. **Accepted.** You test in UAT and move the card to Accepted. A problem becomes a new defect
   card in the same release, or `revert-story` pulls the story out.
6. **Shipped.** When every story in the release is Accepted, `ship-release` opens the release PR.
   You merge it, production deploys, the stories close and their cards go to Done.

## Your touch points

- **Approve** plans and new stories before they're filed.
- **Answer** cards in Needs Robert.
- **Test** in UAT and move cards to Accepted.
- **Ship:** say when, then merge the release PR.

Run `status` any time for a one-screen summary.

## Models

Workflows you type set their own model in frontmatter (`plan`, `create-story`, `defect`, `review`:
opus; `build`, `cut-release`, `ship-release`, `revert-story`, `hotfix`, `release-notes`, `update-requirements`: sonnet;
`status`: haiku). Step skills run on whatever model the calling workflow uses. A `model:` line
only applies when you type the skill yourself. `review` isn't forked into a subagent because
`/code-review` and `security-check` start their own subagents; run it in a fresh session instead.

## One-time setup

1. `gh auth refresh -s project` so `gh` can edit the board.
2. Fill in `.claude/story-stick.json`: repo, branches, project number, check commands, UAT and
   production settings.
3. Create the board columns and fields above with the exact names in the config.
4. Copy `templates/deploy-uat.yml` from Story Stick to `.github/workflows/` and fill in its build
   and deploy steps. Until then, `deploy-uat` reports the failed run and stops.
5. `npm i -D playwright && npx playwright install chromium` for `smoke-check`. Node also runs the
   docs guard hook that `install.sh` adds to `.claude/settings.json` (a `PreToolUse` hook running
   `node "$CLAUDE_PROJECT_DIR/.claude/scripts/guard-docs.mjs"` on Edit, Write, MultiEdit and
   NotebookEdit). If `install.sh` reported your settings file as invalid JSON, add that hook by hand.
6. If UAT sits behind Cloudflare Access, create a service token and export
   `CF_ACCESS_CLIENT_ID` / `CF_ACCESS_CLIENT_SECRET` where agents run.
7. `git remote set-head origin -a` once, so `security-check` can compare against `origin/HEAD`.
8. Merge everything to `main`. The built-in code review reads `REVIEW.md` from there.
9. `cut-release` to open your first release branch.
