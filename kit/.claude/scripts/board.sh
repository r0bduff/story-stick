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
#   board.sh ready [<version>]                    Ready issues, open, every blocker merged (In UAT/Done/closed), no question label, lowest first
#   board.sh release                              version of the one open release branch (empty if none)
#   board.sh questions                            open issues waiting on the owner (the question label), lowest first
#   board.sh parent <child#> <parent#>            make child a sub-issue of parent
#   board.sh blocked-by <issue#> <blocker#>       mark issue as blocked by blocker
#
# Needs: gh (logged in with the "project" scope: gh auth refresh -s project), python3.
# Project id and fields are cached in .uat/board-cache for BOARD_CACHE_TTL seconds (default 600;
# 0 turns it off); BOARD_CACHE_DIR moves the cache.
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

# The project's id and field list hardly ever change, and the field list is expensive: one
# `gh project field-list` costs about 100 of GitHub's 5,000 GraphQL points an hour. Keep both in a
# file for BOARD_CACHE_TTL seconds (default 600) so a run of sets doesn't drain the quota. A lookup
# that misses, or an edit GitHub rejects, drops the cache and tries once more with fresh data.
CACHE="${BOARD_CACHE_DIR:-$ROOT/.uat/board-cache}"
CACHE_KEY="$P_OWNER-$P_NUM"

cached() {  # cached <file> <command...>: print the file if fresh, else run the command (saving its output)
  local f="$CACHE/$1" out tmp age; shift
  if [ -s "$f" ]; then
    age=$(( $(date +%s) - $(date -r "$f" +%s 2>/dev/null || echo 0) ))
    if [ "$age" -lt "${BOARD_CACHE_TTL:-600}" ] && out="$(cat "$f" 2>/dev/null)" && [ -n "$out" ]; then
      printf '%s\n' "$out"; return
    fi
  fi
  out="$("$@")" || return 1
  # Saving is best effort: if another board.sh is reading or replacing the file, skip it.
  mkdir -p "$CACHE" 2>/dev/null && tmp="$f.$$" &&
    { printf '%s\n' "$out" > "$tmp" && mv -f "$tmp" "$f"; } 2>/dev/null || rm -f "${tmp:-}" 2>/dev/null || true
  printf '%s\n' "$out"
}

drop_cache() { rm -f "$CACHE/project-$CACHE_KEY.id" "$CACHE/fields-$CACHE_KEY.json"; }

project_id() { cached "project-$CACHE_KEY.id" gh project view "$P_NUM" --owner "$P_OWNER" --format json --jq .id; }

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
  local id err msg
  id="$(item_id "$1")"
  if [ -z "$id" ]; then
    # gh's messages go to a file, not into $id: a warning printed on success would spoil the item id.
    err="$(mktemp)"
    if ! id="$(gh project item-add "$P_NUM" --owner "$P_OWNER" \
        --url "https://github.com/$REPO/issues/$1" --format json --jq .id 2>"$err")"; then
      msg="$(cat "$err")"; rm -f "$err"
      # The project's auto-add workflow can put a new issue on the board a moment before us.
      case "$msg" in
        *"already exists"*) id="$(item_id "$1")" ;;
        *) die "couldn't put #$1 on project $P_NUM: $msg" ;;
      esac
    fi
    rm -f "$err"
  fi
  case "$id" in PVTI_*) echo "$id" ;; *) die "couldn't find #$1 on project $P_NUM (got '$id')" ;; esac
}

field_json() {  # the field's JSON (empty if the project has no such field)
  local all
  all="$(cached "fields-$CACHE_KEY.json" gh project field-list "$P_NUM" --owner "$P_OWNER" --format json)" ||
    die "couldn't read the fields of project $P_NUM (see gh's message above)"
  printf '%s\n' "$all" | python3 -c '
import json, sys
for f in json.load(sys.stdin)["fields"]:
    if f["name"] == sys.argv[1]:
        print(json.dumps(f)); break
' "$1"
}

option_id() {  # option_id <field json> <value>: the option id, __TEXT__ for a text field, __MISSING__ if no match
  echo "$1" | python3 -c '
import json, sys
f = json.load(sys.stdin); want = sys.argv[1]
opts = f.get("options")
if opts is None:
    print("__TEXT__")
else:
    match = [o["id"] for o in opts if o["name"] == want]
    print(match[0] if match else "__MISSING__")
' "$2"
}

edit_field() {  # edit_field <issue#> <Field> <value>, or with --clear as the value to remove it
  local issue="$1" field="$2" value="$3" item pid fjson fid opt try
  item="$(ensure_item "$issue")"
  for try in 1 2; do
    [ "$try" = 1 ] || drop_cache   # second try: the cached ids may be stale
    pid="$(project_id)"
    fjson="$(field_json "$field")"
    if [ -z "$fjson" ]; then [ "$try" = 1 ] && continue; die "no field named '$field' on project $P_NUM"; fi
    fid="$(echo "$fjson" | python3 -c 'import json,sys;print(json.load(sys.stdin)["id"])')"
    if [ "$value" = --clear ]; then
      opt=--clear
    else
      opt="$(option_id "$fjson" "$value")"
      if [ "$opt" = __MISSING__ ]; then [ "$try" = 1 ] && continue; die "'$value' is not an option of field '$field'"; fi
    fi
    case "$opt" in
      --clear)  set -- --clear ;;
      __TEXT__) set -- --text "$value" ;;
      *)        set -- --single-select-option-id "$opt" ;;
    esac
    if gh project item-edit --id "$item" --project-id "$pid" --field-id "$fid" "$@" >/dev/null; then return 0; fi
    [ "$try" = 1 ] || die "couldn't change '$field' on #$issue"
    echo "board.sh: retrying with fresh field data" >&2
  done
}

set_field() { edit_field "$1" "$2" "$3"; echo "#$1 $2 = $3"; }

clear_field() { edit_field "$1" "$2" --clear; echo "#$1 $2 cleared"; }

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

# Reads the open issues, not `gh project item-list`: that costs about 250 of GitHub's 5,000 GraphQL
# points an hour per call (it emptied the quota and killed the loop, 2026-12-15); this costs 1 per 100.
list_status() {
  local name want="" rel_field
  name="$(status_name "$1")"; rel_field="$(cfg fields.release)"
  [ -n "${2:-}" ] && want=" and .release.name == \"$2\""
  gh api graphql --paginate -f query='
    query($owner:String!,$repo:String!,$release:String!,$endCursor:String){
      repository(owner:$owner,name:$repo){
        issues(first:100,states:OPEN,after:$endCursor){
          pageInfo{ hasNextPage endCursor }
          nodes{ number projectItems(first:20){ nodes{
            project{ number }
            status:fieldValueByName(name:"Status"){ ... on ProjectV2ItemFieldSingleSelectValue{ name } }
            release:fieldValueByName(name:$release){ ... on ProjectV2ItemFieldSingleSelectValue{ name } }
          } } }
        }
      }
    }' -f owner="$OWNER" -f repo="$NAME" -f release="$rel_field" \
    --jq ".data.repository.issues.nodes[] | select(any(.projectItems.nodes[]; .project.number == $P_NUM and .status.name == \"$name\"$want)) | .number" | sort -n
}

current_release() {
  local prefix branches count
  prefix="$(cfg release.branchPrefix)"
  branches="$(git ls-remote --heads origin "${prefix}*" | awk '{print $2}' | sed "s#refs/heads/$prefix##")"
  count="$(printf '%s' "$branches" | grep -c . || true)"
  [ "$count" -le 1 ] || die "more than one open release branch: $(echo $branches)"
  printf '%s\n' "$branches" | sed '/^$/d'
}

# A blocker is satisfied once its work is merged into the release branch: its card is In UAT or
# Done, or its issue is closed. Cards only close when their release ships, so GitHub's own
# "is:blocked" (any open blocker) would hold every dependent until the release that needs it ships.
unblocked() {
  local b st uat done_
  uat="$(status_name uat)"; done_="$(status_name done)"
  for b in $(gh api --paginate "repos/$REPO/issues/$1/dependencies/blocked_by" --jq '.[] | select(.state == "open") | .number'); do
    st="$(get_field "$b" Status)"
    [ "$st" = "$uat" ] || [ "$st" = "$done_" ] || return 1
  done
  return 0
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
    # Not pickable: waiting on a question to the owner (the question label), or blocked by a card that
    # isn't merged yet (see unblocked).
    questions="$(gh issue list --repo "$REPO" --state open --label "$(cfg questionLabel)" --limit 500 --json number --jq '.[].number')"
    list_status ready "${1:-}" | while read -r n; do
      echo "$questions" | grep -qx "$n" && continue
      unblocked "$n" < /dev/null && echo "$n"
    done ;;
  parent)
    gh api -X POST "repos/$REPO/issues/$2/sub_issues" -F sub_issue_id="$(db_id "$1")" >/dev/null
    echo "#$1 is now a sub-issue of #$2" ;;
  blocked-by)
    gh api -X POST "repos/$REPO/issues/$1/dependencies/blocked_by" -F issue_id="$(db_id "$2")" >/dev/null
    echo "#$1 is now blocked by #$2" ;;
  *) sed -n '2,20p' "$0"; exit 1 ;;
esac
