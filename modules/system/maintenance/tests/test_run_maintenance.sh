#!/bin/sh
# Tests for run-maintenance-while-claude-stopped.sh with fake jobs, a
# fake lock holder and a fake reboot. Root in a container/CI only.
# Usage: sh tests/test_run_maintenance.sh [SCRIPT]
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
set -u
[ "$(id -u)" = 0 ] || { echo "FATAL: root in a container/CI only"; exit 1; }
[ -f /.dockerenv ] || [ -f /run/.containerenv ] || [ "${CI:-}" = true ] || { echo "FATAL: container/CI only"; exit 1; }
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/run-maintenance-while-claude-stopped.sh}
T=$(mktemp -d); chmod 755 "$T"
# Clean up even when interrupted (Lesson 28).
trap 'rm -rf "$T"' EXIT INT TERM
U=maintest  # test-only fake account (created in the container)
id $U >/dev/null 2>&1 || useradd -m $U 2>/dev/null || adduser -D $U
H=$(getent passwd $U | cut -d: -f6); ST=$H/.local/state/claude-setup
mkdir -p "$ST"; chown -R $U "$H/.local"
export MAINT_USER="$U" JOBDIR="$T/jobs" LOGROOT="$T/log" CLAUDE_LOCK="$T/claude.lock" WAIT_SECS=3 REBOOT_CMD="touch $T/rebooted" KERNEL_CHECK="echo no"
mkdir -p "$JOBDIR"
for j in apply-system-updates install-dev-tools install-podman-and-man-pages scan-cis-compliance install-claude-code; do
  printf '#!/bin/sh\necho "%s ran args=$* yes=$ASSUME_YES sudo_user=$SUDO_USER"; touch %s/%s.ran\n[ -e %s/%s.fail ] && exit 3\nexit 0\n' "$j" "$T" "$j" "$T" "$j" > "$JOBDIR/$j.sh"
done
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
R=$ST/maintenance-result.md

# Claude still holds the lock: wait, then abort without running anything
touch "$ST/PAUSE"
( exec 9>"$CLAUDE_LOCK"; flock -n 9; sleep 8 ) & HOLD=$!; sleep 1
out=$(sh "$S" updates 2>&1); rc=$?
check "1 Claude still running: aborted, no job, PAUSE removed, result says why" '[ $rc -ne 0 ] && [ ! -e $T/apply-system-updates.ran ] && [ ! -e $ST/PAUSE ] && grep -q "Claude still running" $R'
wait $HOLD; rm -f "$R"

# A Claude WITHOUT the lock (started as plain `claude`): also wait/abort.
# Fake name; a renamed bash (busybox would not run under a new name).
export CLAUDE_COMM=fkclaude
if command -v bash >/dev/null; then
  cp "$(command -v bash)" "$T/fkclaude"; "$T/fkclaude" -c 'sleep 8; true' & FC=$!; sleep 1
  touch "$ST/PAUSE"
  out=$(sh "$S" updates 2>&1); rc=$?
  check "1b Claude without the lock: aborted, no job" '[ $rc -ne 0 ] && [ ! -e $T/apply-system-updates.ran ] && grep -q ABORTED $R'
  kill $FC 2>/dev/null; wait $FC 2>/dev/null; rm -f "$R"
fi
touch "$ST/PAUSE"
out=$(sh "$S" updates dev-tools prereqs openscap 2>&1); rc=$?
check "2b prereqs job runs install-podman-and-man-pages" '[ -e $T/install-podman-and-man-pages.ran ] && grep -q "prereqs: ok" $R'
check "2 all jobs ran in order, unattended" '[ $rc -eq 0 ] && [ -e $T/apply-system-updates.ran ] && [ -e $T/install-dev-tools.ran ] && [ -e $T/scan-cis-compliance.ran ] && grep -q "apply-system-updates ran args=apply yes=1" $LOGROOT/*/updates.log'
check "3 result for the next session: user-owned, per-job status" '[ "$(stat -c %U $R)" = $U ] && grep -q "updates: ok" $R && grep -q "openscap: ok" $R'
touch "$ST/PAUSE"
out=$(sh "$S" claude-code updates 2>&1); rc=$?
check "2c claude-code job: runs install-claude-code with the user as SUDO_USER; others get none" '[ $rc -eq 0 ] && grep -q "claude-code: ok" $R && grep -q "sudo_user=$U" $LOGROOT/*/claude-code.log && grep -q "sudo_user=$" $(ls -t $LOGROOT/*/updates.log | head -n 1)'
check "4 PAUSE removed at the end; no reboot needed -> none" '[ ! -e $ST/PAUSE ] && [ ! -e $T/rebooted ]'

rm -f "$R" "$T"/*.ran; touch "$T/install-dev-tools.fail"
out=$(sh "$S" updates dev-tools openscap 2>&1); rc=$?
check "5 a failing job: others still run, failure reported, exit 1" '[ $rc -eq 1 ] && grep -q "dev-tools: FAILED (exit 3)" $R && [ -e $T/scan-cis-compliance.ran ]'
rm -f "$T/install-dev-tools.fail" "$T"/*.ran

out=$(sh "$S" updates bogus 2>&1); rc=$?
check "6 unknown job: refused before anything runs" '[ $rc -eq 2 ] && echo "$out" | grep -q "unknown job: bogus" && [ ! -e $T/apply-system-updates.ran ]'

rm -f "$R"
out=$(KERNEL_CHECK="echo yes" sh "$S" updates 2>&1); rc=$?
check "7 new kernel installed: result says so, then reboot" '[ -e $T/rebooted ] && grep -q "reboot" $R'

ln -sf /etc/maint-target "$R"; chown -h $U "$R"
out=$(sh "$S" updates 2>&1)
check "8 planted symlink: root did not write through it" '[ ! -e /etc/maint-target ]'

out=$(JOBDIR=$T/inst sh "$HERE/install-claude-maintenance.sh" 2>&1); rc=$?
check "9 installer: 7 scripts, root-owned, not group/other writable" '[ $rc -eq 0 ] && [ "$(find $T/inst -name "*.sh" -user root ! -perm /022 | wc -l)" = 7 ]'

rm -rf "$T"
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
