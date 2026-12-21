#!/bin/bash
# run-cleanups.sh: run each cleanup job in turn, when it is due
# (#1861, part of #1728). The timer fires every minute; each job
# keeps its old cadence through a stamp file (a job runs when its
# last start is at least PERIOD seconds ago). A failing job never
# stops the rest; the script exits 1 if any failed, so the service's
# OnFailure= (cleanups-failed.service) raises the pain call.
# Env (tests): CLEANUPS_STATE dir, CLEANUPS_ROOT repo root,
#   CLEANUPS_JOBS file of "name period_s timeout cmd..." lines.
set -u
R=${CLEANUPS_ROOT:-$(cd "$(dirname "$0")/../../.." && pwd)}
S=${CLEANUPS_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/claude-setup/cleanups}
mkdir -p "$S" || exit 1
SLACK=10
jobs() {
  if [ -n "${CLEANUPS_JOBS:-}" ]; then cat "$CLEANUPS_JOBS"; return; fi
  cat <<JOBS
snapshot-disk-fill 60 3min /usr/bin/python3 -I $R/modules/monitoring/disk-monitor/snapshot-disk-fill.py
log-memory-hogs 120 1min /usr/bin/python3 -I $R/tools/log-memory-hogs
check-disk-usage 900 5min /usr/bin/python3 -I $R/modules/monitoring/disk-monitor/check-disk-usage.py
archive-done-cards 86400 5min /usr/bin/python3 -I $R/tools/board archive-done
clean-claude-scratch 86400 10min /usr/bin/python3 -I $R/modules/monitoring/disk-monitor/clean-claude-scratch.py
prune-podman-images 604800 10min /usr/bin/podman image prune -f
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
  # shellcheck disable=SC2086
  if ! timeout "$tmo" $cmd; then
    echo "cleanups: job $name failed" >&2
    echo "$name" >>"$S/failed"
    bad=1
  fi
done < <(jobs)
exit $bad
