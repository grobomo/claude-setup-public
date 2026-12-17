#!/bin/sh
# add-journal-reader.sh (#1101, follow-up of #1096)
# Installed as /usr/local/sbin/claude-add-journal-reader (root:root
# 0755), run as one step of the approval queue (allowlisted).
#
# Adds the account that runs check-disk-usage.timer to group
# systemd-journal, so the disk monitor also searches the SYSTEM
# journal for ENOSPC errors (man systemd-journald, "Access Control":
# members of systemd-journal may read all journal files). Decision
# 0104.
#
# The account is NOT an argument: it is PLANUSER= in gsu's root-owned
# /etc/claude-sudo-window.conf (the manager account; the timer is its
# user unit), as claude-add-gsu-workers derives it. A caller cannot
# choose the account.
#
# Usage: claude-add-journal-reader [--undo]
# Idempotent. Prints "ok: USER in systemd-journal" (or "not in").
# Takes effect at the next start of the timer's service (group
# membership is read when the user manager starts the process).
set -eu
NAME=claude-add-journal-reader
GSUCONF=/etc/claude-sudo-window.conf
GROUP=systemd-journal

die() { echo "$NAME: $*" >&2; exit 1; }
UNDO=0
case $# in
  0) : ;;
  1) [ "$1" = --undo ] || die "only option: --undo"; UNDO=1 ;;
  *) die "usage: $NAME [--undo]" ;;
esac
[ "$(id -u)" -eq 0 ] || die "must run as root"
[ -f "$GSUCONF" ] || die "$GSUCONF missing: gsu not installed"
OWN=$(stat -c '%u' "$GSUCONF"); MODE=$(stat -c '%A' "$GSUCONF")
[ "$OWN" = 0 ] || die "$GSUCONF must be owned by root"
case $MODE in ?????-??-?) : ;; *) die "$GSUCONF must not be group/other writable" ;; esac
U=$(sed -n 's/^PLANUSER=//p' "$GSUCONF" | head -n 1)
printf '%s\n' "$U" | grep -qxE '[a-z_][a-z0-9_-]{0,31}' \
  || die "no valid PLANUSER= in $GSUCONF"
uid=$(id -u "$U" 2>/dev/null) || die "unknown user '$U'"
[ "$uid" != 0 ] || die "refusing root"
getent group "$GROUP" >/dev/null || die "group $GROUP missing (systemd not installed?)"

member() { id -nG "$U" | tr ' ' '\n' | grep -qx "$GROUP"; }
if [ "$UNDO" = 1 ]; then
  if member; then gpasswd -d "$U" "$GROUP" >/dev/null; fi
  member && die "$U still in $GROUP"
  echo "ok: $U not in $GROUP"
else
  if ! member; then usermod -aG "$GROUP" "$U"; fi
  member || die "$U not in $GROUP after usermod"
  echo "ok: $U in $GROUP"
fi
