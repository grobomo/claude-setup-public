#!/bin/bash
# Tests for run-secretary.sh with a fake secretary (no network).
# shellcheck disable=SC2016,SC2034
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
cat > "$T/sec" <<'F'
import os, sys, time
cmd = sys.argv[1]
open(os.environ["T"] + "/order.log", "a").write(cmd + "\n")  # #3413
if cmd == "relay" and os.environ.get("F_RELAY_SLEEP"): time.sleep(float(os.environ["F_RELAY_SLEEP"]))
def blips(name):  # #835: fail with a blip the first N calls
    f = os.environ["T"] + "/" + name + ".calls"
    k = int(open(f).read()) if os.path.exists(f) else 0
    open(f, "w").write(str(k + 1))
    return k < int(os.environ.get("F_BLIPS", "0"))
if cmd == "collect" and os.environ.get("F_COLLECT_SLEEP"): time.sleep(float(os.environ["F_COLLECT_SLEEP"]))  # #3513
if cmd == "collect":
    if os.environ.get("F_COLLECT_FAIL"): print("secretary: gh api failed: HTTP 404: Not Found", file=sys.stderr); sys.exit(1)
    if os.environ.get("F_COLLECT_124"): sys.exit(124)
    if os.environ.get("F_COLLECT_RATE"):  # #3558
        blips("collect"); print("gh: API rate limit exceeded for user ID 1", file=sys.stderr); sys.exit(1)
    if blips("collect"): print("secretary: gh api repos/o/r/issues failed: HTTP 502: Bad Gateway", file=sys.stderr); sys.exit(1)
    print(os.environ.get("F_COLLECT", "queued 0"))
elif cmd == "relay":
    if os.environ.get("F_RELAY_RATE"):  # #3558
        print("gh blocked by a GitHub secondary rate limit for 300 more seconds", file=sys.stderr); sys.exit(75)
    if os.environ.get("F_RELAY_BLIP"):
        print("relay: sent 0, failed 1\nrelay: last error: read tcp: connection reset by peer"); sys.exit(1)
    print(os.environ.get("F_RELAY", "relay: sent 0, failed 0"))
    sys.exit(1 if "failed 1" in os.environ.get("F_RELAY", "") else 0)
F
cat > "$T/board" <<'F'
import os, sys, time
open(os.environ["T"] + "/order.log", "a").write(sys.argv[1] + "\n")  # #3413
open(os.environ["T"] + "/board.ran", "a").write(" ".join(sys.argv[1:]) + "\n")
if os.environ.get("F_QA_MIX"):  # #1728 NC: error, then success line
    print("board: gh failed: boom", file=sys.stderr); sys.stderr.flush(); print("#9 -> Done"); sys.exit(1)
if os.environ.get("F_QA_OUT"): print("board: stdout only reason"); sys.exit(1)
f = os.environ["T"] + "/qa.calls"; k = int(open(f).read()) if os.path.exists(f) else 0
open(f, "w").write(str(k + 1))
if k < int(os.environ.get("F_QA_GQL", "0")):
    print("gh project item-edit --id failed: GraphQL: Something went wrong while executing your query on X", file=sys.stderr); sys.exit(1)
if os.environ.get("F_QA_SLEEP"): time.sleep(float(os.environ["F_QA_SLEEP"]))
if os.environ.get("F_QA_FAIL"): print("board: gh failed", file=sys.stderr); sys.exit(1)
if os.environ.get("F_QA"): print(os.environ["F_QA"])
F
cat > "$T/l1" <<'F'
import os, sys
import time
if sys.argv[1] == "capped" and os.environ.get("F_CAPPED_MARK"): open(os.environ["F_CAPPED_MARK"], "w").close()  # #4330
if sys.argv[1] == "capped" and os.environ.get("F_CAPPED_SLEEP"): time.sleep(float(os.environ["F_CAPPED_SLEEP"]))
if sys.argv[1] == "pending" and os.environ.get("F_PENDING_SLEEP"): time.sleep(float(os.environ["F_PENDING_SLEEP"]))
if sys.argv[1] == "capped":  # #461: exit 0 = capped
    if os.environ.get("F_CAPPED"): print("daily cap 30 reached"); sys.exit(0)
    sys.exit(1)
if sys.argv[1] == "pending":  # #421: refs of untriaged Claude issues
    print(os.environ.get("F_PENDING", "")); sys.exit(0)
open(os.environ["T"] + "/l1.ran", "a").write(sys.argv[1] + "\n")
if sys.argv[1] == "#66": print("L2 failed: model failed: exit 1", file=sys.stderr); sys.exit(1)
if sys.argv[1] == "#67": print("skipped: daily cap 30 reached", file=sys.stderr); sys.exit(3)
F
cat > "$T/qn" <<'F'
import os, sys
open(os.environ["T"] + "/qn.ran", "a").write(" ".join(sys.argv[1:]) + "\n")
if os.environ.get("F_QN_FAIL"): print("write-qa-notes: gh down", file=sys.stderr); sys.exit(1)
if os.environ.get("F_QN"): print(os.environ["F_QN"])
F
# #3440: fake systemd-run runs the command after "--" (in the background
# when F_SD_BG is set); fake systemctl says active while $T/l2.active exists.
cat > "$T/sdrun" <<'F'
#!/bin/sh
echo "$*" >> "$T/sdrun.args"
while [ "$1" != -- ]; do shift; done; shift
if [ -n "$F_SD_BG" ]; then "$@" & else "$@"; fi
F
printf '#!/bin/sh\n[ -e "$T/l2.active" ]\n' > "$T/sctl"
chmod +x "$T/sdrun" "$T/sctl"
export SYSTEMD_RUN=$T/sdrun SYSTEMCTL=$T/sctl
export T BOARD=$T/board L1=$T/l1 QANOTES=$T/qn
export SECRETARY=$T/sec STATE_DIR=$T/st LOG=$T/st/work.log RETRY_SLEEP=0
mkdir -p "$T/st"
sh "$D/run-secretary.sh"; rc=$?
check "1 nothing new: exit 0, quiet log, last-ok written" '[ $rc -eq 0 ] && [ ! -s $LOG ] && [ -s $T/st/secretary-last-ok ]'
F_COLLECT="queued 1: #57 comment" sh "$D/run-secretary.sh"
check "2 news logged" 'grep -q "secretary: queued 1: #57 comment" $LOG'
rm -f "$T/st/secretary-last-ok"
F_COLLECT_FAIL=1 sh "$D/run-secretary.sh" 2>"$T/err"; rc=$?
check "3 collect fails: exit 1, error logged, no last-ok" '[ $rc -eq 1 ] && grep -q "collect FAILED: secretary: gh api failed: HTTP 404" $LOG && [ ! -e $T/st/secretary-last-ok ]'
check "3j real error: one reason line on stderr (journal, #835)" '[ "$(cat "$T/err")" = "secretary: FAILED collect: secretary: gh api failed: HTTP 404: Not Found" ]'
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
# #1378: qa-notes moved to its own unit; the relay run never calls it.
rm -f "$T/qn.ran"; sh "$D/run-secretary.sh"; rc=$?
check "QN1 write-qa-notes not run by the secretary (#1378)" '[ $rc -eq 0 ] && [ ! -e "$T/qn.ran" ]'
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
# #835: a GitHub/network blip is retried once, then skipped (exit 0).
rm -f "$T"/*.calls "$T/st/secretary-last-ok"; n0=$(grep -c . "$LOG")
F_BLIPS=1 F_COLLECT="queued 1: #58 comment" sh "$D/run-secretary.sh" 2>"$T/err"; rc=$?
check "B1 blip once: retried, run ok, quiet stderr (#835)" '[ $rc -eq 0 ] && [ "$(cat $T/collect.calls)" = 2 ] && [ ! -s "$T/err" ] && [ -s $T/st/secretary-last-ok ] && tail -n 1 $LOG | grep -q "queued 1: #58"'
rm -f "$T"/*.calls "$T/st/secretary-last-ok" "$T/board.ran"; n0=$(grep -c . "$LOG")
F_BLIPS=5 sh "$D/run-secretary.sh" 2>"$T/err"; rc=$?
check "B2 blip twice: exit 0, skipped line in journal and log, no last-ok (#835)" '[ $rc -eq 0 ] && [ "$(cat $T/collect.calls)" = 2 ] && grep -qx "secretary: skipped: collect: secretary: gh api repos/o/r/issues failed: HTTP 502: Bad Gateway (retried once; transient)" "$T/err" && tail -n +$((n0+1)) "$LOG" | grep -q "collect skipped: .*HTTP 502.*(retried once)" && [ ! -e $T/st/secretary-last-ok ]'
check "B3 collect skipped: qa-close not run (#835)" '[ ! -e "$T/board.ran" ]'
rm -f "$T"/*.calls
F_COLLECT_124=1 sh "$D/run-secretary.sh" 2>"$T/err"; rc=$?
check "B4 timeout (exit 124): named, skipped, not retried (#835, #3513)" '[ $rc -eq 0 ] && grep -q "skipped: collect: timed out after 60 s" "$T/err"'
F_RELAY_BLIP=1 sh "$D/run-secretary.sh" 2>"$T/err"; rc=$?
check "B5 relay blip: skipped with its reason (#835)" '[ $rc -eq 0 ] && grep -q "skipped: relay: relay: last error: read tcp: connection reset by peer" "$T/err"'
F_RELAY="relay: sent 0, failed 1" sh "$D/run-secretary.sh" 2>"$T/err"; rc=$?
check "B6 relay real failure: exit 1, one FAILED line (#835)" '[ $rc -eq 1 ] && [ "$(grep -c . "$T/err")" = 1 ] && grep -q "^secretary: FAILED relay: relay: sent 0, failed 1$" "$T/err"'
# Card NC of #1728: reason from stderr; GraphQL error is a blip.
rm -f "$T/st/secretary-last-ok"; n0=$(grep -c . "$LOG")
F_QA_MIX=1 sh "$D/run-secretary.sh" 2>"$T/err"; rc=$?
check "NC1 reason is the stderr line, not stdout (#1728)" '[ $rc -eq 1 ] && tail -n +$((n0+1)) $LOG | grep -q "qa-close FAILED: board: gh failed: boom" && ! tail -n +$((n0+1)) $LOG | grep -q "#9 -> Done"'
rm -f "$T"/qa.calls "$T/st/secretary-last-ok"; n0=$(grep -c . "$LOG")
F_QA_GQL=5 sh "$D/run-secretary.sh" 2>"$T/err"; rc=$?
check "NC2 GraphQL error twice: skipped, no last-ok (#1728)" '[ $rc -eq 0 ] && [ "$(cat $T/qa.calls)" = 2 ] && tail -n +$((n0+1)) $LOG | grep -q "qa-close skipped: .*Something went wrong" && [ ! -e $T/st/secretary-last-ok ]'
rm -f "$T"/qa.calls; n0=$(grep -c . "$LOG")
F_QA_GQL=1 sh "$D/run-secretary.sh" 2>"$T/err"; rc=$?
check "NC3 GraphQL error once: retried, run ok (#1728)" '[ $rc -eq 0 ] && [ "$(cat $T/qa.calls)" = 2 ] && ! tail -n +$((n0+1)) $LOG | grep -qE "FAILED|skipped" && [ -s $T/st/secretary-last-ok ]'
n0=$(grep -c . "$LOG")
F_QA_OUT=1 sh "$D/run-secretary.sh" 2>"$T/err"; rc=$?
check "NC4 stdout-only failure still named (#1728)" '[ $rc -eq 1 ] && tail -n +$((n0+1)) $LOG | grep -q "qa-close FAILED: board: stdout only reason"'
# #3413: relay right after collect; qa-close has its own time cap,
# no retry on a timeout; a TERM logs the step it hit.
rm -f "$T/order.log"; sh "$D/run-secretary.sh"
check "R1 relay runs before qa-close (#3413)" '[ "$(cat "$T/order.log")" = "$(printf "collect\nrelay\nqa-close")" ]'
rm -f "$T/qa.calls" "$T/st/secretary-last-ok"; n0=$(grep -c . "$LOG")
QA_CLOSE_T=1 F_QA_SLEEP=3 sh "$D/run-secretary.sh" 2>"$T/err"; rc=$?
check "R2 qa-close past its cap: called once, skipped (#3413)" '[ $rc -eq 0 ] && [ "$(cat $T/qa.calls)" = 1 ] && tail -n +$((n0+1)) $LOG | grep -q "qa-close skipped: timed out after 1 s (not retried)" && [ ! -e $T/st/secretary-last-ok ]'
n0=$(grep -c . "$LOG")
rm -f "$T/order.log"; F_RELAY_SLEEP=2 sh "$D/run-secretary.sh" & p=$!
i=0; until grep -qx relay "$T/order.log" 2>/dev/null || [ $i -ge 50 ]; do sleep 0.1; i=$((i+1)); done
kill -TERM $p; wait $p; rc=$?; wait
new=$(tail -n +$((n0+1)) "$LOG" | grep "killed by TERM")
check "R3 TERM during a step: one line naming it (#3413)" '[ $rc -eq 143 ] && [ "$(printf "%s\n" "$new" | grep -c .)" = 1 ] && printf "%s\n" "$new" | grep -q "killed by TERM in relay$"'
# #3440: L2 is its own unit; the pass does not wait; one at a time; qa-close
# cap is at most the time left of SECRETARY_MAX_SEC.
cat > "$T/l1slow" <<'F'
import os, sys, time
if sys.argv[1] == "capped": sys.exit(1)
if sys.argv[1] == "pending": sys.exit(0)
time.sleep(3); open(os.environ["T"] + "/l1.ran", "a").write(sys.argv[1] + "\n")
F
rm -f "$T/l1.ran" "$T/sdrun.args"; s0=$(date +%s)
L1=$T/l1slow F_SD_BG=1 F_COLLECT="queued 1: #70 new issue" sh "$D/run-secretary.sh"; rc=$?
check "U1 new issue: L2 started as unit secretary-l2, pass ends first (#3440)" '[ $rc -eq 0 ] && [ $(( $(date +%s) - s0 )) -lt 3 ] && [ ! -e "$T/l1.ran" ] && grep -q -- "--unit=secretary-l2" "$T/sdrun.args" && [ "$(grep -c . "$T/sdrun.args")" = 1 ]; r=$?; sleep 4; [ $r -eq 0 ] && [ "$(cat "$T/l1.ran")" = "#70" ]'
rm -f "$T/l1.ran" "$T/sdrun.args"; : > "$T/l2.active"
F_COLLECT="queued 1: #71 new issue" F_PENDING="#72" sh "$D/run-secretary.sh"; rc=$?
check "U2 L2 unit active: no second one started (#3440)" '[ $rc -eq 0 ] && [ ! -e "$T/sdrun.args" ] && [ ! -e "$T/l1.ran" ]'
rm -f "$T/l2.active" "$T/board.ran"; n0=$(grep -c . "$LOG")
SECRETARY_MARGIN=1 SECRETARY_MAX_SEC=9 F_RELAY_SLEEP=2 F_QA_SLEEP=20 sh "$D/run-secretary.sh" 2>/dev/null
check "U3 qa-close cap is at most the time left (#3440)" 'tail -n +$((n0+1)) $LOG | grep -qE "qa-close skipped: timed out after [1-6] s"'
# #3493: each step after relay gets the time left minus a margin.
rm -f "$T/board.ran"; n0=$(grep -c . "$LOG"); s0=$(date +%s)
SECRETARY_MAX_SEC=30 F_QA_SLEEP=60 sh "$D/run-secretary.sh" 2>/dev/null; e=$(( $(date +%s) - s0 ))
check "M1 slow qa-close: pass ends in 25 s, qa-close skipped, no TERM (#3493)" '[ $e -le 25 ] && tail -n +$((n0+1)) $LOG | grep -q "qa-close skipped" && ! tail -n +$((n0+1)) $LOG | grep -q "killed by TERM"'
n0=$(grep -c . "$LOG"); s0=$(date +%s)
SECRETARY_MAX_SEC=30 F_PENDING_SLEEP=60 sh "$D/run-secretary.sh" 2>/dev/null; e=$(( $(date +%s) - s0 ))
check "M2 slow L2 pending: pass ends in 25 s, line names L2 pending (#3493)" '[ $e -le 25 ] && tail -n +$((n0+1)) $LOG | grep -q "L2 pending skipped" && ! tail -n +$((n0+1)) $LOG | grep -q "killed by TERM"'
# #4330: wait for the L2 capped step to start (marker file), not a fixed sleep.
m3() { # run the pass, TERM it once L2 capped started
  n0=$(grep -c . "$LOG"); rm -f "$T/order.log" "$T/capped.started"
  F_CAPPED_MARK=$T/capped.started F_CAPPED_SLEEP=3 sh "$D/run-secretary.sh" 2>/dev/null & p=$!
  i=0; until [ -e "$T/capped.started" ] || [ $i -ge 200 ]; do sleep 0.1; i=$((i+1)); done
  if [ -e "$T/capped.started" ]; then kill -TERM $p; else echo "L2 capped never started"; kill -KILL $p; fi
  wait $p; rc=$?; wait
}
m3
check "M3 TERM during L2 capped: killed by TERM in L2 capped (#3493)" '[ -e "$T/capped.started" ] && [ $rc -eq 143 ] && tail -n +$((n0+1)) $LOG | grep -q "killed by TERM in L2 capped$"'
F_COLLECT_SLEEP=2 F_RELAY_SLEEP=2 F_QA_SLEEP=2 F_PENDING_SLEEP=2 m3
check "M3b TERM during L2 capped with every earlier step slowed 2 s (#4330)" '[ -e "$T/capped.started" ] && [ $rc -eq 143 ] && tail -n +$((n0+1)) $LOG | grep -q "killed by TERM in L2 capped$"'
n0=$(grep -c . "$LOG"); s0=$(date +%s)
SECRETARY_MAX_SEC=12 F_CAPPED_SLEEP=60 sh "$D/run-secretary.sh" 2>/dev/null; e=$(( $(date +%s) - s0 ))
check "M4 slow L2 capped: capped by the time left, line names it (#3493)" '[ $e -le 12 ] && tail -n +$((n0+1)) $LOG | grep -q "L2 capped skipped"'
# #3513: collect and relay get their cap from the time left too.
n0=$(grep -c . "$LOG"); s0=$(date +%s)
SECRETARY_MAX_SEC=30 F_COLLECT_SLEEP=60 sh "$D/run-secretary.sh" 2>/dev/null; e=$(( $(date +%s) - s0 ))
check "S1 slow collect: pass ends in 25 s, collect skipped, no TERM (#3513)" '[ $e -le 25 ] && tail -n +$((n0+1)) $LOG | grep -q "collect skipped" && ! tail -n +$((n0+1)) $LOG | grep -q "killed by TERM"'
n0=$(grep -c . "$LOG"); s0=$(date +%s)
SECRETARY_MAX_SEC=30 F_COLLECT_SLEEP=15 F_RELAY_SLEEP=60 sh "$D/run-secretary.sh" 2>/dev/null; e=$(( $(date +%s) - s0 ))
check "S2 slow relay: pass ends in 25 s, relay skipped (#3513)" '[ $e -le 25 ] && tail -n +$((n0+1)) $LOG | grep -q "relay skipped" && ! tail -n +$((n0+1)) $LOG | grep -q "killed by TERM"'
rm -f "$T/collect.calls"; n0=$(grep -c . "$LOG")
F_BLIPS=1 sh "$D/run-secretary.sh" 2>/dev/null; rc=$?
check "S3 HTTP 502 once: second try runs, no collect skip (#3513)" '[ $rc -eq 0 ] && [ "$(cat $T/collect.calls)" = 2 ] && ! tail -n +$((n0+1)) $LOG | grep -q "collect skipped"'
# #3558: a rate limit is skipped at once, exit 0, no retry, no last-ok.
rm -f "$T"/*.calls "$T/st/secretary-last-ok"; n0=$(grep -c . "$LOG")
F_COLLECT_RATE=1 sh "$D/run-secretary.sh" 2>"$T/err"; rc=$?
check "RL1 collect rate limit: exit 0, called once, skipped, no last-ok (#3558)" '[ $rc -eq 0 ] && [ "$(cat $T/collect.calls)" = 1 ] && grep "^secretary: skipped: collect:" "$T/err" | grep -q "rate limit" && tail -n +$((n0+1)) $LOG | grep -q "collect skipped: .*(not retried)$" && [ ! -e $T/st/secretary-last-ok ]'
n0=$(grep -c . "$LOG")
F_RELAY_RATE=1 sh "$D/run-secretary.sh" 2>"$T/err"; rc=$?
check "RL2 relay secondary rate limit (exit 75): exit 0, skipped (#3558)" '[ $rc -eq 0 ] && tail -n +$((n0+1)) $LOG | grep -q "relay skipped: .*rate limit.*(not retried)$"'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
