#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4523 (part of #1728): the LOW-SUPPLY line shows "free step keys N,
# split cards last hour M" (N from ALARM_FREE_KEYS_CMD here, M from the
# splits table of ROUTE_DB); "?" when a number cannot be read.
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
# shellcheck disable=SC2120,SC2034
run() { OUT=$(ALARM_NOW=$NOW python3 "$S" "$@" 2>&1); RC=$?; }
has() { grep -qF -- "$1" <<<"$OUT"; }
mkdb() {
  rm -f "$ROUTE_DB"
  python3 - "$ROUTE_DB" "$NOW" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1]); now = int(sys.argv[2])
c.execute("CREATE TABLE splits(id INTEGER PRIMARY KEY AUTOINCREMENT, key TEXT, card INTEGER,"
          " worker TEXT, started INTEGER, pid INTEGER, st INTEGER, k INTEGER, state TEXT, made INTEGER)")
c.execute("INSERT INTO splits(card,started,state,made) VALUES(1,?,'done',3)", (now - 600,))
c.execute("INSERT INTO splits(card,started,state,made) VALUES(1,?,'done',4)", (now - 1800,))
c.execute("INSERT INTO splits(card,started,state,made) VALUES(1,?,'done',9)", (now - 7200,))
c.commit()
PY
}
printf '#!/bin/bash\nprintf "dl-a\\ndl-b\\ndl-c\\n"\n' >"$T/free3"
printf '#!/bin/bash\nexit 1\n' >"$T/freebad"
chmod +x "$T/free3" "$T/freebad"
reset; ticks 11 0; mkdb
ALARM_FREE_KEYS_CMD=$T/free3 run
chk "E1 line shows free step keys 3 and split cards last hour 7 (old split left out)" 'has "free step keys 3, split cards last hour 7"'
reset; ticks 11 0; rm -f "$ROUTE_DB"
ALARM_FREE_KEYS_CMD=$T/freebad run
chk "E2 unreadable: both show ?" 'has "free step keys ?, split cards last hour ?"'
echo "passed $P, failed $F"
[ "$F" = 0 ]
