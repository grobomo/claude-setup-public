#!/bin/sh
# setup-sudo-no-syslog.sh v1 (#753, step 5 of
# wiki/plans/disk-under-70.md, part of #719; decision 0080)
# Each sudo line is written 3 times: /var/log/sudo.log, syslog
# (/var/log/secure) and the journal. This keeps sudo.log (the audit
# copy, plus the I/O logs) and stops the syslog copy for the worker
# accounts. Installed by the approval queue as a fixed root-owned
# script, /usr/local/sbin/claude-setup-sudo-no-syslog
# (wiki/queue/753.steps).
#
#   claude-setup-sudo-no-syslog apply [USER...]  write the file
#   claude-setup-sudo-no-syslog check            print live state
#   claude-setup-sudo-no-syslog undo             remove the file
#
# Default USERs: claude2 claude3 claude4 claude5. The rule is
# "Defaults>USER,... !syslog": ">" matches the account a command runs
# AS (man sudoers, Default_Type). The bulk lines are runs as a
# worker ("claude : ... USER=claude2"); runs as root keep going to
# syslog and the journal. Reason: the gsu audit
# (modules/claude/sudo-window/claude-sudo-window.sh, journalctl
# SYSLOG_IDENTIFIER=sudo, lines of the window account) reads the
# journal, so the window account ("claude", or USER= in
# /etc/claude-sudo-window.conf) must NEVER be listed with ":" and no
# listed name may be it; apply refuses root, claude and that account.
# The audit only counts worker runs (#316), so its count drops to 0
# (sudo.log still has them).
# apply refuses unless sudo already has a logfile (else the worker
# sudo lines would be logged nowhere), checks the new file with
# "visudo -cf" BEFORE moving it into place, and ends with a check of
# the whole sudoers config. check never changes anything.
# Test hooks, IGNORED when run as root: ROOT=DIR (all paths under
# DIR), VISUDO=CMD, SUDO=CMD (fakes).
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export LC_ALL=C
fail() { echo "setup-sudo-no-syslog: $*" >&2; exit 1; }
VS=visudo; SU=sudo
if [ "$(id -u)" = 0 ]; then R=""
else
  R=${ROOT:-}; VS=${VISUDO:-visudo}; SU=${SUDO:-sudo}
  [ -n "$R" ] || fail "run as root (from a gsu plan)"
fi
[ $# -ge 1 ] || fail "usage: apply [USER...]|check|undo"
MODE=$1; shift
MARK='# managed by setup-sudo-no-syslog.sh (#753)'
D=$R/etc/sudoers.d
F=$D/claude-setup-no-syslog
[ $# = 0 ] || [ "$MODE" = apply ] || fail "only apply takes USERs"
[ $# -gt 0 ] || set -- claude2 claude3 claude4 claude5
WU=$(sed -n 's/^USER=//p' "$R/etc/claude-sudo-window.conf" 2>/dev/null | head -n 1 || true)
for u in "$@"; do
  case $u in
  ''|*[!a-z0-9_-]*|-*) fail "bad user name: $u" ;;
  root|claude) fail "$u opens gsu windows or is root: its sudo lines must stay in the journal (audit)" ;;
  esac
  [ -z "$WU" ] || [ "$u" != "$WU" ] || fail "$u opens gsu windows (conf USER=): refused"
done

state() {
  if [ -L "$F" ]; then echo "state: $F is a symlink (bad)"; return 1; fi
  if [ -f "$F" ]; then
    echo "state: ON ($F, $(stat -c '%a %U:%G' "$F"))"
    grep -v '^#' "$F"
  else echo "state: OFF ($F absent, sudo logs to syslog as before)"; fi
  lf=$("$SU" -V 2>/dev/null | grep -i 'log file' || true)
  echo "sudo log file: ${lf:-none found}"
  if [ -f "$R/var/log/sudo.log" ]; then
    echo "sudo.log: $(stat -c %s "$R/var/log/sudo.log") bytes"
  fi
}

case $MODE in
apply)
  [ ! -L "$F" ] || fail "$F is a symlink"
  [ -d "$D" ] || fail "$D missing (no sudoers.d?)"
  "$SU" -V 2>/dev/null | grep -qi 'path to log file: */' \
    || fail "sudo has no logfile: refusing (would log nowhere)"
  list=$(printf '%s,' "$@"); list=${list%,}
  t=$(mktemp "$D/.claude-setup-no-syslog.XXXXXX")
  trap 'rm -f "$t"' EXIT INT TERM
  { echo "$MARK"
    echo "# runs AS a worker: keep sudo.log, drop the syslog/journal copy"
    echo "Defaults>$list !syslog"; } > "$t"
  chmod 0440 "$t"
  # sudo ignores names with "." or "~", so the temp name is inert.
  "$VS" -cf "$t" > /dev/null || fail "visudo rejected the new file"
  mv -f "$t" "$F"
  trap - EXIT INT TERM
  if ! "$VS" -c > /dev/null; then
    rm -f "$F"; fail "sudoers broken after install: removed $F"
  fi
  echo "installed (undo: undo)"; state ;;
check) state ;;
undo)
  if [ -f "$F" ] && ! grep -qx "$MARK" "$F"; then
    fail "$F is not ours: left alone"
  fi
  rm -f "$F"
  echo "removed (sudo logs to syslog again)"; state ;;
*) fail "usage: apply [USER...]|check|undo" ;;
esac
