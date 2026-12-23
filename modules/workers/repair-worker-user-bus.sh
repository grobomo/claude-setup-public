#!/bin/bash
# repair-worker-user-bus.sh (#2287, item 5 of #1728). Run by gsu as
# root, never by a worker.
#   repair-worker-user-bus.sh [--dry-run] ACCOUNT...
# ACCOUNT: claude2 to claude5 only. For each account: ask its user bus
# (busctl --user status, as the account, XDG_RUNTIME_DIR=/run/user/UID).
# Answers -> "ACCOUNT ok". Refuses -> restart dbus-broker.service in
# the account's user manager, ask again -> "ACCOUNT repaired" or
# "ACCOUNT still-failing". --dry-run asks only and prints
# "ACCOUNT ok" or "ACCOUNT would-restart". Nothing else changes: no
# linger, no unit edits. Exit 1 if any account is still failing.
# Why runuser, not systemd-run --machine=ACCOUNT@ --user: the -M path
# itself needs the account's user bus, the thing that is broken, while
# systemctl --user run as the account falls back to the manager's
# private socket (/run/user/UID/systemd/private), so the restart works
# with the bus down. Same pattern as modules/cutover/retire-old-system.sh.
# Env (tests only, refused as root): REPAIR_RUN = a command run as
# "REPAIR_RUN ACCOUNT CMD ARGS..." instead of runuser.
set -u
mode=run accts=()
for a in "$@"; do
  case $a in
    --dry-run) mode=dry ;;
    claude[2-5]) accts+=("$a") ;;
    *) echo "refused: unknown argument or account: $a" >&2; exit 2 ;;
  esac
done
[ ${#accts[@]} -gt 0 ] || { echo "usage: $0 [--dry-run] claude2..claude5" >&2; exit 2; }
if [ -n "${REPAIR_RUN:-}" ] && [ "$(id -u)" = 0 ]; then
  echo "refused: REPAIR_RUN is for tests, not root" >&2; exit 2
fi
as() {  # as ACCOUNT CMD ARGS...: run CMD as ACCOUNT with its runtime dir
  local u=$1; shift
  if [ -n "${REPAIR_RUN:-}" ]; then "$REPAIR_RUN" "$u" "$@"; return; fi
  local id; id=$(id -u "$u") || return 1
  runuser -u "$u" -- env "XDG_RUNTIME_DIR=/run/user/$id" "$@"
}
bus_ok() { as "$1" busctl --user status >/dev/null 2>&1; }
bad=0
for u in "${accts[@]}"; do
  if bus_ok "$u"; then echo "$u ok"; continue; fi
  if [ $mode = dry ]; then echo "$u would-restart"; continue; fi
  as "$u" systemctl --user restart dbus-broker.service >/dev/null 2>&1
  if bus_ok "$u"; then echo "$u repaired"
  else echo "$u still-failing"; bad=1; fi
done
exit $bad
