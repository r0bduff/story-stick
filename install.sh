#!/usr/bin/env bash
# install.sh - copy Story Stick into a project.
# Usage: ./install.sh <path-to-project>
# Never overwrites your settings or review rules if they already exist;
# skills, scripts and Story Stick docs are updated in place (re-run to upgrade).
set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
DEST="${1:?usage: ./install.sh <path-to-project>}"
DEST="$(cd "$DEST" && pwd)"

git -C "$DEST" rev-parse --show-toplevel >/dev/null 2>&1 || { echo "$DEST is not a git repository"; exit 1; }

keep() {  # copy only if the target doesn't exist yet
  local from="$1" to="$2"
  if [ -e "$to" ]; then echo "  kept     ${to#$DEST/} (already exists)"; else
    mkdir -p "$(dirname "$to")"; cp "$from" "$to"; echo "  added    ${to#$DEST/}"; fi
}

echo "Installing Story Stick into $DEST"
mkdir -p "$DEST/.claude/skills" "$DEST/.claude/scripts" "$DEST/.claude/agents" "$DEST/docs/story-stick"

cp -R "$SRC/kit/.claude/skills/." "$DEST/.claude/skills/";        echo "  updated  .claude/skills/"
cp -R "$SRC/kit/.claude/scripts/." "$DEST/.claude/scripts/";      echo "  updated  .claude/scripts/"
chmod +x "$DEST"/.claude/scripts/*.sh
cp -R "$SRC/kit/.claude/agents/." "$DEST/.claude/agents/";        echo "  updated  .claude/agents/"
command -v node >/dev/null || { echo "Node is required (smoke check and docs guard hook)"; exit 1; }
echo "  $(node "$SRC/install-hook.mjs" "$DEST/.claude/settings.json")"
cp -R "$SRC/kit/docs/story-stick/." "$DEST/docs/story-stick/";    echo "  updated  docs/story-stick/"
cp "$SRC/THIRD_PARTY_NOTICES.md" "$DEST/docs/story-stick/THIRD_PARTY_NOTICES.md"

keep "$SRC/kit/.claude/story-stick.json" "$DEST/.claude/story-stick.json"
keep "$SRC/kit/REVIEW.md" "$DEST/REVIEW.md"

ATTR=".claude/scripts/*.sh text eol=lf"   # bash can't run CRLF scripts after a Windows checkout
if ! grep -qxF "$ATTR" "$DEST/.gitattributes" 2>/dev/null; then
  echo "$ATTR" >> "$DEST/.gitattributes"; echo "  added    LF rule for .claude/scripts to .gitattributes"
fi

if ! grep -qxF ".uat/" "$DEST/.gitignore" 2>/dev/null; then
  echo ".uat/" >> "$DEST/.gitignore"; echo "  added    .uat/ to .gitignore"
fi

cat <<'EOF'

Next: open Claude Code in this repo and run /setup.
It reads the repo, proposes .claude/story-stick.json, project rules and REVIEW.md,
and sets up the GitHub board. See "Getting started" in docs/story-stick/workflow.md.
EOF
