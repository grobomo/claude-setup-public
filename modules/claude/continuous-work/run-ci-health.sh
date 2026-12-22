#!/bin/bash
# run-ci-health.sh: the CI jobs of ci-health.timer, in turn, each when
# it is due (#1889, part of #1728; same shape as run-cleanups.sh).
# The timer fires every 5 min. A job with a number period runs when
# its last start is at least PERIOD seconds ago (stamp file); a job
# with "@HH:MM" runs once a day, at the first tick after HH:MM local.
# The stamp is written before the run: a failing job waits for its
# next slot instead of retrying every tick. A failing job never stops
# the rest; exit 1 if any failed, so the unit's OnFailure= fires.
# Exit 75 (TEMPFAIL, a GitHub blip, #1520) counts as ok. An "@HH:MM"
# job that exits 75 loses its stamp, so the next tick retries it the
# same day; at most TRIES runs a day (count in NAME.tries), #2207.
# Env (tests): CI_HEALTH_STATE dir, CI_HEALTH_JOBS file of
#   "name period timeout cmd..." lines, CI_HEALTH_NOW (epoch).
set -u
R=$(cd "$(dirname "$0")/../../.." && pwd)
RA=$R/modules/claude/role-agents
S=${CI_HEALTH_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/claude-setup/ci-health}
mkdir -p "$S" || exit 1
SLACK=10
TRIES=6
jobs() {
  if [ -n "${CI_HEALTH_JOBS:-}" ]; then cat "$CI_HEALTH_JOBS"; return; fi
  cat <<JOBS
watch-ci-failures 300 4m /usr/bin/python3 -I $RA/watch-ci-failures.py
role-agent-ci 600 30m /usr/bin/python3 -I $RA/trigger-role-agent.py ci
report-ci-health @06:30 10m /usr/bin/python3 -I $R/tools/report-ci-health --file
JOBS
}
# due PERIOD LAST NOW: exit 0 when the job should run now
due() {
  case $1 in
    @*) local at today
        at=$(date -d "@$3" +%F)
        today=$(date -d "$at ${1#@}" +%s) || return 1
        [ "$3" -ge "$today" ] && [ "$2" -lt "$today" ] ;;
    *) [ $(($3 - $2)) -ge $(($1 - SLACK)) ] ;;
  esac
}
: >"$S/failed"
bad=0
while read -r name period tmo cmd; do
  [ -n "$name" ] || continue
  now=${CI_HEALTH_NOW:-$(date +%s)}
  last=$(cat "$S/$name.stamp" 2>/dev/null || echo 0)
  due "$period" "$last" "$now" || continue
  echo "$now" >"$S/$name.stamp"
  # shellcheck disable=SC2086
  timeout "$tmo" $cmd </dev/null; rc=$?
  if [ $rc = 75 ] && [ "${period#@}" != "$period" ]; then
    day=$(date -d "@$now" +%F); n=0
    { read -r d c <"$S/$name.tries"; } 2>/dev/null && [ "$d" = "$day" ] && n=$c
    n=$((n + 1)); echo "$day $n" >"$S/$name.tries"
    if [ "$n" -lt $TRIES ]; then
      rm -f "$S/$name.stamp"
      echo "ci-health: job $name blip (exit 75), retry $n/$TRIES next tick" >&2
    fi
  fi
  if [ $rc != 0 ] && [ $rc != 75 ]; then
    echo "ci-health: job $name failed (exit $rc)" >&2
    echo "$name" >>"$S/failed"
    bad=1
  fi
done < <(jobs)
exit $bad
