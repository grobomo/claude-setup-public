#!/bin/bash
# #2358: heartbeat cursor starts at the newest event; mutation caught.
cd "$(dirname "$0")/.." || exit 1
python3 -I tests/runner/test_heartbeat_cursor.py || exit 1
out=$(tools/run-mutation modules/runner/heartbeat.py 'self.after = out["last_id"]' 'self.after = 0' -- python3 -I tests/runner/test_heartbeat_cursor.py 2>&1 | head -n 1)
echo "mutation: $out"
case $out in CAUGHT*) ;; *) exit 1 ;; esac
out=$(tools/run-mutation modules/runner/heartbeat.py 'if len(events) < PAGE:' 'if True:' -- python3 -I tests/runner/test_heartbeat_cursor.py 2>&1 | head -n 1)
echo "mutation: $out"
case $out in CAUGHT*) echo "ok: heartbeat cursor" ;; *) exit 1 ;; esac
