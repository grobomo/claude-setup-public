#!/bin/bash
# shellcheck disable=SC2016  # check() evals single-quoted strings on purpose
# #1638: the receptionist restores a gzipped chat before --resume, and
# starts a new chat (with a notice) when the chat is truly gone.
S=$(cd "$(dirname "$0")/.." && pwd)/serve-comms-app.py
T=$(mktemp -d); PID=""
trap 'kill $PID 2>/dev/null; rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
mkdir -p "$T/st" "$T/wmd" "$T/rec"; echo "# A" > "$T/wmd/a.md"
cat > "$T/claude" <<'C'
#!/usr/bin/env python3
# like claude: --resume SID needs SID.jsonl in the project dir of the cwd
import json, os, re, sys
a = sys.argv[1:]
open(os.environ["CL_RUNS"], "a").write(json.dumps(a) + "\n")
if "--resume" in a:
    sid = a[a.index("--resume") + 1]
    d = os.path.join(os.environ["CLAUDE_CONFIG_DIR"], "projects",
                     re.sub(r"[^a-zA-Z0-9]", "-", os.path.realpath(os.getcwd())))
    if not os.path.exists(os.path.join(d, sid + ".jsonl")):
        print("No conversation found with session ID: " + sid, file=sys.stderr)
        sys.exit(1)
print(json.dumps({"result": "ok", "session_id": "11111111-2222-3333-4444-555555555555",
                  "usage": {"input_tokens": 1, "output_tokens": 1}}))
C
chmod +x "$T/claude"
printf '#!/bin/sh\necho queued\n' > "$T/sec"; chmod +x "$T/sec"
# shellcheck source=/dev/null  # CI runs shellcheck without -x
. "$(dirname "$0")/lib/free_port.sh"
TP=${TEST_PORT:-$(free_port)}
export CLAUDE_BIN=$T/claude CL_RUNS=$T/runs SCOPE_CMD='' RECEPTION_DIR=$T/rec WIKI_MD=$T/wmd
export CLAUDE_CONFIG_DIR=$T/cc SECRETARY=$T/sec STATE_DIR=$T/st BIND=127.0.0.1 PORT=$TP
export PREFETCH_ISSUES=0 BOARD=/bin/true GH=/bin/true COMMS_REPO=o/r SKETCH_REPO=p/q COMMS_PEOPLE='127.0.0.1=user1' WG_PEOPLE_FILE=$T/none
python3 -I "$S" > "$T/log" 2>&1 & PID=$!
U=http://127.0.0.1:$TP
for _ in $(seq 1 30); do curl -s -o /dev/null "$U"/ && break; sleep 0.3; done
TOK=$(curl -s "$U"/ | sed -n 's/.*data-token="\([^"]*\)".*/\1/p')
ch() { curl -s -w '\n%{http_code}' -H 'Content-Type: application/json' -d "{\"text\":\"hi\",\"sid\":\"$1\",\"token\":\"$TOK\"}" "$U"/api/chat; }
PD=$T/cc/projects/$(python3 -c 'import os,re,sys; print(re.sub(r"[^a-zA-Z0-9]","-",os.path.realpath(sys.argv[1])))' "$T/rec")
mkdir -p "$PD"
G=aaaaaaaa-0000-0000-0000-00000000000a
echo '{"x":1}' | gzip > "$PD/$G.jsonl.gz"
out=$(ch $G)
check "R1 gzipped chat: restored, resumed once, 200, no notice" '[ "${out##*$'"'"'\n'"'"'}" = 200 ] && [ "$(wc -l < "$T/runs")" = 1 ] && grep -q -- "--resume" "$T/runs" && [ -f "$PD/$G.jsonl" ] && [ ! -e "$PD/$G.jsonl.gz" ] && [[ "$out" != *"could not be restored"* ]]'
: > "$T/runs"
M=bbbbbbbb-0000-0000-0000-00000000000b
out=$(ch $M)
check "R2 chat gone: 2nd run without --resume, 200, notice" '[ "${out##*$'"'"'\n'"'"'}" = 200 ] && [ "$(wc -l < "$T/runs")" = 2 ] && ! tail -n 1 "$T/runs" | grep -q -- "--resume" && [[ "$out" == *"earlier chat could not be restored, new chat started"* ]]'
echo "pass $pass fail $fail"; [ "$fail" = 0 ]
