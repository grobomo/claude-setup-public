#!/bin/sh
# run-maintenance-while-claude-stopped.sh v2
# Root maintenance that needs the memory Claude uses (451 MB server):
# waits until Claude has stopped, runs the named jobs unattended, writes
# a result for the next Claude session, ends the pause, and reboots if
# a newer kernel was installed. Plan: wiki/plans/maintenance-while-claude-stopped.md
#
# Usage (root, normally via a gsu run + systemd-run, see README):
#   run-maintenance-while-claude-stopped.sh JOB...
#   JOB: updates | dev-tools | openscap   (run in the order given)
# Jobs run ROOT-OWNED copies from JOBDIR (/usr/local/lib/claude-maint),
# installed in the gsu run, so they cannot change after approval.
# Log: LOGROOT/<time>/ (/var/log/claude-maint). Result (user-owned):
# ~USER/.local/state/claude-setup/maintenance-result.md (start hook).
# Env (tests): MAINT_USER (default: USER= in /etc/claude-sudo-window.conf),
# JOBDIR, LOGROOT, CLAUDE_LOCK, CLAUDE_COMM, WAIT_SECS (600), REBOOT_CMD
# (systemctl reboot), KERNEL_CHECK (command printing yes/no).
# A job that exits non-zero also writes one master-log line,
# maintenance.failed level 2 (#2985); an all-ok run writes none. Best
# effort, the writer's result is ignored. Writer: MASTER_LOG_CMD, else
# tools/master-log next to the repo copy; missing means no line.
set -u
[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
JOBDIR=${JOBDIR:-/usr/local/lib/claude-maint}
LOGROOT=${LOGROOT:-/var/log/claude-maint}
U=${MAINT_USER:-$(sed -n 's/^USER=//p' /etc/claude-sudo-window.conf 2>/dev/null)}
[ -n "$U" ] || { echo "no user (MAINT_USER or /etc/claude-sudo-window.conf)"; exit 1; }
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
  logger -t claude-maint "done: $(tail -n 1 "$RES")" 2>/dev/null || true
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
    "${MASTER_LOG_CMD:-$(dirname "$0")/../../../tools/master-log}" add maintenance maintenance.failed 2 "$j" "job $j failed (exit $e)" </dev/null >/dev/null 2>&1 || true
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
