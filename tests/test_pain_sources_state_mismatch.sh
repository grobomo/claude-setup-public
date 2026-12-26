#!/bin/bash
# #3139 (part of #1728): tools/print-hub-tasks and
# tools/list-status-block-cards feed producers/state-mismatch.
# Fake hub on a Unix socket, fake status dir; temp dir only.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
P=$root/modules/pain/producers/state-mismatch
H=$root/tools/print-hub-tasks
L=$root/tools/list-status-block-cards
t=$(mktemp -d)
pid=
trap '[ "$pid" ] && kill "$pid"; rm -rf "$t"' EXIT
fails=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fails=$((fails+1)); }
# chk OK BAD TEST_ARGS...
chk() { if [ "${@:3}" ]; then ok "$1"; else bad "$2"; fi; }

# fake hub: GET /tasks -> TaskList, needs the token header
cat >"$t/hub.py" <<'PY'
import http.server, json, os, socketserver, sys
class H(http.server.BaseHTTPRequestHandler):
    def address_string(s): return "x"
    def log_message(s, *a): pass
    def do_GET(s):
        good = s.headers.get("X-Agent-Token") == "ab12"
        b = {"tasks": [{"id": "t1", "card": 7, "state": "claimed"}]}
        st = 200 if good and s.path == "/tasks" else 401
        d = json.dumps(b if st == 200 else {}).encode()
        s.send_response(st); s.end_headers(); s.wfile.write(d)
class S(socketserver.UnixStreamServer):
    def get_request(s):
        r, _ = super().get_request(); return r, ("x", 0)
srv = S(sys.argv[1], H)
open(sys.argv[1] + ".up", "w").close()
srv.serve_forever()
PY
sock=$t/hub.sock
python3 -I "$t/hub.py" "$sock" & pid=$!
for _ in $(seq 50); do [ -e "$sock.up" ] && break; sleep 0.1; done

export HUB_SOCKET=$sock HUB_AGENT_TOKEN=ab12
out=$("$H"); rc=$?
case $rc:$out in
  '0:{"tasks": [{"id": "t1", "card": 7, "state": "claimed"}]}')
    ok "hub tasks printed";;
  *) bad "hub tasks rc $rc: $out";;
esac
out=$(HUB_AGENT_TOKEN=zz "$H" 2>&1); rc=$?
case $rc:$out in 1:*"hub said 401"*) ok "401 exit 1";;
  *) bad "401: $rc $out";; esac

# status dir: w1 fresh on #7, w2 stale on #8, w3 no task, m on #9
s=$t/status; mkdir -p "$s"
now=$(date +%s); old=$((now-3600))
st() { echo "{\"name\":\"$1\",\"time\":$2,\"text\":\"x\"}" >"$s/$1.json"; }
st w1 "$now"; echo '{"task":"#7 doing"}' >"$s/w1.task"
st w2 "$old"; echo '{"task":"#8 doing"}' >"$s/w2.task"
st w3 "$now"
st m "$now"; echo '{"task":"#9 x"}' >"$s/m.task"
echo 'not json' >"$s/bad.json"
export PAIN_STATUS_DIRS=$s
out=$("$L"); rc=$?
chk "fresh blocks only" "blocks rc $rc: $out" "$rc:$out" = "0:7
9"
PAIN_STATUS_DIRS=$t/none "$L" >/dev/null 2>&1
rc=$?; chk "no dir exit 1" "no dir rc $rc" $rc = 1

# producer with both tools
export PAIN_HUB_TASKS_CMD=$H PAIN_STATUS_BLOCKS_CMD=$L
export PAIN_BOARD_CMD="echo '[{\"number\":7,\"status\":\"Now\"},{\"number\":8,\"status\":\"Queued\"}]'"
out=$("$P"); rc=$?
exp='{"board": {"task_line": "", "cards": [{"card": 7, "column": "Now", "labels": [], "status_block": true}, {"card": 8, "column": "Queued", "labels": [], "status_block": false}]}, "hub_tasks": {"tasks": [{"id": "t1", "card": 7, "state": "claimed"}]}}'
chk "producer board+hub_tasks" "producer rc $rc: $out" \
  "$rc:$out" = "0:$exp"

# hub down -> producer exit 1, no output
kill "$pid"; wait "$pid" 2>/dev/null; pid=
out=$("$P" 2>/dev/null); rc=$?
chk "hub down exit 1" "down rc $rc: $out" "$rc:$out" = "1:"
out=$("$H" 2>&1); rc=$?
case $rc:$out in 1:*"hub socket"*) ok "tool down exit 1";;
  *) bad "tool down: $rc $out";; esac

[ $fails = 0 ] && { echo "PASS test_pain_sources_state_mismatch"; exit 0; }
echo "$fails failed"; exit 1
