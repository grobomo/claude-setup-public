#!/bin/sh
# check-manager-role.sh (#539, more-workers step 7): runs
# tools/audit-manager-role and passes its output through. Exit 0 = ok,
# 1 = FAIL lines (the card text), board unreadable (audit exit 2) = 1
# with a line "board unreadable". Alert only: never writes to GitHub
# or the board. Env BOARD and FLAGS go through to the audit.
# Test hook: AUDIT (command, default tools/audit-manager-role).
set -u
here=$(cd "$(dirname "$0")" && pwd)
audit=${AUDIT:-$here/../../../../tools/audit-manager-role}
out=$("$audit" 2>&1)
rc=$?
printf '%s\n' "$out"
case $rc in
  0) exit 0 ;;
  2) echo "board unreadable"; exit 1 ;;
  *) exit 1 ;;
esac
