# End-to-end check of run-loop.sh with a fake GitHub (gh), board and Claude, and a real git origin.
#   bash tests/run-loop.flow.test.sh
# Proves the loop itself claims, branches, pushes, opens the PR, moves cards and merges, and what it
# does when a build makes no commit, a review sends a card back, or CI is red.
set -u
SRC="$(cd "$(dirname "$0")/../kit" && pwd)"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
fail() { echo "FAIL: $*"; tail -n 30 "$S/out" 2>/dev/null; exit 1; }
ok() { echo "ok: $*"; }

# --- a repo with release/0.4.0 holding one spec, cloned as the loop's checkout ---
git init -q --bare "$T/origin.git"
git clone -q "$T/origin.git" "$T/repo" 2>/dev/null
cd "$T/repo"
git config user.email t@t; git config user.name t
mkdir -p .claude/scripts docs/requirements/EP-Demo
cp "$SRC/.claude/story-stick.json" .claude/
echo "# ST-01" > docs/requirements/EP-Demo/ST-01_Demo.md
echo ".uat/" > .gitignore
git add -A; git commit -qm base; git push -q origin HEAD:refs/heads/release/0.4.0 HEAD:refs/heads/main
cp "$SRC/.claude/scripts/run-loop.sh" .claude/scripts/

# --- fakes: state lives in $T/s ---
S="$T/s"; mkdir -p "$S/board" "$S/bin" "$S/pr" "$S/comments"
cat > "$S/board.sh" <<'EOF'
#!/usr/bin/env bash
S="$FAKE_S"; d() { mkdir -p "$S/board/$1"; echo "$S/board/$1"; }
key() { case "$1" in backlog) echo Backlog;; ready) echo Ready;; inProgress) echo "In progress";; inReview) echo "In review";; uat) echo "In UAT";; *) echo "$1";; esac; }
in_status() { for c in "$S"/board/*/; do n="$(basename "$c")"; [ "$(cat "$c/Status" 2>/dev/null)" = "$1" ] && echo "$n"; done | sort -n; }
case "$1" in
  release) echo 0.4.0 ;;
  questions) cat "$S/questions" 2>/dev/null || true ;;
  list) in_status "$(key "$2")" ;;
  ready) for n in $(in_status Ready); do grep -qx "$n" "$S/questions" 2>/dev/null || echo "$n"; done ;;
  get) cat "$(d "$2")/$3" 2>/dev/null || true ;;
  set) echo "$4" > "$(d "$2")/$3" ;;
  clear) rm -f "$(d "$2")/$3" ;;
  status) key "$3" > "$(d "$2")/Status" ;;
esac
EOF
cat > "$S/bin/gh" <<'EOF'
#!/usr/bin/env bash
S="$FAKE_S"; R=owner/repo
jqarg() { local a; while [ $# -gt 0 ]; do [ "$1" = --jq ] && { echo "$2"; return; }; shift; done; echo .; }
farg() { local k="$1"; shift; while [ $# -gt 0 ]; do case "$1" in -f|-F) case "$2" in "$k="*) v="${2#*=}"; [ "${v:0:1}" = @ ] && v="$(cat "${v:1}")"; printf '%s' "$v"; return;; esac;; esac; shift; done; }
sha() { git --git-dir="$FAKE_ORIGIN" rev-parse "refs/heads/$1" 2>/dev/null || echo 0000; }
prjson() { jq -n --arg b "$(cat "$S/pr/$1/body")" --arg h "$(cat "$S/pr/$1/head")" --arg s "$(sha "$(cat "$S/pr/$1/head")")" \
  --arg st "${FAKE_STATE:-clean}" --argjson n "$1" '{number:$n, body:$b, head:{ref:$h, sha:$s}, mergeable_state:$st}'; }
if [ "$1" = api ]; then
  shift; m=GET; [ "$1" = -X ] && { m="$2"; shift 2; }; path="$1"; shift; q="$(jqarg "$@")"; p="${path#repos/$R/}"
  [ "$m" = GET ] && printf '%s\n' "$@" | grep -qxE -- '-f|-F' && m=POST   # like gh: fields mean POST
  echo "$m $p" >> "$S/calls"
  case "$m $p" in
    "POST graphql") [ -f "$S/offline" ] && { rm "$S/offline"; exit 1; }; echo true ;;   # offline: fails once
    "GET issues/"*"/comments"*) n="${p#issues/}"; n="${n%%/*}"; cat "$S/comments/$n" 2>/dev/null | jq -rs "$q" ;;
    "POST issues/"*"/comments"|"GET issues/"*"/comments") n="${p#issues/}"; n="${n%%/*}"
       id=$(( $(cat "$S/comment-id" 2>/dev/null || echo 0) + 1 )); echo "$id" > "$S/comment-id"
       jq -n --arg b "$(farg body "$@")" --argjson id "$id" '{id:$id, body:$b}' >> "$S/comments/$n" ;;
    "GET issues/"*) n="${p#issues/}"; jq -n --arg n "$n" --slurpfile l <(cat "$S/labels-$n" 2>/dev/null | jq -R . ) \
       '{title:("EP-Demo/ST-01: Demo #"+$n), body:("Text\n\nSpec: [docs/requirements/EP-Demo/ST-01_Demo.md](https://x)\n"), labels:[$l[]|{name:.}]}' | jq -r "$q" ;;
    "POST pulls") n=$(( $(ls "$S/pr" | wc -l) + 100 )); mkdir -p "$S/pr/$n"; farg head "$@" > "$S/pr/$n/head"; farg body "$@" > "$S/pr/$n/body"; echo open > "$S/pr/$n/state"; jq -n --argjson n "$n" '{number:$n}' | jq -r "$q" ;;
    "PATCH pulls/"*) n="${p#pulls/}"; farg body "$@" > "$S/pr/$n/body" ;;
    "PUT pulls/"*"/update-branch") : ;;
    "PUT pulls/"*"/merge") n="${p#pulls/}"; n="${n%%/*}"; [ "${FAKE_MERGE:-ok}" = ok ] || exit 1; echo merged > "$S/pr/$n/state" ;;
    "GET pulls/"*) prjson "${p#pulls/}" | jq -r "$q" ;;
    "GET commits/"*"/check-runs"*) jq -n --arg c "${FAKE_CI:-success}" '{check_runs:[{id:1, name:"CI passed", status:"completed", conclusion:$c}]}' | jq -r "$q" ;;
    "DELETE git/refs/heads/"*) : ;;
    *) echo "fake gh: unhandled $m $p" >&2; exit 1 ;;
  esac
  exit 0
fi
case "$1 $2" in
  "pr list") for d in "$S"/pr/*/; do [ -d "$d" ] && [ "$(cat "$d/state")" = open ] && prjson "$(basename "$d")"; done | jq -rs "$(jqarg "$@")" ;;
  "pr view") prjson "$3" | jq -r "$(jqarg "$@")" ;;
  "pr diff") echo web/src/x.ts ;;
  "issue edit") echo "$3" >> "$S/questions"; echo "$3" >> "$S/labels-$3" ;;
  "issue comment") : ;;
  *) echo "fake gh: unhandled $*" >&2; exit 1 ;;
esac
EOF
cat > "$S/claude" <<'EOF'
#!/usr/bin/env bash
[ "$1" = --help ] && exit 0   # the loop asks which flags this CLI knows; not a session
prompt="$2"; echo "$*" >> "$FAKE_S/claude-calls"
if [ -n "${FAKE_LIMIT_ONCE:-}" ] && [ ! -f "$FAKE_S/limited" ]; then   # stop mid-task, work half done
  touch "$FAKE_S/limited"; echo "half done" > half.txt
  echo "{\"result\":\"Claude AI usage limit reached|$(( $(date +%s) + 2 ))\",\"session_id\":\"sess-42\",\"modelUsage\":{}}"; exit 1
fi
case "$*" in *"--resume sess-42"*) git add half.txt; git commit -qm "Finish after the limit. Card: #4"; echo '{"result":"done","modelUsage":{}}'; exit 0 ;; esac
case "$prompt" in
  /review-code*) pr="${prompt#/review-code }"; pr="${pr%% *}"
     gh api "repos/owner/repo/issues/$pr/comments" -f body="REVIEW: ${FAKE_VERDICT:-PASS}" >/dev/null ;;
  *) if [ "${FAKE_BUILD:-commit}" = commit ]; then
       echo "built $(date +%s%N)" >> built.txt; git add built.txt; git commit -qm "Build. Card: #1"
       mkdir -p .uat; printf '## What changes\nIt works.\n' > .uat/pr-body.md
     fi ;;
esac
jq -nc --arg r "${FAKE_RESULT:-done}" '{result:$r, modelUsage:{}}'
EOF
chmod +x "$S/board.sh" "$S/bin/gh" "$S/claude"
export FAKE_S="$S" FAKE_ORIGIN="$T/origin.git" PATH="$S/bin:$PATH" STORY_STICK_BOARD="bash $S/board.sh" \
  STORY_STICK_CLAUDE="$S/claude" STORY_STICK_POLL=0 STORY_STICK_TICK=0 STORY_STICK_LIMIT_WAIT=0
B() { bash "$S/board.sh" "$@"; }
loop() { bash .claude/scripts/run-loop.sh worker "$1" >> "$S/out" 2>&1; }
state() { cat "$S/pr/$1/state"; }

# 1. Ready card: the loop claims, builds, pushes, opens the PR and moves it to In review.
B set 1 Size S; B status 1 ready
loop build-1
[ "$(B get 1 Status)" = "In review" ] || fail "built card is '$(B get 1 Status)', want In review"; ok "build moves the card to In review"
git --git-dir="$T/origin.git" rev-parse -q --verify refs/heads/story/EP-Demo/ST-01 >/dev/null || fail "branch not pushed"; ok "branch story/EP-Demo/ST-01 pushed"
grep -q '^Card: #1$' "$S/pr/100/body" && grep -q 'It works.' "$S/pr/100/body" || fail "PR body: $(cat "$S/pr/100/body")"; ok "PR opened with the Card line and the session's description"

# 2. Review PASS with CI green: merged, card In UAT.
loop review
[ "$(state 100)" = merged ] || fail "PR not merged"; [ "$(B get 1 Status)" = "In UAT" ] || fail "card is '$(B get 1 Status)'"; ok "PASS + green CI merges and moves the card to In UAT"

# 3. Review PASS but CI red: not merged, card back to In progress, unclaimed, with a note.
B set 2 Size S; B status 2 ready; rm -rf "$S/pr/100"
git --git-dir="$T/origin.git" update-ref -d refs/heads/story/EP-Demo/ST-01
loop build-1; pr=$(ls "$S/pr" | sort -n | tail -1)
FAKE_CI=failure STORY_STICK_MAX_STEPS=1 loop review
[ "$(state "$pr")" = open ] || fail "red CI merged"; [ "$(B get 2 Status)" = "In progress" ] && [ -z "$(B get 2 "Claimed by")" ] || fail "red CI left card '$(B get 2 Status)' claimed '$(B get 2 "Claimed by")'"
grep -q 'CI passed.*failed' "$S/comments/$pr" || fail "no send-back note"; ok "red CI sends the card back to a builder with the failing check"

# 4. The sent-back card is rebuilt on the same branch and PR; then SENT BACK by review.
FAKE_VERDICT="SENT BACK fix the thing" loop review   # review worker builds sent-back cards when no builder runs
[ "$(B get 2 Status)" = "In progress" ] || fail "SENT BACK left '$(B get 2 Status)'"
[ "$(ls "$S/pr" | wc -l)" = 1 ] || fail "a rebuild opened a second PR"; ok "rebuild reuses the PR; SENT BACK returns the card"

# 5. A build that makes no commit: no PR change, claim released, card waits for the next builder.
FAKE_BUILD=none STORY_STICK_MAX_STEPS=1 loop build-1
[ "$(B get 2 Status)" = "In progress" ] && [ -z "$(B get 2 "Claimed by")" ] || fail "no-commit build left '$(B get 2 Status)' / '$(B get 2 "Claimed by")'"; ok "a build with no commit releases its claim"

# 6. A card that keeps bouncing (red CI after every rebuild) is parked after 3 send-backs, not looped on.
B status 2 inReview; FAKE_CI=failure loop review
grep -qx 2 "$S/questions" || fail "bouncing card never parked"; ok "a card sent back 3 times is parked for Robert"

# 7. A card with no spec file on the release is asked about, not built.
cat > "$S/bin/specless" <<'EOF'
EOF
B set 3 Size S; B status 3 ready; rm -f "$S/board/2/Status"
sed -i 's#ST-01_Demo.md#ST-09_Missing.md#' "$S/bin/gh"
STORY_STICK_MAX_STEPS=1 loop build-1
grep -qx 3 "$S/questions" || fail "specless card not asked about"; [ "$(B get 3 Status)" = Ready ] || fail "specless card moved"; ok "a card without a spec gets a question, not a build"

# 8. The usage limit stops a build mid-task: the loop waits, resumes the same session, and the
#    half-done work is finished and shipped, not thrown away or rebuilt from scratch.
sed -i 's#ST-09_Missing.md#ST-01_Demo.md#' "$S/bin/gh"; rm -f "$S/board/3/Status"
B set 4 Size S; B status 4 ready
FAKE_LIMIT_ONCE=1 STORY_STICK_LIMIT_SLACK=0 loop build-1
grep -q -- '--resume sess-42' "$S/claude-calls" || fail "limit didn't resume the same session"
[ "$(B get 4 Status)" = "In review" ] || fail "card after limit is '$(B get 4 Status)'"
git --git-dir="$T/origin.git" show "refs/heads/story/EP-Demo/ST-01:half.txt" >/dev/null 2>&1 || fail "half-done work lost"
ok "a build stopped by the usage limit resumes its own session and ships the half-done work"

# 9. A worker killed mid-build leaves its card In progress, claimed by the loop, with a commit it never
#    pushed. Another worker picks the card up and carries on from that commit instead of resetting it.
#    (git branch -f also fails if a finished step left the branch checked out in its worktree.)
git --git-dir="$T/origin.git" update-ref -d refs/heads/story/EP-Demo/ST-01; git fetch -q origin
c=$(git commit-tree -p origin/release/0.4.0 -m "Unpushed. Card: #5" "origin/release/0.4.0^{tree}")
git branch -f story/EP-Demo/ST-01 "$c" || fail "a finished step left the branch checked out"
B set 5 Size S; B status 5 inProgress; B set 5 "Claimed by" loop-build-2
STORY_STICK_MAX_STEPS=1 loop build-1
[ "$(B get 5 Status)" = "In review" ] || fail "stranded card is '$(B get 5 Status)'"
git --git-dir="$T/origin.git" merge-base --is-ancestor "$c" refs/heads/story/EP-Demo/ST-01 || fail "unpushed commit reset away"
ok "a card stranded by a dead worker is rebuilt on top of its unpushed commit"

# 10. A review whose answer only mentions the usage limit is not a limit stop. GitHub refuses the
#     merge 3 times, so the card stays In review; the next pass merges without a second review.
STORY_STICK_MAX_STEPS=1 FAKE_MERGE=no FAKE_RESULT=$'Fixed it.\nThe old code missed "usage limit reached" lines.' loop review
[ "$(grep -c -- '--resume' "$S/claude-calls")" = 1 ] || fail "a review mentioning the usage limit was treated as a limit stop"
pr=101; [ "$(state $pr)" = open ] && [ "$(B get 4 Status)" = "In review" ] || fail "refused merge left #4 $(B get 4 Status)"  # #4 reviews first (lowest number)
reviews=$(grep -c '^-p /review-code' "$S/claude-calls")
STORY_STICK_MAX_STEPS=1 loop review
[ "$(state "$pr")" = merged ] || fail "approved PR not merged on the next pass"
[ "$(grep -c '^-p /review-code' "$S/claude-calls")" = "$reviews" ] || fail "an approved PR was reviewed again"
ok "an approved PR the merge refused is merged next time without a second review; limit words in an answer are not a limit"

# 11. GitHub can't be read for a moment: the worker says so, waits and carries on instead of finishing early.
B set 6 Size S; B status 6 ready; touch "$S/offline"
STORY_STICK_MAX_STEPS=1 STORY_STICK_TICK=1 loop build-1
grep -q "GitHub can't be read" "$S/out" || fail "worker didn't report that GitHub can't be read"
[ "$(B get 6 Status)" = "In review" ] || fail "card after the outage is '$(B get 6 Status)'"
ok "a worker waits out a GitHub outage or an empty allowance, then builds"

echo "all flow checks passed"
