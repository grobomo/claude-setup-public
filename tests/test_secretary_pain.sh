#!/bin/bash
# tools/secretary raises pain (#1989): a stale since-mark in `next`
# (rca-0001 cursor_stuck) and a locked db (rca-0010 store_locked) each
# call PAIN_CMD once, matching tests/pain/rca-signals.json; a fresh
# mark raises nothing. S=path overrides the tool (mutations).
# shellcheck disable=SC2016,SC2034  # eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/secretary"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      pain: $(cat "$T/pain.log")"; F=$((F+1)); fi; }
printf '#!/usr/bin/python3 -I\nimport json,sys\nopen(sys.argv[0]+".log","a").write(json.dumps(sys.argv[1:])+"\\n")\n' >"$T/pain"
printf '#!/bin/bash\necho "{}"\n' >"$T/gh"
chmod +x "$T/pain" "$T/gh"
export CLAUDE_AGENT=claude GH=$T/gh REPO=o/r BOARD_CMD='' LINK_REPO='' \
  PAIN_CMD="$T/pain" SECRETARY_DB="$T/s.db" CUTOVER_STATE="$T/st"
sql() { python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(sys.argv[1]); c.execute(sys.argv[2]); c.commit()' "$SECRETARY_DB" "$1"; }
cmp() { python3 -I - "$D" "$T/pain.log" "$1" <<'P'
import json, sys
d, log, rca = sys.argv[1:4]
sys.path.insert(0, d + "/modules/pain")
import fingerprint
sig = json.load(open(d + "/tests/pain/rca-signals.json"))["rcas"][rca]["signal"]
calls = [json.loads(l) for l in open(log) if l.strip()]
if len(calls) != 1:
    sys.exit("calls: %d" % len(calls))
a = calls[0]
o = {a[i][2:]: a[i + 1] for i in range(0, len(a) - 1, 2)}
want = fingerprint.fingerprint(sig["source"], sig["kind"], sig["subject"])
got = fingerprint.fingerprint(o.get("source"), o.get("kind"), o.get("subject"))
ok = (o.get("kind") == sig["kind"] and o.get("source") == sig["source"]
      and got == want and o.get("severity") == str(sig["severity"]))
sys.exit(0 if ok else "mismatch: %r" % o)
P
}
python3 -I "$S" status >/dev/null 2>&1   # creates the db
: >"$T/pain.log"
sql "INSERT OR REPLACE INTO meta VALUES('since:o/r', strftime('%Y-%m-%dT%H:%M:%SZ','now'))"
python3 -I "$S" next >/dev/null 2>&1
chk "fresh mark: no pain call" '[ ! -s "$T/pain.log" ]'
sql "UPDATE meta SET v='2020-01-01T00:00:00Z' WHERE k='since:o/r'"
python3 -I "$S" next >/dev/null 2>&1
chk "stale mark: one call matching rca 0001" 'cmp 0001'
# Lock the db from another connection; the call must fail and raise.
# WAL (#3268) lets readers past BEGIN EXCLUSIVE, so hold the file in
# locking_mode=EXCLUSIVE after a write: that blocks readers too.
: >"$T/pain.log"
python3 -I -c 'import sqlite3,sys,time
c=sqlite3.connect(sys.argv[1],isolation_level=None)
c.execute("PRAGMA locking_mode=EXCLUSIVE"); c.execute("BEGIN EXCLUSIVE")
c.execute("INSERT OR REPLACE INTO meta VALUES(\x27lock\x27,\x27x\x27)"); open(sys.argv[2],"w").close(); time.sleep(12)' "$SECRETARY_DB" "$T/held" &
H=$!
while [ ! -e "$T/held" ]; do sleep 0.1; done
SECRETARY_DB_TIMEOUT=2 python3 -I "$S" status >/dev/null 2>&1; rc=$?
kill $H 2>/dev/null; wait $H 2>/dev/null
chk "locked db: call still fails" '[ $rc -ne 0 ]'
chk "locked db: one call matching rca 0010" 'cmp 0010'
echo "$P passed, $F failed"; [ "$F" = 0 ]
