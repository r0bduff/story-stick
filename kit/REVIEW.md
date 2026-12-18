# Review rules

`review-code` has `/ponytail-review` apply this file (and Claude Code's `/code-review` reads it from
the default branch when ponytail isn't installed). Project rules every review checks. `setup` proposes
the first version from the code's own conventions; keep it short.

- **Tests prove the ACs.** Each acceptance criterion has a test named after it (`ST02_AC3_…`);
  golden cases are loaded from `golden-cases.json`, never copied into test code or edited.
- **Lanes and layers.** Changes stay in the card's lane and follow the layer rules in the project
  rules file. Flag a dependency in the wrong direction.
- **Validate at the edges.** Every endpoint or entry point checks the type and range of each input.
- **UI at every size.** UI changes work at each size in `viewports` (touch-sized targets, no
  hover-only controls on touch sizes), with browser tests at each.
- **No secrets in the repo.** Keys, tokens and connection strings come from the environment.

## What must fix means here

A bug this PR adds that breaks an acceptance criterion or golden case, puts a wrong number in front
of a user, leaks data or a secret, or blocks a rollback. Style, naming and refactoring are notes at
most. A bug that was there before this PR is **pre-existing**: reported, never blocking.

## Evidence

Every finding names a `file:line` and shows the problem in the code, or the input that breaks it.
Not an inference from a name, a comment or a guess about code you didn't open.

## Keep it short

- At most five notes per review.
- Don't report anything CI already enforces: build warnings, failing tests, formatting.
- Don't review generated files: `web/src/app/api/schema.ts` and `openapi.json` (regenerate with
  `npm run api:generate` instead), lockfiles.
- Don't flag naming preferences unless the name is misleading.
