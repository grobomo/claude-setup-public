#!/bin/bash
# Tests for the polite web reader against local test servers (no internet).
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd); W=${1:-$D/web}
T=$(mktemp -d)
cat > "$T/srv.py" <<'PY'
import http.server, os, sys
hits = sys.argv[2]
portfile = sys.argv[3]
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        open(hits, "a").write(self.path + "\n")
        if self.path == "/robots.txt":
            b, c = b"User-agent: *\nDisallow: /private\nCrawl-delay: 2\n", 200
        elif self.path == "/page":
            b, c = b"<html><head><title>t</title><script>var x=1;</script></head><body><h1>Hello</h1><p>World &amp; more</p></body></html>", 200
        elif self.path == "/busy":
            b, c = b"slow down", 429
        else:
            b, c = b"nope", 404
        self.send_response(c); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
srv = http.server.HTTPServer(("127.0.0.1", 0), H)  # port 0: the OS picks a free port
open(portfile + ".tmp", "w").write(str(srv.server_address[1]))
os.rename(portfile + ".tmp", portfile)  # appears only once complete
srv.serve_forever()
PY
python3 "$T/srv.py" 0 "$T/hits1" "$T/port1" & S1=$!
python3 "$T/srv.py" 0 "$T/hits2" "$T/port2" & S2=$!
trap 'kill $S1 $S2 2>/dev/null; rm -rf "$T"' EXIT INT TERM
for i in $(seq 50); do [ -s "$T/port1" ] && [ -s "$T/port2" ] && break; sleep 0.1; done
if ! [ -s "$T/port1" ] || ! [ -s "$T/port2" ]; then echo "FAIL  stand-in servers did not start within 5 s"; exit 1; fi
P1=$(cat "$T/port1"); P2=$(cat "$T/port2")
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
export WEB_CACHE=$T/cache WEB_MIN_GAP=0
B1=http://127.0.0.1:$P1; B2=http://127.0.0.1:$P2
h() { awk -v p="$2" '$0 == p {n++} END {print n+0}' "$T/hits$1" 2>/dev/null; }  # grep -c || echo prints 0 twice
out=$(python3 -I "$W" get "$B1/page" 2>&1); rc=$?
check "1 page as text: no script, entities decoded" '[ $rc -eq 0 ] && [[ "$out" == *"Hello"*"World & more"* ]] && [[ "$out" != *"var x"* ]]'
check "2 robots.txt read first" '[ "$(head -1 $T/hits1)" = /robots.txt ]'
out=$(python3 -I "$W" get "$B1/page" 2>&1)
check "3 same URL again: cache, no request" '[ "$(h 1 /page)" = 1 ] && [[ "$out" == *"Hello"* ]]'
out=$(python3 -I "$W" get "$B1/private/x" 2>&1); rc=$?
check "4 disallowed by robots.txt: exit 4, never requested" '[ $rc -eq 4 ] && [ "$(h 1 /private/x)" = 0 ]'
t0=$(date +%s); python3 -I "$W" get "$B1/other" >/dev/null 2>&1; t1=$(date +%s)
check "5 crawl-delay 2 s honoured between requests to a host" '[ $((t1 - t0)) -ge 1 ]'
out=$(python3 -I "$W" get "$B2/busy" 2>&1); rc=$?
check "6 HTTP 429: exit 3, host blocked" '[ $rc -eq 3 ] && [ -f $WEB_CACHE/BLOCKED-127.0.0.1_$P2 ] && [[ "$out" == *STOPPED* ]]'
n=$(wc -l < "$T/hits2")
out=$(python3 -I "$W" get "$B2/page" 2>&1); rc=$?
check "7 blocked host: refused, no request sent" '[ $rc -eq 3 ] && [ "$(wc -l < $T/hits2)" = "$n" ]'
out=$(python3 -I "$W" get "$B1/page" 2>&1); rc=$?
check "8 other host unaffected by the block" '[ $rc -eq 0 ]'
out=$(python3 -I "$W" get "file:///etc/passwd" 2>&1); rc=$?
check "9 non-http URL refused" '[ $rc -eq 2 ] && [[ "$out" != *root:* ]]'
out=$(python3 -I "$W" status 2>&1)
check "10 status lists the blocked host" '[[ "$out" == *"blocked hosts: 127.0.0.1_$P2"* ]]'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
