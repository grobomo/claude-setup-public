#!/bin/sh
# setup-log-rotation.sh v2 (#721, steps 2-4 and 7 of
# wiki/plans/disk-under-70.md, part of #719)
# v2 (#1088): both stanzas set "dateformat -%Y%m%d-%s". The system
# logrotate.conf has "dateext" (suffix -YYYYMMDD); with the hourly
# timer a 2nd rotation on the same day then fails ("destination
# ...-20261217.gz already exists", rc=1), logrotate.service goes red
# and sudo.log grows uncapped. The epoch seconds make each suffix
# unique. A re-run of apply rewrites old drop-ins (put is atomic).
# Root caps the logs that filled the root disk: sudo.log (no rotation
# rule before) and /var/log/secure (weekly only, grew 1G in 2 days).
# Installed by the approval queue as a fixed root-owned script,
# /usr/local/sbin/claude-setup-log-rotation (wiki/queue/721.steps).
#
#   claude-setup-log-rotation apply      install, then check
#   claude-setup-log-rotation check      dry run of the whole config
#   claude-setup-log-rotation rollback   undo everything apply did
#
# What apply changes (rollback undoes each):
#  1. /etc/logrotate.d/claude-setup-sudo: /var/log/sudo.log,
#     size 200M, rotate 7, compress, dateformat, create 0600 root root
#  2. /etc/logrotate.d/claude-setup-secure: /var/log/secure with the
#     same options and a rsyslog reload; the line "/var/log/secure"
#     is removed from /etc/logrotate.d/rsyslog (a second stanza for
#     one file is an error). Original saved once in
#     /var/lib/claude-disk/rsyslog.orig.
#  3. logrotate.timer drop-in: OnCalendar=hourly, so "size 200M" is
#     a real cap (the stock timer runs once a day)
#  4. /etc/tmpfiles.d/tmp.conf (same name as the vendor file, so it
#     replaces it): /tmp and /var/tmp files older than 10 days go
#     (vendor: 10d and 30d)
# Idempotent. Never runs a bare "logrotate -f" (it forces EVERY
# config); check only does a dry run (-d) of the whole config (what
# the timer runs) and fails on "duplicate log entry". Never
# reboots, never restarts rsyslog.
# Test hooks, IGNORED when run as root: ROOT=DIR (all paths under
# DIR), LOGROTATE=CMD, SYSTEMCTL=CMD (fakes).
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
fail() { echo "setup-log-rotation: $*" >&2; exit 1; }
LR=logrotate; SC=systemctl
if [ "$(id -u)" = 0 ]; then R=""
else
  R=${ROOT:-}; LR=${LOGROTATE:-logrotate}; SC=${SYSTEMCTL:-systemctl}
  [ -n "$R" ] || fail "run as root (from a gsu plan)"
fi
[ $# = 1 ] || fail "usage: apply|check|rollback"
MARK='# managed by setup-log-rotation.sh (#721)'
LD=$R/etc/logrotate.d
SUDO_CONF=$LD/claude-setup-sudo
SECURE_CONF=$LD/claude-setup-secure
RSYS=$LD/rsyslog
STATE=$R/var/lib/claude-disk
TIMER=$R/etc/systemd/system/logrotate.timer.d/50-claude-hourly.conf
TMPF=$R/etc/tmpfiles.d/tmp.conf

# put FILE MODE: write stdin whole, atomically; refuse a symlink.
put() {
  [ ! -L "$1" ] || fail "$1 is a symlink"
  mkdir -p "$(dirname "$1")"
  t=$(mktemp "$1.XXXXXX")
  cat > "$t"; chmod "$2" "$t"; mv -f "$t" "$1"
}
opts() {
  printf '%s\n' '    size 200M' '    rotate 7' '    compress' \
    '    dateformat -%Y%m%d-%s' '    missingok' '    notifempty' \
    '    create 0600 root root'
}
check() {
  out=$("$LR" -d "$R/etc/logrotate.conf" 2>&1) \
    || { echo "$out" >&2; fail "logrotate -d failed"; }
  case $out in *"duplicate log entry"*)
    echo "$out" >&2; fail "duplicate log entry" ;;
  esac
  for f in /var/log/sudo.log /var/log/secure; do
    n=$(printf '%s\n' "$out" | grep -c "^rotating pattern: $f " || true)
    [ "$n" = 1 ] || fail "$f listed $n times (want 1)"
  done
  echo "check ok: sudo.log and secure each listed once"
}

case $1 in
apply)
  { echo "$MARK"; echo '/var/log/sudo.log {'; opts; echo '}'; } \
    | put "$SUDO_CONF" 0644
  { echo "$MARK"; echo '/var/log/secure {'; opts
    echo '    sharedscripts'; echo '    postrotate'
    echo '        /usr/bin/systemctl reload rsyslog.service >/dev/null 2>&1 || true'
    echo '    endscript'; echo '}'; } | put "$SECURE_CONF" 0644
  if [ -f "$RSYS" ] && grep -qx '/var/log/secure' "$RSYS"; then
    mkdir -p "$STATE"
    [ -f "$STATE/rsyslog.orig" ] || cp -p "$RSYS" "$STATE/rsyslog.orig"
    grep -vx '/var/log/secure' "$RSYS" | put "$RSYS" 0644
    echo "removed /var/log/secure from $RSYS"
  fi
  printf '%s\n' "$MARK" '[Timer]' 'OnCalendar=' 'OnCalendar=hourly' \
    'RandomizedDelaySec=5min' | put "$TIMER" 0644
  printf '%s\n' "$MARK" 'q /tmp 1777 root root 10d' \
    'q /var/tmp 1777 root root 10d' | put "$TMPF" 0644
  # Check BEFORE the timer picks the new config up; undo on failure.
  if ! ( check ); then
    echo "check failed: rolling back" >&2
    sh "$0" rollback >&2 || true
    exit 1
  fi
  "$SC" daemon-reload
  "$SC" restart logrotate.timer
  echo "log rotation installed (undo: rollback)" ;;
check) check ;;
rollback)
  for f in "$SUDO_CONF" "$SECURE_CONF" "$TIMER" "$TMPF"; do
    if [ -f "$f" ] && grep -qx "$MARK" "$f"; then rm -f "$f"; fi
  done
  rmdir --ignore-fail-on-non-empty "$(dirname "$TIMER")" 2>/dev/null || true
  if [ -f "$STATE/rsyslog.orig" ]; then
    cp -p "$STATE/rsyslog.orig" "$RSYS"; rm -f "$STATE/rsyslog.orig"
  fi
  "$SC" daemon-reload
  "$SC" restart logrotate.timer
  echo "log rotation rolled back (rotated .gz files are kept)" ;;
*) fail "usage: apply|check|rollback" ;;
esac
