#!/bin/bash
# Tests for tools/run-release-audit (#1298): a clean tree passes,
# a seeded tree reports every planted fault.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'kill $SP 2>/dev/null; rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
has() { if grep -q -- "$3" <<<"$2"; then ok "$1"; else no "$1"; fi; }
A=$D/tools/run-release-audit
export AUDIT_LINK_PAUSE=0

mk() { # DIR: a small clean git tree
  mkdir -p "$1/wiki/inventory" "$1/tools" "$1/modules/m"
  echo "# Index" > "$1/wiki/README.md"
  echo "# Mod" > "$1/modules/m/README.md"
  printf '| C | V | S | Ver | H | U | R |\n|---|---|---|---|---|---|---|\n| foo | 1.0 | PyPI | x | x | x | x |\n' \
    > "$1/wiki/inventory/dependencies.md"
  printf '#!/bin/bash\n# Usage: tools/good\necho hi\n' > "$1/tools/good"
  chmod +x "$1/tools/good"
  echo "see tools/good" > "$1/wiki/notes.md"
  echo "[notes](notes.md)" >> "$1/wiki/README.md"
  echo "[deps](inventory/dependencies.md)" >> "$1/wiki/README.md"
  git -C "$1" init -q
  git -C "$1" add -A
  git -C "$1" -c user.name=t -c user.email=t@example.com commit -qm init
}

# fake OSV server and link server on a free port
cat > "$T/srv.py" <<'PY'
import http.server, json, sys
class H(http.server.BaseHTTPRequestHandler):
    def do_HEAD(s):
        s.send_response(404 if "dead" in s.path else 200); s.end_headers()
    def do_POST(s):
        n = int(s.headers["Content-Length"]); b = json.loads(s.rfile.read(n))
        v = [{"id": "FAKE-1", "database_specific": {"severity": "HIGH"}}] \
            if b["package"]["name"] == "badpkg" else []
        s.send_response(200); s.end_headers()
        s.wfile.write(json.dumps({"vulns": v}).encode())
    def log_message(*a): pass
http.server.HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
PY
PORT=$((20000 + RANDOM % 20000))
python3 -I "$T/srv.py" $PORT & SP=$!
sleep 1
export OSV_URL=http://127.0.0.1:$PORT/v1/query

mk "$T/clean"
out=$(python3 -I "$A" --root "$T/clean" v1.0.0 2>&1); rc=$?
[ $rc -eq 0 ] && ok "clean tree exits 0" || { no "clean tree exits 0 ($out)"; }
echo "$out" | grep -E '^FAIL' && no "clean tree has no FAIL" || ok "clean tree has no FAIL"
[ -f "$T/clean/wiki/releases/v1.0.0-audit.md" ] && ok "report written" || no "report written"

mk "$T/bad"
B=$T/bad
KEYL="-----BEGIN RSA PRIVATE"; printf '%s KEY-----\nabc\n' "$KEYL" > "$B/secret.txt"
git -C "$B" add -A; git -C "$B" -c user.name=t -c user.email=t@example.com commit -qm k
git -C "$B" rm -q -f secret.txt
git -C "$B" -c user.name=t -c user.email=t@example.com commit -qm rm
echo "[dead](http://127.0.0.1:$PORT/dead)" >> "$B/wiki/notes.md"
printf '#!/bin/bash\necho nohelp\n' > "$B/tools/nohdr"; chmod +x "$B/tools/nohdr"
mkdir -p "$B/modules/nomod"; echo x > "$B/modules/nomod/f"
echo "path \`tools/gone\`" >> "$B/wiki/notes.md"
printf '| badpkg | 2.0 | PyPI | x | x | x | x |\n' >> "$B/wiki/inventory/dependencies.md"
echo "foo.service disabled" > "$T/units"; echo "uses foo.service" >> "$B/wiki/notes.md"
git -C "$B" add -A
export AUDIT_UNIT_LIST=$T/units
out=$(python3 -I "$A" --root "$B" v2.0.0 2>&1); rc=$?
[ $rc -eq 1 ] && ok "seeded tree exits 1" || no "seeded tree exits 1 ($rc)"
has "history secret" "$out" "^FAIL.*history-secrets"
has "dead link" "$out" "^FAIL.*external-links.*dead"
has "HIGH vuln" "$out" "^FAIL.*high-vulns.*FAKE-1"
has "tool without header" "$out" "^FAIL.*tool-usage-headers.*nohdr"
has "module without README" "$out" "^FAIL.*module-readmes.*nomod"
has "stale doc path" "$out" "^FAIL.*stale-doc-paths.*tools/gone"
has "disabled unit" "$out" "^FAIL.*disabled-units.*foo.service"
has "tool unreferenced" "$out" "^FAIL.*unreferenced-tools.*nohdr"
has "report has fail row" "$(cat "$B/wiki/releases/v2.0.0-audit.md")" "| history-secrets | fail"

out=$(python3 -I "$A" --fast --root "$B" v2.0.1 2>&1)
has "fast runs blockers" "$out" "high-vulns"
echo "$out" | grep -q external-links && no "fast skips links" || ok "fast skips links"

printf 'history-secrets: test key, reviewed\nhigh-vulns: test\n' > "$B/wiki/releases/audit-waivers.txt"
out=$(python3 -I "$A" --fast --root "$B" v2.0.2 2>&1); rc=$?
has "blocker waiver ignored" "$out" "^FAIL.*history-secrets.*waiver ignored: blocker"
[ $rc -eq 1 ] && ok "waived blockers still exit 1" || no "waived blockers still exit 1 ($rc)"
has "report keeps fail row" "$(cat "$B/wiki/releases/v2.0.2-audit.md")" "| history-secrets | fail | waiver ignored"
printf 'stale-doc-paths: known\n' > "$B/wiki/releases/audit-waivers.txt"
out=$(python3 -I "$A" --no-network --root "$B" v2.0.4 2>&1)
has "non-blocker waived" "$out" "^WAIVED.*stale-doc-paths.*known"
DEADPORT=$(python3 -I -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')
out=$(OSV_URL=http://127.0.0.1:$DEADPORT/v1/query python3 -I "$A" --fast --root "$B" v2.0.3 2>&1)
has "OSV down: high-vulns skip" "$out" "^SKIP.*high-vulns.*NOT checked"
echo "$out" | grep -E '^PASS.*high-vulns' && no "OSV down is not pass" || ok "OSV down is not pass"
python3 -I "$A" bogus >/dev/null 2>&1; [ $? -eq 2 ] && ok "bad version exit 2" || no "bad version exit 2"

echo "passed $pass failed $fail"
[ $fail -eq 0 ]
