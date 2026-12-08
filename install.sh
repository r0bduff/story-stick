#!/usr/bin/env bash
# install.sh - copy Story Stick into a project.
# Usage: ./install.sh <path-to-project>
# Never overwrites your settings, review rules or deploy workflow if they already exist;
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
mkdir -p "$DEST/.claude/skills" "$DEST/.claude/scripts" "$DEST/docs/story-stick"

cp -R "$SRC/kit/.claude/skills/." "$DEST/.claude/skills/";        echo "  updated  .claude/skills/"
cp -R "$SRC/kit/.claude/scripts/." "$DEST/.claude/scripts/";      echo "  updated  .claude/scripts/"
chmod +x "$DEST/.claude/scripts/board.sh" "$DEST/.claude/scripts/run-loop.sh"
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

Next:
  1. Fill in .claude/story-stick.json
  2. Set up the board columns, fields and question label (docs/story-stick/workflow.md)
  3. Follow "One-time setup" in docs/story-stick/workflow.md
EOF
