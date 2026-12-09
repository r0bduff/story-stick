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
- **Don't flag:** formatting a formatter would fix, or naming preferences, unless the name is misleading.
