#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4993: a Priority: P0 answer -> route_chat makes a "P0 " title and
# keeps it local (no hub post); a P1 answer does not.
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
F=0
chk() { if [ "$2" = "$3" ]; then echo "PASS  $1"; else echo "FAIL  $1 (got $2, want $3)"; F=1; fi; }
printf '#!/bin/bash\nprintf "%%s|%%s\\n" "$2" "$3" >> %s/sec.log\necho "queued: item 7"\n' "$T" > "$T/sec"
chmod +x "$T/sec"
mkdir -p "$T/state/cutover"; echo new > "$T/state/cutover/replies"
export SECRETARY=$T/sec STATE_DIR=$T/state HUB_SOCKET=$T/none.sock R T
run() { # ANSWER TARGET -> "match|result"
  python3 -I - "$1" "$2" <<'P'
import importlib.util, json, os, sys
R, T = os.environ["R"], os.environ["T"]
log = os.path.join(T, "chats.jsonl")
with open(log, "w") as f:
    f.write(json.dumps({"sid": "s1", "at": "now", "q": "hi", "a": "ok"}) + "\n")
sp = importlib.util.spec_from_file_location("srv", R + "/modules/comms-app/serve-comms-app.py")
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
p0 = bool(m.P0_LINE.search(sys.argv[1]))
m.ROUTE_QUEUED["ids"] = []; m.ROUTE_QUEUED["p0"] = p0
print(p0, m.route_chat(log, "s1", sys.argv[2], "it is down"))
P
}
: > "$T/sec.log"
chk "P0 answer: match and routed" "$(run $'Title: x\nPriority: P0' new)" "True new"
chk "P0: title starts 'P0 '" "$(grep -c '^chat|P0 ' "$T/sec.log")" 1
chk "P0: no hub post (log says P0 fast path)" "$(grep -c 'P0 fast path' "$T/state/chat-handoff.log")" 1
: > "$T/sec.log"; rm -f "$T/state/chat-handoff.log"
chk "P1 answer: no match" "$(run $'Title: x\nPriority: P1' new)" "False new"
chk "P1: title has no 'P0 '" "$(grep -c '|P0 ' "$T/sec.log")" 0
chk "P1: not the P0 path" "$(grep -c 'P0 fast path' "$T/state/chat-handoff.log")" 0
chk "P0 on a tagged issue is not prefixed" "$(run $'Priority: P0' '#5')" "True #5"
chk "P00 is not P0" "$(run 'Priority: P00' new)" "False new"
exit $F
