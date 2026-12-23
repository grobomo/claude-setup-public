#!/bin/bash
# Fails when any timer unit in the repo is not marked in wiki/inventory/timers.tsv (#2521).
cd "$(dirname "$0")/.." || exit 1
out=$(tools/inventory-timers --dir . --strict 2>&1); rc=$?
if [ $rc -ne 0 ] || echo "$out" | grep -q UNMARKED; then
  echo "FAIL: unmarked timers:"; echo "$out" | grep UNMARKED; exit 1
fi
echo "PASS: all timers marked"
