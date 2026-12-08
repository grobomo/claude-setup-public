#!/bin/sh
# apply-system-updates.sh v1
# Shows and applies pending OS package updates, safely, with a log.
#
# Usage:  sh apply-system-updates.sh [status|apply]
#   status (default): how many updates are pending (security too) and
#                     whether a reboot is needed. Changes nothing.
#   apply:  checks disk space and memory, shows the counts, asks you to
#           type "yes", installs all updates, logs everything, and says
#           whether a reboot is needed. It NEVER reboots by itself.
# Run as your normal user; it asks for your sudo password itself.
#
# Works with dnf (AlmaLinux/RHEL/Fedora), apt (Debian/Ubuntu) and apk
# (Alpine). Log: /var/log/apply-system-updates.log
# Env: ASSUME_YES=1 (no question; for tests), MIN_DISK_MB (default
# 1024), MIN_MEM_MB (free memory + free swap, default 400).
# All screen text fits a 38-character-wide phone screen.
set -eu

VER=v1
NAME=apply-system-updates.sh
LOG=${UPDATE_LOG:-/var/log/apply-system-updates.log}
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
say() { for t in "$@"; do echo "$t"; done; }
fail() { box "PROBLEM:" "$@" "" "Screenshot this screen and" "send it to your server admin."; exit 1; }

CMD=${1:-status}
case "$CMD" in status|apply) ;; *)
  box "HOW TO RUN THIS SCRIPT" "" "sh $NAME" "  (shows pending updates)" "sh $NAME apply" "  (installs them)"; exit 2 ;;
esac

# --- become root (asks the sudo password once) -----------------
if [ "$(id -u)" != 0 ]; then
  command -v sudo >/dev/null 2>&1 || fail "This needs root, and sudo" "is not installed."
  say "Type your sudo password (your" "normal password) if asked:"
  exec sudo ASSUME_YES="${ASSUME_YES:-}" sh "$0" "$@"
fi

if command -v dnf >/dev/null 2>&1; then PM=dnf
elif command -v apt-get >/dev/null 2>&1; then PM=apt
elif command -v apk >/dev/null 2>&1; then PM=apk
else fail "No supported package manager" "(dnf, apt-get or apk)."; fi

# --- counting ----------------------------------------------------
# Sets PENDING (number) and SEC (security summary text).
count() {
  SEC="n/a"
  case $PM in
    dnf)
      rc=0; out=$(dnf -q "$@" check-update 2>/dev/null) || rc=$?
      [ $rc = 0 ] || [ $rc = 100 ] || fail "dnf check-update failed" "(exit $rc). Network?"
      PENDING=$(printf '%s\n' "$out" | awk 'NF==3 && $1 ~ /\./ {n++} END {print n+0}')
      SEC=$(dnf -q "$@" updateinfo list --security 2>/dev/null \
        | awk '{sub("/Sec.","",$2); c[$2]++} END {for (k in c) printf "%s %s ", c[k], k}')
      [ -n "$SEC" ] || SEC="none" ;;
    apt)
      [ "${1:-}" = -C ] || apt-get update -qq >/dev/null 2>&1 || fail "apt-get update failed." "Network?"
      out=$(apt-get -s upgrade 2>/dev/null | grep '^Inst ' || true)
      PENDING=$(printf '%s' "$out" | grep -c '^Inst ' || true)
      SEC="$(printf '%s' "$out" | grep -ci security || true) from security repo" ;;
    apk)
      [ "${1:-}" = -C ] || apk update -q >/dev/null 2>&1 || fail "apk update failed." "Network?"
      PENDING=$(apk version -l '<' 2>/dev/null | tail -n +2 | wc -l | tr -d ' ') ;;
  esac
}

# Sets REBOOT to yes / no / unknown.
reboot_check() {
  REBOOT=unknown
  case $PM in
    dnf)
      # exit 1 also means "unknown command" when the plugin is missing,
      # so only trust needs-restarting when its --help works.
      rc=9
      if dnf -q needs-restarting --help >/dev/null 2>&1; then
        rc=0; dnf -q needs-restarting -r >/dev/null 2>&1 || rc=$?
      fi
      if [ $rc = 0 ]; then REBOOT=no; elif [ $rc = 1 ]; then REBOOT=yes
      elif rpm -q kernel-core >/dev/null 2>&1; then
        new=$(rpm -q --last kernel-core | head -n 1 | awk '{print $1}' | sed 's/^kernel-core-//')
        if [ "$new" = "$(uname -r)" ]; then REBOOT=no; else REBOOT=yes; fi
      fi ;;
    apt) if [ -f /var/run/reboot-required ]; then REBOOT=yes; else REBOOT=no; fi ;;
  esac
}

# --- preflight -----------------------------------------------------
preflight() {
  disk=$(df -Pk / | awk 'NR==2 {print int($4/1024)}')
  [ "$disk" -ge "${MIN_DISK_MB:-1024}" ] || fail "Not enough free disk space:" "${disk} MB free on /," "need ${MIN_DISK_MB:-1024} MB."
  mem=$(awk '/^MemAvailable|^SwapFree/ {s+=$2} END {print int(s/1024)}' /proc/meminfo)
  [ "$mem" -ge "${MIN_MEM_MB:-400}" ] || fail "Not enough free memory:" "${mem} MB (RAM + swap)," "need ${MIN_MEM_MB:-400} MB." "Close Claude and try again."
  say "disk: ${disk} MB free, ok" "memory: ${mem} MB free, ok"
  if pgrep -x claude >/dev/null 2>&1; then
    say "" "WARNING: Claude is running." "Updates use a lot of memory;" "close Claude first if you can."
  fi
}

# --- status ----------------------------------------------------------
if [ "$CMD" = status ]; then
  box "CHECKING FOR UPDATES ($PM)"
  count; reboot_check
  box "RESULT" "" "Copy the lines between the" "scissors and send them to" "Claude:"
  echo "---8<---"
  echo "$NAME $VER status"
  echo "pending: $PENDING"; echo "security: $SEC"; echo "reboot needed: $REBOOT"
  echo "---8<---"
  exit 0
fi

# --- apply -----------------------------------------------------------
box "STEP 1 of 4: CHECKS"
preflight
box "STEP 2 of 4: PENDING UPDATES"
count
BEFORE=$PENDING
say "pending: $PENDING" "security: $SEC"
if [ "$PENDING" = 0 ]; then
  say "" "Nothing to do."
else
  if [ "${ASSUME_YES:-}" != 1 ]; then
    say "" "Install them now? Type yes:"
    read -r ans || ans=""
    [ "$ans" = yes ] || { box "Stopped. Nothing changed."; exit 3; }
  fi
  box "STEP 3 of 4: INSTALLING" "" "This can take 5-20 minutes." "Details go to the log:" "$LOG"
  mkdir -p "$(dirname "$LOG")"
  echo "=== $(date '+%F %T %Z') $NAME $VER apply ($PM, $PENDING pending)" >> "$LOG"
  rc=0
  case $PM in
    dnf) dnf -y upgrade >> "$LOG" 2>&1 || rc=$? ;;
    apt) DEBIAN_FRONTEND=noninteractive apt-get -y upgrade >> "$LOG" 2>&1 || rc=$? ;;
    apk) apk upgrade >> "$LOG" 2>&1 || rc=$? ;;
  esac
  echo "=== exit $rc" >> "$LOG"
  tail -n 3 "$LOG" | cut -c1-38
  [ $rc = 0 ] || fail "The update failed (exit $rc)." "See the log:" "$LOG"
fi
box "STEP 4 of 4: RESULT"
count -C
reboot_check
say "Copy the lines between the" "scissors and send them to" "Claude:"
echo "---8<---"
echo "$NAME $VER apply"
echo "before: $BEFORE, after: $PENDING"
echo "reboot needed: $REBOOT"
echo "---8<---"
[ "$REBOOT" != yes ] || say "" "Reboot when ready:" "sudo systemctl reboot"
