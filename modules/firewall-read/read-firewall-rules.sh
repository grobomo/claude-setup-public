#!/bin/sh
# read-firewall-rules.sh (#2797, part of #1728)
# Runs the read-only sudo plan of wiki/howto/ios-web-push-requirements.md
# section 2: shows whether the comms app port is open inbound for the
# phone. Installed by the approval queue as
# /usr/local/sbin/claude-read-firewall-rules (wiki/queue/2797.steps).
#
#   claude-read-firewall-rules
#
# Read-only: it only lists rules, writes no file and changes no rule.
# Prints three labeled sections, each with its rc. Exit 0 only if all
# three commands exit 0.
# Tests: run NOT as root with FWREAD_TEST=1 and fakes on PATH. As root
# PATH is fixed and no variable is read.
set -eu
fail() { echo "read-firewall-rules: $*" >&2; exit 1; }
if [ "$(id -u)" = 0 ]; then
  PATH=/usr/sbin:/usr/bin:/sbin:/bin
else
  [ "${FWREAD_TEST:-}" = 1 ] || fail "run as root (from a gsu plan)"
fi
export LC_ALL=C
[ ! -L "$0" ] || fail "$0 is a symlink"
[ $# = 0 ] || fail "usage: no arguments"
bad=0
section() {  # $1 = label, rest = command
  echo "== $1"
  shift
  r=0; "$@" < /dev/null 2>&1 || r=$?
  echo "rc $r"
  [ "$r" = 0 ] || bad=1
}
section "1 firewall-cmd --list-all" firewall-cmd --list-all
section "2 firewall-cmd --direct --get-all-rules" \
  firewall-cmd --direct --get-all-rules
section "3 nft list ruleset" nft list ruleset
[ "$bad" = 0 ] || { echo "READ FAILED"; exit 1; }
echo "READ OK: 3 sections"
