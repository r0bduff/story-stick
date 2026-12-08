# Review rules

`review-code` has `/ponytail-review` apply this file (and Claude Code's `/code-review` reads it from
the default branch when ponytail isn't installed). These are Cut Once (C1X)
rules from `CLAUDE.md` and `docs/requirements/README.md`. Keep it short; it applies to every review.

- **Units.** Internal lengths are `decimal` inches, never `double`; fractions only at display, to the
  nearest 1/16" through the one tested formatting utility. Flag anything else.
- **Layers.** `Plans.Core` references nothing: no ASP.NET, no EF. `Api → Core`, `Api → Data`,
  `Data → Core` only. Flag a reference in the wrong direction.
- **Server owns the math.** Plan, part and cut-list calculations belong in `Plans.Core`. Flag that
  logic appearing in `web/`, where anyone can read and change it.
- **Validation returns results.** The engine returns errors and warnings as data, not exceptions;
  every API endpoint checks the type and range of each input.
- **Tests prove the ACs.** Each acceptance criterion has a test named after it (`ST02_AC3_…`);
  golden cases are loaded from `golden-cases.json`, never copied into test code or edited.
- **Phones first.** Front-end changes work at 375×812 with touch (44px targets, no hover-only
  controls, vertical swipes scroll) and at 1280×800, with Playwright tests at both.
- **No secrets in the repo.** Keys, tokens and connection strings come from the environment.
- **Don't flag:** formatting a formatter would fix, or naming preferences, unless the name is misleading.
