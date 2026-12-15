#!/bin/sh
# export-selinux-denials.sh v1 (#6, #494)
# Root copies the SELinux denials (AVC and USER_AVC audit records)
# since a date into a file that one group may read, so Claude can
# review them (plan: wiki/plans/selinux.md, step 2) without root.
# Installed by the approval queue as a fixed root-owned script,
# /usr/local/sbin/claude-export-selinux-denials (wiki/queue/6.steps).
#
#   claude-export-selinux-denials YYYY-MM-DD GROUP
#
# Writes /var/log/claude-selinux/denials.txt (dir root 755, file
# root:GROUP 640, replaced whole on each run) and prints the number
# of records. No denials = empty file, exit 0.
# Test hooks, IGNORED when run as root: ROOT=DIR (write under DIR),
# AUDIT_LOG=FILE (ausearch reads FILE instead of the audit log),
# AUSEARCH=CMD (a fake ausearch).
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
fail() { echo "export-selinux-denials: $*" >&2; exit 1; }
AU=ausearch
if [ "$(id -u)" = 0 ]; then R=""; IF=""
else
  R=${ROOT:-}; IF=${AUDIT_LOG:-}; AU=${AUSEARCH:-ausearch}
  [ -n "$R" ] || fail "run as root (from a gsu plan)"
fi
[ $# = 2 ] || fail "usage: YYYY-MM-DD GROUP"
printf '%s\n' "$1" | grep -qxE '20[0-9]{2}-[01][0-9]-[0-3][0-9]' \
  || fail "date must be YYYY-MM-DD: $1"
printf '%s\n' "$2" | grep -qxE '[a-z_][a-z0-9_-]{0,31}' \
  || fail "bad group name: $2"
G=$2
getent group "$G" > /dev/null || fail "no such group: $G"
# ausearch reads -ts in the locale's %x format. In the C locale that
# is MM/DD/YY: "12/01/2026" and "2026-12-01" are refused (#494).
y=${1%%-*}; md=${1#*-}
ts="${md%-*}/${md#*-}/${y#20}"

D=$R/var/log/claude-selinux
F=$D/denials.txt
# Root must not follow a planted link out of place.
for p in "$D" "$F"; do [ ! -L "$p" ] || fail "$p is a symlink"; done
mkdir -p "$D"
[ -n "$R" ] || chown root:root "$D"
chmod 755 "$D"
tmp=$(mktemp "$D/.denials.XXXXXX")
set -- -m avc,user_avc -ts "$ts"
[ -z "$IF" ] || set -- "$@" -if "$IF"
rc=0
"$AU" "$@" > "$tmp" 2> "$tmp.err" || rc=$?
# exit 1 + "<no matches>" on stderr = no denials (not an error)
if [ "$rc" = 1 ] && grep -q '<no matches>' "$tmp.err"; then
  : > "$tmp"
elif [ "$rc" != 0 ]; then
  cat "$tmp.err" >&2; rm -f "$tmp" "$tmp.err"
  fail "ausearch failed (exit $rc)"
fi
rm -f "$tmp.err"
chgrp "$G" "$tmp"
chmod 640 "$tmp"
mv -f "$tmp" "$F"
n=$(grep -c '^type=' "$F" || true)
echo "$n denial record(s) since $ts (MM/DD/YY) in $F"
