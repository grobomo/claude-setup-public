#!/bin/bash
# Offline tests for tools/worker-alarm (#275): runs every split
# part (#1994, the one file went over the shellcheck cap). CI
# calls this name; tools/local-tests.d runs each part alone.
# Parts share tests/worker-alarm-lib.sh. S=path passes through.
H=$(dirname "$0"); rc=0
for p in router fleet oldpr busy flow; do
  echo "=== test_worker_alarm_$p.sh"
  bash "$H/test_worker_alarm_$p.sh" || rc=1
done
exit "$rc"
