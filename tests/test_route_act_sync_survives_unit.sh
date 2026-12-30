#!/usr/bin/env bash
# Tests (#4251): route-act now's background sync-now survives the
# end of its caller's systemd unit. Hermetic: a fake board and a
# fake systemd-run; the "unit" is every process carrying a marker
# env var (like a cgroup, children inherit it), killed when the
# caller exits (KillMode=control-group, systemd.kill(5)).
# Usage: bash tests/test_route_act_sync_survives_unit.sh
# shellcheck disable=SC2016,SC1091
. "$(dirname "$0")/lib/hermetic-header.sh"
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
RA=${ROUTE_ACT:-$ROOT/tools/route-act}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
printf 'REPO=own/work\nPUBLIC_REPO=own/pub\n' > "$T/board.env"
cat > "$T/board" <<'B'
#!/bin/sh
[ "$1" = sync-now ] || exit 0
sleep 3; echo ok >> "$SYNCED"
B
for f in secretary gh; do printf '#!/bin/sh\nexit 0\n' > "$T/$f"; done
# Fake systemd-run: log args, run the part after -- outside the
# "unit" (drop the marker), detached. No &: a & subshell keeps the
# marker until env execs, so the kill loop could hit it (CI race).
# setsid -f forks after env dropped it, like a real new unit.
cat > "$T/systemd-run" <<'S'
#!/bin/bash
echo "$*" >> "$SR_LOG"
[ "${SR_FAIL:-}" = 1 ] && exit 1
while [ "$1" != -- ]; do shift; done; shift
env -u UNIT_MARK setsid -f "$@" </dev/null >/dev/null 2>&1
S
chmod +x "$T"/board "$T"/secretary "$T"/gh "$T"/systemd-run
export BOARD=$T/board SECRETARY=$T/secretary GH=$T/gh
export BOARD_CONFIG=$T/board.env STATE_DIR=$T/state
export SYSTEMD_RUN=$T/systemd-run SR_LOG=$T/sr.log
mkdir -p "$T/state/status"
# The CI runner is itself a systemd unit: drop its INVOCATION_ID so
# only the cases that set it run "in a unit".
unset INVOCATION_ID
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }

# unit_run TOKEN CARD [ENV...]: run route-act now as a unit, then
# kill the unit's leftovers like systemd does when it ends.
unit_run() {
  tok=$1 c=$2; shift 2
  env UNIT_MARK="$tok" "$@" bash "$RA" now "$c" w1 >/dev/null 2>&1
  # One grep over all environ files (a per-process loop is slower
  # than the fake sync). Repeat: a child forked after a scan
  # would survive; systemd kills the whole cgroup at once.
  for _ in 1 2 3 4 5; do
    grep -lsxz "UNIT_MARK=$tok" /proc/[0-9]*/environ |
      while read -r e; do p=${e#/proc/}; kill -9 "${p%/environ}" 2>/dev/null; done
    sleep 0.2
  done
}
# synced FILE: wait up to 8 s for the fake sync to write.
synced() { for _ in $(seq 16); do [ -s "$1" ] && return 0; sleep 0.5; done; return 1; }

SYNCED=$T/s1 unit_run t1 5 INVOCATION_ID=x SYNCED="$T/s1"
check "1 in a unit: sync-now survives the unit's end" 'synced "$T/s1"'
check "2 own unit: --user, --collect, unit name" 'grep -q -- "--user --collect.*--unit=route-act-sync-5-" "$SR_LOG"'
check "3 unit gets STATE_DIR" 'grep -q -- "--setenv=STATE_DIR=$T/state" "$SR_LOG"'

unit_run t2 6 INVOCATION_ID=x ROUTE_NO_SYSTEMD_RUN=1 SYNCED="$T/s2"
check "4 old way (setsid &) dies with the unit (the bug)" '! synced "$T/s2"'

: > "$SR_LOG"
env -u INVOCATION_ID SYNCED="$T/s3" bash "$RA" now 7 w1 >/dev/null 2>&1
check "5 not in a unit: no systemd-run, sync still runs" 'synced "$T/s3" && [ ! -s "$SR_LOG" ]'

env SYNCED="$T/s4" INVOCATION_ID=x SR_FAIL=1 bash "$RA" now 8 w1 >/dev/null 2>&1
check "6 systemd-run fails: falls back to setsid &" 'synced "$T/s4" && [ -s "$SR_LOG" ]'

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
