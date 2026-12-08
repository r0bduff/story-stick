#!/usr/bin/env bash
# board.sh - Story Stick: read and change issues on the GitHub Project board.
# Every skill uses this instead of hand-writing gh project commands.
#
# Usage:
#   board.sh add <issue#>                         put the issue on the board
#   board.sh status <issue#> <status-key>         set Status (keys from story-stick.json "statuses", e.g. inReview)
#   board.sh set <issue#> "<Field>" "<value>"     set a single-select or text field (Type, Size, Agent, Model, Release, Claimed by)
#   board.sh clear <issue#> "<Field>"             remove a field's value (e.g. release the Agent claim)
#   board.sh get <issue#> "<Field>"               print a field's value (empty if unset)
#   board.sh list <status-key> [<version>]        issue numbers in that column (optionally one release), lowest first
#   board.sh ready [<version>]                    Ready issues, open, not blocked, no question label (optionally one release), lowest first
#   board.sh release                              version of the one open release branch (empty if none)
#   board.sh questions                            open issues waiting on Robert (the question label), lowest first
#   board.sh parent <child#> <parent#>            make child a sub-issue of parent
#   board.sh blocked-by <issue#> <blocker#>       mark issue as blocked by blocker
#
# Needs: gh (logged in with the "project" scope: gh auth refresh -s project), python3.
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
CONFIG="${STORY_STICK_CONFIG:-$ROOT/.claude/story-stick.json}"

cfg() { python3 - "$CONFIG" "$1" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
for key in sys.argv[2].split("."):
    data = data[key]
print(data if not isinstance(data, (dict, list)) else json.dumps(data))
PY
}

REPO="$(cfg repo)"
OWNER="${REPO%%/*}"
NAME="${REPO##*/}"
P_OWNER="$(cfg project.owner)"
P_NUM="$(cfg project.number)"

die() { echo "board.sh: $*" >&2; exit 1; }

status_name() { cfg "statuses.$1" 2>/dev/null || die "unknown status key '$1' (see statuses in story-stick.json)"; }

project_id() { gh project view "$P_NUM" --owner "$P_OWNER" --format json --jq .id; }

item_id() {
  gh api graphql -f query='
    query($owner:String!,$repo:String!,$num:Int!){
      repository(owner:$owner,name:$repo){
        issue(number:$num){ projectItems(first:20){ nodes{ id project{ number } } } }
      }
    }' -f owner="$OWNER" -f repo="$NAME" -F num="$1" \
    --jq ".data.repository.issue.projectItems.nodes[] | select(.project.number == $P_NUM) | .id"
}

ensure_item() {
  local id
  id="$(item_id "$1")"
  if [ -z "$id" ]; then
    id="$(gh project item-add "$P_NUM" --owner "$P_OWNER" \
      --url "https://github.com/$REPO/issues/$1" --format json --jq .id)"
  fi
  echo "$id"
}

field_json() {
  gh project field-list "$P_NUM" --owner "$P_OWNER" --format json \
    --jq ".fields[] | select(.name == \"$1\")"
}

set_field() {
  local issue="$1" field="$2" value="$3" item pid fjson fid opt
  item="$(ensure_item "$issue")"
  pid="$(project_id)"
  fjson="$(field_json "$field")"
  [ -n "$fjson" ] || die "no field named '$field' on project $P_NUM"
  fid="$(echo "$fjson" | python3 -c 'import json,sys;print(json.load(sys.stdin)["id"])')"
  opt="$(echo "$fjson" | python3 -c '
import json, sys
f = json.load(sys.stdin); want = sys.argv[1]
opts = f.get("options")
if opts is None:
    print("__TEXT__")
else:
    match = [o["id"] for o in opts if o["name"] == want]
    print(match[0] if match else "__MISSING__")
' "$value")"
  case "$opt" in
    __TEXT__)    gh project item-edit --id "$item" --project-id "$pid" --field-id "$fid" --text "$value" >/dev/null ;;
    __MISSING__) die "'$value' is not an option of field '$field'" ;;
    *)           gh project item-edit --id "$item" --project-id "$pid" --field-id "$fid" --single-select-option-id "$opt" >/dev/null ;;
  esac
  echo "#$issue $field = $value"
}

clear_field() {
  local issue="$1" field="$2" item pid fid
  item="$(ensure_item "$issue")"
  pid="$(project_id)"
  fid="$(field_json "$field" | python3 -c 'import json,sys;print(json.load(sys.stdin)["id"])')"
  gh project item-edit --id "$item" --project-id "$pid" --field-id "$fid" --clear >/dev/null
  echo "#$issue $field cleared"
}

get_field() {
  gh api graphql -f query='
    query($owner:String!,$repo:String!,$num:Int!,$field:String!){
      repository(owner:$owner,name:$repo){
        issue(number:$num){ projectItems(first:20){ nodes{
          project{ number }
          fieldValueByName(name:$field){
            ... on ProjectV2ItemFieldSingleSelectValue{ name }
            ... on ProjectV2ItemFieldTextValue{ text }
          }
        } } }
      }
    }' -f owner="$OWNER" -f repo="$NAME" -F num="$1" -f field="$2" \
    --jq ".data.repository.issue.projectItems.nodes[] | select(.project.number == $P_NUM) | (.fieldValueByName.name // .fieldValueByName.text // \"\")"
}

list_status() {
  local name query rel_field
  name="$(status_name "$1")"
  query="status:\"$name\" is:issue is:open"
  if [ -n "${2:-}" ]; then
    rel_field="$(cfg fields.release | tr '[:upper:]' '[:lower:]')"
    query="$query $rel_field:\"$2\""
  fi
  gh project item-list "$P_NUM" --owner "$P_OWNER" --limit 500 --format json \
    --query "$query" --jq '.items[].content.number' | sort -n
}

current_release() {
  local prefix branches count
  prefix="$(cfg release.branchPrefix)"
  branches="$(git ls-remote --heads origin "${prefix}*" | awk '{print $2}' | sed "s#refs/heads/$prefix##")"
  count="$(printf '%s' "$branches" | grep -c . || true)"
  [ "$count" -le 1 ] || die "more than one open release branch: $(echo $branches)"
  printf '%s\n' "$branches" | sed '/^$/d'
}

db_id() { gh api "repos/$REPO/issues/$1" --jq .id; }

cmd="${1:-}"; shift || true
case "$cmd" in
  add)        ensure_item "$1" >/dev/null; echo "#$1 is on the board" ;;
  status)     name="$(status_name "$2")"; set_field "$1" Status "$name" ;;
  set)        set_field "$1" "$2" "$3" ;;
  clear)      clear_field "$1" "$2" ;;
  get)        get_field "$1" "$2" ;;
  list)       list_status "$1" "${2:-}" ;;
  release)    current_release ;;
  questions)  gh issue list --repo "$REPO" --state open --label "$(cfg questionLabel)" --limit 500 --json number --jq '.[].number' | sort -n ;;
  ready)
    # Not pickable: blocked by another issue, or waiting on a question to Robert (the question label).
    blocked="$( { gh issue list --repo "$REPO" --state open --search "is:blocked" --limit 500 --json number --jq '.[].number'
                  gh issue list --repo "$REPO" --state open --label "$(cfg questionLabel)" --limit 500 --json number --jq '.[].number'; } | sort -nu)"
    list_status ready "${1:-}" | while read -r n; do
      echo "$blocked" | grep -qx "$n" || echo "$n"
    done ;;
  parent)
    gh api -X POST "repos/$REPO/issues/$2/sub_issues" -F sub_issue_id="$(db_id "$1")" >/dev/null
    echo "#$1 is now a sub-issue of #$2" ;;
  blocked-by)
    gh api -X POST "repos/$REPO/issues/$1/dependencies/blocked_by" -F issue_id="$(db_id "$2")" >/dev/null
    echo "#$1 is now blocked by #$2" ;;
  *) sed -n '2,19p' "$0"; exit 1 ;;
esac
