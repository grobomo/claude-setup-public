#!/bin/bash
# tools/worker-alarm LOW-SUPPLY in a P0 (#3509): workers held in
# p0-standby or pinned with nothing to start count as free, the
# tick's "startable" beats queued_ok, and the line raises pain
# idle_with_work rca.0021 once.
# S=path overrides the tool (mutations).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/worker-alarm"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; echo "      pain: $(cat "$T/pain.log")"; F=$((F+1)); fi; }
export STATE_DIR=$T/state ROUTE_DB=$T/routes.db
export ROUTE_PROC=$T/proc WORKER_STATUS_DIR=$T/ws
export ROUTE_ENABLED=1 ROUTE_WORKERS="claude4 claude5 claude6"
export ALARM_ENV_FILE=$T/no-wake.env ALARM_PRS_CMD="echo []"
export ALARM_BUSY_CMD="echo" REVIEW_DIR=$T/rv
export ALARM_FREE_KEYS_CMD=true  # #4523: no real feed or git
export ALARM_MERGED_CMD="echo []" ROUTE_WORKER_TICKS=$T/ticks.jsonl
export ROUTE_HISTORY=$T/none PAIN_CMD=$T/pain MASTER_LOG_CMD=$T/mlog
NOW=1000000
printf '#!/usr/bin/python3 -I\nimport json,sys\nopen(sys.argv[0]+".log","a").write(json.dumps(sys.argv[1:])+"\\n")\n' >"$T/pain"
printf '#!/bin/bash\necho "$@" >>"$0.log"\n' >"$T/mlog"
chmod +x "$T/pain" "$T/mlog"
reset() {
  rm -f "$T/mlog.log"; : >"$T/mlog.log"; rm -rf "$STATE_DIR" "$T/proc" "$T/ws" "$REVIEW_DIR" "$ROUTE_WORKER_TICKS"
  mkdir -p "$STATE_DIR" "$T/proc" "$T/ws" "$REVIEW_DIR"; : >"$T/pain.log"
  printf '{"time": %s, "workers": {"claude4": {"state": "p0-standby"}, "claude5": {"state": "p0-standby"}, "claude6": {"state": "pinned"}}}' \
    "$NOW" >"$STATE_DIR/router-heartbeat.json"
}
# ticks MIN STARTABLE: today's log, a tick per min for MIN min,
# queued_ok 79; STARTABLE "-" leaves the key out (old rows). The
# ticks of the 4 min before are busy (the workers just finished).
ticks() {
  python3 - "$ROUTE_WORKER_TICKS" "$NOW" "$@" <<'PY'
import json, sys
p, now, m, s = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
ws = [("claude4", "p0-standby", "none-startable"),
      ("claude5", "p0-standby", "none-startable"),
      ("claude6", "pinned", "")]
with open(p, "a") as f:
    for t in range(now - m * 60 - 240, now + 1, 60):
        busy = t < now - m * 60
        for w, st, sub in ws:
            if busy:
                f.write(json.dumps({"t": t, "w": w, "state": "busy", "why": "", "queued_ok": 79}) + "\n")
                continue
            r = {"t": t, "w": w, "state": st, "why": "", "queued_ok": 79}
            if sub:
                r["sub"] = sub
            if s != "-":
                r["startable"] = int(s)
            f.write(json.dumps(r) + "\n")
PY
}
run() { OUT=$(ALARM_NOW=$NOW python3 "$S" "$@" 2>&1); RC=$?; }
has() { grep -qF -- "$1" <<<"$OUT"; }
lowpain() { grep -c '"idle-lowsupply-' "$T/pain.log"; }

reset; ticks 11 0; run
chk "P1 P0 idle 11 min, startable 0 (queued_ok 79): due, rc 1" 'has "LOW-SUPPLY: 0 startable cards for 3 free workers" && [ $RC = 1 ]'
chk "P2 one pain call: idle_with_work rca.0021" '[ "$(lowpain)" = 1 ] && grep "idle-lowsupply-" "$T/pain.log" | grep -q "\"idle_with_work\", \"--source\", \"rca.0021\""'
run
chk "P3 repeat tick inside 30 min: no second pain call" '[ "$(lowpain)" = 1 ]'
reset; ticks 11 5; run
chk "P4 startable 5 >= 3 free + 2: quiet, no pain" '! has LOW-SUPPLY && [ "$(lowpain)" = 0 ]'
reset; ticks 9 0; run
chk "P5 idle only 9 min (busy before): quiet" '! has LOW-SUPPLY && [ "$(lowpain)" = 0 ]'
reset; ticks 11 -; run
chk "P6 old rows (no startable): queued_ok 79 used, quiet" '! has LOW-SUPPLY'
reset; ticks 11 0; run show
chk "P7 show prints it, rc 0, one pain call" 'has "LOW-SUPPLY: 0 startable" && [ $RC = 0 ] && [ "$(lowpain)" = 1 ]'
fired() { grep -c 'alarm.fired' "$T/mlog.log"; }
run show
chk "P8 show twice: one pain call, one alarm.fired" '[ "$(lowpain)" = 1 ] && [ "$(fired)" = 1 ]'
reset; ticks 11 5; run show; run show
chk "P9 line not due: no call, no row" '[ "$(lowpain)" = 0 ] && [ "$(fired)" = 0 ]'
reset; ticks 11 0; run show
reset2() { rm -rf "$ROUTE_WORKER_TICKS"; }
reset2; ticks 11 5; run show
reset2; ticks 11 0; run show
chk "P10 cleared then due again: second call and row" '[ "$(lowpain)" = 2 ] && [ "$(fired)" = 2 ]'
reset; ticks 11 0; run; run show
chk "P11 check then show: one call" '[ "$(lowpain)" = 1 ]'
reset; ticks 11 0; printf '#!/bin/bash\nsleep 60\n' >"$T/slow"; chmod +x "$T/slow"
t0=$(date +%s); PAIN_CMD=$T/slow run show; t1=$(date +%s)
chk "P12 slow PAIN_CMD: show ends within 20 s" '[ $((t1-t0)) -lt 20 ] && [ $RC = 0 ]'
echo "passed $P, failed $F"
[ "$F" = 0 ]
