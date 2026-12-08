#!/bin/bash
# Tests for run-secretary.sh with a fake secretary (no network).
# shellcheck disable=SC2016,SC2034
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
cat > "$T/sec" <<'F'
import os, sys
cmd = sys.argv[1]
if cmd == "collect":
    if os.environ.get("F_COLLECT_FAIL"): print("secretary: gh api failed: HTTP 503", file=sys.stderr); sys.exit(1)
    print(os.environ.get("F_COLLECT", "queued 0"))
elif cmd == "relay":
    print(os.environ.get("F_RELAY", "relay: sent 0, failed 0"))
    sys.exit(1 if "failed 1" in os.environ.get("F_RELAY", "") else 0)
F
export SECRETARY=$T/sec STATE_DIR=$T/st LOG=$T/st/work.log
mkdir -p "$T/st"
sh "$D/run-secretary.sh"; rc=$?
check "1 nothing new: exit 0, quiet log, last-ok written" '[ $rc -eq 0 ] && [ ! -s $LOG ] && [ -s $T/st/secretary-last-ok ]'
F_COLLECT="queued 1: #57 comment" sh "$D/run-secretary.sh"
check "2 news logged" 'grep -q "secretary: queued 1: #57 comment" $LOG'
rm -f "$T/st/secretary-last-ok"
F_COLLECT_FAIL=1 sh "$D/run-secretary.sh"; rc=$?
check "3 collect fails: exit 1, error logged, no last-ok" '[ $rc -eq 1 ] && grep -q "collect FAILED: secretary: gh api failed: HTTP 503" $LOG && [ ! -e $T/st/secretary-last-ok ]'
F_RELAY="relay: sent 0, failed 1" sh "$D/run-secretary.sh"; rc=$?
check "4 relay fails: exit 1, logged" '[ $rc -eq 1 ] && grep -q "relay FAILED" "$LOG" && [ ! -e "$T/st/secretary-last-ok" ]'
n0=$(grep -c . "$LOG")
F_COLLECT="$(printf 'o/a: queued 0\no/b: queued 0\nrepo discovery: 0 new')" sh "$D/run-secretary.sh"
check "5 several repos, nothing new: no log line" '[ "$(grep -c . $LOG)" = "$n0" ]'
F_COLLECT="$(printf 'o/a: queued 0\no/b: queued 1: #5 comment\nrepo discovery: 1 new: o/c')" sh "$D/run-secretary.sh"
check "6 several repos: only the news, one line" 'tail -n 1 $LOG | grep -q "secretary: o/b: queued 1: #5 comment;repo discovery: 1 new: o/c$"'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
