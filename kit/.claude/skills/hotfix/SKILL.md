---
name: hotfix
description: "Workflow: an urgent bug on the live site gets a patch release the C1X way: a defect file and card, release/<x.y.z+1> from main, the fix through the normal build/review loop and UAT, then ship-release."
model: sonnet
effort: high
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
C1X: "Live defects get a patch release (`release/0.x.1` from `main`) through the same steps."

Arguments: $ARGUMENTS — the defect (`DF-NNN` / card number) or what's broken on the live site.

**Roll back first if production is badly broken.** Tell Robert the rollback from
`docs/requirements/releases/README.md` (Branch flow step 8: set `APP_IMAGE` to the previous version
on the VM and force an update). Agents never touch the VM.

## Steps

1. **Capture.** No defect yet → `defect <description> live`. It files `DF-NNN` with a card.
2. **Patch release.** Version = latest production tag with patch + 1 (`0.2.0` → `0.2.1`).
   `cut-release <patch version>` (it opens alongside a minor release if one is open). Set the defect
   card's Release to it and move it to Ready (Robert asked for the fix by running this).
3. **Fix.** The build/review loop picks it up like any card: `fix/DF-NNN` off the patch branch,
   PR into it, review merges, UAT. While a newer minor release branch is open, UAT deploys of the
   patch use the Deploy to UAT button (CR-06 only auto-deploys the newest branch); `deploy-uat`
   handles that.
4. **Ship.** After Robert checks it in UAT: `ship-release` (it targets the open release; with two
   open, name the patch version). After it's live, `ship-release finish` merges `main` into the
   other open release branch so the fix is carried forward.

## Recap

```text
Hotfix
- **<what works again> (DF-NNN, #<n>)**: <in UAT as <rc> | waiting for your merge: <PR link> | live as v<x.y.z>>
Steps you must do
- <check it in UAT | merge the release PR | nothing required from you>
```
