#!/bin/sh
# start-maintenance-detached.sh (#4087)
# Root, pinned in a gsu batch: starts the maintenance runner as a timer-started
# transient unit and returns at once, so the batch ends first. The runner waits
# for Claude to stop and may reboot at the end, which would end a batch that ran
# it inline (allowlist.txt leaves claude-reboot out for the same reason).
# Usage: start-maintenance-detached.sh JOB...   (updates dev-tools prereqs openscap claude-code)
# Only these job names and only the root-owned runner copy can be started.
set -u
[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
[ $# -gt 0 ] || { echo "usage: $0 JOB..."; exit 2; }
for j in "$@"; do
  case "$j" in updates|dev-tools|prereqs|openscap|claude-code) ;; *) echo "unknown job: $j"; exit 2 ;; esac
done
exec /usr/bin/systemd-run --unit=claude-maint --on-active=90s \
  /usr/local/lib/claude-maint/run-maintenance-while-claude-stopped.sh "$@"
