#!/bin/bash
# shellcheck disable=SC2034  # eval strings
# wiki/queue/2873.steps (#2873): redeploys clock jobs.py to /opt.
# Runs the pinned file alone, like the live /opt tree.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
S=wiki/queue/2873.steps
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
ok "jobs.py is pinned" "grep -q '^gsu-file modules/clock/jobs.py /opt/claude-setup/modules/clock/jobs.py ' $D/$S"
ok "steps text has why, check and undo" "grep -q 'Why:' $D/$S && grep -q 'Check:' $D/$S && grep -q 'Undo:' $D/$S"
out=$(python3 -I "$D/tools/check-steps-pins" --root "$D" "$D/$S" 2>&1); rc=$?
ok "every import of the pinned file is pinned (rc $rc)" '[ $rc = 0 ]'
G=$T/opt; while read -r f; do mkdir -p "$G/$(dirname "$f")"; cp -p "$D/$f" "$G/$f"; done < <(awk '$1=="gsu-file"{print $2}' "$D/$S")
out=$(cd "$T" && python3 -I -c "
import sys; sys.path.insert(0,'$G/modules/clock'); import jobs" 2>&1); rc=$?
ok "pinned jobs.py imports alone (rc $rc)" '[ $rc = 0 ]'
ok "jobs.py sets the swap cap" "grep -q 'MemorySwapMax=100M' $D/modules/clock/jobs.py"
[ $fails = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
