# Review rules

Claude Code's `/code-review` follows this file (from the default branch). These are Cut Once (C1X) rules; edit them for your project. Keep it short; it applies
to every review.

- **Units.** Plan dimensions carry a unit. Flag any arithmetic that mixes inches and millimetres,
  or loses precision on fractions of an inch.
- **Server owns the math.** Pattern, cut-list and dimension calculations belong in the C# API.
  Flag that logic appearing in the Angular bundle, where anyone can read and change it.
- **Validate at the edge.** Every API endpoint checks the type and range of each input before using it.
- **Tests that can fail.** A new behaviour needs a test that would fail if the behaviour broke,
  including one bad-input case.
- **No secrets in the repo.** Keys, tokens and connection strings come from the environment.
- **Don't flag:** formatting a formatter would fix, or naming preferences, unless the name is misleading.
