---
name: hotfix
description: "Workflow: an urgent bug on the live site gets a patch release: a defect file and card, release/<x.y.z+1> from the main branch, the fix through the normal build/review loop and UAT, then ship-release."
model: sonnet
effort: high
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
Live defects get a patch release (`release/x.y.1` from the main branch) through the same steps as any
release.

Arguments: $ARGUMENTS — the defect (`DF-NNN` / card number) or what's broken on the live site.

**Roll back first if production is badly broken.** Tell the owner to redeploy the previous release
the way the project deploys (`production.workflow` on the previous tag, or the project's own
rollback). Agents never touch production servers.

## Steps

1. **Capture.** No defect yet → `defect <description> live`. It files `DF-NNN` with a card.
2. **Patch release.** Version = latest production tag with patch + 1 (`1.2.0` → `1.2.1`).
   `cut-release <patch version>` (it opens alongside a minor release if one is open). Set the defect
   card's Release to it and move it to Ready (the owner asked for the fix by running this).
3. **Fix.** The build/review loop picks it up like any card: `fix/DF-NNN` off the patch branch,
   PR into it, review merges, UAT. `deploy-uat` presses the deploy button for the patch branch when
   its merge doesn't deploy on its own.
4. **Ship.** After the owner checks it in UAT: `ship-release` (it targets the open release; with two
   open, name the patch version). After it's live, `ship-release finish` merges the main branch into
   the other open release branch so the fix is carried forward.

## Recap

```text
Hotfix
- **<what works again> (DF-NNN, #<n>)**: <in UAT as <rc> | waiting for your merge: <PR link> | live as v<x.y.z>>
Steps you must do
- <check it in UAT | merge the release PR | nothing required from you>
```
