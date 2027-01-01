#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test for tools/journal-secretary-waits (#4579): a new open secretary item
# journals one manager_wait {"item": "sec-ID"}, closing it one manager_done with
# the same item, a run with no change writes nothing, a refused row is retried.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
# fake hub: POST /journal on a unix socket, 201 and one line per entry
cat >"$T/hub.py" <<'PY'
import http.server, os, socketserver, sys
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(s):
        b = s.rfile.read(int(s.headers["Content-Length"]))
        ok = not os.path.exists(sys.argv[3])
        if ok:
            with open(sys.argv[2], "ab") as f:
                f.write(b + b"\n")
        s.send_response(201 if ok else 503); s.end_headers()
    def log_message(s, *a): pass
    def address_string(s): return "x"
class S(socketserver.ThreadingMixIn, socketserver.UnixStreamServer): pass
S(sys.argv[1], H).serve_forever()
PY
python3 -I "$T/hub.py" "$T/sock" "$T/posted" "$T/down" & HP=$!
trap 'kill $HP 2>/dev/null; rm -rf "$T"' EXIT
for _ in $(seq 50); do [ -S "$T/sock" ] && break; sleep 0.1; done
run() { env HUB_SOCKET="$T/sock" HUB_AGENT_TOKEN=t STATE_DIR="$T/st" \
  SECRETARY_DB="$T/sec.db" "$D/tools/journal-secretary-waits" >/dev/null 2>&1; }
n() { [ -e "$T/posted" ] && wc -l <"$T/posted" || echo 0; }
has() { python3 -I -c 'import json,sys
r=[json.loads(l) for l in open(sys.argv[1])]
sys.exit(0 if {"task":"phase5-events","type":sys.argv[2],"body":{"item":sys.argv[3]}} in r else 1)' "$T/posted" "$1" "$2"; }
sq() { python3 -I -c 'import sqlite3,sys
c=sqlite3.connect(sys.argv[1]); c.execute(sys.argv[2], sys.argv[3:]); c.commit()' "$T/sec.db" "$@"; }
sq "CREATE TABLE items(id INTEGER PRIMARY KEY, status TEXT DEFAULT 'waiting', due TEXT)"
chk "(a) empty queue: nothing written" "run && [ \$(n) = 0 ]"
sq "INSERT INTO items(id) VALUES(7)"
sq "INSERT INTO items(id,status) VALUES(8,'done')"
chk "(b) new item: one manager_wait sec-7" \
  "run && [ \$(n) = 1 ] && has manager_wait sec-7"
chk "(c) second run, no change: nothing" "run && [ \$(n) = 1 ]"
sq "UPDATE items SET status='given' WHERE id=7"
chk "(c2) waiting -> given: still open, nothing" "run && [ \$(n) = 1 ]"
sq "UPDATE items SET status='done' WHERE id=7"
chk "(d) done: one manager_done sec-7" \
  "run && [ \$(n) = 2 ] && has manager_done sec-7"
chk "(e) run after done, no change: nothing" "run && [ \$(n) = 2 ]"
sq "INSERT INTO items(id) VALUES(9)"
touch "$T/down"
chk "(f) hub refuses: exit 1, nothing kept" "! run && [ \$(n) = 2 ]"
rm -f "$T/down"
chk "(g) hub back: the wait is sent then" \
  "run && [ \$(n) = 3 ] && has manager_wait sec-9"
sq "UPDATE items SET status='deferred' WHERE id=9"
chk "(h) deferred: manager_done sec-9" "run && [ \$(n) = 4 ] && has manager_done sec-9"
sq "INSERT INTO items(id,due) VALUES(10,'2999-01-01T00:00:00Z')"
chk "(i) reminder not yet due: nothing" "run && [ \$(n) = 4 ]"
sq "INSERT INTO items(id) VALUES(11)"
run; mv "$T/sec.db" "$T/sec.db.bak"; echo junk >"$T/sec.db"
chk "(j) unreadable DB: exit 0, no mass manager_done" "run && [ \$(n) = 5 ]"
echo "passed $P, failed $F"
[ "$F" = 0 ]
