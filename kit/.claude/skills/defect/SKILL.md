---
name: defect
model: opus
effort: high
description: "Workflow: capture a bug in plain language and, if Robert wants it fixed now, run it straight through build and review using the same steps as any story."
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
Adapted from DevStride's `create-defect` (MIT).

Arguments: $ARGUMENTS — what is wrong, in any words. Add `now` to fix it right away.

## Steps

1. **Fix now or later?** If Robert didn't say `now`, ask once: "Fix it now, or leave it in the
   backlog?" Agents can't move cards to Ready, so the answer decides how it is filed.
2. **Capture.** `create-story --defect <description>`, plus `--ready` if fixing now. A defect
   found in UAT goes into the open release. A defect found in production with no time to wait for
   the next release → use `hotfix` instead. It asks for
   missing repro details, drafts what happens, what should happen, steps and where, and asks
   "File this?" Fixing later → stop here with it in Backlog.
3. **Build.** Run the `build` workflow with the new issue number. The fix must include a test that
   fails without it.
4. **Review.** Tell Robert to start `review` in a fresh session (or run it as a separate agent if
   one is available). Same gate as any story: review, UAT, smoke, then Robert.

## Recap

```text
Defect
- **<What will work again> (#<n>)** — <Backlog | being fixed now>
Steps the agent does
- <nothing further | build, then review in a fresh session>
Steps you must do
- <move it to Ready when you want it fixed | test in UAT when it arrives>
```
