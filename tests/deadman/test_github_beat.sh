#!/bin/bash
# github-beat (#2828): one PATCH with 'beat NAME AT' to a fake API
# (DEADMAN_GITHUB_API); no config = no call; a 403 gives the
# 'check the token' hint; a failure is one stderr line.
set -u
R=$(cd "$(dirname "$0")/../.." && pwd)
GB=$R/modules/deadman/github-beat
D=$(mktemp -d)
trap 'kill $SRV 2>/dev/null; rm -rf "$D"' EXIT
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
cat > "$D/srv.py" <<'PY'
import http.server, json, sys
log, portf = sys.argv[1], sys.argv[2]
class H(http.server.BaseHTTPRequestHandler):
    def do_PATCH(self):
        n = int(self.headers.get("Content-Length", 0))
        b = self.rfile.read(n).decode()
        with open(log, "a") as f:
            f.write(json.dumps([self.command, self.path,
                self.headers.get("Authorization"), b]) + "\n")
        code = 403 if "/comments/403" in self.path else 200
        self.send_response(code)
        self.send_header("Content-Length", "2")
        self.end_headers()
        self.wfile.write(b"{}")
    def log_message(self, *a):
        pass
s = http.server.HTTPServer(("127.0.0.1", 0), H)
open(portf, "w").write(str(s.server_address[1]))
s.serve_forever()
PY
python3 -I "$D/srv.py" "$D/log" "$D/port" & SRV=$!
for _ in $(seq 50); do [ -s "$D/port" ] && break; sleep 0.1; done
DEADMAN_GITHUB_API=http://127.0.0.1:$(cat "$D/port")
export DEADMAN_GITHUB_API
export GROUP_SELF=node-b
printf 'tok123\n' > "$D/tok"; chmod 600 "$D/tok"
run() { GROUP_GITHUB_BEAT=$1 python3 -I "$GB" 2>"$D/err"; }

# 1. no config file: exit 0, no call
run "$D/none"; rc=$?
[ $rc -eq 0 ] && [ ! -s "$D/log" ] && ok "no config: no call" \
  || bad "no config: rc=$rc log=$(cat "$D/log" 2>/dev/null)"

# 2. config: exactly one PATCH with the right body
echo "# c" > "$D/cfg"
echo "$D/tok own/repo 77" >> "$D/cfg"
t0=$(date +%s); run "$D/cfg"; rc=$?
if python3 -I - "$D/log" "$t0" <<'PY'
import json, sys, time
L = [json.loads(x) for x in open(sys.argv[1])]
assert len(L) == 1, L
m, p, a, b = L[0]
assert (m, p, a) == ("PATCH", "/repos/own/repo/issues/comments/77", "Bearer tok123"), L
top, rest = json.loads(b)["body"].split("\n", 1)
assert top == "<!-- beat:node-b -->", top
w = rest.split()
assert w[:2] == ["beat", "node-b"] and len(w) == 3, w
assert int(sys.argv[2]) <= int(w[2]) <= time.time() + 1, w
PY
then [ $rc -eq 0 ] && ok "one PATCH, marker + 'beat node-b AT'" || bad "rc=$rc"
else bad "PATCH wrong: $(cat "$D/log")"; fi

# 3. a 403: one stderr line with the token hint, exit 1
echo "$D/tok own/repo 403" > "$D/cfg403"
run "$D/cfg403"; rc=$?
[ $rc -eq 1 ] && [ "$(wc -l < "$D/err")" -eq 1 ] \
  && grep -q "check the token" "$D/err" \
  && ! grep -q tok123 "$D/err" && ok "403: token hint" \
  || bad "403: rc=$rc err=$(cat "$D/err")"

# 4. bad config line: one stderr line, exit 1, no call
: > "$D/log"; echo "$D/tok own/repo" > "$D/cfgbad"
run "$D/cfgbad"; rc=$?
[ $rc -eq 1 ] && [ "$(wc -l < "$D/err")" -eq 1 ] && [ ! -s "$D/log" ] \
  && ok "bad config: one line" || bad "bad config: rc=$rc"
# 5. #2852: two beats in a row; the checker's beats() finds the
# node in each PATCH body (the marker survives the edit)
: > "$D/log"; run "$D/cfg"; run "$D/cfg"
if python3 -I - "$D/log" "$R/modules/deadman/github" <<'PY'
import importlib.util, json, sys
sp = importlib.util.spec_from_file_location(
    "cbc", sys.argv[2] + "/check-beat-comments.py")
cbc = importlib.util.module_from_spec(sp)
sp.loader.exec_module(cbc)
L = [json.loads(x) for x in open(sys.argv[1])]
assert len(L) == 2, L
for x in L:
    c = {"body": json.loads(x[3])["body"],
         "updated_at": "2026-12-24T00:00:00Z"}
    assert "node-b" in cbc.beats([c]), c
PY
then ok "two beats: checker finds node-b in both"
else bad "two beats: marker lost: $(cat "$D/log")"; fi
exit $fail
