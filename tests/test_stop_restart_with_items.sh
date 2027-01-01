#!/usr/bin/env bash
# #4744: waiting items must not starve the restart ask; repeat items are one short line.
# shellcheck disable=SC2016,SC2034,SC1091  # eval-style checks, as in test_work_hooks.sh
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
S=${HOOK:-$ROOT/modules/claude/continuous-work/keep-working-on-stop.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export SESSION_HEADLESS=0 MARK_HEADLESS=0 DIRECT_CHAT=0 HOME=$T
export STATE_DIR=$T/state FLEET_BUSY_CMD="" BOARD_CMD=true
mkdir -p "$STATE_DIR/compactions.d"
printf '#!/bin/sh\nprintf "ITEM 11 (1 more waiting): P1 x y\\n"; printf "ITEM 12 (0 more waiting): P1 x y\\n"; printf "%%08000d\\n" 0\n' > "$T/sec"
chmod +x "$T/sec"; export SECRETARY_CMD=$T/sec
printf '#!/bin/bash\npython3 -I "%s"\n' "$S" > "$T/claude"; chmod +x "$T/claude"
in='{"session_id":"sess0001","stop_hook_active":false,"last_assistant_message":"working"}'
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
stop() { printf '%s' "$in" | "$T/claude" x; }
echo 2 > "$STATE_DIR/compactions.d/sess0001"
out=$(stop)
check "1 2 compactions + items: restart ask" '[[ "$out" == *"RESTART NOW"* ]]'
rm -f "$STATE_DIR/firm-restart-asked"
echo 0 > "$STATE_DIR/compactions.d/sess0001"
out=$(stop)
check "2 no compactions: items in full" '[[ "$out" == *"ITEM 11"* && ${#out} -gt 7000 ]]'
out=$(stop)
check "3 same items again: one short line" '[[ "$out" == *"items 11,12 still open"* && ${#out} -lt 300 ]]'
echo 5 > "$STATE_DIR/compactions"   # another session's global count
out=$(stop)
check "4 global count of another session ignored" '[[ "$out" != *"RESTART NOW"* ]]'
lim=$(unset IDLE_RESTART_TOKENS; CLAUDE_CODE_AUTO_COMPACT_WINDOW=120000 python3 -I -c "
import importlib.util as u
s=u.spec_from_file_location('h','$S'); m=u.module_from_spec(s); s.loader.exec_module(m)
print(m.idle_restart_default())")
check "5 idle limit 60% of the window" '[ "$lim" = 72000 ]'
echo "$pass passed, $fail failed"; [ "$fail" = 0 ]
