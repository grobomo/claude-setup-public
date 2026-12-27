#!/bin/bash
# Test (#3516): the pain-rca-check clock job runs rca_card.check for every
# fingerprint with a case in the last 7 days, against the hub stub.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
J=$R/modules/clock/user-jobs.d/pain-rca-check
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
T=$(mktemp -d); trap 'kill $SP 2>/dev/null; rm -rf "$T"' EXIT
[ -x "$J" ] && ok "job executable" || no "job missing or not executable"
sed -n 2p "$J" | grep -q '^# Clock user job (#' && ok "line 2 header" || no "line 2 header"
python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); assert m["every"]==1 and m["timeout"]>0' "$J.json" \
  && ok "manifest" || no "manifest"
python3 -I "$R/modules/hub/stub/hub-stub.py" --socket "$T/hub.sock" --test-mode & SP=$!
for _ in $(seq 100); do [ -S "$T/hub.sock" ] && break; sleep 0.1; done
# seed: 3 closed cases of F (kind ci_failing), 2 of G (kind disk_full)
python3 -I - "$R" "$T/hub.sock" <<'PY'
import sys
sys.path[:0] = [sys.argv[1] + "/tests/harness"]
import hubclient
def mk(fp, kind):
    c = hubclient.call(sys.argv[2], "POST", "/pain", {"kind": kind, "text": "x", "fingerprint": fp}, token="pain.responder")[1]
    hubclient.call(sys.argv[2], "POST", "/cases/%s/close" % c["id"], {}, token="pain.responder")
for _ in range(3): mk("F", "ci_failing")
for _ in range(2): mk("G", "disk_full")
PY
cat > "$T/board" <<SH
#!/bin/bash
echo "\$*" >> "$T/board.log"
SH
chmod +x "$T/board"
run() { HUB_SOCKET=$T/hub.sock HUB_AGENT_TOKEN=pain.responder BOARD=$T/board "$@" "$J" 2>&1; }
msgs() { python3 -I - "$R" "$T/hub.sock" <<'PY'
import sys, json
sys.path[:0] = [sys.argv[1] + "/tests/harness"]
import hubclient
ms = hubclient.call(sys.argv[2], "GET", "/messages?to=pain.rca", token="pain.responder")[1]["messages"]
print(len(ms), sum(json.loads(m["body"])["dry_run"] for m in ms))
PY
}
# dry run is the default: one dry-run message, no board call
PAIN_RCA_CARD=0 run env >"$T/o0"
[ "$(msgs)" = "1 1" ] && [ ! -e "$T/board.log" ] && ok "PAIN_RCA_CARD=0: one dry-run request, no board add" || no "dry run: $(msgs) $(cat "$T/o0")"
PAIN_RCA_CARD=1 run env >"$T/o1"
[ "$(wc -l < "$T/board.log" 2>/dev/null)" = 1 ] && grep -q '^add Queued RCA: ci_failing ' "$T/board.log" \
  && ! grep -q disk_full "$T/board.log" && ok "live: one board add naming kind of F, none for G" || no "live: $(cat "$T/board.log" "$T/o1" 2>&1)"
PAIN_RCA_CARD=1 run env >"$T/o2"
[ "$(wc -l < "$T/board.log")" = 1 ] && ok "second run: no new board add" || no "second run added a card"
# hub down: one line, exit 0
HUB_SOCKET=$T/none.sock HUB_AGENT_TOKEN=x "$J" 2>"$T/e"; rc=$?
[ $rc = 0 ] && grep -q 'pain-rca-check: skipped' "$T/e" && ok "hub down: skip line, exit 0" || no "hub down rc=$rc"
exit $fail
