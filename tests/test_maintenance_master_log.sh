#!/bin/bash
# Tests the master-log lines of the maintenance scripts (#2985, part of
# #1728): prune-sudo-io-logs.sh writes maintenance.pruned (level 1) only
# when it removed something; run-maintenance-while-claude-stopped.sh
# logs one journal line per failed job via logger (#3130; the user job
# import-maintenance-failures copies it to the master log). No root: the prune
# script runs under ROOT=tmp; the root check of the other is met by a
# fake id and a fake runuser in a temp PATH dir. Writes only to temp dirs.
# Usage: bash tests/test_maintenance_master_log.sh
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
M=$HERE/modules/system/maintenance
[ "$(id -u)" != 0 ] || { echo "FATAL: run as a normal user"; exit 1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
export MASTER_LOG_DIR=$T/mlog MASTER_LOG_JOURNAL=0 MASTER_LOG_CMD=$HERE/tools/master-log
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
lines() { if [ -f "$MASTER_LOG_DIR/master.jsonl" ]; then wc -l < "$MASTER_LOG_DIR/master.jsonl"; else echo 0; fi; }

# --- prune-sudo-io-logs.sh
export ROOT=$T/root SYSTEMCTL=true
D=$ROOT/var/log/sudo-io; mkdir -p "$D/00/00/01" "$ROOT/etc"
echo t > "$D/00/00/01/timing"; touch -t 202001010000 "$D/00/00/01/timing"
sh "$M/prune-sudo-io-logs.sh" run --days 30 --dry-run >/dev/null 2>&1
check "dry run writes no line" '[ "$(lines)" = 0 ]'
sh "$M/prune-sudo-io-logs.sh" run --days 30 >/dev/null 2>&1
check "pruning writes one line" '[ "$(lines)" = 1 ]'
check "line is maintenance.pruned level 1" 'grep -q "\"kind\": *\"maintenance.pruned\"" "$MASTER_LOG_DIR/master.jsonl" && grep -q "\"level\": *1[,}]" "$MASTER_LOG_DIR/master.jsonl" && grep -q "removed 1 sudo" "$MASTER_LOG_DIR/master.jsonl"'
rm -rf "$MASTER_LOG_DIR"   # the writer folds a repeat of one line, so start clean
sh "$M/prune-sudo-io-logs.sh" run --days 30 >/dev/null 2>&1
check "quiet run (nothing old) writes no line" '[ "$(lines)" = 0 ]'
MASTER_LOG_CMD=/nonexistent sh "$M/prune-sudo-io-logs.sh" run --days 30 >/dev/null 2>&1
check "missing writer does not fail the run" '[ $? = 0 ]'

# --- run-maintenance-while-claude-stopped.sh (root faked)
B=$T/bin; mkdir -p "$B" "$T/jobs" "$T/home/.local/state/claude-setup"
printf '#!/bin/sh\n[ "$1" = -u ] && { echo 0; exit 0; }\nexec /usr/bin/id "$@"\n' > "$B/id"
printf '#!/bin/sh\nshift 2; exec "$@"\n' > "$B/runuser"
printf '#!/bin/sh\necho "x:x:0:0::%s:/bin/sh"\n' "$T/home" > "$B/getent"
chmod +x "$B"/*
printf 'exit 0\n' > "$T/jobs/apply-system-updates.sh"
printf 'exit 3\n' > "$T/jobs/install-dev-tools.sh"
run() { PATH=$B:$PATH MAINT_USER=u JOBDIR=$T/jobs LOGROOT=$T/maint CLAUDE_LOCK=$T/lock \
  CLAUDE_COMM=nosuchproc WAIT_SECS=3 KERNEL_CHECK="echo no" sh "$M/run-maintenance-while-claude-stopped.sh" "$@" >/dev/null 2>&1; }
printf '#!/bin/sh\necho "$*" >> "%s/logger.calls"\n' "$T" > "$B/logger"
printf '#!/bin/sh\necho called >> "%s/ml.calls"\n' "$T" > "$T/fake-ml"
chmod +x "$B/logger" "$T/fake-ml"
rm -rf "$MASTER_LOG_DIR"
run updates
check "all jobs ok: no failed line" '! grep -q maintenance.failed "$T/logger.calls"'
MASTER_LOG_CMD=$T/fake-ml run updates dev-tools
check "failed job: logger gets the line" '[ "$(grep -c maintenance.failed "$T/logger.calls")" = 1 ] && grep -qx -- "-t claude-maint maintenance.failed job dev-tools exit 3" "$T/logger.calls"'
check "failed job: runner calls no master-log" '[ ! -e "$T/ml.calls" ] && [ "$(lines)" = 0 ]'
printf '#!/bin/sh\nexit 1\n' > "$B/logger"
run updates dev-tools
check "failing logger: exit code unchanged (1)" '[ $? = 1 ]'

echo "passed $pass, failed $fail"; [ "$fail" = 0 ]
