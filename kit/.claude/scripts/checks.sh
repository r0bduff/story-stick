#!/usr/bin/env bash
# checks.sh - run the project's configured checks with short output (the run-checks skill's steps 3 to 7 as a script).
# Same checks, order, path scoping and receipt as the run-checks skill, done by a script so a session
# spends one tool call and reads ~10 lines instead of whole build and test logs.
# Full logs: .uat/checks/<tree>/<check>.log. Receipt: .uat/receipts/<tree>.json (run-checks' format).
# Usage: bash .claude/scripts/checks.sh [all]
set -uo pipefail
ROOT="$(git rev-parse --show-toplevel)"; cd "$ROOT"
CONFIG="${STORY_STICK_CONFIG:-$ROOT/.claude/story-stick.json}"
[ -n "$(git status --porcelain)" ] && { echo "CHECKS: NOT RUN (uncommitted changes; commit first)"; exit 2; }
TREE="$(git rev-parse 'HEAD^{tree}')"; LOGS=".uat/checks/$TREE"; RECEIPT=".uat/receipts/$TREE.json"
mkdir -p "$LOGS" .uat/receipts
BRANCH="$(git rev-parse --abbrev-ref HEAD)"
CHANGED=""
if [ "${1:-}" != all ] && [[ "$BRANCH" =~ ^(story|fix)/ || "$BRANCH" = HEAD ]]; then
  VERSION="$(bash .claude/scripts/board.sh release 2>/dev/null || true)"
  [ -n "$VERSION" ] && CHANGED="$(git diff --name-only "origin/release/$VERSION...HEAD")"
fi
exec python3 - "$CONFIG" "$LOGS" "$RECEIPT" "$CHANGED" "${1:-}" <<'PY'
import json, os, re, subprocess, sys, datetime
sys.stdout.reconfigure(encoding="utf-8")  # Windows defaults to cp1252; a failing check's log has ✘ and ×
config, logs, receipt, changed, mode = sys.argv[1:6]
checks = json.load(open(config)).get("checks") or []
if not checks:
    print("CHECKS: NOT CONFIGURED"); sys.exit(2)
cmds = [c["command"] for c in checks]
if os.path.exists(receipt):
    r = json.load(open(receipt))
    if [x["command"] for x in r["results"]] == cmds and all(x["status"] in ("pass", "skipped") for x in r["results"]):
        print("CHECKS: PASS (reused receipt for this exact code)"); sys.exit(0)
files = [f for f in changed.splitlines() if f]
results, failed = [], None
print("Checks on " + subprocess.check_output(["git", "rev-parse", "--short", "HEAD"], text=True).strip())
ERR = re.compile(r"error|fail|✘|×|exception|expected|assert", re.I)
for c in checks:
    name = c["name"]
    if files and mode != "all" and c.get("paths") and not any(re.search(c["paths"], f) for f in files):
        results.append({"name": name, "command": c["command"], "status": "skipped"}); continue
    log = os.path.join(logs, re.sub(r"\W+", "-", name) + ".log")
    with open(log, "w") as out:
        rc = subprocess.call(c["command"], shell=True, stdout=out, stderr=subprocess.STDOUT)
    lines = open(log, encoding="utf-8", errors="replace").read().splitlines()
    count = next((m.group(0) for l in reversed(lines) for m in [re.search(r"\b\d+ (tests? )?(passed|succeeded)\b|Passed!.*|Total tests: \d+", l)] if m), "")
    results.append({"name": name, "command": c["command"], "status": "pass" if rc == 0 else "fail", "count": count})
    if rc != 0:
        failed = (name, log, lines); break
for r in results:
    print(f"- {r['name']}: {'passed' if r['status']=='pass' else 'skipped (no changes under its paths)' if r['status']=='skipped' else 'failed'}{' (' + r['count'] + ')' if r.get('count') else ''}")
if failed:
    name, log, lines = failed
    hits = [l for l in lines if ERR.search(l)][-15:] or lines[-15:]
    print(f"CHECKS: FAIL [{name}]  full log: {log} ({len(lines)} lines)")
    print("\n".join(l[:220] for l in hits))
    sys.exit(1)
head = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
json.dump({"head": head, "tree": os.path.basename(logs), "createdAt": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"), "results": results}, open(receipt, "w"))
print(f"CHECKS: PASS {sum(r['status']=='pass' for r in results)}")
PY
