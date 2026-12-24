#!/bin/bash
# Tests for tools/phase5-preflight (#2634): each blocker line
# appears and disappears as the fake state changes.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
P=${PREFLIGHT:-$D/tools/phase5-preflight}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
export STATE=$T/s PHASE5_UNIT_DIR=$T/u PHASE5_HUB_CMD=false
mkdir -p "$STATE" "$T/u"
run() { bash "$P" 2>&1; }
has() { run | grep -q "$1"; }
chk() { # name pattern want(1=present)
  if has "$2"; then g=1; else g=0; fi
  if [ "$g" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi
}
chk "hub blocks" "hub not active" 1
PHASE5_HUB_CMD=true; chk "hub clears" "hub not active" 0
chk "switch missing" "switch replies" 1
for p in replies review builds board; do echo shadow >"$STATE/$p"; done
chk "switch clears" "switch " 0
echo old >"$STATE/builds"; chk "old switch blocks" "switch builds" 1
echo shadow >"$STATE/builds"
chk "timer blocks" "no phase5 timer" 1
touch "$T/u/phase5-x.timer"; chk "timer clears" "no phase5 timer" 0
chk "events blocks" "events file" 1
echo '{}' >"$STATE/phase5-events.jsonl"; chk "events clears" "events file" 0
chk "phase4 blocks" "phase 4" 1
touch "$STATE/phase4-worker-check"; chk "phase4 clears" "phase 4" 0
if run | grep -qx OK && run >/dev/null; then echo "ok   all clear exits 0"; else echo "FAIL all clear"; fail=1; fi
rm "$STATE/replies"; run >/dev/null && { echo "FAIL exit1"; fail=1; } || echo "ok   blocker exits 1"
exit $fail
