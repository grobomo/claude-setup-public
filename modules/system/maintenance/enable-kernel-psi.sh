#!/bin/sh
# enable-kernel-psi.sh v1 (#649, for #636)
# Turns on kernel pressure stall information (PSI) by adding the boot
# argument psi=1 to every installed kernel. RHEL-family kernels are
# built with CONFIG_PSI_DEFAULT_DISABLED=y, so /proc/pressure does not
# exist until psi=1 is set and the machine reboots.
#
# Usage: sh enable-kernel-psi.sh COMMAND [--dry-run]
#   status    print on / set-needs-reboot / off (no root needed)
#   enable    add psi=1 if missing (root); idempotent
#   disable   rollback: remove psi=1 (root); idempotent
# --dry-run prints what would run and changes nothing.
# Never reboots: run the reboot step yourself afterwards.
#
# Test hooks: PSI_DIR (default /proc/pressure), GRUBBY (default
# grubby), PSI_TEST_NOROOT=1 (skip the root check).
# Docs: modules/system/maintenance/README.md
set -eu
PSI_DIR=${PSI_DIR:-/proc/pressure}
GRUBBY=${GRUBBY:-grubby}
NAME=enable-kernel-psi.sh
die() { echo "$NAME: $*" >&2; exit 1; }

CMD=${1:-}; DRY=0
[ "${2:-}" = --dry-run ] && DRY=1
case ${2:-} in ""|--dry-run) ;; *) die "unknown option: $2";; esac

# Boot arguments of the default kernel. Fails if grubby cannot read
# the boot config (a normal user cannot: Permission denied), so a
# failed read is never mistaken for "psi=1 not set".
default_args() {
  _i=$("$GRUBBY" --info=DEFAULT 2>/dev/null) || return 1
  printf '%s\n' "$_i" | sed -n 's/^args="\(.*\)"$/\1/p' | grep . # no args line = unreadable
}
has_psi1() {
  _a=$(default_args) || die "grubby cannot read the boot config (run as root)"
  case " $_a " in *" psi=1 "*) return 0;; esac
  return 1
}
state() {
  if [ -e "$PSI_DIR/memory" ]; then echo on
  elif _a=$(default_args); then
    case " $_a " in *" psi=1 "*) echo set-needs-reboot;; *) echo off;; esac
  else echo unknown-run-as-root; fi
}
need_root() {
  [ "$DRY" = 1 ] && return 0
  [ "${PSI_TEST_NOROOT:-}" = 1 ] && return 0
  [ "$(id -u)" = 0 ] || die "needs root (use the approval queue)"
}
run() { # print the command, run it unless --dry-run
  echo "+ $*"
  [ "$DRY" = 1 ] || "$@"
}

case $CMD in
status) state ;;
enable)
  need_root
  s=$(state)
  case $s in
  on) echo "PSI already on (psi=1 active); nothing to do" ;;
  set-needs-reboot)
    echo "psi=1 already set; reboot needed" ;;
  unknown*) die "grubby cannot read the boot config (run as root)" ;;
  off)
    run "$GRUBBY" --update-kernel=ALL --args=psi=1
    echo "psi=1 added; reboot needed" ;;
  esac ;;
disable)
  need_root
  if has_psi1; then
    run "$GRUBBY" --update-kernel=ALL --remove-args=psi=1
    echo "psi=1 removed; reboot to turn PSI off"
  else echo "psi=1 not set; nothing to do"; fi ;;
*) die "usage: sh $NAME status|enable|disable [--dry-run]" ;;
esac
