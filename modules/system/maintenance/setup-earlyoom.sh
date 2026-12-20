#!/bin/sh
# setup-earlyoom.sh v1 (#661, phase D of #636; decision 0073)
# Installs earlyoom (EPEL), a user-space OOM killer that acts early,
# while the machine still answers, instead of the kernel's late one.
# Settings keep sshd, systemd and the manager's services safe and
# prefer test processes as victims.
#
# Usage: sh setup-earlyoom.sh COMMAND [MANAGER_USER] [--dry-run]
#   status             print installed/active/config state (no root)
#   install USER       install, configure, protect USER's services
#   rollback           disable, remove the package, restore config
# USER = the manager account (its services must be killed last).
# --dry-run prints what would run and changes nothing.
# Both root commands are idempotent. Neither reboots.
#
# What install changes (all undone by rollback):
#  1. package earlyoom (pinned version, from EPEL)
#  2. /etc/default/earlyoom (original saved first)
#  3. drop-in user@UID.service.d: OOMScoreAdjust=-500, so every
#     process the manager's services start is a poor victim
#     (oom_score_adj is inherited by children)
#  4. drop-in user-UID.slice.d: MemoryLow=, a soft protection
#     against reclaim for the manager's memory
#  5. earlyoom.service enabled and started
# Drop-ins reach already-running manager services only after the
# user manager restarts (next reboot); nothing is restarted here.
#
# Test hooks: EO_ROOT (prefix for all paths), DNF, SYSTEMCTL, RPM,
# EO_TEST_NOROOT=1 (skip the root check), EO_UID (skip id lookup).
# Docs: modules/system/maintenance/README.md
set -eu
NAME=setup-earlyoom.sh
EO_ROOT=${EO_ROOT:-}
DNF=${DNF:-dnf}
SYSTEMCTL=${SYSTEMCTL:-systemctl}
RPM=${RPM:-rpm}
PKG_VERSION=${PKG_VERSION:-1.9.0}   # reviewed: decision 0074
MEM_LOW=${MEM_LOW:-400M}            # manager slice soft floor
CONF=$EO_ROOT/etc/default/earlyoom
STATE=$EO_ROOT/var/lib/claude-earlyoom
MARK='# managed by setup-earlyoom.sh'
die() { echo "$NAME: $*" >&2; exit 1; }

CMD=${1:-}; shift || true
MGR=; DRY=0
for a in "$@"; do
  case $a in
  --dry-run) DRY=1 ;;
  -*) die "unknown option: $a" ;;
  *) [ -z "$MGR" ] || die "one USER only"; MGR=$a ;;
  esac
done

need_root() {
  [ "$DRY" = 1 ] && return 0
  [ "${EO_TEST_NOROOT:-}" = 1 ] && return 0
  [ "$(id -u)" = 0 ] || die "needs root (use the approval queue)"
}
run() { # print the command, run it unless --dry-run
  echo "+ $*"
  [ "$DRY" = 1 ] || "$@"
}
put() { # put FILE: write stdin to FILE (dry-run: show only)
  echo "+ write $1"
  if [ "$DRY" = 1 ]; then cat > /dev/null
  else mkdir -p "$(dirname "$1")"; cat > "$1"; fi
}
# Process names (comm, max 15 chars) earlyoom must not pick, and
# those it should pick first. Test tools only: the workers' claude
# processes are not named here (killing one loses a whole card).
AVOID='^(sshd|systemd|systemd-journal|systemd-logind|dbus-broker|dbus-broker-lau|chronyd|NetworkManager|auditd|crond|earlyoom|serve-comms-app)$'
PREFER='^(pytest|shellcheck|chrome|chromium|headless_shell|playwright)$'
args() {
  # -m 8,4: SIGTERM below 8% available memory, SIGKILL below 4%,
  #   but only while free swap is also low: -s 30,15.
  # -r 0: no periodic memory report in the log (less noise).
  printf '%s\n' "EARLYOOM_ARGS=\"-r 0 -m 8,4 -s 30,15 --prefer '$PREFER' --avoid '$AVOID'\""
}
user_id() {
  [ -z "${EO_UID:-}" ] || { echo "$EO_UID"; return; }
  id -u "$1" 2>/dev/null || die "no such user: $1"
}
svc_dropin() { echo "$EO_ROOT/etc/systemd/system/user@$1.service.d/50-claude-oom.conf"; }
slice_dropin() { echo "$EO_ROOT/etc/systemd/system/user-$1.slice.d/50-claude-oom.conf"; }

case $CMD in
status)
  if [ -f "$CONF" ] && grep -q "^$MARK" "$CONF"; then c=ours
  elif [ -f "$CONF" ]; then c=package-default
  else c=absent; fi
  p=no; "$RPM" -q earlyoom > /dev/null 2>&1 && p=yes
  a=$("$SYSTEMCTL" is-active earlyoom.service 2>/dev/null) || true
  echo "package=$p service=${a:-unknown} config=$c" ;;
install)
  need_root
  [ -n "$MGR" ] || die "usage: sh $NAME install MANAGER_USER"
  uid=$(user_id "$MGR")
  [ "$uid" -ge 1 ] 2>/dev/null || die "bad uid: $uid"
  case $PKG_VERSION in *[!0-9.]*|"") die "bad PKG_VERSION" ;; esac
  run "$DNF" -y install "earlyoom-$PKG_VERSION"
  # Keep the package's own config once; never overwrite the copy.
  if [ -f "$CONF" ] && ! grep -q "^$MARK" "$CONF" \
     && [ ! -f "$STATE/default.orig" ]; then
    run mkdir -p "$STATE"
    run cp -p "$CONF" "$STATE/default.orig"
  fi
  { echo "$MARK; rollback restores the original"; args; } | put "$CONF"
  printf '%s\n%s\n%s\n' "$MARK" '[Service]' 'OOMScoreAdjust=-500' | put "$(svc_dropin "$uid")"
  printf '%s\n%s\n%s\n' "$MARK" '[Slice]' "MemoryLow=$MEM_LOW" | put "$(slice_dropin "$uid")"
  run "$SYSTEMCTL" daemon-reload
  run "$SYSTEMCTL" enable --now earlyoom.service
  echo "earlyoom installed; manager services protected after the next reboot" ;;
rollback)
  need_root
  # Stop first: a running daemon must not read a half-removed config.
  run "$SYSTEMCTL" disable --now earlyoom.service || true
  if "$RPM" -q earlyoom > /dev/null 2>&1 || [ "$DRY" = 1 ]; then
    run "$DNF" -y remove earlyoom
  fi
  # Restore or drop the config. Only a file we wrote is touched.
  if [ -f "$STATE/default.orig" ]; then
    run cp -p "$STATE/default.orig" "$CONF"
    run rm -f "$STATE/default.orig"
  elif [ -f "$CONF" ] && grep -q "^$MARK" "$CONF"; then
    run rm -f "$CONF"
  fi
  run rm -f "$CONF.rpmsave"
  # Remove only the drop-ins we wrote (marker check), any UID.
  for f in "$EO_ROOT"/etc/systemd/system/user@*.service.d/50-claude-oom.conf \
           "$EO_ROOT"/etc/systemd/system/user-*.slice.d/50-claude-oom.conf; do
    [ -f "$f" ] || continue
    grep -q "^$MARK" "$f" || continue
    run rm -f "$f"
    run rmdir --ignore-fail-on-non-empty "$(dirname "$f")"
  done
  run "$SYSTEMCTL" daemon-reload
  echo "earlyoom rolled back" ;;
*) die "usage: sh $NAME status|install USER|rollback [--dry-run]" ;;
esac
