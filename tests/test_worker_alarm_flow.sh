#!/bin/bash
# tools/worker-alarm: LOW-SUPPLY, SLOW-DISPATCH, queue waits, false idle.
# Split from test_worker_alarm.sh (shellcheck cap, #1994).
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# shellcheck source=tests/worker-alarm-lib.sh
. "$(dirname "$0")/worker-alarm-lib.sh"

# --- flow alarms (#1489): LOW-SUPPLY, SLOW-DISPATCH, MERGE BACKLOG p95 ---
export ROUTE_WORKER_TICKS=$T/ticks.jsonl ALARM_MERGED_CMD="cat $T/merged.json" REVIEW_DIR=$T/rev
mkdir -p "$REVIEW_DIR"
# ticks FIRST LAST STEP STATE QUEUED [WHY]: one tick row per STEP s for claude2
ticks() {
  python3 - "$ROUTE_WORKER_TICKS" "$@" <<'PY'
import json, sys
p, a, b, step, st, q = sys.argv[1:7]
why = sys.argv[7] if len(sys.argv) > 7 else ""
with open(p, "a") as f:
    for t in range(int(a), int(b) + 1, int(step)):
        f.write(json.dumps({"t": t, "w": "claude2", "state": st, "why": why, "queued_ok": int(q)}) + "\n")
PY
}
fl() { rm -f "$ROUTE_WORKER_TICKS" "$STATE_DIR"/worker-alarm.json* ; reset; echo '[]' >"$T/merged.json"; echo '[]' >"$T/prs.json"; rm -f "$REVIEW_DIR"/*; }
fhb() { hb no-cards "" ; }
echo "== LOW-SUPPLY (#1489)"
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-660)) $((NOW-60)) 120 no-cards 1 "no-card,held"; run
chk "S1 1 startable < 1 free + 2 for 10 min: fires, names cause, check rc 1" 'has "LOW-SUPPLY: 1 startable cards for 1 free" && has "causes: no-card,held" && [ $RC = 1 ]'
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-660)) $((NOW-60)) 120 no-cards 2 x; run
chk "S1b 2 startable < 1 free + 2: fires (boundary)" 'has "LOW-SUPPLY: 2 startable"'
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-660)) $((NOW-60)) 120 no-cards 3 x; run
chk "S2 3 startable >= 1 + 2: quiet, rc 0" '! has LOW-SUPPLY && [ $RC = 0 ]'
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-660)) $((NOW-360)) 120 no-cards 1 x; ticks $((NOW-240)) $((NOW-60)) 120 no-cards 5 x; run
chk "S3 supply back in the window: quiet" '! has LOW-SUPPLY'
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-660)) $((NOW-60)) 120 busy 0; run
chk "S4 worker busy (not free): quiet" '! has LOW-SUPPLY'
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-240)) $((NOW-60)) 120 no-cards 0 x; run
chk "S5 only 4 min of ticks: quiet" '! has LOW-SUPPLY'
echo "== SLOW-DISPATCH (#1489)"
# three waits: free with 2 cards queued, then busy after WAIT s
slow() { # WAIT
  ticks $((NOW-3000)) $((NOW-3000)) 1 idle 2; ticks $((NOW-3000+$1)) $((NOW-3000+$1)) 1 busy 2
  ticks $((NOW-2000)) $((NOW-2000)) 1 idle 2; ticks $((NOW-2000+$1)) $((NOW-2000+$1)) 1 busy 2
  ticks $((NOW-1000)) $((NOW-1000)) 1 idle 2; ticks $((NOW-1000+$1)) $((NOW-1000+$1)) 1 busy 2; }
fl; NOW=$((T0+5000)); fhb; slow 360; run
chk "D1 p95 360 s: fires, check rc 1" 'has "SLOW-DISPATCH: free worker -> next card p95 360 s over 3 starts" && has "worst claude2 360 s" && [ $RC = 1 ]'
fl; NOW=$((T0+5000)); fhb; slow 60; run
chk "D2 p95 60 s: quiet" '! has SLOW-DISPATCH && [ $RC = 0 ]'
fl; NOW=$((T0+5000)); fhb; slow 120; run
chk "D3 exactly 120 s: quiet (over 2 min only)" '! has SLOW-DISPATCH'
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-3000)) $((NOW-2400)) 600 idle 0; ticks $((NOW-2000)) $((NOW-1000)) 500 idle 0; run
chk "D4 free but no card queued: no wait, quiet" '! has SLOW-DISPATCH'
# #1627: the admission gate's hold time is not a dispatch delay
export ROUTE_HISTORY=$T/history.jsonl
gate() { # FIRST LAST STEP ALLOW REASON: admission-shadow rows
  python3 - "$ROUTE_HISTORY" "$@" <<'PY'
import json, sys
p, a, b, step, allow, why = sys.argv[1:7]
with open(p, "a") as f:
    for t in range(int(a), int(b) + 1, int(step)):
        f.write(json.dumps({"kind": "admission-shadow", "time": t, "allow": allow == "yes", "reason": why}) + "\n")
PY
}
fl; rm -f "$ROUTE_HISTORY"; NOW=$((T0+5000)); fhb; slow 300
for b in 3000 2000 1000; do gate $((NOW-b)) $((NOW-b+300)) 30 no "settle: 100s since last start"; done; run
chk "D5 #1627 300 s of settle hold per wait: quiet" '! has SLOW-DISPATCH'
fl; rm -f "$ROUTE_HISTORY"; NOW=$((T0+5000)); fhb; slow 300
for b in 3000 2000 1000; do gate $((NOW-b)) $((NOW-b+300)) 30 yes ok; done; run
chk "D6 #1627 300 s free, startable card, gate allows: fires" 'has "SLOW-DISPATCH: free worker -> next card p95 300 s"  && ! has "mostly gate"'
fl; rm -f "$ROUTE_HISTORY"; NOW=$((T0+5000)); fhb; slow 700
for b in 3000 2000 1000; do gate $((NOW-b)) $((NOW-b+420)) 30 no "cpu: psi some avg300 30 >= 20"; gate $((NOW-b+450)) $((NOW-b+450)) 30 yes ok; done; run
chk "D7 #1627 700 s wait, 450 s gate cpu: fires on the 250 s rest, names gate" 'has "p95 250 s" && has "mostly gate: cpu"'
rm -f "$ROUTE_HISTORY"; unset ROUTE_HISTORY
echo "== queue waits are a state, faults alarm (#1425)"
okfile() { : >"$REVIEW_DIR/pr-$1-$2.ok"; touch -d "@$3" "$REVIEW_DIR/pr-$1-$2.ok"; }
# prq N SECS_AGO ROLLUP: open approved worker PR, created 6 h ago
prq() { printf '{"number":%s,"createdAt":"%s","headRefName":"claude2/%s-x","headRefOid":"%s0","statusCheckRollup":%s}' \
  "$1" "$(iso $((NOW-6*3600)))" "$1" "$2" "${3:-[]}"; }
GREEN='[{"__typename":"CheckRun","status":"COMPLETED","conclusion":"SUCCESS"}]'
RUN='[{"__typename":"CheckRun","status":"IN_PROGRESS","conclusion":""}]'
fl; NOW=$((T0+30000)); fhb
for n in 21 22 23; do okfile $n aaaaaaaaaaa$((n-20)) $((NOW-5*3600)); done
echo "[$(prq 21 aaaaaaaaaaa1 "$GREEN"),$(prq 22 aaaaaaaaaaa2 "$GREEN"),$(prq 23 aaaaaaaaaaa3 "$GREEN")]" >"$T/prs.json"
echo "[{\"mergedAt\":\"$(iso $((NOW-600)))\",\"number\":20}]" >"$T/merged.json"; run
chk "M1 real shape: 3 approved PRs 5 h in queue, merge 10 min ago: zero alarms" '[ -z "$OUT" ] && [ $RC = 0 ]'
fl; NOW=$((T0+30000)); fhb
okfile 21 aaaaaaaaaaa1 $((NOW-7200)); okfile 22 aaaaaaaaaaa2 $((NOW-3600))
echo "[$(prq 21 aaaaaaaaaaa1 "$GREEN"),$(prq 22 aaaaaaaaaaa2 "$GREEN")]" >"$T/prs.json"; run
chk "M2 head approved 2 h, CI green, no merge: one MERGE STALLED for the head, rc 1" '[ "$(grep -c . <<<"$OUT")" = 1 ] && has "MERGE STALLED: PR 21 approved, CI green, no merge for 2 h" && [ $RC = 1 ]'
fl; NOW=$((T0+30000)); fhb
okfile 21 aaaaaaaaaaa1 $((NOW-7200)); echo "[$(prq 21 aaaaaaaaaaa1 "$RUN")]" >"$T/prs.json"; run
chk "M3 same but CI still running: waiting-ci state, quiet" '[ -z "$OUT" ]'
fl; NOW=$((T0+30000)); fhb
okfile 21 aaaaaaaaaaa1 $((NOW-7200)); echo "[$(prq 21 aaaaaaaaaaa1 "$GREEN")]" >"$T/prs.json"
echo "[{\"mergedAt\":\"$(iso $((NOW-1200)))\",\"number\":20}]" >"$T/merged.json"; run
chk "M4 head waits 2 h but a PR merged 20 min ago: queue moves, quiet" '[ -z "$OUT" ]'
fl; NOW=$((T0+30000)); fhb
echo "[$(prq 24 bbbbbbbbbbb1 "$GREEN")]" >"$T/prs.json"; run
chk "M5 unreviewed 6 h PR: exactly one OLD PR line" '[ "$(grep -c . <<<"$OUT")" = 1 ] && has "OLD PR: #24 PR 24 open 6 h"'

echo "== false idle cases (#1668, #1420)"
# 1. router lock held by another run: a skip row, not an idle worker
fl; NOW=$((T0+5000)); fhb; ticks $((NOW-660)) $((NOW-60)) 120 error 0 lock-held; run
chk "F1 lock-held ticks for 10 min: no LOW-SUPPLY" '! has LOW-SUPPLY'
fl; NOW=$((T0+5000)); fhb
ticks $((NOW-3000)) $((NOW-3000)) 1 idle 2; ticks $((NOW-2900)) $((NOW-2400)) 100 error 0 lock-held
ticks $((NOW-2300)) $((NOW-2300)) 1 busy 2
ticks $((NOW-2000)) $((NOW-2000)) 1 idle 2; ticks $((NOW-1900)) $((NOW-1900)) 1 busy 2
ticks $((NOW-1000)) $((NOW-1000)) 1 idle 2; ticks $((NOW-900)) $((NOW-900)) 1 busy 2; run
chk "F2 start delayed by a held lock: not SLOW-DISPATCH" '! has SLOW-DISPATCH'
# 2. between two cards, inside the 180 s settle gate, no gate rows
fl; NOW=$((T0+5000)); fhb; slow 170; run
chk "F3 free 170 s (settle is 180 s): quiet" '! has SLOW-DISPATCH'
# 3. a card in Verify: its PR is merged, the row is review, no card queued
fl; NOW=$((T0+5000)); hb no-cards ""; sql "INSERT INTO routes VALUES(7,'claude2',$((NOW-7200)),0,'review','7',0,0)"
run; NOW=$((NOW+1800)); hb no-cards ""; run
chk "F4 only a Verify card, nothing queued: no STUCK/CRASHED/HUNG" '! has STUCK && ! has CRASHED && ! has HUNG'

run bogus
chk "X1 unknown mode: usage, rc 2" '[ $RC = 2 ] && has "Usage"'

finish
