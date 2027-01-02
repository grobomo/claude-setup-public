#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# The console audit retention plan and record must hold each part (#5409, #1199).
# Usage: bash tests/test_console_audit_retention_plan.sh [PLAN [RECORD]]
root=$(cd "$(dirname "$0")/.." && pwd)
p=${1:-$root/wiki/plans/console-audit-retention.md}
d=${2:-$(ls "$root"/wiki/decisions/*-console-audit-retention.md 2>/dev/null | head -1)}
[ -f "$p" ] || { echo "FAIL: no plan $p"; exit 1; }
[ -f "$d" ] || { echo "FAIL: no record"; exit 1; }
rc=0
need() { grep -qiE -- "$3" "$2" && echo "ok   $1" || { echo "FAIL $1"; rc=1; }; }
need "plan Index line" "$p" '^<!-- Index: .+ -->'
need "place: host journal with lifetime" "$p" '^\| host journal .*SystemMaxUse'
need "place: host syslog files with lifetime" "$p" '^\| host syslog files .*weekly, rotate 4'
need "place: session dirs with lifetime" "$p" '^\| session dirs .*retention_days'
need "place: log host copy with lifetime" "$p" '^\| log host copy .*logrotate'
need "three options" "$p" '^\| 3\. journald namespace'
need "option 2 box-only rsyslog socket" "$p" '^\| 2\. box-only rsyslog socket'
need "Pick part" "$p" '^## Pick$'
need "Build cards in plan" "$p" '^## Build cards'
need "record Index line" "$d" '^<!-- Index: .+ -->'
need "record Status proposed" "$d" '^Status: proposed'
need "record Options part" "$d" '^## Options$'
need "record Choice part" "$d" '^## Choice$'
need "record Build cards part" "$d" '^## Build cards$'
grep -q $'[^\t -~]' "$p" "$d" && { echo "FAIL ASCII only"; rc=1; }
exit $rc
