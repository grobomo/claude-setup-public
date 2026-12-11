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
cat > "$T/board" <<'F'
import os, sys
open(os.environ["T"] + "/board.ran", "a").write(" ".join(sys.argv[1:]) + "\n")
if os.environ.get("F_QA_FAIL"): print("board: gh failed", file=sys.stderr); sys.exit(1)
if os.environ.get("F_QA"): print(os.environ["F_QA"])
F
export T BOARD=$T/board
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
# #167: qa-close runs after a good collect only; output logged.
rm -f "$T/board.ran"; F_COLLECT_FAIL=1 sh "$D/run-secretary.sh"
check "7 collect failed: qa-close not run (#167)" '[ ! -e "$T/board.ran" ]'
n0=$(grep -c . "$LOG"); sh "$D/run-secretary.sh"; rc=$?
check "8 qa-close runs, quiet when nothing due" '[ $rc -eq 0 ] && [ "$(cat "$T/board.ran")" = qa-close ] && [ "$(grep -c . $LOG)" = "$n0" ]'
F_QA="#9 -> Done (closed due to no response after 48 hours)" sh "$D/run-secretary.sh"
check "9 closed cards logged" 'tail -n 1 $LOG | grep -q "secretary: qa-close: #9 -> Done"'
F_QA_FAIL=1 sh "$D/run-secretary.sh"; rc=$?
check "10 qa-close fails: exit 1, logged" '[ $rc -eq 1 ] && tail -n 1 $LOG | grep -q "qa-close FAILED: board: gh failed"'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
