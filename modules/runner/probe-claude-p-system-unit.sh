#!/bin/sh
# probe-claude-p-system-unit.sh (#2782, part of #1728)
# Runs steps 3, 4, 6 and 7 of wiki/howto/claude-p-system-unit-sudo-plan.md
# (#2761): one `claude -p` in a root transient system unit with User=
# MemoryMax=1G and MemorySwapMax=0, then the same at MemoryMax=64M, which must end in
# oom-kill (no swap, so it cannot swap instead). Proves a deployed service can run claude -p that way.
# Installed by the approval queue as
# /usr/local/sbin/claude-probe-claude-p-unit (wiki/queue/2782.steps).
#
#   claude-probe-claude-p-unit USER
#
# Creates nothing persistent: the unit is transient (--collect), and
# on any exit it is stopped and reset-failed. Prints no environment.
# Exit 0 only if 1G gave OK + success and 64M gave oom-kill.
# Tests: run NOT as root with PROBE_TEST=1 and fakes on PATH. As root
# PATH is fixed and no variable is read.
set -eu
fail() { echo "probe-claude-p: $*" >&2; exit 1; }
if [ "$(id -u)" = 0 ]; then
  PATH=/usr/sbin:/usr/bin:/sbin:/bin
  C=/usr/bin/claude
else
  [ "${PROBE_TEST:-}" = 1 ] || fail "run as root (from a gsu plan)"
  C=$(command -v claude) || fail "no claude on PATH"
fi
export LC_ALL=C
[ ! -L "$0" ] || fail "$0 is a symlink"
[ $# = 1 ] || fail "usage: USER"
printf '%s\n' "$1" | grep -qxE '[a-z_][a-z0-9_-]{0,31}' \
  || fail "bad user name: $1"
U=$1
ent=$(getent passwd "$U") || fail "no such user: $U"
H=$(printf '%s\n' "$ent" | cut -d: -f6)
[ -d "$H" ] || fail "home of $U is not a directory: $H"
N=plan-claude-p

# Step 3: refuse a left-over unit. rc 4 = no such unit (systemctl(1)).
rc=0; systemctl status "$N" > /dev/null 2>&1 || rc=$?
[ "$rc" = 4 ] || fail "unit $N exists (status rc $rc): clean it first"

# Step 7 on any exit from here on.
cleanup() {
  systemctl stop "$N" > /dev/null 2>&1 || true
  systemctl reset-failed "$N" > /dev/null 2>&1 || true
  rc=0; systemctl status "$N" > /dev/null 2>&1 || rc=$?
  echo "cleanup: unit $N status rc $rc (4 = gone)"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

run() {  # $1 = MemoryMax; prints the output, returns systemd-run's rc
  echo "== run MemoryMax=$1"
  r=0
  systemd-run --wait --pipe --collect --unit="$N" \
    -p User="$U" -p MemoryMax="$1" -p WorkingDirectory="$H" -p MemorySwapMax=0 \
    "$C" -p 'Say OK.' < /dev/null > "$out" 2>&1 || r=$?
  cat "$out"
  echo "rc $r"
  return 0
}
out=$(mktemp)
trap 'rm -f "$out"; cleanup' EXIT

ok=1
run 1G   # step 4
grep -q 'OK' "$out" || { echo "FAIL: no OK at 1G"; ok=0; }
grep -q 'Memory peak:' "$out" || { echo "FAIL: no Memory peak at 1G"; ok=0; }
grep -q 'Finished with result: success' "$out" \
  || { echo "FAIL: 1G result is not success"; ok=0; }
run 64M  # step 6
grep -q 'Finished with result: oom-kill' "$out" \
  || { echo "FAIL: 64M result is not oom-kill"; ok=0; }
[ "$ok" = 1 ] || { echo "PROBE FAILED"; exit 1; }
echo "PROBE OK: 1G success, 64M oom-kill"
