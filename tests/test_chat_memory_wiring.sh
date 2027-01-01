#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Tests #4868: chat_memory.search is used by both the app
# (GET /api/chat/search) and the receptionist (recent.md
# "Earlier chats" + prompt rule). A turn kept only in a
# rotated-off file from a past session must be found.
# Temp dirs, throwaway server on a free port, no gh.
# Usage: bash tests/test_chat_memory_wiring.sh
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
export STATE_DIR=$T/st RECEPTION_DIR=$T/r
export WIKI_MD=$T/wiki BOARD=/bin/false
mkdir -p "$T/st" "$T/r" "$T/wiki"
echo '# w' > "$T/wiki/README.md"
S=$T/st/receptionist-chats.jsonl
printf '%s\n' '{"q":"plan the zebrafish tank","a":"We said: 40 litres, Friday.","at":"2026-11-02 10:00","session_id":"old"}' > "$S.1"
printf '%s\n' '{"q":"hello","a":"hi","at":"2027-01-01 09:00","session_id":"new"}' > "$S"
python3 -I - "$ROOT/modules/comms-app/serve-comms-app.py" <<'PY'
import importlib.util, json, os, sys, threading
import http.server, urllib.request
s = importlib.util.spec_from_file_location("m", sys.argv[1])
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
ok = bad = 0
def check(name, cond):
    global ok, bad
    print(("PASS  " if cond else "FAIL  ") + name)
    ok, bad = ok + bool(cond), bad + (not cond)
m.refresh_reception("do you remember the zebrafish plan?", "new")
r = open(os.path.join(m.RECEPTION, "recent.md")).read()
sec = r.split("Earlier chats")[1].split("\n\n")[0]
check("receptionist: rotated chat quoted in recent.md",
      "40 litres, Friday" in sec and "2026-11-02" in sec)
m.refresh_reception("unrelated kettle", "new")
r = open(os.path.join(m.RECEPTION, "recent.md")).read()
sec = r.split("Earlier chats")[1].split("\n\n")[0]
check("receptionist: no hit -> (none)", "(none)" in sec)
check("prompt tells the receptionist to use it",
      "Earlier chats" in m.RECEPTION_PROMPT
      and "cannot tell" in m.RECEPTION_PROMPT)
check("key words skip stop words",
      m.memory_lines("remember what we said") == [])
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), m.H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
u = f"http://127.0.0.1:{srv.server_port}/api/chat/search?q="
def get(q):
    try:
        with urllib.request.urlopen(u + q, timeout=10) as f:
            return json.loads(f.read())
    except Exception as e:
        return {"err": str(e)}
d = get("zebrafish")
check("UI endpoint finds the rotated chat",
      [h.get("time") for h in d.get("hits", [])] == ["2026-11-02 10:00"])
check("UI endpoint empty query -> []", get("").get("hits") == [])
srv.shutdown()
check("chat search box calls the endpoint",
      'api/chat/search?q=' in open(sys.argv[1]).read())
print(f"{ok} passed, {bad} failed")
sys.exit(1 if bad else 0)
PY
