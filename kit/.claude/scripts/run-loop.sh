#!/usr/bin/env bash
# run-loop.sh - Story Stick build/review loop. Runs on your machine (Linux, or Git Bash on Windows).
# Each step is a fresh headless Claude Code session in the loop's own worktree:
#   In review card      -> claude -p "/review" --model opus
#   sent-back card      -> claude -p "/build <n>" --model <card's Model>   (In progress, no "Claimed by")
#   next Ready card     -> claude -p "/build <n>" --model <card's Model>
# Cards with the question label are skipped. Stops when there's nothing to do, on `stop`, after
# loop.maxSteps steps, or when the same step on the same card comes up twice in a row (no progress).
# Usage limit: the loop waits for the reset (the time in Claude's message, else 15 minutes) and
# retries; the wait isn't a step. A build that ends with its card still In progress and claimed by
# that session (limit, crash) has the claim released, so the next step picks that card up again.
#
# Usage:
#   run-loop.sh start    run in the background (log: .uat/loop/loop.log)
#   run-loop.sh run      run in the foreground
#   run-loop.sh stop     ask a running loop to stop after its current step
#   run-loop.sh status   running or not, and the last lines of its log
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
STATE="$ROOT/.uat/loop"
CONFIG="${STORY_STICK_CONFIG:-$ROOT/.claude/story-stick.json}"
# The default is built as an array, not split from a string, so a checkout path with spaces works
# (e.g. "C:/Users/me/Documents/Claude Projects/app"). STORY_STICK_BOARD is still split on spaces.
if [ -n "${STORY_STICK_BOARD:-}" ]; then read -ra BOARD <<< "$STORY_STICK_BOARD"; else BOARD=(bash "$ROOT/.claude/scripts/board.sh"); fi
# The installer puts claude in ~/.local/bin; a shell started before that was on PATH won't see it.
[[ -z "${STORY_STICK_CLAUDE:-}" ]] && ! command -v claude >/dev/null 2>&1 && [[ -x "$HOME/.local/bin/claude" || -x "$HOME/.local/bin/claude.exe" ]]   && PATH="$HOME/.local/bin:$PATH"
read -ra CLAUDE <<< "${STORY_STICK_CLAUDE:-claude}"
WORK="${STORY_STICK_WORKTREE:-$STATE/worktree}"

mkdir -p "$STATE"
say() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*"; }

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
IN_PROGRESS="$(cfg statuses.inProgress "In progress")"
LIMIT_WAIT="${STORY_STICK_LIMIT_WAIT:-900}"    # seconds to wait when the limit message gives no reset time
LIMIT_SLACK="${STORY_STICK_LIMIT_SLACK:-60}"   # extra seconds after the reset time
TICK="${STORY_STICK_TICK:-60}"                 # how often a wait checks for `stop`
# Allowed tools for the headless sessions, one rule per line (rules can contain spaces).
mapfile -t TOOLS < <(printf '%s\n' "${STORY_STICK_TOOLS:-$(cfg loop.allowedTools "")}" | sed '/^$/d')

alive() { [ -n "$1" ] && kill -0 "$1" 2>/dev/null; }

lock() {
  if ! mkdir "$STATE/lock" 2>/dev/null; then
    local pid; pid="$(cat "$STATE/lock/pid" 2>/dev/null || true)"
    if alive "$pid"; then say "already running (pid $pid)"; exit 0; fi
    say "clearing a stale lock (pid ${pid:-unknown} is gone)"
    rm -rf "$STATE/lock"; mkdir "$STATE/lock"
  fi
  echo $$ > "$STATE/lock/pid"
  trap 'rm -rf "$STATE/lock"' EXIT
}

in_list() { grep -qx "$1" <<< "$2"; }

model_for() {
  case "$("${BOARD[@]}" get "$1" Model | tr '[:upper:]' '[:lower:]')" in
    *opus*) echo opus ;;
    *) echo sonnet ;;
  esac
}

# Prints "review <n>", "build <n>" or "idle".
next_step() {
  local version="$1" questions n
  questions="$("${BOARD[@]}" questions)"
  for n in $("${BOARD[@]}" list inReview "$version"); do
    in_list "$n" "$questions" || { echo "review $n"; return; }
  done
  for n in $("${BOARD[@]}" list inProgress "$version"); do
    in_list "$n" "$questions" && continue
    [ -z "$("${BOARD[@]}" get "$n" "Claimed by")" ] && { echo "build $n"; return; }
  done
  for n in $("${BOARD[@]}" ready "$version"); do
    in_list "$n" "$questions" || { echo "build $n"; return; }
  done
  echo idle
}

prepare_worktree() {  # a clean checkout of the release branch, apart from your own
  local version="$1"
  [ -n "${STORY_STICK_SKIP_GIT:-}" ] && return 0
  git -C "$ROOT" fetch -q origin
  if [ ! -e "$WORK/.git" ]; then
    git -C "$ROOT" worktree add -q --detach "$WORK" "origin/release/$version"
  fi
  if [ -n "$(git -C "$WORK" status --porcelain)" ]; then
    say "stopping: the loop's worktree has uncommitted changes ($WORK); look at them, then clean it"
    exit 1
  fi
  git -C "$WORK" switch -q --detach "origin/release/$version"
}

# Claude Code's usage-limit message, at the end of a session's log.
hit_limit() { tail -n 5 "$1" 2>/dev/null | grep -qiE '(usage|session|weekly|5-hour|opus) limit|hit your limit|limit reached'; }

reset_in() {  # reset_in <log>: seconds to wait before trying again
  local text now t
  text="$(tail -n 5 "$1" 2>/dev/null || true)"; now="$(date +%s)"
  # "Claude AI usage limit reached|<epoch>", or "... resets 12:50pm (America/Chicago)" (local time).
  t="$(grep -oE '\|[0-9]{10}' <<< "$text" | tail -n 1 | tr -d '|' || true)"
  if [ -z "$t" ]; then
    t="$(grep -oiE 'resets? (at )?[0-9]{1,2}(:[0-9]{2})? ?[ap]m' <<< "$text" | tail -n 1 | sed -E 's/^[Rr]esets? (at )?//' || true)"
    [ -n "$t" ] && t="$(date -d "$t" +%s 2>/dev/null || true)"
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

release_stranded() {  # release_stranded <n> <agent>: the build ended without handing the card on
  [ "$("${BOARD[@]}" get "$1" "Claimed by")" = "$2" ] || return 0      # not ours, or never claimed
  [ "$("${BOARD[@]}" get "$1" Status)" = "$IN_PROGRESS" ] || return 0  # In review keeps its claim
  "${BOARD[@]}" clear "$1" "Claimed by" >/dev/null &&
    say "#$1: the session ended before handing it on; released its claim so the next step picks it up again"
}

LIMIT_LOG=""   # set by run_step when the session hit the usage limit

run_step() {
  local kind="$1" n="$2" model prompt stamp log agent
  if [ "$kind" = review ]; then model=opus; prompt="/review"; else model="$(model_for "$n")"; prompt="/build $n"; fi
  stamp="$(date +%Y%m%d-%H%M%S)"
  log="$STATE/$stamp-$kind-$n.log"
  say "$kind #$n on $model (log: $log)"
  # Git Bash rewrites an argument like "/build 39" into "C:/Program Files/Git/build 39" before it
  # reaches claude.exe; MSYS2_ARG_CONV_EXCL leaves arguments starting /build or /review alone.
  agent="loop-$stamp-$kind-$n"; LIMIT_LOG=""
  ( cd "$WORK" && STORY_STICK_AGENT="$agent" MSYS2_ARG_CONV_EXCL="/build;/review" \
      "${CLAUDE[@]}" -p "$prompt" --model "$model" --permission-mode acceptEdits --allowedTools "${TOOLS[@]}" ) \
    > "$log" 2>&1 || say "$kind #$n: session ended with exit $? (see its log)"
  hit_limit "$log" && LIMIT_LOG="$log"
  if [ "$kind" = build ]; then release_stranded "$n" "$agent"; fi
  return 0
}

loop() {
  if ! command -v "${CLAUDE[0]}" >/dev/null 2>&1; then
    say "can't find the Claude Code CLI ('${CLAUDE[0]}'). Install it (see docs/story-stick/workflow.md, One-time setup), open a new terminal, and start the loop again."
    return 1
  fi
  lock
  rm -f "$STATE/stop"
  local steps=0 last="" repeats=0 version step
  while :; do
    if [ -f "$STATE/stop" ]; then rm -f "$STATE/stop"; say "stopped on request"; return 0; fi
    version="$("${BOARD[@]}" release)"
    if [ -z "$version" ]; then say "no open release; nothing to build"; return 0; fi
    step="$(next_step "$version")"
    if [ "$step" = idle ]; then say "nothing to do in $version; loop finished"; return 0; fi
    if [ "$steps" -ge "$MAX" ]; then say "reached $MAX steps; stopping (run it again to continue)"; return 0; fi
    if [ "$step" = "$last" ]; then
      repeats=$((repeats + 1))
      if [ "$repeats" -ge 2 ]; then say "no progress on #${step#* } ($step twice); stopping. Check its card and log."; return 1; fi
    else
      repeats=0
    fi
    prepare_worktree "$version"
    run_step ${step}
    if [ -n "$LIMIT_LOG" ]; then wait_for_reset "$(reset_in "$LIMIT_LOG")"; continue; fi   # not a step
    last="$step"; steps=$((steps + 1))
  done
}

case "${1:-}" in
  run) loop ;;
  start)
    nohup bash "$0" run >> "$STATE/loop.log" 2>&1 < /dev/null &
    disown || true
    echo "Story Stick loop started (log: $STATE/loop.log)" ;;
  stop)
    touch "$STATE/stop"; echo "The loop will stop after its current step." ;;
  reset-in) reset_in "$2" ;;   # for tests: how long a limit message in log $2 makes the loop wait
  status)
    pid="$(cat "$STATE/lock/pid" 2>/dev/null || true)"
    if alive "$pid"; then echo "running (pid $pid)"; else echo "not running"; fi
    [ -f "$STATE/loop.log" ] && tail -n 5 "$STATE/loop.log" || true ;;
  *) sed -n '2,15p' "$0"; exit 1 ;;
esac
