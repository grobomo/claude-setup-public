#!/bin/sh
# check-report-jobs-on.sh (#2854): fails, one line per job, when a
# retired-units.d line folds a job into weekly-report.timer but the
# job's enable file is missing (the job would never run).
# Env: RETIRED_DIR, ON_DIR (tests).
here=$(cd "$(dirname "$0")" && pwd)
rd=${RETIRED_DIR:-$here/../../../claude/continuous-work/retired-units.d}
on=${ON_DIR:-$HOME/.config/claude-setup/weekly-report.d}
bad=0
for f in "$rd"/*; do
  [ -f "$f" ] || continue
  while read -r n new _; do
    [ "$new" = weekly-report.timer ] || continue
    [ -e "$on/$n" ] || { echo "job off: $n (no $on/$n)"; bad=1; }
  done <"$f"
done
[ $bad = 0 ] && echo ok
exit $bad
