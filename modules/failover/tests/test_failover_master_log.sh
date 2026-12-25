#!/bin/bash
# Tests for the master-log lines of promote, fence-self, the restic backup and
# the config snapshot (#2934). Temp log path only; exit codes must not change.
# shellcheck disable=SC2016,SC2034  # checks are eval strings
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
export MASTER_LOG_DIR=$T/ml MASTER_LOG_JOURNAL=0 HOME=$T/home
mkdir -p "$HOME"
L=$T/ml/master.jsonl
printf '#!/bin/sh\nexit 3\n' > "$T/bad"; chmod +x "$T/bad"

# promote: every step but announce recorded done, so no hub is needed
P=$T/p; mkdir -p "$P"
echo '{"done":["check","fence","epoch","restore","hubfence","clock","verify"],"epoch":7,"from":6,"fenced_by":"ssh"}' > "$P/promote.state"
PROMOTE_DIR=$P PROMOTE_PING_CMD=true python3 -I "$R/modules/failover/promote" --go >/dev/null; rc=$?
chk "promote ok: exit 0" '[ $rc = 0 ]'
chk "promote: one failover.promoted line, level 3, part alarms" '[ "$(wc -l < "$L")" = 1 ] && grep -q failover.promoted "$L" && grep -q "\"alarms\"" "$L" && grep -Eq "\"(level|lvl)\": ?3" "$L"'
rm -f "$L"
PROMOTE_DIR=$T/p2 python3 -I "$R/modules/failover/promote" >/dev/null 2>&1; rc=$?
chk "promote refused (no --go): exit 1, no line" '[ $rc = 1 ] && [ ! -s "$L" ]'
echo '{"done":["check","fence","epoch","restore","hubfence","clock","verify"],"epoch":7,"from":6}' > "$P/promote.state"
MASTER_LOG_CMD=$T/bad PROMOTE_DIR=$P PROMOTE_PING_CMD=true python3 -I "$R/modules/failover/promote" --go >/dev/null; rc=$?
chk "promote with failing writer: exit still 0" '[ $rc = 0 ]'
MASTER_LOG_CMD=$T/missing PROMOTE_DIR=$P PROMOTE_PING_CMD=true python3 -I "$R/modules/failover/promote" --go >/dev/null; rc=$?
chk "promote with missing writer: exit still 0" '[ $rc = 0 ]'

# fence-self
export FENCE_STOP_CLOCK_CMD=true FENCE_STOP_HUB_CMD=true FENCE_DB=$T/none.db
python3 -I "$R/modules/failover/fence-self" >/dev/null; rc=$?
chk "fence ok: exit 0, failover.fenced level 3" '[ $rc = 0 ] && grep -q failover.fenced "$L" && grep -Eq "\"(level|lvl)\": ?3" "$L"'
rm -f "$L"
FENCE_STOP_HUB_CMD=false python3 -I "$R/modules/failover/fence-self" >/dev/null 2>&1; rc=$?
chk "fence failed: exit 2, no line" '[ $rc = 2 ] && [ ! -s "$L" ]'
MASTER_LOG_CMD=$T/bad python3 -I "$R/modules/failover/fence-self" >/dev/null; rc=$?
chk "fence with failing writer: exit still 0" '[ $rc = 0 ]'

# restic backup
mkdir -p "$HOME/.config/claude-setup"; echo pw > "$T/pw"; chmod 600 "$T/pw"
printf 'RESTIC_REPOSITORY=%s/repo\nRESTIC_PASSWORD_FILE=%s/pw\nBACKUP_INVENTORY=no\nBACKUP_PROJECTS=no\nBACKUP_EXTRA_PATHS=%s\n' "$T" "$T" "$T/pw" > "$HOME/.config/claude-setup/backup.conf"
printf '#!/bin/sh\nexit %s\n' '${FAKE_RC:-0}' > "$T/restic"; chmod +x "$T/restic"
rm -f "$L"; FAKE_RC=0 RESTIC=$T/restic bash "$R/modules/backup/restic/backup-claude-state.sh" >/dev/null; rc=$?
chk "backup ok: exit 0, job.done level 1" '[ $rc = 0 ] && grep -q job.done "$L" && grep -q backup-claude-state "$L" && grep -Eq "\"(level|lvl)\": ?1" "$L"'
rm -f "$L"; FAKE_RC=1 RESTIC=$T/restic bash "$R/modules/backup/restic/backup-claude-state.sh" >/dev/null; rc=$?
chk "backup failed: exit 1 kept, job.failed level 2" '[ $rc = 1 ] && grep -q job.failed "$L" && grep -Eq "\"(level|lvl)\": ?2" "$L"'
rm -f "$L"; FAKE_RC=1 MASTER_LOG_CMD=$T/bad RESTIC=$T/restic bash "$R/modules/backup/restic/backup-claude-state.sh" >/dev/null; rc=$?
chk "backup failed + failing writer: exit still 1" '[ $rc = 1 ]'

# config snapshot: no --repo and no --dry-run is a usage error (exit 2)
rm -f "$L"; python3 -I "$R/modules/backup/config-snapshot/save-personal-configs.py" >/dev/null 2>&1; rc=$?
chk "snapshot usage error: exit 2, job.failed" '[ $rc = 2 ] && grep -q job.failed "$L" && grep -q save-personal-configs "$L"'
rm -f "$L"; python3 -I "$R/modules/backup/config-snapshot/save-personal-configs.py" --dry-run --local-root "$T/snap" >/dev/null 2>&1
chk "snapshot dry-run writes no line" '[ ! -s "$L" ]'

# rules fixture: the shipped alarms rules map both kinds to level 3
python3 -I - "$R" <<'PY'
import sys, os
sys.path.insert(0, os.path.join(sys.argv[1], "modules/pain"))
import master_log_rules as M
f = M.Filter(raiser=lambda e, l: None)
for i, k in enumerate(("failover.promoted", "failover.fenced")):
    r = f.process({"ts": "2026-12-25T00:00:0%dZ" % i, "part": "alarms", "kind": k, "level": 1, "subject": "hub", "msg": "m"})
    assert r["level"] == 3, (k, r)
PY
chk "rules: promoted and fenced map to level 3" '[ $? = 0 ]'
exit $fail
