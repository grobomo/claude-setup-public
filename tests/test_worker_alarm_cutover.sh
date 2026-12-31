#!/bin/bash
# #1957: worker-alarm skips router files once builds is cut over.
# Split from test_worker_alarm.sh (shellcheck size limit, #1048).
# S=path overrides the script (mutation checks).
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/worker-alarm"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); fi; }
export STATE_DIR=$T/state ROUTE_DB=$T/routes.db CUTOVER_STATE=$T/cut
export ROUTE_PROC=$T/proc WORKER_STATUS_DIR=$T/ws ROUTE_ENABLED=1 ROUTE_WORKERS=claude2
export ALARM_ENV_FILE=$T/no-wake.env ALARM_PRS_CMD="cat $T/prs.json"
export ALARM_BUSY_CMD="cat $T/busy.json" REVIEW_DIR=$T/rev ALARM_MERGED_CMD="echo []"
export ALARM_FREE_KEYS_CMD=true  # #4523: no real feed or git
export ROUTE_WORKER_TICKS=$T/none
mkdir -p "$STATE_DIR" "$ROUTE_PROC" "$WORKER_STATUS_DIR" "$REVIEW_DIR"
echo '[]' >"$T/prs.json"; : >"$T/busy.json"
NOW=1000000
run() { OUT=$(ALARM_NOW=$NOW python3 "$S" 2>&1); }
has() { grep -qF -- "$1" <<<"$OUT"; }
stale() { # stale heartbeat (60 min) and a running row; fresh seen-state
  rm -f "$STATE_DIR"/* "$ROUTE_DB"
  printf '{"time": %s, "workers": {"claude2": {"state": "idle", "cards": []}}}' \
    $((NOW-3600)) >"$STATE_DIR/router-heartbeat.json"
  python3 - "$ROUTE_DB" "$NOW" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1])
c.execute("CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT, started INTEGER,"
          " pid INTEGER, state TEXT, pr TEXT, st INTEGER, miss INTEGER)")
c.execute("CREATE TABLE fixes(pr TEXT PRIMARY KEY, card INTEGER, n INTEGER,"
          " noted INTEGER, last INTEGER, head TEXT)")
c.execute("INSERT INTO routes VALUES(9,'claude2',?,4242,'running','',1,0)", (int(sys.argv[2]) - 3000,))
c.commit()
PY
}
stale; run
chk "C1 builds old, stale heartbeat: ROUTER DEAD" 'has "ROUTER DEAD"'
stale; mkdir -p "$CUTOVER_STATE/cutover"; echo new >"$CUTOVER_STATE/cutover/builds"; run
chk "C2 builds new, stale heartbeat + row: no router alarm" '! has "ROUTER DEAD" && ! has CRASHED && ! has HUNG'
echo "passed $P, failed $F"
[ "$F" = 0 ]
