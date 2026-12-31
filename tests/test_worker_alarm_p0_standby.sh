#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# tools/worker-alarm P0-STANDBY (#4453, decision 0314): a worker in
# p0-standby over 15 min is named with its cause. S=path overrides the tool.
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/worker-alarm"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
export STATE_DIR=$T/state ROUTE_DB=$T/routes.db
export ROUTE_PROC=$T/proc WORKER_STATUS_DIR=$T/ws
export ROUTE_ENABLED=1 ROUTE_WORKERS="w5 w6"
export ALARM_ENV_FILE=$T/no-wake.env ALARM_PRS_CMD="echo []"
export ALARM_BUSY_CMD="echo" REVIEW_DIR=$T/rv ALARM_MERGED_CMD="echo []"
export ALARM_FREE_KEYS_CMD=true  # #4523: no real feed or git
export ROUTE_WORKER_TICKS=$T/ticks.jsonl ROUTE_HISTORY=$T/none
export PAIN_CMD=true MASTER_LOG_CMD=true
NOW=1000000
reset() {
  rm -rf "$STATE_DIR" "$T/proc" "$T/ws" "$REVIEW_DIR" "$ROUTE_WORKER_TICKS"
  mkdir -p "$STATE_DIR" "$T/proc" "$T/ws" "$REVIEW_DIR"
  printf '{"time": %s, "workers": {"w5": {"state": "busy"}, "w6": {"state": "p0-standby"}}}' \
    "$NOW" >"$STATE_DIR/router-heartbeat.json"
}
# ticks MIN SUB: w6 in p0-standby (sub SUB) for MIN min, a tick per min
ticks() {
  python3 - "$ROUTE_WORKER_TICKS" "$NOW" "$1" "$2" <<'PY'
import json, sys
p, now, m, sub = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
with open(p, "a") as f:
    for t in range(now - m * 60 - 240, now + 1, 60):
        pin = t >= now - m * 60
        f.write(json.dumps({"t": t, "w": "w5", "state": "busy", "why": "", "queued_ok": 5}) + "\n")
        f.write(json.dumps({"t": t, "w": "w6", "state": "p0-standby" if pin else "busy",
                            "why": "G", "sub": sub, "queued_ok": 5}) + "\n")
PY
}
run() { OUT=$(ALARM_NOW=$NOW python3 "$S" 2>&1); }
has() { grep -qF -- "$1" <<<"$OUT"; }
reset; ticks 16 none-startable; run
chk "P1 16 min: one line naming w6 and the cause" '[ "$(grep -c P0-STANDBY <<<"$OUT")" = 1 ] && has "P0-STANDBY w6 16m" && has "no startable P0 sub-card"'
reset; ticks 14 none-startable; run
chk "P2 14 min: no line" '! has P0-STANDBY'
reset; ticks 16 in-review; run
chk "P3 in-review sub names the Verify queue" 'has "P0-STANDBY w6" && has "Verify/review"'
reset; ticks 16 none-startable; python3 - "$ROUTE_WORKER_TICKS" "$NOW" <<'PY'
import json, sys
with open(sys.argv[1], "a") as f:
    f.write(json.dumps({"t": int(sys.argv[2]) - 120, "w": "w6", "state": "busy", "why": "", "queued_ok": 5}) + "\n")
PY
run
chk "P4 a busy tick 2 min ago breaks the run: no line" '! has P0-STANDBY'
reset; ticks 16 in-review; ALARM_VERIFY_CMD="echo VERIFY-BACKLOG 7" run
chk "P5 the line shows the Verify backlog from the picker" 'has "P0-STANDBY w6" && has "Verify backlog 7"'
reset; ticks 16 in-review; ALARM_VERIFY_CMD="false" run
chk "P6 picker failure: line stays, no backlog text" 'has "P0-STANDBY w6" && ! has "Verify backlog"'
reset; ticks 16 in-review; grep -v '"w": "w5"' "$ROUTE_WORKER_TICKS" >"$T/t2"; mv "$T/t2" "$ROUTE_WORKER_TICKS"; python3 - "$ROUTE_WORKER_TICKS" "$NOW" <<'PY'
import json, sys
with open(sys.argv[1], "a") as f:
    for t in range(int(sys.argv[2]) - 16 * 60, int(sys.argv[2]) + 1, 60):
        f.write(json.dumps({"t": t, "w": "w5", "state": "p0-standby", "why": "G", "sub": "in-review", "queued_ok": 5}) + "\n")
PY
: >"$T/calls"; ALARM_VERIFY_CMD="bash -c 'echo x >>$T/calls; echo VERIFY-BACKLOG 7'" run
chk "P7 two standby workers: both lines, picker called once" 'has "P0-STANDBY w5" && has "P0-STANDBY w6" && [ "$(wc -l <"$T/calls")" = 1 ]'
echo "passed $P failed $F"; [ "$F" = 0 ]
