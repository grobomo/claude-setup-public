#!/bin/sh
# read-worker-user-bus.sh (#2814, part of #1728)
# Read-only root diagnosis of one worker account's user bus. Installed
# by the approval queue as /usr/local/sbin/claude-read-worker-user-bus
# (wiki/queue/2814.steps).
#
#   claude-read-worker-user-bus claudeN
#
# Three reads, in order, each with its rc: busctl --user status and
# journalctl --user -u dbus-broker -n 30 (both as that account, via
# runuser), then ausearch -m avc -ts recent. Nothing is restarted or
# written. Exit 0 only if all three exit 0.
# Tests: run NOT as root with BUSREAD_TEST=1 and fakes on PATH. As root
# PATH is fixed and no variable is read.
set -eu
fail() { echo "read-worker-user-bus: $*" >&2; exit 1; }
if [ "$(id -u)" = 0 ]; then
  PATH=/usr/sbin:/usr/bin:/sbin:/bin
else
  [ "${BUSREAD_TEST:-}" = 1 ] || fail "run as root (from a gsu plan)"
fi
export LC_ALL=C
[ ! -L "$0" ] || fail "$0 is a symlink"
[ $# = 1 ] || fail "usage: claudeN"
acct=$1
case $acct in
  claude[0-9]|claude[0-9][0-9]) ;;
  *) fail "account must be named claudeN: $acct" ;;
esac
uid=$(id -u "$acct") || fail "no such account: $acct"
bad=0
section() {  # $1 = label, rest = command
  echo "== $1"
  shift
  r=0; "$@" < /dev/null 2>&1 || r=$?
  echo "rc $r"
  [ "$r" = 0 ] || bad=1
}
asuser() {
  runuser -u "$acct" -- env "XDG_RUNTIME_DIR=/run/user/$uid" "$@"
}
section "1 busctl --user status ($acct)" asuser busctl --user status
section "2 journalctl --user -u dbus-broker -n 30 ($acct)" \
  asuser journalctl --user -u dbus-broker -n 30 --no-pager
section "3 ausearch -m avc -ts recent" ausearch -m avc -ts recent
[ "$bad" = 0 ] || { echo "READ FAILED"; exit 1; }
echo "READ OK: 3 sections"
