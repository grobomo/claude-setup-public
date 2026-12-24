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
mkdir -p "$T/modules/claude/continuous-work"
printf 'a-user x\nb-clean x\n' >"$T/modules/claude/continuous-work/retired-units.txt"
want=$(printf 'a-user\tdone\tmodules/clock/user-jobs.d/a-user\nb-clean\tdone\tmodules/monitoring/cleanups/run-cleanups.sh:3\nc-none\topen\t-')
got=$(FOLD_ROOT=$T "$D/tools/report-fold-progress"); rc=$?
if [ "$got" = "$want" ] && [ $rc = 0 ]; then echo "ok   fixture"; else echo "FAIL fixture: $got"; exit 1; fi
# #2573: comment, say text, half, retired txt, retired.d
mkdir -p "$T/modules/claude/continuous-work/retired-units.d"
printf 'p-comm.timer\tfold\tx\nq-say.timer\tfold\tx\nr-half.timer\tfold\tx\ns-txt.timer\tfold\tx\nt-dir.timer\tfold\tx\n' >"$T/wiki/inventory/timers.tsv"
printf '#!/bin/bash\n  # p-comm old\nsay "q-say is gone"\nr-half 1\ns-txt 1\nt-dir 1\n' >"$T/modules/monitoring/cleanups/run-cleanups.sh"
printf '# hdr\ns-txt s-new #1\n' >"$T/modules/claude/continuous-work/retired-units.txt"
: >"$T/modules/claude/continuous-work/retired-units.d/t-dir"
want=$(printf 'p-comm\topen\t-\nq-say\topen\t-\nr-half\thalf\tmodules/monitoring/cleanups/run-cleanups.sh:4\ns-txt\tdone\tmodules/monitoring/cleanups/run-cleanups.sh:5\nt-dir\tdone\tmodules/monitoring/cleanups/run-cleanups.sh:6')
got=$(FOLD_ROOT=$T "$D/tools/report-fold-progress")
if [ "$got" = "$want" ]; then echo "ok   states"; else echo "FAIL states: $got"; exit 1; fi
# real repo: the five names the #2557 card lists must not be open
real=$("$D/tools/report-fold-progress")
for n in claude-usage-report run-security-guard queue-ask secretary renew-server-cert; do
  if printf '%s\n' "$real" | grep -q "^$n	open"; then echo "FAIL real repo: $n open"; exit 1; fi
done
echo "ok   real repo runners"
# secretary left this check: #2580 retired its timer, so done is right
if printf '%s\n' "$real" | grep -q "^run-health-checks	done"; then echo "FAIL real repo: run-health-checks done"; exit 1; fi
echo "ok   real repo not done"
