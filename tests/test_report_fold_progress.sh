#!/bin/bash
# Tests for tools/report-fold-progress (#2551).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/wiki/inventory" "$T/modules/clock/jobs.d" "$T/modules/clock/user-jobs.d" "$T/modules/monitoring/cleanups" "$T/modules/monitoring/health-checks"
printf 'a-user.timer\tfold\tclock\nb-clean.timer\tfold\tcleanups\nc-none.timer\tfold\tclock\nkeepme.timer\tkeep\tx\n' >"$T/wiki/inventory/timers.tsv"
: >"$T/modules/clock/user-jobs.d/a-user"
printf '#!/bin/bash\nx\nb-clean 60 1m true\n' >"$T/modules/monitoring/cleanups/run-cleanups.sh"
: >"$T/modules/monitoring/health-checks/checks.conf"
want=$(printf 'a-user\tdone\tmodules/clock/user-jobs.d/a-user\nb-clean\tdone\tmodules/monitoring/cleanups/run-cleanups.sh:3\nc-none\topen\t-')
got=$(FOLD_ROOT=$T "$D/tools/report-fold-progress"); rc=$?
if [ "$got" = "$want" ] && [ $rc = 0 ]; then echo "ok   fixture"; else echo "FAIL fixture: $got"; exit 1; fi
# real repo: the five names the #2557 card lists must not be open
real=$("$D/tools/report-fold-progress")
for n in claude-usage-report run-security-guard queue-ask secretary renew-server-cert; do
  if printf '%s\n' "$real" | grep -q "^$n	open"; then echo "FAIL real repo: $n open"; exit 1; fi
done
echo "ok   real repo runners"
