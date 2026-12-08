---
name: release-notes
description: "Write plain-language release notes for a version that reached production, as a draft GitHub Release for Robert to check, and publish when he says so. Runs only when Robert asks."
model: sonnet
effort: medium
---

**Human output.** Read `docs/story-stick/plain-language.md` and `docs/story-stick/rules.md` once per run.
Adapted from DevStride's `write-release-notes` and its release recap (MIT).

Arguments: $ARGUMENTS — a version (`0.3.0`), or nothing for the latest production tag. Add `publish`
to publish a draft Robert approved.

## Verdict

`RELEASE NOTES: DRAFTED <tag> | PUBLISHED <tag> | NOT LIVE <tag> | FAILED <why>`

## Floors

- **Only when asked.** Never decide on Robert's behalf that a release deserves notes.
- **Only what shipped.** Items come from the issues the release PR closed. Nothing planned, nothing
  still in UAT, nothing reverted.
- **Only after it's live.** The version tag exists (`ship-release finish` creates it only after the
  production deploy succeeded). No tag → `NOT LIVE`.
- **Behaviour, never mechanism.** Readers may be site visitors. No class names, branch names, PR
  jargon or tool names.

## Draft

1. **Version.** Given, or the latest production tag
   (`git tag --list "<tagPrefix>*" --sort=-v:refname | grep -v -- -rc | head -1`). Tag missing → `NOT LIVE`.
2. **What shipped.** The merged PR titled `Release <version>` into `main`:
   `gh pr list --state merged --base <mainBranch> --search "Release <version> in:title" --json number,closingIssuesReferences`.
   For a hotfix tag (patch version), the hotfix PR merged at that tag. Read each closed issue's
   as-built body.
3. **Sort.** **New** (stories), **Fixed** (defects), **Behind the scenes** (chores, one short line each,
   or leave it out). Decision issues are never listed.
4. **Write** each item in the wanted shape: a bold everyday headline with the issue number, then what
   a person can do now and what happened before.

   ```markdown
   # <product> <version>

   <One sentence: the theme of this release.>

   ## New
   **Cut lists match the size you entered (#42).** When you change a plan's width or height, the
   downloaded cut list now uses those exact measurements. Before, it kept the plan's default sizes.

   ## Fixed
   **Folder tabs work on phones (#47).** Tapping a plan tab on a phone now switches plans. Before,
   the tap was ignored on small screens.
   ```
5. **Save as a draft** on the existing tag:
   `gh release create <tag> --verify-tag --draft --title "<product> <version>" --notes-file <file>`.
   A release already exists for the tag → `gh release edit <tag> --notes-file <file>`.
6. **Show Robert** the text and the draft link. Ask: "Publish this?"

## Publish

Robert said yes: `gh release edit <tag> --draft=false`. Report the link.

## Recap

```text
Release notes
- <DRAFTED / PUBLISHED> <tag>: <link>
Included
- <each headline>
Steps you must do
- <read the draft and say "publish" | nothing required from you>
```
