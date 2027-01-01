# shellcheck shell=bash
# shellcheck disable=SC2034  # RC, P, F are read by the tests that source this
# Shared setup for the tests/test_worker_alarm*.sh files
# (split from test_worker_alarm.sh, shellcheck cap, #1994).
# Source it; call finish at the end.
# Offline tests for tools/worker-alarm (#275). Heartbeat,
# routes.db, /proc and worker status are fakes in a temp dir;
# ALARM_NOW fixes the clock. S=path overrides the script
# (mutation checks).
D=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
S=${S:-"$D/tools/worker-alarm"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
ok() { echo "PASS  $1"; P=$((P+1)); }
no() { echo "FAIL  $1"; echo "      out: $OUT"; F=$((F+1)); }
chk() { if eval "$2"; then ok "$1"; else no "$1"; fi; }

export STATE_DIR=$T/state ROUTE_DB=$T/routes.db
export ROUTE_PROC=$T/proc WORKER_STATUS_DIR=$T/ws
export ROUTE_ENABLED=1 ROUTE_WORKERS=claude2
# never read the tester's real wake env file (#937)
export ALARM_ENV_FILE=$T/no-wake.env
# #1067: open PRs come from a file, never from the real gh
export ALARM_PRS_CMD="cat $T/prs.json"
# #1404: measure-worker-busy output is a fake file, never the real logs
export ALARM_BUSY_CMD="cat $T/busy.json"
# #4523: free step keys come from a fake, never the real feed or git
export ALARM_FREE_KEYS_CMD=true
# #4717: PR files and P0 card bodies are fakes: a plain, unprotected PR
# and no After: line (tests override them)
printf '#!/bin/sh\necho wiki/notes.md\n' >"$T/pr-files"; chmod +x "$T/pr-files"
printf '#!/bin/sh\ntrue\n' >"$T/p0-after"; chmod +x "$T/p0-after"
export ALARM_PR_FILES_CMD="$T/pr-files" ALARM_P0_AFTER_CMD="$T/p0-after"
: >"$T/busy.json"
echo '[]' >"$T/prs.json"
# #1489: approvals, merged PRs and router ticks are fakes too: never the
# real auto-reviews dir, a real `gh pr list --state merged` or real ticks
export REVIEW_DIR=$T/reviews0 ALARM_MERGED_CMD="echo []" ROUTE_WORKER_TICKS=$T/none
mkdir -p "$REVIEW_DIR"
mkdir -p "$STATE_DIR" "$ROUTE_PROC" "$WORKER_STATUS_DIR"
T0=1000000; NOW=$T0
run() { OUT=$(ALARM_NOW=$NOW python3 "$S" "$@" 2>&1); RC=$?; }
has() { grep -qF -- "$1" <<<"$OUT"; }
# hb STATE [CARDS] [AGE_S]: router heartbeat for claude2
hb() {
  printf '{"time": %s, "workers": {"claude2": {"state": "%s", "cards": [%s]}}}' \
    $((NOW-${3:-0})) "$1" "$2" >"$STATE_DIR/router-heartbeat.json"
}
reset() { rm -f "$STATE_DIR"/* "$ROUTE_DB"; rm -rf "${ROUTE_PROC:?}"/*; NOW=$T0; }
# sql STATEMENT...: run on routes.db (router schema)
sql() {
  python3 - "$ROUTE_DB" "$@" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1], isolation_level=None)
c.execute("CREATE TABLE IF NOT EXISTS routes(card INTEGER UNIQUE, worker TEXT,"
          " started INTEGER, pid INTEGER, state TEXT, pr TEXT, st INTEGER, miss INTEGER)")
c.execute("CREATE TABLE IF NOT EXISTS fixes(pr TEXT PRIMARY KEY, card INTEGER,"
          " n INTEGER, noted INTEGER, last INTEGER, head TEXT)")
for s in sys.argv[2:]:
    c.execute(s)
PY
}
# mkproc PID START: fake /proc/PID/stat (start time = field 22)
mkproc() {
  mkdir -p "$ROUTE_PROC/$1"
  printf '%s (a) b) S 1 1 1 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 %s\n' \
    "$1" "$2" >"$ROUTE_PROC/$1/stat"
}
step() { printf '{"time": %s}' "$1" >"$WORKER_STATUS_DIR/claude2.json"; }
# #1994: pain() always calls PAIN_CMD; a fake keeps the tests
# off the real pain hub (env -i calls pass it on too).
export PAIN_CMD=/bin/true
iso() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%SZ; }
# hbq STATE CARDS: heartbeat with queued_ok list
hbq() { printf '{"time": %s, "workers": {"claude2": {"state": "%s"}}, "queued_ok": [%s]}' \
  "$NOW" "$1" "$2" >"$STATE_DIR/router-heartbeat.json"; }
finish() { echo "passed $P, failed $F"; [ "$F" = 0 ]; }
