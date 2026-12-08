---
name: defect
model: opus
effort: high
description: "Workflow: capture a bug as a C1X defect file (docs/requirements/defects/DF-NNN) with repro steps and the build it was found in, show it to Robert, land it through a requirements PR, and file its card in the open release (UAT) or a patch release (live) so the build/review loop fixes it."
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.

Arguments: $ARGUMENTS — what's wrong, where, and `live` if it's on the production site.

## Steps

1. **Enough to act on?** Need what happens, what should happen, where (page, phone or desktop) and
   steps. Ask for what's missing (at most three questions).
2. **Which build.** UAT: `GET <uat.url><uat.health>` with the Access headers
   (`$C1X_UAT_CF_ACCESS_CLIENT_ID` / `$C1X_UAT_CF_ACCESS_CLIENT_SECRET`, never printed) gives
   `<version>-rc.<n>` and the commit. Live: `GET <production.url><production.health>`. Ask Robert if
   he saw it on a different build.
3. **Found in.** The story that built the broken behaviour (`EP-<Name>/ST-NN`), from the release
   record's scope and the stories' ACs, or `live`.
4. **Draft** `docs/requirements/defects/DF-NNN_<Short-Name>.md` with the **Defect template** from
   `docs/requirements/README.md`: Status Open, Severity (Blocker / Major / Minor, your proposal),
   Found in, Found in build, Found by Robert, the golden case that should have caught it (or "none —
   add one"), steps, expected, actual. NNN is one above the highest DF file (site-wide).
   Acceptance for the fix goes under Fix notes: it works per Expected at both sizes where it matters,
   and a test (named after the DF) fails without the fix.
5. **Show it and ask once:** "File this?" with the file and where it goes:
   - Found in UAT → the open release, card Ready (Robert asked for it to be fixed) or Backlog if he
     says later.
   - Found live → a patch release: say so and run `hotfix` with this defect after filing.
6. **Land the file** with `update-requirements` (Robert's yes covers it).
7. **File the card** with `file-issue`: title `DF-NNN: <title>`, Card type Defect, the file, Release, Agent
   (where the fix lives), Model, Size, parent = the card of the story it was found in, if any.
8. **Start the loop** if the card is Ready in the open release: `bash .claude/scripts/run-loop.sh start`.
9. **Recap.**
   ```text
   Defect
   - **<What will work again> (DF-NNN, #<n>)**: <Ready in <version> | Backlog | patch release <x.y.z>>
   Steps the agent does
   - <the build/review loop fixes it on fix/DF-NNN | nothing yet>
   Steps you must do
   - <test it in UAT when it lands | move it to Ready when you want it fixed>
   ```
