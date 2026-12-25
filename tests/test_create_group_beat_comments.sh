#!/bin/bash
# create-group-beat-comments (#2838): against a fake GitHub API
# (GITHUB_API_URL): two nodes = two POSTs, a second run = none, one
# existing marker is reported not duplicated, a title finds or creates
# the issue, a 403 gives the token hint, the token is never printed.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$R/tools/create-group-beat-comments
D=$(mktemp -d)
trap 'kill $SRV 2>/dev/null; rm -rf "$D"' EXIT
fail=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fail=1; }
cat > "$D/srv.py" <<'PY'
import http.server, json, sys
log, portf = sys.argv[1], sys.argv[2]
comments = {5: [{"id": 900, "body": "<!-- beat:old -->\nx"}]}
issues = [{"number": 3, "title": "a pr", "pull_request": {}},
          {"number": 5, "title": "group watch beats"}]
nid = [1000]
class H(http.server.BaseHTTPRequestHandler):
    def reply(self, code, obj):
        b = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Length", str(len(b)))
        self.end_headers()
        self.wfile.write(b)
    def note(self, body=""):
        with open(log, "a") as f:
            f.write("%s %s\n" % (self.command, self.path.split("?")[0]))
    def do_GET(self):
        p = self.path.split("?")[0]
        if "/403/" in p:
            return self.reply(403, {})
        if p.endswith("/issues"):
            return self.reply(200, issues)
        n = int(p.split("/")[-2])
        self.reply(200, comments.get(n, []))
    def do_POST(self):
        b = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        self.note()
        p = self.path.split("?")[0]
        if p.endswith("/issues"):
            issues.append({"number": 8, "title": b["title"]})
            return self.reply(201, {"number": 8})
        n = int(p.split("/")[-2])
        nid[0] += 1
        comments.setdefault(n, []).append({"id": nid[0], "body": b["body"]})
        self.reply(201, {"id": nid[0]})
    def log_message(self, *a):
        pass
s = http.server.HTTPServer(("127.0.0.1", 0), H)
open(portf, "w").write(str(s.server_address[1]))
s.serve_forever()
PY
python3 -I "$D/srv.py" "$D/log" "$D/port" & SRV=$!
for _ in $(seq 50); do [ -s "$D/port" ] && break; sleep 0.1; done
GITHUB_API_URL=http://127.0.0.1:$(cat "$D/port")
export GITHUB_API_URL
printf 'sekret123\n' > "$D/tok"; chmod 600 "$D/tok"
run() { python3 -I "$T" "$D/tok" "$@" >"$D/out" 2>"$D/err"; }
posts() { grep -c '^POST' "$D/log" 2>/dev/null; }

: > "$D/log"
run own/repo 5 node-a node-b; rc=$?
[ $rc -eq 0 ] && [ "$(posts)" -eq 2 ] \
  && [ "$(cat "$D/out")" = "$(printf 'node-a 1001\nnode-b 1002')" ] \
  && ok "two nodes: two POSTs, NAME ID lines" || bad "two nodes rc=$rc $(cat "$D/log" "$D/out" "$D/err")"

: > "$D/log"
run own/repo 5 node-a node-b; rc=$?
[ $rc -eq 0 ] && [ "$(posts)" -eq 0 ] \
  && [ "$(cat "$D/out")" = "$(printf 'node-a 1001\nnode-b 1002')" ] \
  && ok "second run: no POST, same ids" || bad "second run rc=$rc $(cat "$D/log" "$D/out")"

: > "$D/log"
run own/repo 5 old node-c; rc=$?
[ $rc -eq 0 ] && [ "$(posts)" -eq 1 ] && head -1 "$D/out" | grep -qx 'old 900' \
  && ok "existing marker reported, only the new node posted" || bad "mixed rc=$rc $(cat "$D/out")"

: > "$D/log"
run own/repo "group watch beats" node-a; rc=$?
[ $rc -eq 0 ] && [ "$(posts)" -eq 0 ] && grep -qx 'node-a 1001' "$D/out" \
  && ok "title finds the issue (a pull request is skipped)" || bad "title rc=$rc $(cat "$D/out" "$D/err")"

: > "$D/log"
run own/repo "brand new" node-a; rc=$?
[ $rc -eq 0 ] && head -1 "$D/log" | grep -q '^POST /repos/own/repo/issues$' \
  && [ "$(posts)" -eq 2 ] && ok "unknown title creates the issue and the comment" \
  || bad "new title rc=$rc $(cat "$D/log" "$D/err")"

run 403/x 5 node-a; rc=$?
[ $rc -eq 1 ] && [ "$(wc -l < "$D/err")" -eq 1 ] && grep -q "check the token" "$D/err" \
  && ok "403: token hint" || bad "403 rc=$rc $(cat "$D/err")"

run own/repo 5 'Bad Name'; rc=$?
[ $rc -eq 1 ] && ok "bad node name refused" || bad "bad name rc=$rc"

chmod 644 "$D/tok"; run own/repo 5 node-a; rc=$?
[ $rc -eq 1 ] && ok "loose token file refused" || bad "loose token rc=$rc"
chmod 600 "$D/tok"

if grep -rq sekret123 "$D/out" "$D/err"; then bad "token printed"; else ok "token never printed"; fi
exit $fail
