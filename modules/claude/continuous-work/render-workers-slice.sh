#!/bin/sh
# render-workers-slice.sh (#1622, from #1620): print the user unit
# claude-workers.slice, sized from the host's RAM.
# Usage: sh render-workers-slice.sh [MEMTOTAL_KB]
#   MEMTOTAL_KB defaults to MemTotal in /proc/meminfo (tests pass fakes).
#   APP_MAX_MB   what the apps may use (default 320: comms-app.service
#                160M + comms-app-dev.service 160M).
# Formula (MB, integer division):
#   MemoryMax  = 70% of MemTotal - APP_MAX_MB   (at least 256)
#   MemoryHigh = 90% of MemoryMax               (the kernel slows the
#                slice first, then kills at Max)
# The other 30% of RAM stays for the kernel, sshd, the manager session.
# Sources: systemd.resource-control(5) MemoryHigh=/MemoryMax=, systemd.slice(5).
set -eu
kb=${1:-$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)}
app=${APP_MAX_MB:-320}
case $kb$app in *[!0-9]*|"") echo "render-workers-slice: bad number" >&2; exit 2 ;; esac
[ "$kb" -gt 0 ] || { echo "render-workers-slice: bad MemTotal" >&2; exit 2; }
max=$(( kb / 1024 * 70 / 100 - app ))
[ "$max" -ge 256 ] || max=256
high=$(( max * 90 / 100 ))
cat <<EOT
# managed by install-continuous-work.sh (#1622); do not edit
[Unit]
Description=Memory-capped slice for worker jobs (route scopes)

[Slice]
MemoryHigh=${high}M
MemoryMax=${max}M
EOT
