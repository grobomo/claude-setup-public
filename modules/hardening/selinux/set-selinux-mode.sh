#!/bin/sh
# set-selinux-mode.sh v1
# Moves SELinux one safe step at a time: disabled -> permissive ->
# enforcing, with a rollback timer for the risky step.
#
# Usage:  sh set-selinux-mode.sh COMMAND
#   status          what SELinux does now (no root needed)
#   permissive      disabled -> permissive (needs a reboot, which
#                   relabels all files), or enforcing -> permissive
#   enforcing [MIN] TRIAL: enforcing now, live, NOT saved; after MIN
#                   minutes (1-60, default 3) it goes back to
#                   permissive by itself unless you run "confirm".
#                   Refused while denials were logged since boot
#                   (FORCE=1 overrides) or if not permissive now.
#   confirm         keep enforcing: stop the timer, save the config
#   undo            back to permissive now and in the config
#   denials         what SELinux would have blocked since boot
# All but status need root (sudo sh set-selinux-mode.sh ...).
#
# Locked out during a trial? Wait MIN minutes, or use your
# provider's web console: sudo sh set-selinux-mode.sh undo
#
# Plan and reasons: wiki/plans/selinux.md (claude-setup).
# Needs systemd for the trial timer. All screen text fits a
# 38-character-wide phone screen.
#
# Test hooks: SELINUX_CONFIG (config file), SELINUX_BIN (folder of
# fake tools), SELINUX_TEST_NOROOT=1 (skip the root check),
# SELINUX_CMDLINE (kernel command line file), SELINUX_ROOTDIR
# (where .autorelabel lives).
set -eu

VER=v1
NAME=set-selinux-mode.sh
CONF=${SELINUX_CONFIG:-/etc/selinux/config}
CMDLINE=${SELINUX_CMDLINE:-/proc/cmdline}
ROOTDIR=${SELINUX_ROOTDIR:-}
UNIT=selinux-enforcing-rollback
LINE="======================================"
# Box lines are indented 1 space, except commands to copy ("sudo ..."):
# those start at column 0, so the longest still fits 38 chars.
box() {
  echo; echo "$LINE"
  for t in "$@"; do case $t in sudo\ *) echo "$t" ;; *) echo " $t" ;; esac; done
  echo "$LINE"
}
say() { for t in "$@"; do echo "$t"; done; }
# ml KIND SUBJECT TEXT: one master-log line (level 2); never breaks
# the script (#2987, part of #1728). MASTER_LOG_CMD is a test hook.
ml() { "${MASTER_LOG_CMD:-$(dirname "$0")/../../../tools/master-log}" add hardening "$1" 2 "$2" "$3" >/dev/null 2>&1 || true; }
fail() { ml hardening.failed selinux "$*"; box "PROBLEM:" "$@"; exit 1; }
usage() {
  box "HOW TO RUN ($NAME $VER)" "" "sh $NAME status" \
    "  permissive | enforcing [MIN]" "  confirm | undo | denials"
  exit 2
}

# Find a tool: the test folder first, then the usual places.
tool() {
  for d in ${SELINUX_BIN:-} /usr/sbin /sbin /usr/bin /bin; do
    [ -x "$d/$1" ] && { echo "$d/$1"; return 0; }
  done
  command -v "$1" 2>/dev/null || return 1
}
run() { t=$(tool "$1") || fail "Missing tool: $1"; shift; "$t" "$@"; }

need_root() {
  [ "${SELINUX_TEST_NOROOT:-}" = 1 ] && return 0
  [ "$(id -u)" = 0 ] || fail "Needs root. Run:" "sudo sh $NAME $CMD"
}

live_mode() { t=$(tool getenforce) && "$t" 2>/dev/null || echo Disabled; }
conf_mode() { sed -n 's/^SELINUX=//p' "$CONF" 2>/dev/null | tail -1; }

set_conf() { # $1 = disabled|permissive|enforcing
  [ -f "$CONF" ] || fail "No config file:" "$CONF"
  grep -q '^SELINUX=' "$CONF" || fail "No SELINUX= line in" "$CONF"
  cp -p "$CONF" "$CONF.bak-$NAME"
  sed -i "s/^SELINUX=.*/SELINUX=$1/" "$CONF"
  [ "$(conf_mode)" = "$1" ] || fail "Could not set SELINUX=$1" "in $CONF"
}

# AVC denials since boot; prints a number, or "?" if unknown.
denial_count() {
  t=$(tool ausearch) || { echo "?"; return 0; }
  out=$("$t" -m AVC,USER_AVC -ts boot 2>/dev/null) || true
  printf '%s\n' "$out" | grep -c '^type=\(USER_\)\{0,1\}AVC' || true
}

timer_active() {
  t=$(tool systemctl) || return 1
  "$t" is-active --quiet "$UNIT.timer" 2>/dev/null
}
stop_timer() {
  t=$(tool systemctl) || return 0
  "$t" stop "$UNIT.timer" 2>/dev/null || true
}

CMD=${1:-}
MIN=${2:-3}
case "$CMD" in status|permissive|enforcing|confirm|undo|denials) ;;
  *) usage ;; esac
case "$MIN" in [1-9]|[1-5][0-9]|60) ;; *) usage ;; esac
[ $# -le 1 ] || [ "$CMD" = enforcing ] || usage

case "$CMD" in
status)
  live=$(live_mode); conf=$(conf_mode)
  box "SELINUX STATUS ($VER)"
  say "Now (live):    $live" "Config (boot): ${conf:-?}"
  grep -qw 'selinux=0' "$CMDLINE" 2>/dev/null &&
    say "Kernel: selinux=0 on the command" "line: SELinux stays OFF."
  [ -e "$ROOTDIR/.autorelabel" ] &&
    say "Relabel pending: next boot."
  timer_active && say "TRIAL running: back to" "permissive soon unless confirm."
  exit 0 ;;
denials)
  need_root
  n=$(denial_count)
  box "DENIALS SINCE BOOT: $n"
  [ "$n" = 0 ] || [ "$n" = "?" ] || {
    t=$(tool ausearch)
    "$t" -m AVC,USER_AVC -ts boot 2>/dev/null |
      grep -o 'comm="[^"]*"\|scontext=[^ ]*\|tcontext=[^ ]*\|tclass=[^ ]*' |
      sort | uniq -c | sort -rn | head -20
  }
  [ "$n" = "?" ] && say "ausearch not found (audit pkg)."
  exit 0 ;;
esac

need_root
live=$(live_mode)
case "$CMD" in
permissive)
  if [ "$live" = Disabled ]; then
    set_conf permissive
    run fixfiles -F onboot
    ml hardening.selinux-changed permissive "disabled -> permissive, reboot needed"
    box "SAVED: permissive." "Reboot now. The first boot" \
      "relabels every file, then" "reboots once more by itself."
  else
    stop_timer
    run setenforce 0
    set_conf permissive
    ml hardening.selinux-changed permissive "$live -> permissive"
    box "PERMISSIVE now and at boot."
  fi ;;
enforcing)
  [ "$live" = Permissive ] || fail "Must be Permissive now." \
    "It is: $live" "Run:" "sudo sh $NAME permissive"
  n=$(denial_count)
  if [ "$n" != 0 ] && [ "${FORCE:-}" != 1 ]; then
    fail "Denials since boot: $n" "Fix them first (see: denials)," \
      "or override: FORCE=1"
  fi
  timer_active && fail "A trial is already running." "Run confirm or undo first."
  st=$(tool setenforce) || fail "Missing tool: setenforce"
  run systemd-run --quiet --unit="$UNIT" --on-active="${MIN}m" \
    "$st" 0 || fail "Could not start the rollback" "timer; nothing changed."
  run setenforce 1
  ml hardening.selinux-changed enforcing "trial $MIN min, not saved"
  box "TRIAL: ENFORCING for $MIN min" "" \
    "Test NOW in a NEW ssh session:" "log in, run your tools." \
    "All fine? Then run:" "sudo sh $NAME confirm" "Else wait: it goes back to" \
    "permissive by itself." ;;
confirm)
  [ "$live" = Enforcing ] || fail "Not enforcing now ($live)." \
    "Trial ended? Start again:" "sudo sh $NAME enforcing"
  stop_timer
  set_conf enforcing
  ml hardening.selinux-changed enforcing "confirmed, saved"
  box "CONFIRMED: enforcing now" "and after reboots." ;;
undo)
  stop_timer
  [ "$live" = Disabled ] || run setenforce 0
  set_conf permissive
  ml hardening.selinux-changed permissive "undone: $live -> permissive"
  box "UNDONE: permissive now" "and at boot." ;;
esac
