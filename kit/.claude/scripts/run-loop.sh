#!/usr/bin/env bash
# run-loop.sh - Story Stick build/review loop. Runs on your machine (Linux, or Git Bash on Windows).
# Workers, each in its own worktree. The loop itself does every fixed step (claim, branch, push, PR,
# card moves, CI wait, merge) and checks its result; each Claude session only builds or reviews:
#   build-<i>  sent-back or stranded card (In progress, unclaimed or loop-claimed), then the next Ready card no other worker holds:
#              claim, branch, headless session builds and commits (no board or PR work), the loop
#              pushes, opens or updates the PR and moves the card to In review. No new commit = no
#              progress: the claim is released and the card waits for the next builder.
#              (loop.builders of them, default 2)
#   review     In review card: the loop brings the PR up to date with the release, a headless
#              session runs review-code and posts its REVIEW verdict, then the loop acts on it:
#              PASS/FIXED -> wait for "CI passed", merge, card to In UAT; SENT BACK or red CI ->
#              card back to In progress for a builder. Also builds sent-back cards once no builder runs.
# Cards with the question label are skipped. A worker stops when it has nothing to do, on `stop`, or
# after loop.maxSteps steps. A card whose step comes up twice in a row without progress is parked
# (question label plus a comment) and the loop carries on with other cards.
# Usage limit: the loop waits for the reset (the time in Claude's message, else 15 minutes) and
# retries; the wait isn't a step.
#
# Usage per step (tokens, cost, the card's Size) is logged to loop.log as "usage #<n> <kind> ...".
# Usage:
#   run-loop.sh start            start every worker not already running, in the background (log: .uat/loop/loop.log)
#   run-loop.sh run [<worker>]   run one worker in the foreground (default: review)
#   run-loop.sh stop             ask every worker to stop after its current step
#   run-loop.sh status           which workers run, on which card, and the last lines of the log
set -euo pipefail
# Bash reads a script while it runs, so a pull mid-run garbles a running worker ("d: command not
# found", 2026-12-15). Every run executes a private copy instead (workers copy the copy).
if [ -z "${STORY_STICK_COPY:-}" ]; then
  copy="$(mktemp)"; cp "$0" "$copy"
  STORY_STICK_COPY=1 exec bash "$copy" "$@"
fi
unset STORY_STICK_COPY   # so a run-loop.sh started inside a step's session copies itself too

ROOT="$(git rev-parse --show-toplevel)"
STATE="$ROOT/.uat/loop"
CONFIG="${STORY_STICK_CONFIG:-$ROOT/.claude/story-stick.json}"
# The default is built as an array, not split from a string, so a checkout path with spaces works
# (e.g. "C:/Users/me/Documents/Claude Projects/app"). STORY_STICK_BOARD is still split on spaces.
if [ -n "${STORY_STICK_BOARD:-}" ]; then read -ra BOARD <<< "$STORY_STICK_BOARD"; else BOARD=(bash "$ROOT/.claude/scripts/board.sh"); fi
# The installer puts claude in ~/.local/bin; a shell started before that was on PATH won't see it.
[[ -z "${STORY_STICK_CLAUDE:-}" ]] && ! command -v claude >/dev/null 2>&1 && [[ -x "$HOME/.local/bin/claude" || -x "$HOME/.local/bin/claude.exe" ]]   && PATH="$HOME/.local/bin:$PATH"
read -ra CLAUDE <<< "${STORY_STICK_CLAUDE:-claude}"
# Keep the folder, OS and git status out of the system prompt so sessions share one cached prefix.
# Older CLIs don't know the flag, so it is only passed when `claude --help` lists it.
CACHE_FLAGS=(); "${CLAUDE[@]}" --help 2>/dev/null | grep -q -- --exclude-dynamic-system-prompt-sections && CACHE_FLAGS=(--exclude-dynamic-system-prompt-sections)

mkdir -p "$STATE"
say() { echo "$(date '+%Y-%m-%d %H:%M:%S') [${WORKER:-loop}] $*"; }

cfg() {  # cfg <dotted.key> [default]
  python3 - "$CONFIG" "$1" "${2:-}" <<'PY' 2>/dev/null || echo "${2:-}"
import json, sys
try:
    data = json.load(open(sys.argv[1]))
    for k in sys.argv[2].split("."):
        data = data[k]
    print("\n".join(data) if isinstance(data, list) else data)
except Exception:
    print(sys.argv[3])
PY
}

MAX="${STORY_STICK_MAX_STEPS:-$(cfg loop.maxSteps 30)}"
BUILDERS="${STORY_STICK_BUILDERS:-$(cfg loop.builders 2)}"
# Diffs touching these always get the full review (opus, high). Security-check triggers are still
# judged by review-code on every tier; this only picks the model, effort and review depth.
# Review tiers (loop.fullPaths, loop.lightPaths: regexes over the PR's changed files). A diff touching
# fullPaths (API, config, deploy, .claude) gets the full review; an XS/S diff only in lightPaths the light one.
FULL_PATHS="$(cfg loop.fullPaths '^\.github/|^deploy/|^\.claude/|Dockerfile|docker-compose|appsettings')"
LIGHT_PATHS="$(cfg loop.lightPaths '^docs/|\.md$')"
IN_PROGRESS="$(cfg statuses.inProgress "In progress")"
LIMIT_WAIT="${STORY_STICK_LIMIT_WAIT:-900}"    # seconds to wait when the limit message gives no reset time
LIMIT_SLACK="${STORY_STICK_LIMIT_SLACK:-60}"   # extra seconds after the reset time
TICK="${STORY_STICK_TICK:-60}"                 # how often a wait checks for `stop`
# Allowed tools for the headless sessions, one rule per line (rules can contain spaces).
mapfile -t TOOLS < <(printf '%s\n' "${STORY_STICK_TOOLS:-$(cfg loop.allowedTools "")}" | sed '/^$/d')

alive() { [ -n "$1" ] && kill -0 "$1" 2>/dev/null; }

worker_pid() { cat "$STATE/$1/lock/pid" 2>/dev/null || true; }
builders_alive() { local d; for d in "$STATE"/build-*/; do [ -d "$d" ] && alive "$(worker_pid "$(basename "$d")")" && return 0; done; return 1; }

lock() {
  mkdir -p "$STATE/$WORKER"
  if ! mkdir "$STATE/$WORKER/lock" 2>/dev/null; then
    local pid; pid="$(worker_pid "$WORKER")"
    if alive "$pid"; then say "already running (pid $pid)"; exit 0; fi
    say "clearing a stale lock (pid ${pid:-unknown} is gone)"
    rm -rf "$STATE/$WORKER/lock"; mkdir "$STATE/$WORKER/lock"
  fi
  echo $$ > "$STATE/$WORKER/lock/pid"
  trap 'rm -rf "$STATE/$WORKER/lock" "$STATE/$WORKER/card"' EXIT
}

held() {  # cards other running workers are on right now
  local f w
  for f in "$STATE"/*/card; do
    [ -f "$f" ] || continue
    w="$(basename "$(dirname "$f")")"
    [ "$w" != "$WORKER" ] && alive "$(worker_pid "$w")" && cat "$f"
  done
  return 0
}

in_list() { grep -qx "$1" <<< "$2"; }

model_for() {
  case "$("${BOARD[@]}" get "$1" Model | tr '[:upper:]' '[:lower:]')" in
    *opus*) echo opus ;;
    *) echo sonnet ;;
  esac
}

pr_for() {  # pr_for <card> <version>: the open PR into the release carrying "Card: #<card>"
  gh pr list --state open --base "release/$2" --limit 500 --json number,body \
    --jq ".[] | select(.body | test(\"Card: #$1\\\\b\")) | .number" | head -1
}

# light: XS/S card whose diff stays in loop.lightPaths. full: Opus card, L/XL, or FULL_PATHS touched.
review_tier() {  # review_tier <card> <pr>
  local files size
  files="$(gh pr diff "$2" --name-only)"
  grep -qE "$FULL_PATHS" <<< "$files" && { echo full; return; }
  [ "$(model_for "$1")" = opus ] && { echo full; return; }
  size="$("${BOARD[@]}" get "$1" Size | tr '[:lower:]' '[:upper:]')"
  case "$size" in
    L|XL) echo full ;;
    XS|S) if grep -qvE "$LIGHT_PATHS" <<< "$files"; then echo standard; else echo light; fi ;;
    *) echo standard ;;
  esac
}

# Review effort by size: XS/S low, M medium, L/XL and cards built on Opus high.
# A diff touching FULL_PATHS (API, config, deploy, .claude) goes one step up: low->medium, medium->high.
review_effort() {  # review_effort <card> <pr>
  local size e
  size="$("${BOARD[@]}" get "$1" Size | tr '[:lower:]' '[:upper:]')"
  case "$size" in XS|S) e=low ;; M) e=medium ;; *) e=high ;; esac
  [ "$(model_for "$1")" = opus ] && e=high
  if [ -n "$2" ] && gh pr diff "$2" --name-only | grep -qE "$FULL_PATHS"; then
    case "$e" in low) e=medium ;; medium) e=high ;; esac
  fi
  echo "$e"
}

sent_back() {  # sent_back <version> <questions> <held>: In progress, unclaimed or claimed by the loop
  local n
  for n in $("${BOARD[@]}" list inProgress "$1"); do
    in_list "$n" "$2" && continue
    in_list "$n" "$3" && continue
    # A loop-* claim on a card no running worker holds is stranded (a worker that died or was killed
    # mid-build, or a question the owner has since answered): pick it up rather than leave it forever.
    case "$("${BOARD[@]}" get "$n" "Claimed by")" in ""|loop-*) echo "$n"; return ;; esac
  done
  return 0
}

# A batch: Ready cards with the same "batch:<name>" label and the same parent epic, built as one PR
# (one commit per card, one "Card:" line each). The owner (or a review) sets the label.
BATCH_MAX=3
batch_of() {  # batch_of <n> <candidates>: n, then up to BATCH_MAX-1 candidates in its batch
  local key m out="$1" count=1 repo; repo="$(cfg repo)"
  card_key() { gh api "repos/$repo/issues/$1" --jq '([.labels[].name | select(startswith("batch:"))][0] // "") + " " + (.parent_issue_url // "")'; }
  key="$(card_key "$1")"
  case "$key" in "batch:"*" "?*) ;; *) echo "$1"; return ;; esac   # no batch label, or no parent epic
  for m in $2; do
    [ "$count" -ge "$BATCH_MAX" ] && break
    [ "$m" != "$1" ] && [ "$(card_key "$m")" = "$key" ] && { out="$out $m"; count=$((count + 1)); }
  done
  echo "$out"
}

pr_cards() {  # pr_cards <card> <version>: every card on the open PR that carries this card (just <card> if none)
  local pr; pr="$(pr_for "$1" "$2")"
  [ -n "$pr" ] || { echo "$1"; return; }
  gh pr view "$pr" --json body --jq '[.body | scan("(?im)^[ \\t]*card:[ \\t]*#([0-9]+)") | .[0]] | join(" ")'
}

# Prints "review <n>", "build <n> [<n>...]", "wait" or "idle".
next_step() {
  local version="$1" questions busy n
  questions="$("${BOARD[@]}" questions)"
  busy="$(held)"
  if [ "$WORKER" = review ]; then
    for n in $("${BOARD[@]}" list inReview "$version"); do
      in_list "$n" "$questions" || { echo "review $n"; return; }
    done
    if builders_alive; then echo wait; return; fi
    n="$(sent_back "$version" "$questions" "$busy")"; [ -n "$n" ] && { echo "build $(pr_cards "$n" "$version")"; return; }
    echo idle; return
  fi
  n="$(sent_back "$version" "$questions" "$busy")"; [ -n "$n" ] && { echo "build $(pr_cards "$n" "$version")"; return; }
  local ready free=""; ready="$("${BOARD[@]}" ready "$version")"
  # Read the held cards again: `ready` takes minutes, and builders that started it together all
  # get the same list, so the one that wrote its card file first wins and the rest move on.
  for n in $ready; do in_list "$n" "$questions" || in_list "$n" "$(held)" || free="$free $n"; done
  for n in $free; do echo "build $(batch_of "$n" "$free")"; return; done
  echo idle
}

prepare_worktree() {  # a clean checkout of the release branch, apart from your own
  local version="$1"
  [ -n "${STORY_STICK_SKIP_GIT:-}" ] && return 0
  # Workers share one repo; a fetch can collide with another worker's, so try twice.
  git -C "$ROOT" fetch -q origin || { sleep 5; git -C "$ROOT" fetch -q origin; }
  if [ ! -e "$WORK/.git" ]; then
    git -C "$ROOT" worktree add -q --detach "$WORK" "origin/release/$version"
  fi
  git -C "$WORK" merge --abort 2>/dev/null || true   # a session stopped mid-merge: stash and switch can't run over it
  if [ -n "$(git -C "$WORK" status --porcelain)" ]; then   # an earlier step's leftovers: keep them in a stash, don't stop
    git -C "$WORK" stash push -u -q -m "loop: leftovers $(date +%F-%H%M)" && say "stashed leftover changes in $WORK (git stash list)"
  fi
  git -C "$WORK" switch -q --detach "origin/release/$version"
}

# Claude Code's usage-limit message, at the end of a session's log.
# Only a line that starts with Claude's limit notice: a session's own answer can mention "usage limit".
hit_limit() { tail -n 5 "$1" 2>/dev/null | grep -qiE "^(error: )?(claude ai usage limit reached|you.ve (hit|reached) your ([a-z0-9-]+ )*limit)"; }

reset_in() {  # reset_in <log>: seconds to wait before trying again
  local text now t
  text="$(tail -n 5 "$1" 2>/dev/null || true)"; now="$(date +%s)"
  # "Claude AI usage limit reached|<epoch>", or "... resets 12:50pm (America/Chicago)" (local time).
  t="$(grep -oE '\|[0-9]{10}' <<< "$text" | tail -n 1 | tr -d '|' || true)"
  if [ -z "$t" ]; then
    t="$(grep -oiE 'resets? (at )?[0-9]{1,2}(:[0-9]{2})? ?[ap]m' <<< "$text" | tail -n 1 | sed -E 's/^[Rr]esets? (at )?//' || true)"
    [ -n "$t" ] && t="$(date -d "$t" +%s 2>/dev/null || true)"
    # "resets 3am" said at 11pm means tomorrow's 3am, not this morning's.
    [ -n "$t" ] && [ "$t" -le "$now" ] && [ $(( now - t )) -gt 300 ] && t=$(( t + 86400 ))
  fi
  if [ -n "$t" ] && [ "$t" -gt "$now" ]; then echo $(( t - now + LIMIT_SLACK )); else echo "$LIMIT_WAIT"; fi
}

wait_for_reset() {  # wait_for_reset <seconds>, checking for `stop` every TICK seconds
  local until=$(( $(date +%s) + $1 ))
  say "usage limit reached; waiting until $(date -d "@$until" '+%H:%M' 2>/dev/null || echo "$1 s from now"), then carrying on"
  while [ "$(date +%s)" -lt "$until" ]; do
    [ -f "$STATE/stop" ] && return 0
    sleep "$TICK"
  done
}

LIMIT_LOG=""   # set by run_step when the session hit the usage limit

# The session's reply goes into <log> as before; its usage report (<log>.json) becomes one line in
# loop.log per step, with the card's Size, for comparing cost against the estimate.
log_usage() {  # log_usage <log> <kind> <n> <model>
  local line
  line="$(python3 - "$1.json" "$1" <<'PY'
import json, sys
src, log = sys.argv[1], sys.argv[2]
raw = open(src, encoding='utf-8', errors='replace').read()
try:
    d = json.loads(raw)
except ValueError:
    open(log, 'a', encoding='utf-8').write(raw)   # not a usage report (crash): keep whatever it printed
    sys.exit(0)
open(log, 'a', encoding='utf-8').write(str(d.get('result') or '') + '\n')
mu = d.get('modelUsage') or {}
keys = ('inputTokens', 'outputTokens', 'cacheReadInputTokens', 'cacheCreationInputTokens')
t = [sum(m.get(k, 0) for m in mu.values()) for k in keys]
cost = d.get('total_cost_usd') or sum(m.get('costUSD', 0) for m in mu.values())
print(f"tokens={sum(t)} (in {t[0]}, out {t[1]}, cache read {t[2]}, cache write {t[3]}) "
      f"cost=${cost:.2f} turns={d.get('num_turns')} minutes={d.get('duration_ms', 0) / 60000:.0f} "
      f"models={'+'.join(mu) or '-'}")
PY
)" || return 0
  [ -n "$line" ] && say "usage #$3 $2 size=$("${BOARD[@]}" get "$3" Size 2>/dev/null || echo ?) model=$4 $line"
  return 0
}

# --- The loop does every fixed step itself; a Claude session only builds or reviews. ---
# Claiming, branching, pushing, opening the PR, moving cards, waiting for CI and merging used to be
# skill steps inside the session, and a session that stopped early or lost its shell left them
# half done (#139, #149, #165, #171, #221). Here each is a command whose result the loop checks.

REPO="$(cfg repo)"
QLABEL="$(cfg questionLabel question)"
CI_CHECK="${STORY_STICK_CI_CHECK:-CI passed}"   # the one check release/* requires (ci.yml)
CI_WAIT="${STORY_STICK_CI_WAIT:-2400}"         # seconds to wait for it
POLL="${STORY_STICK_POLL:-30}"
SEND_BACKS="${STORY_STICK_SEND_BACKS:-3}"     # a card sent back this many times is parked for the owner

spec_of() {  # spec_of <card>: the requirement file named on the card's "Spec:" line
  gh api "repos/$REPO/issues/$1" --jq .body | sed -nE 's/^Spec:[[:space:]]*\[?([^] (]+).*/\1/p' | head -n 1
}

branch_for() {  # branch_for <spec path>: story/EP-<Name>/ST-NN, story/EP-<Name>/CR-NN or fix/DF-NNN
  local f; f="$(basename "$1")"
  case "$1" in
    */defects/DF-*) echo "fix/${f%%_*}" ;;
    */EP-*/ST-*|*/EP-*/CR-*) echo "story/$(basename "$(dirname "$1")")/${f%%_*}" ;;
  esac
}

has_question() { gh api "repos/$REPO/issues/$1" --jq '[.labels[].name] | index("'"$QLABEL"'") != null' | grep -qx true; }

send_back() {  # send_back "<cards>" <pr> <why>: back to In progress, unclaimed, so a builder fixes it
  local c
  [ -n "$2" ] && gh api "repos/$REPO/issues/$2/comments" -f body="Sent back by the loop: $3" >/dev/null || true
  for c in $1; do "${BOARD[@]}" status "$c" inProgress >/dev/null; "${BOARD[@]}" clear "$c" "Claimed by" >/dev/null || true; done
  say "#${1%% *}: sent back to a builder: $3"
  # Build and review alternate, so the "same step twice" park never sees a card that bounces forever.
  local f="$STATE/sent-back-${1%% *}" k; k=$(( $(cat "$f" 2>/dev/null || echo 0) + 1 )); echo "$k" > "$f"
  if [ "$k" -ge "$SEND_BACKS" ]; then
    park "${1%% *}" "it was sent back $k times"; rm -f "$f"
  fi
}

unclaim() {  # unclaim "<cards>": a build that made no progress; the card stays In progress for the next builder
  local c
  for c in $1; do
    has_question "$c" && continue   # the session asked the owner (record-decision): the label holds it
    "${BOARD[@]}" clear "$c" "Claimed by" >/dev/null || true
  done
}

pr_state() {  # pr_state <pr>: "<head sha> <mergeable_state>", waiting while GitHub still computes it
  local out t
  for t in 1 2 3 4 5 6 7 8 9 10; do
    out="$(gh api "repos/$REPO/pulls/$1" --jq '"\(.head.sha) \(.mergeable_state)"')"
    [ "${out#* }" != unknown ] && { echo "$out"; return; }
    sleep 3
  done
  echo "$out"
}

catch_up() {  # catch_up <pr>: merge the release branch into the PR when it is behind; prints the head sha
  local st sha t
  st="$(pr_state "$1")"; sha="${st%% *}"
  if [ "${st#* }" = behind ]; then
    gh api -X PUT "repos/$REPO/pulls/$1/update-branch" -f expected_head_sha="$sha" >/dev/null 2>&1 || true
    for t in $(seq 1 20); do   # GitHub makes the merge commit a moment later
      sleep 3; st="$(pr_state "$1")"; [ "${st%% *}" != "$sha" ] && break
    done
  fi
  echo "${st%% *}"
}

ci_of() {  # ci_of <sha>: success, failure (any other conclusion), pending or none
  gh api "repos/$REPO/commits/$1/check-runs?check_name=$(sed 's/ /%20/g' <<< "$CI_CHECK")" \
    --jq '.check_runs | sort_by(.id) | last | if . == null then "none" elif .status != "completed" then "pending" elif .conclusion == "success" then "success" else "failure" end'
}

wait_ci() {  # wait_ci <sha>: success or failure; "none" if the check never appears, "timeout"
  local until=$(( $(date +%s) + CI_WAIT )) r
  while :; do
    r="$(ci_of "$1")"
    case "$r" in success|failure) echo "$r"; return ;; esac
    [ "$(date +%s)" -ge "$until" ] && { [ "$r" = none ] && echo none || echo timeout; return; }
    sleep "$POLL"
  done
}

failed_checks() {  # failed_checks <sha>: names of the failed check runs, for the send-back note
  gh api "repos/$REPO/commits/$1/check-runs?per_page=100" --jq '[.check_runs[] | select(.conclusion == "failure" or .conclusion == "cancelled" or .conclusion == "timed_out") | .name] | unique | join(", ")'
}

merge_pr() {  # merge_pr "<cards>" <pr>: wait for CI, merge (squash), move the cards to In UAT
  local cards="$1" pr="$2" sha r head try
  for try in 1 2 3; do
    sha="$(catch_up "$pr")"
    [ "$(pr_state "$pr" | cut -d' ' -f2)" = dirty ] && { send_back "$cards" "$pr" "it conflicts with the release branch. Merge origin/release into it and resolve."; return; }
    r="$(wait_ci "$sha")"
    case "$r" in
      failure) send_back "$cards" "$pr" "\`$CI_CHECK\` failed on $sha ($(failed_checks "$sha")). The release branch itself is green (it is protected), so this PR's change or its tests caused it."; return ;;
      none|timeout) say "#${cards%% *}: \`$CI_CHECK\` gave no result on $sha within $((CI_WAIT / 60)) min; leaving PR #$pr In review"; return ;;
    esac
    head="$(gh api "repos/$REPO/pulls/$pr" --jq .head.ref)"
    if gh api -X PUT "repos/$REPO/pulls/$pr/merge" -f merge_method=squash -f sha="$sha" >/dev/null 2>&1; then
      gh api -X DELETE "repos/$REPO/git/refs/heads/$head" >/dev/null 2>&1 || true
      local c; for c in $cards; do "${BOARD[@]}" status "$c" uat >/dev/null || true; done
      rm -f "$STATE/sent-back-${cards%% *}"
      say "#${cards%% *}: merged PR #$pr into the release branch; UAT deploys it"
      return
    fi
    say "#${cards%% *}: GitHub refused to merge PR #$pr at $sha (the release branch moved?); catching up and trying again"
  done
  say "#${cards%% *}: PR #$pr still not merged after 3 tries; leaving it In review"
}

run_session() {  # run_session <kind> <n> <model> <effort> <prompt> [<system prompt>]: one headless Claude session
  # The 5-hour limit stops a session mid-task. The loop keeps the card, the worktree and the session
  # as they are, waits for the reset, and resumes that same session (claude --resume) so it carries
  # on where it stopped instead of a new session starting over. LIMIT_LOG stays set only when `stop`
  # came during the wait.
  local stamp log agent sid="" prompt="$5" tries=0
  local extra=(); [ -n "${6:-}" ] && extra=(--append-system-prompt "$6")
  while :; do
    stamp="$(date +%Y%m%d-%H%M%S)"; log="$STATE/$stamp-$1-$2.log"; agent="loop-$stamp-$1-$2"; LIMIT_LOG=""
    say "$1 #$2 on $3, effort $4${sid:+, resuming session $sid} (log: $log)"
    local resume=(); [ -n "$sid" ] && resume=(--resume "$sid")
    # Git Bash rewrites an argument like "/build 39" into "C:/Program Files/Git/build 39" before it
    # reaches claude.exe. Only the /review-code prompt starts with a slash; "*" would also reach every
    # command the session runs (git, node and the like) and stop Git Bash converting their /c/... paths.
    ( cd "$WORK" && STORY_STICK_AGENT="$agent" MSYS2_ARG_CONV_EXCL="/review-code" \
        "${CLAUDE[@]}" -p "$prompt" ${resume[@]+"${resume[@]}"} ${extra[@]+"${extra[@]}"} --model "$3" --effort "$4" --permission-mode acceptEdits --allowedTools "${TOOLS[@]}" \
        ${CACHE_FLAGS[@]+"${CACHE_FLAGS[@]}"} --output-format json < /dev/null ) > "$log.json" 2> "$log" || say "$1 #$2: session ended with exit $? (see its log)"
    log_usage "$log" "$1" "$2" "$3/$4"
    hit_limit "$log" || return 0
    LIMIT_LOG="$log"; tries=$((tries + 1))
    [ "$tries" -gt 12 ] && { say "$1 #$2: hit the usage limit $tries times in a row; giving the card back"; return 0; }
    sid="$(sed -nE 's/.*"session_id"[[:space:]]*:[[:space:]]*"([^"]+)".*/\1/p' "$log.json" | head -n 1)"
    [ -z "$sid" ] && sid="$(grep -ohE '"session_id"[[:space:]]*:[[:space:]]*"[^"]+"' "$log.json" | head -n 1 | sed -E 's/.*"([^"]+)"$/\1/')"
    prompt="The usage limit stopped you in the middle of this task. Carry on from exactly where you stopped and finish it; your uncommitted changes are still in this folder."
    [ -z "$sid" ] && prompt="$5 An earlier session on this card was stopped by the usage limit; its uncommitted changes are still in this folder: check them with git status and carry on from them."
    wait_for_reset "$(reset_in "$log")"
    [ -f "$STATE/stop" ] && { say "$1 #$2: stop requested during the limit wait; the worktree keeps the unfinished work"; return 0; }
  done
}

run_build() {  # run_build "<cards>" <version>
  local cards="$1" v="$2" n="${1%% *}" c spec specs="" branch pr model=sonnet effort=medium before title body
  spec="$(spec_of "$n")"; branch="$(branch_for "$spec")"
  if [ -z "$spec" ] || [ -z "$branch" ] || ! git -C "$WORK" cat-file -e "origin/release/$v:$spec" 2>/dev/null; then
    gh issue edit "$n" --repo "$REPO" --add-label "$QLABEL" >/dev/null || true
    gh api "repos/$REPO/issues/$n/comments" -f body="The loop can't build this card: its \`Spec:\` line (\`${spec:-none}\`) doesn't name a requirement file on release/$v. Which file is its spec? Remove the \`$QLABEL\` label once the card links it." >/dev/null || true
    say "#$n: no requirement file on release/$v; asked on the card and moved on"; return
  fi
  for c in $cards; do
    specs="$specs #$c $(spec_of "$c");"
    [ "$(model_for "$c")" = opus ] && model=opus
    case "$("${BOARD[@]}" get "$c" Size | tr '[:lower:]' '[:upper:]')" in XS|S) ;; *) effort=high ;; esac
    "${BOARD[@]}" set "$c" "Claimed by" "loop-$WORKER" >/dev/null
    "${BOARD[@]}" status "$c" inProgress >/dev/null
  done
  pr="$(pr_for "$n" "$v")"
  # The branch: the PR's (a sent-back card), an earlier attempt's, or a new one off the release.
  local start="origin/release/$v"
  if git -C "$WORK" ls-remote --exit-code --heads origin "$branch" >/dev/null 2>&1; then
    git -C "$WORK" fetch -q origin "$branch"; start="$(git -C "$WORK" rev-parse FETCH_HEAD)"
  fi
  # Local commits origin never got (a stop during a limit wait, a failed push, a killed worker) are
  # carried on from, not reset away, when the local branch is ahead of the start point.
  git -C "$WORK" merge-base --is-ancestor "$start" "refs/heads/$branch" 2>/dev/null && start="refs/heads/$branch"
  # Git 2.44+ refuses -C on a branch another worktree has checked out (a worker killed mid-step).
  git -C "$WORK" switch -q --ignore-other-worktrees -C "$branch" "$start"
  before="$(git -C "$WORK" rev-parse HEAD)"; rm -f "$WORK/.uat/pr-body.md"
  # One context pack per card: the rules card, the story, the story a CR changes, and only the decision
  # rows and golden cases it cites (everything else listed by ID). The session reads this instead of
  # re-reading README, rules, epic, decisions and golden cases in full.
  local pack=".uat/pack-$n.md"
  ( cd "$WORK" && mkdir -p .uat && python3 .claude/scripts/build-pack.py "$spec" > "$pack" ) || rm -f "$WORK/$pack"
  run_session build "$n" "$model" "$effort" \
    "Build card(s)$specs for release $v. Branch $branch is checked out here.${pr:+ This is a sent-back card: PR #$pr is open, and its latest comment from the loop or its latest REVIEW comment is the work.}" \
    "You are the build step of the project's loop. Read .uat/pack-$n.md first if it exists: it holds the rules and the parts of the requirements this card cites, so open other requirement files only when the pack lists something the code needs. Then do steps 4 to 7 of .claude/skills/build/SKILL.md (read the work, implement, run checks with .claude/scripts/checks.sh, implementation notes) under the agent rules, then commit; every commit message ends with Card: #<n>. If the branch conflicts with origin/release/$v, merge that in and resolve it. Write the pull request body (the layout in .claude/skills/open-pr/SKILL.md step 5, without the Card and Spec lines) to .uat/pr-body.md. Do NOT claim the card, create branches, push, open or edit the PR, or move cards: the loop does each of those after you finish and checks your commits. If a choice is the owner's, use record-decision and stop without committing. Keep the shell in this folder: run commands elsewhere in a subshell, like (cd web && npx ng test)."
  if [ -n "$LIMIT_LOG" ]; then   # stopped during a limit wait: keep its commits on origin (no PR yet), so the next build carries on from them
    [ "$(git -C "$WORK" rev-parse HEAD)" != "$before" ] && { git -C "$WORK" push -q origin "HEAD:refs/heads/$branch" || true; }
    unclaim "$cards"; return
  fi
  if [ "$(git -C "$WORK" rev-parse HEAD)" = "$before" ]; then
    [ -n "$(git -C "$WORK" status --porcelain)" ] && git -C "$WORK" stash push -u -q -m "loop: uncommitted work from build #$n $(date +%F-%H%M)" || true
    unclaim "$cards"; say "#$n: the build made no commit; card left In progress for the next builder"; return
  fi
  [ -n "$(git -C "$WORK" status --porcelain)" ] && say "#$n: the build left uncommitted changes; pushing its commits only"
  if ! git -C "$WORK" push -q -u origin "HEAD:refs/heads/$branch"; then
    unclaim "$cards"; say "#$n: push of $branch failed; card left In progress"; return
  fi
  body="$STATE/$WORKER/pr-body.md"
  { for c in $cards; do echo "Card: #$c"; done; echo "Spec: $spec · Release $v"; echo
    if [ -s "$WORK/.uat/pr-body.md" ]; then grep -vE '^(Card: #|Spec: )' "$WORK/.uat/pr-body.md"; else echo "The build wrote no description; see the commits and the story's implementation notes."; fi
  } > "$body"
  if [ -n "$pr" ]; then
    gh api -X PATCH "repos/$REPO/pulls/$pr" -F body=@"$body" >/dev/null
  else
    title="$(gh api "repos/$REPO/issues/$n" --jq .title)"
    pr="$(gh api "repos/$REPO/pulls" -f title="$title" -f head="$branch" -f base="release/$v" -F body=@"$body" --jq .number)" ||
      { unclaim "$cards"; say "#$n: couldn't open the PR for $branch; card left In progress"; return; }
  fi
  for c in $cards; do "${BOARD[@]}" status "$c" inReview >/dev/null; done
  say "#$n: built; PR #$pr is In review"
}

run_review() {  # run_review <n> <version>
  local n="$1" v="$2" pr cards tier effort start verdict
  pr="$(pr_for "$n" "$v")"
  if [ -z "$pr" ]; then send_back "$n" "" "no open PR into release/$v carries Card: #$n"; return; fi
  cards="$(pr_cards "$n" "$v")"
  catch_up "$pr" >/dev/null   # review the code as it will merge, and let CI start meanwhile
  # Approved before, and nothing since but catch-up merges from the release branch (CI timed out or the
  # merge was refused): merge it without paying for another full review.
  local ok="$STATE/approved-$pr" now_sha
  now_sha="$(gh api "repos/$REPO/pulls/$pr" --jq .head.sha)"
  if [ -f "$ok" ] && { [ "$(head -n 1 "$ok")" = "$now_sha" ] || [ "$(gh api "repos/$REPO/compare/$(head -n 1 "$ok")...$now_sha" --jq '.status != "diverged" and (.commits | all(.parents | length > 1))' 2>/dev/null)" = true ]; }; then
    say "#$n: PR #$pr was approved at $(head -n 1 "$ok" | cut -c1-7) and only caught up since; merging without a new review"
    verdict="$(tail -n +2 "$ok")"
  else
    tier="$(review_tier "$n" "$pr")"; effort="$(review_effort "$n" "$pr")"
    # Comment ids only grow, so "after the last one now" picks this session's verdict whatever the PC's clock says.
    start="$(gh api "repos/$REPO/issues/$pr/comments?per_page=100" --jq 'map(.id) | max // 0')"
    run_session review "$n" opus "$effort" "/review-code $pr $tier" \
      "You are the review step of the project's loop. Run review-code on PR #$pr. If it conflicts with origin/release/$v, merge that into the PR branch, resolve and push first. Post your one REVIEW comment (step 7) and stop there: do NOT wait for CI, merge, or move cards; the loop does those after reading your verdict. Bugs: fix them on the branch when small; a bigger one gets a defect file on this branch and a card filed in Backlog with Release $v, and its number goes on a line 'Defects: #<n>' in your comment (the loop makes it Ready once this merges)."
    [ -n "$LIMIT_LOG" ] && return
    verdict="$(gh api "repos/$REPO/issues/$pr/comments?per_page=100" --jq "[.[] | select(.id > $start) | select(.body | startswith(\"REVIEW:\"))] | last | .body // \"\"")"
    case "$verdict" in "REVIEW: PASS"*|"REVIEW: FIXED"*)
      { gh api "repos/$REPO/pulls/$pr" --jq .head.sha; printf '%s\n' "$verdict"; } > "$ok" ;; esac
  fi
  case "$verdict" in
    "REVIEW: PASS"*|"REVIEW: FIXED"*)
      merge_pr "$cards" "$pr"
      if [ "$("${BOARD[@]}" get "$n" Status)" = "$(cfg statuses.uat "In UAT")" ]; then
        rm -f "$ok"
        local d; for d in $(grep -m1 '^Defects:' <<< "$verdict" | grep -oE '[0-9]+'); do
          "${BOARD[@]}" status "$d" ready >/dev/null && say "#$d: defect from review of #$n is Ready"
        done
      fi ;;
    "REVIEW: SENT BACK"*) send_back "$cards" "" "review sent it back (PR #$pr)" ;;
    "REVIEW: QUESTION"*) say "#$n: review asked the owner a question; card waits" ;;
    *) say "#$n: the review posted no REVIEW comment; it stays In review" ;;
  esac
}

run_step() {  # run_step <kind> "<n> [<n>...]" <version>
  LIMIT_LOG=""   # a step that ends before its session must not look like a limit stop
  if [ "$1" = review ]; then run_review "${2%% *}" "$3"; else run_build "$2" "$3"; fi
}

park() {  # park <n> <why>: label the card so next_step skips it until the owner removes the label
  gh issue edit "$1" --repo "$REPO" --add-label "$QLABEL" >/dev/null || return 1
  gh issue comment "$1" --repo "$REPO" --body "Parked by the build/review loop: $2, so the loop set it aside and carried on with other cards. The step logs are in \`.uat/loop/\` on the loop's machine (\`*-$1.log\`). Remove the \`$QLABEL\` label to let the loop try it again." >/dev/null || true
  say "#$1: parked with the $QLABEL label ($2); carrying on with other cards"
}

# A failed board read looks like an empty board (the worker finishes early) or ends the script, so
# don't read it while GitHub is down or its hourly GraphQL allowance is nearly gone.
wait_for_github() {
  local told=""
  until [ "$(gh api graphql -f query='{rateLimit{remaining}}' --jq '.data.rateLimit.remaining >= 200' 2>/dev/null)" = true ]; do
    [ -f "$STATE/stop" ] && return 0
    [ -n "$told" ] || say "GitHub can't be read (offline, or its hourly limit is used up); trying again every $TICK s"
    told=1; sleep "$TICK"
  done
}

loop() {  # loop <worker>
  WORKER="$1"
  WORK="${STORY_STICK_WORKTREE:-$STATE/$WORKER/worktree}"
  if ! command -v "${CLAUDE[0]}" >/dev/null 2>&1; then
    say "can't find the Claude Code CLI ('${CLAUDE[0]}'). Install it (see docs/story-stick/workflow.md, One-time setup), open a new terminal, and start the loop again."
    return 1
  fi
  lock
  local steps=0 last="" repeats=0 version step first taken c
  while :; do
    wait_for_github
    if [ -f "$STATE/stop" ]; then say "stopped on request"; return 0; fi  # left for the other workers; start clears it
    version="$("${BOARD[@]}" release)"
    if [ -z "$version" ]; then say "no open release; nothing to build"; return 0; fi
    step="$(next_step "$version")"
    if [ "$step" = idle ]; then say "nothing to do in $version; worker finished"; return 0; fi
    if [ "$step" = wait ]; then sleep "$TICK"; continue; fi
    if [ "$steps" -ge "$MAX" ]; then say "reached $MAX steps; stopping (run it again to continue)"; return 0; fi
    if [ "$step" = "$last" ]; then
      repeats=$((repeats + 1))
      if [ "$repeats" -ge 2 ]; then   # stuck: set this card aside for the owner and build what else we can
        first="${step#* }"; first="${first%% *}"   # a batch is parked by its first card
        park "$first" "\`$step\` ran twice without moving this card on" || { say "no progress on #$first ($step twice) and couldn't park it; stopping. Check its card and log."; return 1; }
        last=""; repeats=0; continue
      fi
    else
      repeats=0
    fi
    # Pick under a lock: two builders can choose the same card in the same second (sent-back or Ready).
    # shortcut: a worker killed while holding pick.lock leaves it behind; delete $STATE/pick.lock by hand.
    until mkdir "$STATE/pick.lock" 2>/dev/null; do sleep 1; done
    taken=""; for c in ${step#* }; do in_list "$c" "$(held)" && taken=1; done
    if [ -n "$taken" ]; then rmdir "$STATE/pick.lock"; sleep 5; continue; fi
    tr ' ' '\n' <<< "${step#* }" > "$STATE/$WORKER/card"   # before the fetch, so other builders skip them sooner
    rmdir "$STATE/pick.lock"
    prepare_worktree "$version"
    run_step "${step%% *}" "${step#* }" "$version"
    # Let go of the branch (uncommitted changes stay), so another worker's switch or gh pr checkout can take it.
    git -C "$WORK" switch -q --detach 2>/dev/null || true
    rm -f "$STATE/$WORKER/card"
    if [ -n "$LIMIT_LOG" ]; then continue; fi   # a limit wait that `stop` cut short: not a step
    last="$step"; steps=$((steps + 1))
  done
}

case "${1:-}" in
  run) rm -f "$STATE/stop"; loop "${2:-review}" ;;
  worker) loop "$2" ;;   # what start launches; unlike run, it doesn't clear a pending stop
  start)
    rm -f "$STATE/stop"
    for w in $(seq -f "build-%g" 1 "$BUILDERS") review; do   # builders first, so review sees them and waits
      alive "$(worker_pid "$w")" && { echo "$w already running"; continue; }
      nohup bash "$0" worker "$w" >> "$STATE/loop.log" 2>&1 < /dev/null &
      disown || true
      echo "started $w"
      sleep 2   # stagger, so two builders don't read the board at the same instant
    done
    echo "Story Stick loop log: $STATE/loop.log" ;;
  stop)
    touch "$STATE/stop"; echo "Every worker will stop after its current step." ;;
  reset-in) reset_in "$2" ;;   # for tests: how long a limit message in log $2 makes the loop wait
  status)
    any=""
    for d in "$STATE"/*/; do
      w="$(basename "$d")"; alive "$(worker_pid "$w")" || continue
      any=1; echo "$w: running$([ -f "$d/card" ] && echo " on #$(cat "$d/card")")"
    done
    [ -n "$any" ] || echo "not running"
    [ -f "$STATE/loop.log" ] && tail -n 8 "$STATE/loop.log" || true ;;
  *) sed -n '2,24p' "$0"; exit 1 ;;
esac
