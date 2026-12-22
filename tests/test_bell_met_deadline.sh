#!/bin/bash
# #1917: met deadline -> no bell; arrived -> bell; mutation caught.
cd "$(dirname "$0")/.." || exit 1
python3 -I tests/runner/test_bell_met_deadline.py || exit 1
out=$(tools/run-mutation modules/runner/heartbeat.py 'and self.met(' 'and False and self.met(' -- python3 -I tests/runner/test_bell_met_deadline.py 2>&1 | head -n 1)
echo "mutation: $out"
case $out in CAUGHT*) echo "ok: bell met deadline" ;; *) exit 1 ;; esac
