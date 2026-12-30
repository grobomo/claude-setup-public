#!/bin/bash
# run-cleanups.sh: run each cleanup job in turn, when it is due
# (#1861, part of #1728). The timer fires every minute; each job
# keeps its old cadence through a stamp file (a job runs when its
# last start is at least PERIOD seconds ago). A failing job never
# stops the rest; the script exits 1 if any failed, so the service's
# OnFailure= (cleanups-failed.service) raises the pain call.
# Timeouts use GNU timeout syntax (s, m, h, d), not systemd's (3min).
# The stamp is written before the run on purpose: a job that fails
# fast must not retry every minute (a broken job would hammer the
# host and re-raise the pain call 1440 times a day).
# Retry rule (#2001): a failed job is due again after
# min(period, RETRY) seconds (RETRY default 3600), so a slow job
# (daily, weekly) is not hidden for a whole period by one failure;
# a job that fails every time runs at most once per RETRY.
# Env (tests): CLEANUPS_STATE dir, CLEANUPS_ROOT repo root,
#   CLEANUPS_RETRY seconds (default 3600),
#   CLEANUPS_JOBS file of "name period_s timeout cmd..." lines,
#   CLEANUPS_DETACH job names started detached (default
#   clock-user-jobs), SYSTEMD_RUN, SYSTEMCTL.
# Detached jobs (#2655, decision 0205): the 15-min clock lane can
# run for minutes, and an active unit is not restarted, so inline
# it stalled the 1-min lane. It starts as transient unit NAME-run
# (systemd-run --no-block, RuntimeMaxSec=timeout, flock -n on its
# own lock) and this script returns at once. Still active: skip.
# Any inline job over 30 s prints one line (name, seconds).
# Order matters: jobs run in list order, so clock-user-fast (the
# 1-min clock lane, user-jobs-fast.d, decision 0198) is first and
# a slow job never delays it.
set -u
R=${CLEANUPS_ROOT:-$(cd "$(dirname "$0")/../../.." && pwd)}
B=${XDG_STATE_HOME:-$HOME/.local/state}
S=${CLEANUPS_STATE:-$B/claude-setup/cleanups}
mkdir -p "$S" || exit 1
SLACK=10
RETRY=${CLEANUPS_RETRY:-3600}
DETACH=" ${CLEANUPS_DETACH-clock-user-jobs} "
# A transient unit does not inherit the caller's env, so jobs
# lost PATH and GH (gh not found, #3133). --setenv=NAME with no
# value makes systemd-run copy it from this env; GH only if set.
detach() { # name tmo cmd...: start as a transient unit
  local n=$1 t=$2; shift 2
  if "${SYSTEMCTL:-systemctl}" --user is-active --quiet "$n-run.service"; then
    echo "cleanups: $n still running, skipped"; return 0
  fi
  local env=(--setenv=PATH)
  [ -n "${GH:-}" ] && env+=(--setenv=GH)
  "${SYSTEMD_RUN:-/usr/bin/systemd-run}" --user --quiet --collect \
    --no-block --unit="$n-run" -p RuntimeMaxSec="$t" "${env[@]}" \
    /usr/bin/flock -n "$S/$n.lock" "$@"
}
jobs() {
  if [ -n "${CLEANUPS_JOBS:-}" ]; then cat "$CLEANUPS_JOBS"; return; fi
  cat <<JOBS
clock-user-fast 60 6m /usr/bin/env CLOCK_JOBS_DIR=$R/modules/clock/user-jobs-fast.d CLOCK_STATE_DIR=$B/claude-setup/clock-user-fast /usr/bin/python3 -I $R/modules/clock/jobs.py --run-due
snapshot-disk-fill 60 3m /usr/bin/python3 -I $R/modules/monitoring/disk-monitor/snapshot-disk-fill.py
log-memory-hogs 120 1m /usr/bin/python3 -I $R/tools/log-memory-hogs
check-disk-usage 900 5m /usr/bin/python3 -I $R/modules/monitoring/disk-monitor/check-disk-usage.py
archive-done-cards 86400 5m /usr/bin/python3 -I $R/tools/board archive-done
clean-claude-scratch 86400 10m /usr/bin/python3 -I $R/modules/monitoring/disk-monitor/clean-claude-scratch.py
janitor 86400 10m /usr/bin/python3 -I $R/modules/monitoring/janitor/run-janitor.py --apply
set-transcript-retention 86400 2m /bin/sh $R/modules/claude/claude-user/set-transcript-retention.sh $HOME
prune-podman-images 604800 10m /usr/bin/podman image prune -f
prune-unpinned-images 604800 5m /bin/bash $R/tools/prune-unpinned-images --apply
gh-limit-alert 600 3m /usr/bin/python3 -I $R/tools/alert-gh-limit
clock-user-jobs 900 25m /usr/bin/env CLOCK_JOBS_DIR=$R/modules/clock/user-jobs.d CLOCK_STATE_DIR=$B/claude-setup/clock-user-jobs /usr/bin/python3 -I $R/modules/clock/jobs.py --run-due
JOBS
}
: >"$S/failed"
bad=0
while read -r name period tmo cmd; do
  [ -n "$name" ] || continue
  now=$(date +%s)
  last=$(cat "$S/$name.stamp" 2>/dev/null || echo 0)
  [ $((now - last)) -ge $((period - SLACK)) ] || continue
  echo "$now" >"$S/$name.stamp"
  t0=$SECONDS
  if [ "${DETACH#* "$name" }" != "$DETACH" ]; then
    # shellcheck disable=SC2086
    detach "$name" "$tmo" $cmd
  else
    # shellcheck disable=SC2086
    timeout "$tmo" $cmd
  fi
  rc=$?
  [ $((SECONDS - t0)) -le 30 ] ||
    echo "cleanups: job $name took $((SECONDS - t0)) s"
  if [ $rc != 0 ]; then
    echo "cleanups: job $name failed" >&2
    echo "$name" >>"$S/failed"
    # back-date the stamp so the job is due after RETRY, not period
    [ "$period" -le "$RETRY" ] ||
      echo $((now + RETRY - period + SLACK)) >"$S/$name.stamp"
    bad=1
  fi
done < <(jobs)
exit $bad
