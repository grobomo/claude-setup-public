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
print(json.dumps(c.call(client_env.socket_path(), "POST", sys.argv[2], client_env.token(), json.loads(sys.argv[3]))))' "$R" "$@"; }
post >/dev/null /pain '{"kind":"disk","text":"full"}'
post >/dev/null /pain '{"kind":"disk2","text":"full"}'
$F >/dev/null; ck "run 1 exit" $? 0
ck "2 events written" "$(wc -l <"$L")" 2
$F >/dev/null; ck "run 2 exit" $? 0
ck "run 2 writes nothing new" "$(wc -l <"$L")" 2
ck "cursor kept" "$(cat "$T"/d/hub-cursor)" 2
post >/dev/null /pain '{"kind":"disk3","text":"full"}'
$F >/dev/null
ck "run 3 adds only the new one" "$(wc -l <"$L")" 3
last=$(tail -1 "$L")
ck "case event part=hub" "$(echo "$last" | grep -c '"part":"hub"')" 1
ck "case event level 1" "$(echo "$last" | grep -c '"level":1,')" 1
ck "case event origin=masterlog" "$(echo "$last" | grep -c 'origin=masterlog')" 1
ck "cursor 3" "$(cat "$T"/d/hub-cursor)" 3
ck "case.opened kind" "$(echo "$last" | grep -c '"kind":"hub.case.opened"')" 1
post >/dev/null /pain '{"kind":"d","text":"x","fingerprint":"fp1"}'
post >/dev/null /pain '{"kind":"d","text":"x","fingerprint":"fp1"}'
$F >/dev/null
ck "5 events after fingerprint pair" "$(wc -l <"$L")" 5
last=$(tail -1 "$L")
ck "case.merged kind" "$(echo "$last" | grep -c '"kind":"hub.case.merged"')" 1
ck "case.merged origin=masterlog" "$(echo "$last" | grep -c 'origin=masterlog')" 1
ck "cursor 5" "$(cat "$T"/d/hub-cursor)" 5
# #2957: level 0 kinds (hub.json: hub.task, hub.lease) move the cursor, write no line
tid=$(post /tasks '{"title":"t"}' | python3 -I -c 'import sys,json; print(json.load(sys.stdin)["id"])')
lid=$(post "/tasks/$tid/claim" '{"ttl":60}' | python3 -I -c 'import sys,json; print(json.load(sys.stdin)["id"])')
post >/dev/null "/leases/$lid/heartbeat" '{}'
out=$($F); ck "level 0 run exit" $? 0
ck "level 0 events write no line" "$(wc -l <"$L")" 5
ck "cursor past level 0 events" "$(cat "$T"/d/hub-cursor)" 8
ck "skipped count printed" "$(echo "$out" | grep -c 'skipped 3 level 0')" 1
post >/dev/null /pain '{"kind":"disk4","text":"full"}'
$F >/dev/null
ck "level 1 event writes one line" "$(wc -l <"$L")" 6
ck "cursor 9" "$(cat "$T"/d/hub-cursor)" 9
# #2957: a 0 s deadline stops before any event, exit 0, cursor kept
post >/dev/null /pain '{"kind":"disk5","text":"full"}'
out=$(FOLLOW_HUB_DEADLINE_S=0 $F); ck "deadline exit 0" $? 0
ck "deadline keeps cursor" "$(cat "$T"/d/hub-cursor)" 9
ck "deadline writes nothing" "$(wc -l <"$L")" 6
ck "deadline reported" "$(echo "$out" | grep -c 'deadline reached')" 1
# #2991: the kind written is hub.TYPE, so the hub.json rules apply to it
post /tasks '{"title":"t2"}' >/dev/null
tid2=$(post /tasks '{"title":"t3"}' | python3 -I -c 'import sys,json; print(json.load(sys.stdin)["id"])')
post >/dev/null "/tasks/$tid2/claim" '{"ttl":1}'
post >/dev/null "/_test/advance" '{"seconds":100}'
post >/dev/null /pain '{"kind":"disk6","text":"full"}'
$F >/dev/null
ck "lease.expired line written" "$(grep -c '"kind":"hub.lease.expired"' "$L")" 1
ck "no heartbeat/claimed line" "$(grep -cE '"kind":"hub.(lease.heartbeat|task)' "$L")" 0
python3 -I - "$R" "$L" <<'PY'; ck "rules Filter: lease.expired level 2" $? 0
import sys, json
sys.path.insert(0, sys.argv[1] + "/modules/pain")
import master_log_rules as m
f = m.Filter(raiser=lambda ev, lv: None)
ev = [json.loads(x) for x in open(sys.argv[2]) if '"hub.lease.expired"' in x][0]
sys.exit(0 if f.process(ev)["level"] == 2 else 1)
PY
$F extra 2>/dev/null; ck "bad usage exit" $? 2
kill $P; wait $P 2>/dev/null
$F 2>/dev/null; ck "hub down exit 1" $? 1
ck "cursor kept when hub down" "$(cat "$T"/d/hub-cursor)" 15
if [ $fail = 0 ]; then echo PASS; else echo FAILED; exit 1; fi
