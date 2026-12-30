#!/bin/sh
# run-maintenance-while-claude-stopped.sh v3
# Root maintenance that needs the memory Claude uses (451 MB server):
# waits until Claude has stopped, runs the named jobs unattended, writes
# a result for the next Claude session, ends the pause, and reboots if
# a newer kernel was installed. Plan: wiki/plans/maintenance-while-claude-stopped.md
#
# Usage (root, normally started detached by start-maintenance-detached.sh,
# so the gsu batch ends before this waits, ends Claude or reboots):
#   run-maintenance-while-claude-stopped.sh JOB...
#   JOB: updates | dev-tools | openscap   (run in the order given)
# Jobs run ROOT-OWNED copies from JOBDIR (/usr/local/lib/claude-maint),
# installed in the gsu run, so they cannot change after approval.
# Log: LOGROOT/<time>/ (/var/log/claude-maint). Result (user-owned):
# ~PLANUSER/.local/state/claude-setup/maintenance-result.md (start hook).
# Env (tests): MAINT_USER (default: PLANUSER= in MAINT_CONF, else USER=; #4144),
# MAINT_CONF (/etc/claude-sudo-window.conf), WORKERS (default: WORKERS= of the conf),
# JOBDIR, LOGROOT, CLAUDE_LOCK, CLAUDE_COMM, WAIT_SECS (600), REBOOT_CMD
# (systemctl reboot), KERNEL_CHECK (command printing yes/no).
# A job that exits non-zero logs one journal line, best effort:
# logger -t claude-maint "maintenance.failed job J exit E" (#3130). Root
# runs no user-editable tool; the user job import-maintenance-failures
# copies these lines (UID 0 only) into the master log (#2985, #1728).
set -u
[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
JOBDIR=${JOBDIR:-/usr/local/lib/claude-maint}
LOGROOT=${LOGROOT:-/var/log/claude-maint}
CONF=${MAINT_CONF:-/etc/claude-sudo-window.conf}
conf_get() { sed -n "s/^$1=//p" "$CONF" 2>/dev/null | head -n 1; }
# USER= is the gsu (human) account; PLANUSER= is Claude's account, whose home
# holds PAUSE, STOP-ONE, the lock and the result (#4144). USER= only when
# the conf has no PLANUSER= (an install without workers).
U=${MAINT_USER:-$(conf_get PLANUSER)}
[ -n "$U" ] || U=$(conf_get USER)
[ -n "$U" ] || { echo "no user (MAINT_USER or PLANUSER=/USER= in $CONF)"; exit 1; }
H=$(getent passwd "$U" | cut -d: -f6)
ST=$H/.local/state/claude-setup
LOCK=${CLAUDE_LOCK:-$H/.cache/claude/claude.lock}
as_user() { runuser -u "$U" -- "$@"; }

# job name -> script + arguments (checked before anything runs)
job() {
  case "$1" in
    updates)   echo "apply-system-updates.sh apply" ;;
    dev-tools) echo "install-dev-tools.sh" ;;
    prereqs)   echo "install-podman-and-man-pages.sh" ;;
    openscap)  echo "scan-cis-compliance.sh" ;;
    claude-code) echo "install-claude-code.sh" ;;  # #40: package repo, native fallback
    *) return 1 ;;
  esac
}
[ $# -gt 0 ] || { echo "usage: $0 JOB... (updates dev-tools prereqs openscap claude-code)"; exit 2; }
for j in "$@"; do job "$j" >/dev/null || { echo "unknown job: $j"; exit 2; }; done

TS=$(date +%Y%m%d-%H%M%S); L=$LOGROOT/$TS
mkdir -p "$L"; chmod 750 "$LOGROOT" "$L"
RES=$L/result.md
say() { echo "$*" | tee -a "$RES"; }
finish() {  # copy result to the user (no symlink tricks: written as the user), end pause
  # shellcheck disable=SC2016  # $1 expands in the user's shell
  as_user sh -c 'cat > "$1.tmp" && mv -f "$1.tmp" "$1"' _ "$ST/maintenance-result.md" < "$RES"
  as_user rm -f "$ST/PAUSE"
  resume_workers
  logger -t claude-maint "done: $(tail -n 1 "$RES")" 2>/dev/null || true
}
WORKERS=${WORKERS:-$(conf_get WORKERS)}   # the gsu conf lists them (#4144)
SW=$ST/STOP-ONE; paused=""
pause_workers() {  # stop-one switch per worker; remember the ones we wrote
  for w in $WORKERS; do
    [ -e "$SW/$w" ] && continue
    # shellcheck disable=SC2016  # $1 $2 expand in the user's shell
    as_user sh -c 'mkdir -p "$1" && echo "maintenance $(date -u +%FT%TZ)" > "$2"' _ "$SW" "$SW/$w" 2>/dev/null \
      && paused="$paused $w"
  done
  [ -z "$paused" ] || say "Paused workers:$paused"
}
resume_workers() { for w in $paused; do as_user rm -f "$SW/$w"; done; paused=""; }
worker_pids() {  # pids of claude processes owned by a worker user or the manager user
  for p in /proc/[0-9]*; do
    [ "$(cat "$p/comm" 2>/dev/null)" = "${CLAUDE_COMM:-claude}" ] || continue
    [ "$(tr '\0' '\n' < "$p/cmdline" 2>/dev/null | sed -n 2p)" = daemon ] && continue
    o=$(stat -c %U "$p" 2>/dev/null) || continue
    for w in $WORKERS $U; do [ "$o" = "$w" ] && echo "${p#/proc/}"; done
  done
}
end_workers() {  # grace, then TERM, then KILL
  g=0
  while [ "$g" -lt "${WORKER_GRACE:-120}" ] && [ -n "$(worker_pids)" ]; do g=$((g + 1)); sleep 1; done
  pids=$(worker_pids)
  [ -z "$pids" ] || { say "Ending worker and manager claude after ${WORKER_GRACE:-120}s: $pids"
    # shellcheck disable=SC2086
    kill -TERM $pids 2>/dev/null
    g=0; while [ "$g" -lt "${WORKER_KILL_WAIT:-15}" ] && [ -n "$(worker_pids)" ]; do g=$((g + 1)); sleep 1; done
    pids=$(worker_pids)
    # shellcheck disable=SC2086
    [ -z "$pids" ] || kill -KILL $pids 2>/dev/null; }
}
say "# Maintenance $TS $(date +%Z): $*"

# wait for Claude to stop (it ends itself after scheduling this). The
# lock alone is not enough: a Claude started without `cl` holds no lock,
# and dnf next to it filled RAM and swap (2026-12-07). So also wait
# until no Claude CLI runs ("claude daemon" does not count).
# CLAUDE_COMM: process name (tests use a fake one).
claude_running() {
  for p in /proc/[0-9]*; do
    [ "$(cat "$p/comm" 2>/dev/null)" = "${CLAUDE_COMM:-claude}" ] || continue
    [ "$(tr '\0' '\n' < "$p/cmdline" 2>/dev/null | sed -n 2p)" = daemon ] && continue
    return 0
  done
  return 1
}
# EXIT resumes the workers; INT and TERM must end the run, because a
# trap that only resumes lets the script carry on (#4087 review).
trap 'resume_workers' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
# The manager's own claude is a claude process too (#4087 review): keep the
# watchdog from restarting it (PAUSE, expires after 60 min), then end it with
# the same grace, TERM and KILL as the workers.
as_user touch "$ST/PAUSE"
pause_workers; end_workers
w=0
until flock -n "$LOCK" true 2>/dev/null && ! claude_running; do
  w=$((w + 1))
  if [ "$w" -ge "${WAIT_SECS:-600}" ]; then
    say "ABORTED: Claude still running after ${WAIT_SECS:-600}s; nothing was run."
    finish; exit 1
  fi
  sleep 1
done

rc=0
for j in "$@"; do
  as_user touch "$ST/PAUSE"   # keep the watchdog off while jobs run
  # shellcheck disable=SC2046
  set -- $(job "$j"); script=$1; shift   # word split on purpose: script + args
  # claude-code: a native fallback must install for the user, not root
  if [ "$j" = claude-code ]; then su_user=$U; else su_user=""; fi
  if SUDO_USER=$su_user ASSUME_YES=1 sh "$JOBDIR/$script" "$@" > "$L/$j.log" 2>&1; then say "- $j: ok"
  else e=$?; say "- $j: FAILED (exit $e), log $L/$j.log"; rc=1
    logger -t claude-maint "maintenance.failed job $j exit $e" </dev/null >/dev/null 2>&1 || true
  fi
  tail -n 5 "$L/$j.log" | sed 's/^/    /' >> "$RES"
done

kernel_new() {  # yes if the newest installed kernel is not the running one
  n=$(rpm -q --last kernel-core 2>/dev/null | head -n 1 | awk '{print $1}' | sed 's/^kernel-core-//')
  if [ -n "$n" ] && [ "$n" != "$(uname -r)" ]; then echo yes; else echo no; fi
}
if [ -n "${KERNEL_CHECK:-}" ]; then newk=$(sh -c "$KERNEL_CHECK"); else newk=$(kernel_new); fi
if [ "$newk" = yes ]; then
  say "Newer kernel installed: reboot now (Claude starts after boot)."
  finish; ${REBOOT_CMD:-systemctl reboot}; exit $rc
fi
say "Done (exit $rc). Claude restarts via the watchdog within 5 min."
finish
exit $rc
