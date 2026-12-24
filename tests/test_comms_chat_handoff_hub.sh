#!/bin/bash
# shellcheck disable=SC2034  # vars are read inside ok's eval strings
# #2752: the receptionist chat hand-off posts a hub message + a task
# with a due time (hub stub); with the hub down, add-local runs.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
PID=
trap 'kill $PID 2>/dev/null; rm -rf "$T"' EXIT
F=0
ok() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; F=$((F+1)); fi; }
S=$T/hub.sock
python3 -I "$R/modules/hub/stub/hub-stub.py" --socket "$S" --test-mode >/dev/null 2>&1 &
PID=$!
for _ in $(seq 100); do [ -S "$S" ] && break; sleep 0.1; done
printf '#!/bin/bash\nprintf "%%s\\n" "$1 $2" >> %s/sec.log\necho "queued: item 7"\n' "$T" > "$T/sec"
chmod +x "$T/sec"
mkdir -p "$T/state/cutover"
echo new > "$T/state/cutover/replies"
export SECRETARY=$T/sec STATE_DIR=$T/state HUB_AGENT_TOKEN=comms-app R T
run() { # SOCKET -> prints route_chat result
  HUB_SOCKET=$1 python3 -I - <<'P'
import importlib.util, json, os
R, T = os.environ["R"], os.environ["T"]
log = os.path.join(T, "chats.jsonl")
with open(log, "w") as f:
    f.write(json.dumps({"sid": "s1", "at": "now", "q": "hi", "a": "ok"}) + "\n")
sp = importlib.util.spec_from_file_location("srv", R + "/modules/comms-app/serve-comms-app.py")
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
print(m.route_chat(log, "s1", "#5", "needs a look"))
P
}
hub() { # PATH -> JSON from the stub
  python3 -I - "$S" "$1" <<'P'
import http.client, socket, sys
class C(http.client.HTTPConnection):
    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX); self.sock.connect(sys.argv[1])
c = C("hub"); c.request("GET", sys.argv[2], headers={"X-Agent-Token": "t"})
print(c.getresponse().read().decode())
P
}
out=$(run "$S" 2>&1)
ok "H1 hub path returns the target" '[ "$out" = "#5" ]'
ok "H2 no add-local call" '[ ! -e "$T/sec.log" ]'
m=$(hub "/messages?to=secretary")
ok "H3 one chat-handoff message to secretary" '[ "$(grep -o chat-handoff <<<"$m" | wc -l)" = 1 ]'
tid=$(python3 -I -c 'import json,sys;print(json.loads(sys.argv[1])["messages"][0]["body"])' "$m")
t=$(hub "/tasks/$tid")
ok "H4 message names a chat task" '[[ "$t" == *"chat about #5"* ]]'
d=$(hub "/deadlines")
ok "H5 task has a due time" '[[ "$d" == *"\"task_id\": \"$tid\""* || "$d" == *"\"task_id\":\"$tid\""* ]] && [[ "$d" == *due_at* ]]'
ok "H6 log says hub" 'grep -q "\"path\": \"hub $tid\"" "$T/state/chat-handoff.log"'
out=$(run "$T/none.sock" 2>&1)
ok "D1 hub down still returns the target" '[ "$out" = "#5" ]'
ok "D2 add-local fallback ran" '[ "$(cat "$T/sec.log")" = "add-local chat" ]'
ok "D3 log says add-local" 'grep -q "add-local (hub unreachable)" "$T/state/chat-handoff.log"'
echo old > "$T/state/cutover/replies"
rm -f "$T/sec.log"; n0=$(hub "/messages?to=secretary")
out=$(run "$S" 2>&1)
ok "O1 switch old with hub up returns the target" '[ "$out" = "#5" ]'
ok "O2 add-local ran" '[ "$(cat "$T/sec.log")" = "add-local chat" ]'
ok "O3 hub got no new request" '[ "$(hub "/messages?to=secretary")" = "$n0" ]'
ok "O4 log says replies not new" 'grep -q "add-local (replies not new)" "$T/state/chat-handoff.log"'
echo "failures: $F"; [ $F = 0 ]
