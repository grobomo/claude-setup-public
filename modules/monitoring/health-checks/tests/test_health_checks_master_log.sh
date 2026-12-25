#!/bin/sh
# #2925: run-health-checks.py writes master-log lines (stub writer).
# Usage: bash modules/monitoring/health-checks/tests/test_health_checks_master_log.sh
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
# Sandbox repo root: runner + stub checks + board_repo.
mkdir -p "$T/root/tools" "$T/root/modules/monitoring"
cp -r "$D" "$T/root/modules/monitoring/health-checks"
cp "$D/../../../tools/board_repo.py" "$T/root/tools/"
C=$T/root/modules/monitoring/health-checks
printf '#!/bin/sh\necho boom\nexit 1\n' > "$C/checks/bad"
printf '#!/bin/sh\necho fine\n' > "$C/checks/good"
chmod +x "$C/checks/bad" "$C/checks/good"
printf 'bad-one 1m log - bad\ngood-one 1m log - good\n' > "$C/c.conf"
printf '#!/bin/sh\necho "$@" >> %s/ml\n' "$T" > "$T/w"
chmod +x "$T/w"
export HEALTH_CONF="$C/c.conf" HEALTH_STATE="$T/s/h.json"
export REPO=o/board MASTER_LOG_CMD="$T/w" HEALTH_CARD_CMD=true
R=$C/run-health-checks.py
fail=0
t() { if [ "$2" = "$3" ]; then echo "ok   $1"; else
  echo "FAIL $1 (got $3, want $2)"; fail=1; fi; }
HEALTH_NOW=1000000000 python3 -I "$R" --run bad-one >/dev/null 2>&1 && rc=0 || rc=$?
t "failing check exits 1" 1 "$rc"
t "one check_failed line" 1 "$(grep -c '^add health health.check_failed 1 bad-one boom' "$T/ml" || true)"
# Timer pass an hour later: both checks are due.
HEALTH_NOW=1000003600 python3 -I "$R" >/dev/null 2>&1 || true
t "run_done line" 1 "$(grep -c '^add health health.run_done 0 run-health-checks 1 passed, 1 failed' "$T/ml" || true)"
MASTER_LOG_CMD=/nonexistent HEALTH_NOW=1000000000 python3 -I "$R" --run bad-one >/dev/null 2>&1 && rc=0 || rc=$?
t "missing writer keeps exit 1" 1 "$rc"
exit $fail
