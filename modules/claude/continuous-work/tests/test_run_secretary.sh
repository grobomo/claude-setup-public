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
cat > "$T/l1" <<'F'
import os, sys
if sys.argv[1] == "capped":  # #461: exit 0 = capped
    if os.environ.get("F_CAPPED"): print("daily cap 30 reached"); sys.exit(0)
    sys.exit(1)
if sys.argv[1] == "pending":  # #421: refs of untriaged Claude issues
    print(os.environ.get("F_PENDING", "")); sys.exit(0)
open(os.environ["T"] + "/l1.ran", "a").write(sys.argv[1] + "\n")
if sys.argv[1] == "#66": print("L2 failed: model failed: exit 1", file=sys.stderr); sys.exit(1)
if sys.argv[1] == "#67": print("skipped: daily cap 30 reached", file=sys.stderr); sys.exit(3)
F
export T BOARD=$T/board L1=$T/l1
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
# #172: L2 (support agent; env var L1=) runs once per NEW issue (not comments), any repo prefix.
rm -f "$T/l1.ran"; F_COLLECT="$(printf 'o/a: queued 2: #190 new issue, #12 comment\no/b: queued 1: #3 new issue')" sh "$D/run-secretary.sh"
check "11 L2 per new issue, repo kept (#172)" '[ "$(cat "$T/l1.ran")" = "$(printf "o/a#190\no/b#3")" ]'
rm -f "$T/l1.ran"; F_COLLECT="queued 1: #57 comment" sh "$D/run-secretary.sh"
check "12 comment only: L2 not run" '[ ! -e "$T/l1.ran" ]'
rm -f "$T/l1.ran"; F_COLLECT="queued 1: #66 new issue" sh "$D/run-secretary.sh"; rc=$?
check "13 L2 fails: logged, run still ok" '[ $rc -eq 0 ] && tail -n 1 $LOG | grep -q "L2 #66: L2 failed: model failed"'
rm -f "$T/l1.ran"; L1='' F_COLLECT="queued 1: #8 new issue" sh "$D/run-secretary.sh"
check "14 L1= turns it off" '[ ! -e "$T/l1.ran" ]'
rm -f "$T/l1.ran"; F_RELAY="relay: sent 0, failed 1" F_COLLECT="queued 1: #4 new issue" sh "$D/run-secretary.sh"
check "15 relay failed: L2 still runs" '[ "$(cat "$T/l1.ran")" = "#4" ]'
mkdir -p "$STATE_DIR"; : > "$STATE_DIR/STOP-ALL"; rm -f "$T/l1.ran"; F_COLLECT="queued 1: #5 new issue" sh "$D/run-secretary.sh"; rc=$?
check "SA10 STOP-ALL: L2 skipped and logged, collect still runs (#250)" '[ $rc -eq 0 ] && [ ! -e "$T/l1.ran" ] && grep -q "STOP-ALL set; L2 skipped" $LOG'
rm -f "$STATE_DIR/STOP-ALL"
# #421: Claude-opened issues come from "pending", not from collect.
rm -f "$T/l1.ran"; F_PENDING="$(printf '#31\n#32')" sh "$D/run-secretary.sh"
check "16 Claude-opened issues get L2 (#421)" '[ "$(cat "$T/l1.ran")" = "$(printf "#31\n#32")" ]'
rm -f "$T/l1.ran"; F_PENDING="#31" F_COLLECT_FAIL=1 sh "$D/run-secretary.sh"
check "17 collect failed: no pending triage (#421)" '[ ! -e "$T/l1.ran" ]'
rm -f "$T/l1.ran"; L1='' F_PENDING="#31" sh "$D/run-secretary.sh"
check "18 L1= off: pending not run (#421)" '[ ! -e "$T/l1.ran" ]'
# #461: daily cap: one check per tick, one log line per day.
rm -f "$T/l1.ran" "$T/st/l2-capped-day"; n0=$(grep -c . "$LOG")
F_CAPPED=1 F_PENDING="#31" F_COLLECT="queued 1: #5 new issue" sh "$D/run-secretary.sh"; rc=$?
check "C1 capped: no L2 runs, one daily line (#461)" '[ $rc -eq 0 ] && [ ! -e "$T/l1.ran" ] && [ "$(tail -n +$((n0+1)) "$LOG" | grep -c "L2 skipped today: daily cap 30 reached")" = 1 ] && ! tail -n +$((n0+1)) "$LOG" | grep -q "L2 #"'
n0=$(grep -c . "$LOG")
F_CAPPED=1 F_PENDING="#31" F_COLLECT="queued 1: #5 new issue" sh "$D/run-secretary.sh"
check "C2 capped again same day: no new L2 line (#461)" '[ ! -e "$T/l1.ran" ] && ! tail -n +$((n0+1)) "$LOG" | grep -q "L2"'
echo 2000-01-01 > "$T/st/l2-capped-day"; n0=$(grep -c . "$LOG")
F_CAPPED=1 sh "$D/run-secretary.sh"
check "C3 capped, marker from another day: one line (#461)" '[ "$(tail -n +$((n0+1)) "$LOG" | grep -c "L2 skipped today")" = 1 ] && [ "$(cat "$T/st/l2-capped-day")" = "$(date +%F)" ]'
rm -f "$T/l1.ran"; n0=$(grep -c . "$LOG")
F_PENDING="$(printf '#67\n#66\n#31')" sh "$D/run-secretary.sh"
check "C4 not capped: loops run; exit 3 not logged, exit 1 is (#461)" '[ "$(cat "$T/l1.ran")" = "$(printf "#67\n#66\n#31")" ] && ! tail -n +$((n0+1)) "$LOG" | grep -q "#67" && tail -n +$((n0+1)) "$LOG" | grep -q "L2 #66: L2 failed"'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
