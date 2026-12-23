#!/bin/sh
# measure-disk.sh v2 (#721, #2356; step 1 of wiki/plans/disk-under-70.md, #719)
# Read-only: root measures what fills the root disk (du -sh of the
# places that hold logs and caches, plus df /, then du -xm -d1 of
# the other workers' homes, /var/lib and /var/log/sudo-io|audit, /var/tmp) and writes it to a file
# that one group may read, so Claude can plan without root.
# Installed by the approval queue as a fixed root-owned script,
# /usr/local/sbin/claude-measure-disk (wiki/queue/721.steps).
#
#   claude-measure-disk GROUP
#
# Writes /var/log/claude-disk/measure.txt (dir root 755, file
# root:GROUP 640, replaced whole on each run). Changes nothing else.
# Test hooks, IGNORED when run as root: ROOT=DIR (write and measure
# under DIR instead of /).
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
fail() { echo "measure-disk: $*" >&2; exit 1; }
if [ "$(id -u)" = 0 ]; then R=""
else
  R=${ROOT:-}
  [ -n "$R" ] || fail "run as root (from a gsu plan)"
fi
[ $# = 1 ] || fail "usage: GROUP"
printf '%s\n' "$1" | grep -qxE '[a-z_][a-z0-9_-]{0,31}' \
  || fail "bad group name: $1"
G=$1
getent group "$G" > /dev/null || fail "no such group: $G"

D=$R/var/log/claude-disk
F=$D/measure.txt
# Root must not follow a planted link out of place.
for p in "$D" "$F"; do [ ! -L "$p" ] || fail "$p is a symlink"; done
mkdir -p "$D"
[ -n "$R" ] || chown root:root "$D"
chmod 755 "$D"
tmp=$(mktemp "$D/.measure.XXXXXX")
trap 'rm -f "$tmp"' EXIT INT TERM
{
  echo "# claude-measure-disk: $(date -u +%Y-%m-%dT%H:%MZ)"
  echo "## df /"
  df -h "${R:-/}"
  echo "## du -sh (one filesystem, -x; sorted by name)"
  # Every /var/log entry, then the other places from the plan.
  for p in "$R"/var/log/* "$R"/var/log/sudo-io "$R"/var/log/audit \
           "$R"/home/* "$R"/var/lib/systemd/coredump "$R"/var/cache/dnf \
           "$R"/tmp "$R"/var/tmp; do
    [ -e "$p" ] || continue
    [ ! -L "$p" ] || continue
    echo "$p"
  done | sort -u | while IFS= read -r p; do
    du -sxh "$p" 2>&1 || true
  done
  echo "## du -xm -d1 (MB, one level, one filesystem)"
  for p in /home/claude2 /home/claude3 /home/claude4 /var/lib \
           /var/log/sudo-io /var/log/audit /var/tmp; do
    [ -e "$R$p" ] || continue
    [ ! -L "$R$p" ] || continue
    echo "$R$p"
  done | while IFS= read -r p; do
    du -xm -d1 "$p" 2>&1 || true
  done
} > "$tmp" 2>&1
chgrp "$G" "$tmp"
chmod 640 "$tmp"
mv -f "$tmp" "$F"
trap - EXIT INT TERM
echo "measured: $(sed '1,/^## du/d' "$F" | grep -c .) paths, written to $F"
