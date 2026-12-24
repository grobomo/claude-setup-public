#!/bin/bash
# #2677: close-duplicate-hub-cases on a stub hub.
R=$(dirname "$(dirname "$(readlink -f "$0")")")
T=$(mktemp -d); trap 'kill $P 2>/dev/null; rm -rf "$T"' EXIT
export HUB_SOCKET=$T/s.sock HUB_AGENT_TOKEN=abc123
python3 -I "$R/modules/hub/stub/hub-stub.py" --socket "$HUB_SOCKET" --test-mode >/dev/null 2>&1 &
P=$!
for _ in $(seq 50); do [ -S "$HUB_SOCKET" ] && break; sleep 0.1; done
fail=0
ck() { if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FAIL: $1 (got '$2', want '$3')"; fail=1; fi; }
post() { python3 -I -c '
import sys, json; sys.path.insert(0, sys.argv[1]); import close_duplicate_cases as c, client_env
b = json.loads(sys.argv[3]); c.call(client_env.socket_path(), "POST", sys.argv[2], client_env.token(), b)' "$R/modules/hub" "$@"; }
open_ids() { python3 -I -c '
import sys; sys.path.insert(0, sys.argv[1]); import close_duplicate_cases as c, client_env
print(" ".join(x["id"] for x in c.call(client_env.socket_path(), "GET", "/cases", client_env.token())["cases"] if x["state"] != "closed"))' "$R/modules/hub"; }
for _ in 1 2 3; do post /pain '{"kind":"ship-backup","text":"no backup"}'; done
post /pain '{"kind":"other","text":"x"}'
post /pain '{"kind":"ship-backup","text":"no backup","fingerprint":"fp1"}'
D=$R/tools/close-duplicate-hub-cases
out=$($D); ck "dry run exit" $? 0
ck "dry run reports group" "$(echo "$out" | grep -c 'ship-backup: 2 duplicates')" 1
ck "dry run closes none" "$(open_ids)" "c-1 c-2 c-3 c-4 c-5"
$D --apply >/dev/null; ck "apply exit" $? 0
ck "apply keeps newest, other, fingerprinted" "$(open_ids)" "c-3 c-4 c-5"
out=$($D --apply); ck "second apply closes none" "$(echo "$out" | tail -1)" "closed 0"
ck "open ids unchanged" "$(open_ids)" "c-3 c-4 c-5"
$D --bogus 2>/dev/null; ck "bad flag exit" $? 2
if [ $fail = 0 ]; then echo PASS; else echo FAILED; exit 1; fi
