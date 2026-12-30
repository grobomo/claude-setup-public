#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test for tools/journal-flag-waits (#4378): a new worker FLAG journals one
# manager_wait {"item": "flag-N"}, the answer one manager_done with the same
# item, a run with no change writes nothing, a refused row is retried.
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
  ROUTE_FLAGS="$T/flags" "$D/tools/journal-flag-waits" >/dev/null 2>&1; }
n() { [ -e "$T/posted" ] && wc -l <"$T/posted" || echo 0; }
has() { python3 -I -c 'import json,sys
r=[json.loads(l) for l in open(sys.argv[1])]
sys.exit(0 if {"task":"phase5-events","type":sys.argv[2],"body":{"item":sys.argv[3]}} in r else 1)' "$T/posted" "$1" "$2"; }
chk "(a) no flag log: nothing written" "run && [ \$(n) = 0 ]"
echo '{"t":1,"card":7,"kind":"flag","text":"stuck"}' >"$T/flags"
echo '{"t":1,"card":8,"kind":"done","text":"x"}' >>"$T/flags"
chk "(b) new flag: one manager_wait flag-7" \
  "run && [ \$(n) = 1 ] && has manager_wait flag-7"
chk "(c) second run, no change: nothing" "run && [ \$(n) = 1 ]"
echo '{"t":2,"card":7,"kind":"answer","text":"answered"}' >>"$T/flags"
chk "(d) answered: one manager_done flag-7" \
  "run && [ \$(n) = 2 ] && has manager_done flag-7"
chk "(e) run after answer, no change: nothing" "run && [ \$(n) = 2 ]"
echo '{"t":3,"card":9,"kind":"flag","text":"again"}' >>"$T/flags"
touch "$T/down"
chk "(f) hub refuses: exit 1, nothing kept" "! run && [ \$(n) = 2 ]"
rm -f "$T/down"
chk "(g) hub back: the wait is sent then" \
  "run && [ \$(n) = 3 ] && has manager_wait flag-9"
echo "passed $P, failed $F"
[ "$F" = 0 ]
