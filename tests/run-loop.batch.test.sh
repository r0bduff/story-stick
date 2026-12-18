# Self-check for run-loop.sh batch_of with a stubbed gh: bash tests/run-loop.batch.test.sh kit/.claude/scripts/run-loop.sh
set -u
eval "$(sed -n '/^BATCH_MAX=/,/^}/p' "$1")"
cfg() { echo owner/repo; }
gh() { case "$2" in */157) echo "batch:shell P1";; */158) echo "batch:shell P1";; */160) echo "batch:shell P1";; */161) echo "batch:shell P1";; */162) echo "batch:shell P2";; */163) echo "batch:other P1";; */170) echo " P1";; *) echo " ";; esac; }
check() { [ "$2" = "$3" ] && echo "ok: $1" || { echo "FAIL: $1 got '$2' want '$3'"; exit 1; }; }
check "groups same label and epic, max 3" "$(batch_of 157 " 157 158 162 163 160 161")" "157 158 160"
check "no label builds alone" "$(batch_of 170 " 170 157 158")" "170"
check "other epic or label left out" "$(batch_of 162 " 157 162 163")" "162"
