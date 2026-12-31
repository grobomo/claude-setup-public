#!/bin/bash
# tools/worker-alarm raises pain (#1988): a printed OLD PR,
# STUCK PR or ALL IDLE line calls PAIN_CMD once with the kind,
# source, severity and fingerprint of modules/pain/rcas.d
# 0029, 0027, 0021; a quiet tick raises nothing.
# S=path overrides the tool (mutations).
# shellcheck disable=SC2016  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/worker-alarm"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: $OUT"; echo "      pain: $(cat "$T/pain.log")"; F=$((F+1)); fi; }
export STATE_DIR=$T/state ROUTE_DB=$T/routes.db
export ROUTE_PROC=$T/proc WORKER_STATUS_DIR=$T/ws
export ROUTE_ENABLED=1 ROUTE_WORKERS=claude2
export ALARM_ENV_FILE=$T/no-wake.env ALARM_PRS_CMD="cat $T/prs.json"
export ALARM_BUSY_CMD="cat $T/busy.json" REVIEW_DIR=$T/rv
export ALARM_FREE_KEYS_CMD=true  # #4523: no real feed or git
export ALARM_MERGED_CMD="echo []" ROUTE_WORKER_TICKS=$T/none
export ALARM_MIN=0 ALARM_ALLIDLE_MIN=0 PAIN_CMD=$T/pain
NOW=1000000
# Fake pain-raise: one JSON line of its argv per call.
printf '#!/usr/bin/python3 -I\nimport json,sys\nopen(sys.argv[0]+".log","a").write(json.dumps(sys.argv[1:])+"\\n")\n' >"$T/pain"
chmod +x "$T/pain"
reset() {
  rm -rf "$STATE_DIR" "$ROUTE_DB" "$T/proc" "$T/ws" "$REVIEW_DIR"
  mkdir -p "$STATE_DIR" "$T/proc" "$T/ws" "$REVIEW_DIR"
  : >"$T/busy.json"; echo '[]' >"$T/prs.json"; : >"$T/pain.log"
}
hb() { printf '{"time": %s, "workers": {"claude2": {"state": "%s"}}, "queued_ok": [%s]}' \
  "$NOW" "$1" "$2" >"$STATE_DIR/router-heartbeat.json"; }
sql() {
  python3 - "$ROUTE_DB" "$@" <<'PY'
import sqlite3, sys
c = sqlite3.connect(sys.argv[1], isolation_level=None)
c.execute("CREATE TABLE routes(card INTEGER UNIQUE, worker TEXT,"
          " started INTEGER, pid INTEGER, state TEXT, pr TEXT, st INTEGER, miss INTEGER)")
c.execute("CREATE TABLE fixes(pr TEXT PRIMARY KEY, card INTEGER,"
          " n INTEGER, noted INTEGER, last INTEGER, head TEXT)")
for s in sys.argv[2:]:
    c.execute(s)
PY
}
run() { OUT=$(ALARM_NOW=$NOW python3 "$S" 2>&1); }
# cmp RCA KEY: exactly one call, matching the catalog signal and KEY.
cmp() { python3 -I - "$D" "$T/pain.log" "$1" "$2" <<'P'
import json, sys
d, log, n, key = sys.argv[1:5]
sys.path.insert(0, d + "/modules/pain")
import fingerprint
sig = json.load(open(d + "/modules/pain/rcas.d/" + n + ".json"))["signal"]
calls = [json.loads(l) for l in open(log) if l.strip()]
if len(calls) != 1:
    sys.exit("calls: %d" % len(calls))
a = calls[0]
o = {a[i][2:]: a[i + 1] for i in range(0, len(a) - 1, 2)}
want = fingerprint.fingerprint(sig["source"], sig["kind"], sig["subject"])
got = fingerprint.fingerprint(o.get("source"), o.get("kind"), o.get("subject"))
ok = (o.get("kind") == sig["kind"] and o.get("source") == sig["source"]
      and got == want and o.get("severity") == str(sig["severity"])
      and o.get("key") == key)
sys.exit(0 if ok else "mismatch: %r" % o)
P
}
reset; hb busy ""
printf '[{"number":812,"headRefName":"claude2/77-x","headRefOid":"ab12","createdAt":"1970-01-01T00:00:00Z"}]' >"$T/prs.json"
run
chk "OLD PR: one pain call matching rca 0029" 'cmp 0029 oldpr-812'
reset; hb busy ""
sql "INSERT INTO routes VALUES(9,'claude2',$NOW,0,'review','17',0,0)" \
    "INSERT INTO fixes VALUES('17',9,2,1,0,'')"
run
chk "STUCK PR: one pain call matching rca 0027" 'cmp 0027 stuck-pr-17'
reset; hb idle "5,6"; run
chk "ALL IDLE: one pain call matching rca 0021" 'cmp 0021 idle-allidle-1970-01-12'
reset; hb busy ""; run
chk "quiet tick: no pain call" '[ -z "$OUT" ] && [ ! -s "$T/pain.log" ]'
reset; hb idle "5,6"; PAIN_CMD=$T/missing run
chk "failing PAIN_CMD: alarm line still printed" 'grep -q "ALL IDLE" <<<"$OUT"'
# #1994: no PAIN_CMD, test clock set: the default sibling pain-raise
# is still called (no test-only early return in pain()).
reset; hb idle "5,6"; mkdir -p "$T/tool"; cp "$S" "$T/tool/worker-alarm"; cp "$(dirname "$S")/ci_state.py" "$T/tool/"
cp "$T/pain" "$T/tool/pain-raise"; : >"$T/tool/pain-raise.log"
OUT=$(env -u PAIN_CMD ALARM_NOW=$NOW python3 "$T/tool/worker-alarm" 2>&1)
chk "no PAIN_CMD: default pain-raise called (#1994)" 'grep -q idle "$T/tool/pain-raise.log"'
echo "$P passed, $F failed"; [ "$F" = 0 ]
