#!/bin/bash
# E10 (rebuild-phase-2): tools/deadline with the hub mirror (#1909).
# Same cases on: no hub, the stub, the real hub, a dead socket. Then the Phase 0 push test unchanged.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
dl() { "$R/tools/deadline" "$@"; }
T=$(mktemp -d)
PIDS=()
trap 'kill "${PIDS[@]}" 2>/dev/null; rm -rf "$T"' EXIT
FAILS=0
ok() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: want [$2] got [$3]"; FAILS=$((FAILS+1)); fi; }

start() { # NAME CMD... -> socket in $T/NAME.sock
  local n=$1; shift
  python3 -I "$@" --socket "$T/$n.sock" --test-mode >/dev/null 2>&1 &
  PIDS+=($!)
  for _ in $(seq 100); do [ -S "$T/$n.sock" ] && return 0; sleep 0.1; done
  return 1
}
hubrows() { # SOCK -> count of deadlines (via the hub API)
  python3 -I - "$1" <<'P'
import sys, os
sys.path.insert(0, os.path.join(os.environ["R"], "tools", "lib"))
import deadline_hub as h
print(len(h.call(sys.argv[1], "GET", "/deadlines")["deadlines"]))
P
}
export R

cases() { # NAME SOCK(or empty) EXPECT_HUB(yes|no)
  local n=$1 s=$2 hub=$3
  export STATE_DIR=$T/state-$n
  if [ -n "$s" ]; then export HUB_SOCK=$s; else unset HUB_SOCK; fi
  dl add +30m "first" --card 5 >/dev/null
  dl add +1d "second" >/dev/null
  ok "$n list has 2" 2 "$(dl list | wc -l)"
  dl "done" 1 >/dev/null
  ok "$n list shows done" 1 "$(dl list | grep -c ' done ')"
  [ "$hub" = yes ] && ok "$n hub has 2 rows" 2 "$(hubrows "$s")"
  # push fires once: make id 2 due by editing the store, tick twice
  python3 -I - "$STATE_DIR/deadlines.json" <<'P'
import json, sys, time
d = json.load(open(sys.argv[1]))
d["items"][1]["when"] = time.time() - 5
json.dump(d, open(sys.argv[1], "w"))
P
  ok "$n tick 1 pushes" 2 "$(dl tick 2>/dev/null | wc -l)"  # early (id 1) + due (id 2)
  ok "$n tick 2 pushes nothing" 0 "$(dl tick 2>/dev/null | wc -l)"
  if [ "$hub" = yes ]; then
    ok "$n import sends 0 (all mirrored)" "imported 0" "$(dl import)"
    dl import >/dev/null
    ok "$n import twice: still 2 rows" 2 "$(hubrows "$s")"
  fi
}

cases local "" no

if start stub "$R/modules/hub/stub/hub-stub.py"; then cases stub "$T/stub.sock" yes; else ok "stub starts" up down; fi
if start hub "$R/modules/hub/hub.py" --db "$T/hub.db"; then cases hub "$T/hub.sock" yes; else ok "hub starts" up down; fi

# import twice on a store written while the hub was away: no duplicates
export STATE_DIR=$T/state-late
unset HUB_SOCK
dl add +1h "late one" >/dev/null
dl add +2h "late two" >/dev/null
export HUB_SOCK=$T/hub.sock
before=$(hubrows "$HUB_SOCK")
ok "import 1 sends 2" "imported 2" "$(dl import)"
ok "import 2 sends 0" "imported 0" "$(dl import)"
ok "no duplicates" $((before+2)) "$(hubrows "$HUB_SOCK")"
# lost local hub id (crash between send and save): the key still gives no duplicate
python3 -I -c "
import json,os
p=os.environ['STATE_DIR']+'/deadlines.json'; d=json.load(open(p))
for i in d['items']: i.pop('hub_id',None)
json.dump(d,open(p,'w'))"
dl import >/dev/null
ok "lost hub_id: no duplicates" $((before+2)) "$(hubrows "$HUB_SOCK")"

# hub down: add and done still work, exit 0, one warning, tick still pushes
export STATE_DIR=$T/state-down HUB_SOCK=$T/nothing.sock
out=$(dl add +1h "offline" 2>&1); rc=$?
ok "down: add exit 0" 0 $rc
ok "down: warning shown" 1 "$(echo "$out" | grep -c 'kept local')"
dl "done" 1 >/dev/null 2>&1; ok "down: done exit 0" 0 $?
ok "down: list works" 1 "$(dl list 2>&1 | grep -c offline)"
ok "down: import fails loudly" 1 "$(dl import >/dev/null 2>&1; echo $?)"

# Phase 0 push test, unchanged
unset HUB_SOCK
python3 -I "$R/modules/comms-app/tests/test_deadline_push.py" >/dev/null 2>&1; ok "phase 0 push test" 0 $?

if [ "$FAILS" = 0 ]; then echo "ALL OK"; else echo "$FAILS FAILED"; exit 1; fi
