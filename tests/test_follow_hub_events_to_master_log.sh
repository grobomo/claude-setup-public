#!/bin/bash
# #2900: follow-hub-events-to-master-log on a stub hub, throwaway log dir.
R=$(dirname "$(dirname "$(readlink -f "$0")")")
T=$(mktemp -d); trap 'kill $P 2>/dev/null; rm -rf "$T"' EXIT
export HUB_SOCKET=$T/s.sock HUB_AGENT_TOKEN=abc123 MASTER_LOG_DIR=$T/d
unset MASTER_LOG_OFF MASTER_LOG_NOW
python3 -I "$R/modules/hub/stub/hub-stub.py" --socket "$HUB_SOCKET" --test-mode >/dev/null 2>&1 &
P=$!
for _ in $(seq 50); do [ -S "$HUB_SOCKET" ] && break; sleep 0.1; done
F=$R/tools/follow-hub-events-to-master-log
L=$T/d/master.jsonl
fail=0
ck() { if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FAIL: $1 (got '$2', want '$3')"; fail=1; fi; }
post() { python3 -I -c '
import sys, json; sys.path.insert(0, sys.argv[1]+"/modules/hub"); sys.path.insert(0, sys.argv[1]+"/tools/lib")
import doing_hub_note as c, client_env
c.call(client_env.socket_path(), "POST", sys.argv[2], client_env.token(), json.loads(sys.argv[3]))' "$R" "$@"; }
post /pain '{"kind":"disk","text":"full"}'
post /pain '{"kind":"disk2","text":"full"}'
$F >/dev/null; ck "run 1 exit" $? 0
ck "2 events written" "$(wc -l <"$L")" 2
$F >/dev/null; ck "run 2 exit" $? 0
ck "run 2 writes nothing new" "$(wc -l <"$L")" 2
ck "cursor kept" "$(cat "$T"/d/hub-cursor)" 2
post /pain '{"kind":"disk3","text":"full"}'
$F >/dev/null
ck "run 3 adds only the new one" "$(wc -l <"$L")" 3
last=$(tail -1 "$L")
ck "case event part=hub" "$(echo "$last" | grep -c '"part":"hub"')" 1
ck "case event level 1" "$(echo "$last" | grep -c '"level":1,')" 1
ck "case event origin=masterlog" "$(echo "$last" | grep -c 'origin=masterlog')" 1
ck "cursor 3" "$(cat "$T"/d/hub-cursor)" 3
ck "case.opened kind" "$(echo "$last" | grep -c '"kind":"case.opened"')" 1
post /pain '{"kind":"d","text":"x","fingerprint":"fp1"}'
post /pain '{"kind":"d","text":"x","fingerprint":"fp1"}'
$F >/dev/null
ck "5 events after fingerprint pair" "$(wc -l <"$L")" 5
last=$(tail -1 "$L")
ck "case.merged kind" "$(echo "$last" | grep -c '"kind":"case.merged"')" 1
ck "case.merged origin=masterlog" "$(echo "$last" | grep -c 'origin=masterlog')" 1
ck "cursor 5" "$(cat "$T"/d/hub-cursor)" 5
$F extra 2>/dev/null; ck "bad usage exit" $? 2
kill $P; wait $P 2>/dev/null
$F 2>/dev/null; ck "hub down exit 1" $? 1
ck "cursor kept when hub down" "$(cat "$T"/d/hub-cursor)" 5
if [ $fail = 0 ]; then echo PASS; else echo FAILED; exit 1; fi
