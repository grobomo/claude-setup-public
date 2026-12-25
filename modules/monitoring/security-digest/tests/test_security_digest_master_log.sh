#!/bin/bash
# #2977: post-security-digest.py writes master-log lines, best effort.
# shellcheck disable=SC2016,SC2034
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
printf '#!/bin/sh\ncat "$FJ"\n' > "$T/journalctl"
printf '#!/bin/sh\necho "<no matches>" >&2; exit 1\n' > "$T/ausearch"
printf '#!/bin/sh\n[ -e "$FAIL" ] && { echo HTTP 502 >&2; exit 1; }\necho {}\n' > "$T/gh"
printf '#!/bin/sh\necho "$*" >> "$LOG"\n' > "$T/mlog"
printf '#!/bin/sh\nexit 7\n' > "$T/badlog"
chmod +x "$T"/journalctl "$T"/ausearch "$T"/gh "$T"/mlog "$T"/badlog
: > "$T/j"
export JOURNALCTL=$T/journalctl AUSEARCH=$T/ausearch GH=$T/gh FJ=$T/j FAIL=$T/fail \
  LOG=$T/log DIGEST_REPO=o/p DIGEST_ISSUE=4 TZ=UTC MASTER_LOG_CMD=$T/mlog
P="python3 -I $D/post-security-digest.py"
$P >/dev/null 2>&1; rc=$?
check "post ok exits 0" '[ $rc = 0 ]'
check "digest.posted level 1, quiet" 'grep -q "add security-digest digest.posted 1 digest posted, quiet day" "$LOG"'
: > "$LOG"; touch "$FAIL"
$P >/dev/null 2>&1; rc=$?
check "failed post exits 1" '[ $rc = 1 ]'
check "digest.failed level 2" 'grep -q "add security-digest digest.failed 2 digest post failed, exit code 1" "$LOG"'
check "no posted line on failure" '! grep -q digest.posted "$LOG"'
rm "$FAIL"
MASTER_LOG_CMD=$T/badlog $P >/dev/null 2>&1; rc=$?
check "failing writer keeps exit 0" '[ $rc = 0 ]'
MASTER_LOG_CMD=$T/none $P >/dev/null 2>&1; rc=$?
check "missing writer keeps exit 0" '[ $rc = 0 ]'
touch "$FAIL"; MASTER_LOG_CMD=$T/badlog $P >/dev/null 2>&1; rc=$?
check "failing writer keeps exit 1 on failed post" '[ $rc = 1 ]'
echo "$pass passed, $fail failed"; [ $fail = 0 ]
