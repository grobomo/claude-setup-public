#!/bin/sh
# Tests for install-claude-maintenance.sh --check-copies (#898). Needs no
# root: a temp copy of the modules tree and a fake JOBDIR filled with cp.
# Usage: sh modules/system/maintenance/tests/test_check_copies.sh
set -eu
HERE=$(cd "$(dirname "$0")/.." && pwd)
R=$(cd "$HERE/../../.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
cp -r "$R/modules" "$T/modules"
I=$T/modules/system/maintenance/install-claude-maintenance.sh
export JOBDIR="$T/inst"
fails=0
t() { # name want_rc want_text
  set +e; out=$(sh "$I" --check-copies 2>&1); rc=$?; set -e
  if [ "$rc" = "$2" ] && { [ -z "$3" ] && [ -z "$out" ] || { [ -n "$3" ] && printf %s "$out" | grep -q -- "$3"; }; }
  then echo "ok   $1"; else echo "FAIL $1 (rc=$rc): $out"; fails=$((fails+1)); fi
}
fill() { mkdir -p "$JOBDIR"; sed -n '/^FILES="/,/"$/p' "$I" | sed 's/^FILES="//;s/"$//' | while read -r f; do [ -n "$f" ] && cp "$T/modules/${f}" "$JOBDIR/"; done; }
t "1 not installed -> ok" 0 ""
fill
t "2 all copies current -> ok" 0 ""
echo "# change" >> "$T/modules/system/updates/apply-system-updates.sh"
t "3 source changed -> alert" 1 "apply-system-updates.sh differs from"
fill
t "4 re-synced -> ok" 0 ""
rm "$JOBDIR/install-dev-tools.sh"
t "5 missing copy -> alert" 1 "install-dev-tools.sh missing"
fill
echo x > "$T/modules/system/updates/README.md"
t "6 unrelated file -> ok" 0 ""
# the hourly check finds the marker
echo "# change" >> "$T/modules/claude/install/install-claude-code.sh"
set +e; out=$(COPIES_MODULES="$T/modules" sh "$R/modules/monitoring/health-checks/checks/check-installed-copies.sh" 2>&1); rc=$?; set -e
if [ $rc = 1 ] && printf %s "$out" | grep -q "install-claude-code.sh differs"; then echo "ok   7 hourly check reports it"; else echo "FAIL 7 (rc=$rc): $out"; fails=$((fails+1)); fi
if [ "$fails" = 0 ]; then echo "all ok"; else echo "$fails failed"; exit 1; fi
