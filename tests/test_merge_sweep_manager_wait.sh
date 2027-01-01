#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# #4655: the merge sweep journals one manager_wait {"item":"pr-N"} when it
# refuses a PR as protected path, one manager_done when it merges/closes,
# and nothing on a run with no change.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/rv" "$T/st"
cat >"$T/hub.py" <<'PY'
import http.server, socketserver, sys
class H(http.server.BaseHTTPRequestHandler):
    def do_POST(s):
        b = s.rfile.read(int(s.headers["Content-Length"]))
        with open(sys.argv[2], "ab") as f:
            f.write(b + b"\n")
        s.send_response(201); s.end_headers()
    def log_message(s, *a): pass
    def address_string(s): return "x"
class S(socketserver.ThreadingMixIn, socketserver.UnixStreamServer): pass
S(sys.argv[1], H).serve_forever()
PY
python3 -I "$T/hub.py" "$T/sock" "$T/posted" & HP=$!
trap 'kill $HP 2>/dev/null; rm -rf "$T"' EXIT
for _ in $(seq 50); do [ -S "$T/sock" ] && break; sleep 0.1; done
HA=a$(printf '%039d' 0)
mklist() { python3 - "$T/list.json" "$1" <<'PY'
import json, sys
l = [] if sys.argv[2] == "none" else [{"number": 7, "headRefName": "claude2/7-x",
  "headRefOid": sys.argv[2], "title": "x (part of #12)", "isDraft": False,
  "mergeStateStatus": "CLEAN", "mergeable": "MERGEABLE", "body": "b",
  "statusCheckRollup": [{"status": "COMPLETED", "conclusion": "SUCCESS"}]}]
json.dump(l, open(sys.argv[1], "w"))
PY
}
cat >"$T/bin/gh" <<G
#!/bin/sh
case "\$1 \$2" in "pr list") cat "$T/list.json" ;; "api --method") echo 0 ;; *) echo '[]' ;; esac
G
printf '#!/bin/sh\necho "[]"\n' >"$T/bin/route"
printf '#!/bin/sh\necho "[]"\n' >"$T/bin/board"
printf '#!/bin/sh\nexit 0\n' >"$T/bin/sec"
cat >"$T/bin/merge" <<G
#!/bin/sh
[ -e $T/ok ] && exit 0
[ -e $T/nmr ] && { echo "not merged: self-review: needs-main-review (see /x)"; exit 1; }
[ -e $T/red ] && { echo "not merged: CI red"; exit 1; }
echo "not merged: protected path tools/x"; exit 1
G
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH GH=$T/bin/gh BOARD=$T/bin/board
export ROUTE_PRS_CMD=$T/bin/route SELF_MERGE_CMD=$T/bin/merge SECRETARY=$T/bin/sec
export PR_REPO=o/p REVIEW_DIR=$T/rv STATE_DIR=$T/st XDG_STATE_HOME=$T/x
export SWEEP_NOW=10000 SWEEP_NO_RECHECK_S=0 HUB_SOCKET=$T/sock HUB_AGENT_TOKEN=t
SW=$D/tools/route-merge-green-prs
sweep() { "$SW" >"$T/out" 2>&1; [ -n "${DBG:-}" ] && { cat "$T/out"; cat "$T/posted"; }; }
n() { [ -e "$T/posted" ] && wc -l <"$T/posted" || echo 0; }
has() { grep -q "\"type\": \"$1\".*\"item\": \"pr-7\"\|\"item\": \"pr-7\".*\"type\": \"$1\"" "$T/posted"; }
mklist "$HA"
sweep
t "refused: one manager_wait pr-7" '[ "$(n)" = 1 ] && has manager_wait'
sweep
t "second run, no change: nothing" '[ "$(n)" = 1 ]'
touch "$T/ok"; sweep
t "merged: one manager_done pr-7" '[ "$(n)" = 2 ] && has manager_done'
mklist none; sweep
t "gone after done: nothing more" '[ "$(n)" = 2 ]'
rm "$T/ok"; mklist "$HA"; sweep; mklist none; sweep
t "refused then closed: wait then done" '[ "$(n)" = 4 ]'
# #4879: the needs-main-review verdict waits too; losing it clears the wait
rm -f "$T/posted"; : >"$T/posted"; rm -rf "$T/st"/*; touch "$T/nmr"; mklist "$HA"; sweep
t "needs-main-review: one manager_wait pr-7" '[ "$(n)" = 1 ] && has manager_wait'
sweep
t "needs-main-review again: nothing" '[ "$(n)" = 1 ]'
rm "$T/nmr"; touch "$T/red"; sweep
t "verdict lost (CI red): one manager_done" '[ "$(n)" = 2 ] && has manager_done'
echo "pass $pass fail $fail"
[ "$fail" = 0 ]
