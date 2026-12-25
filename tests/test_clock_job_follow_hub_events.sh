#!/bin/bash
# #2947: the clock job follow-hub-events-to-master-log on a stub hub, throwaway dirs.
R=$(dirname "$(dirname "$(readlink -f "$0")")")
T=$(mktemp -d); trap 'kill $P 2>/dev/null; rm -rf "$T"' EXIT
export HOME=$T/h; mkdir -p "$HOME"
export HUB_SOCKET=$T/s.sock HUB_AGENT_TOKEN=abc123 MASTER_LOG_DIR=$T/d
unset MASTER_LOG_OFF MASTER_LOG_NOW
python3 -I "$R/modules/hub/stub/hub-stub.py" --socket "$HUB_SOCKET" --test-mode >/dev/null 2>&1 &
P=$!
for _ in $(seq 50); do [ -S "$HUB_SOCKET" ] && break; sleep 0.1; done
J=$R/modules/clock/user-jobs-fast.d/follow-hub-events-to-master-log
L=$T/d/master.jsonl
fail=0
ck() { if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FAIL: $1 (got '$2', want '$3')"; fail=1; fi; }
post() { python3 -I -c '
import sys, json; sys.path.insert(0, sys.argv[1]+"/modules/hub"); sys.path.insert(0, sys.argv[1]+"/tools/lib")
import doing_hub_note as c, client_env
c.call(client_env.socket_path(), "POST", sys.argv[2], client_env.token(), json.loads(sys.argv[3]))' "$R" "$@"; }
ck "json every 2 timeout 20" "$(python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]));print(d["every"],d["timeout"])' "$J.json")" "2 20"
post /pain '{"kind":"disk","text":"full"}'
post /pain '{"kind":"disk2","text":"full"}'
"$J"; ck "run 1 exit" $? 0
n=$(wc -l <"$L"); ck "run 1 wrote events" "$([ "$n" -ge 2 ] && echo y)" y
"$J"; ck "run 2 exit" $? 0
ck "run 2 copies nothing again" "$(wc -l <"$L")" "$n"
ck "origin=masterlog on every line" "$(grep -c origin=masterlog "$L")" "$n"
ck "case event present" "$(grep -c '"kind":"hub.case.opened"' "$L")" 2
kill $P; wait $P 2>/dev/null
"$J"; ck "hub down exit 0" $? 0
ck "hub down writes no lines" "$(wc -l <"$L")" "$n"
if [ $fail = 0 ]; then echo PASS; else echo FAILED; exit 1; fi
