#!/bin/sh
# install-security-guard.sh v1 (#258): run the drift check every 15 min.
# Usage:  sh install-security-guard.sh ANCHOR OWNER/REPO#N
#   ANCHOR = the sha256 printed by `check-security-drift.py baseline`
#   when the user approved it. OWNER/REPO#N = where summaries go.
# Run as your normal user, after the baseline exists. Safe to re-run.
# Refuses to install when the saved baseline does not hash to ANCHOR.
# Undo: delete the env file (the job is then skipped):
#   rm ~/.config/claude-setup/security-guard.env
# Env (tests): GUARD_STATE, GUARD_NO_SYSTEMCTL=1, HOME.
set -eu
fail() { echo "PROBLEM: $*" >&2; exit 1; }
A=${1:-}; R=${2:-}
case "$A" in *[!0-9a-f]*|'') fail "ANCHOR must be 64 hex chars";; esac
[ "${#A}" = 64 ] || fail "ANCHOR must be 64 hex chars"
case "$R" in */*#[0-9]*) ;; *) fail "second argument: OWNER/REPO#N";; esac
[ "$(id -u)" != 0 ] || fail "Run as your normal user."
HERE=$(cd "$(dirname "$0")" && pwd)
S=${GUARD_STATE:-$HOME/.local/state/claude-setup/security-guard}
[ -r "$S/baseline.json" ] || fail "no baseline in $S: run baseline first"
got=$(sha256sum "$S/baseline.json" | cut -d' ' -f1)
[ "$got" = "$A" ] || fail "baseline hash $got is not the anchor"
AF=${GUARD_ANCHOR_FILE:-/var/lib/claude-guard-anchor/anchor.json}
if [ -e "$AF" ]; then  # #1053: a 2FA-approved anchor exists, ANCHOR must be it
  grep -q "\"anchor\": \"$A\"" "$AF" || fail "ANCHOR is not the 2FA-approved one in $AF"
fi
mkdir -p "$HOME/.config/claude-setup" "$HOME/.config/systemd/user"
umask 077
printf 'GUARD_ANCHOR=%s\nGUARD_REPORT=%s\n' "$A" "$R" \
  > "$HOME/.config/claude-setup/security-guard.env"
# #1948: the check is a job (every 15 min) of the shared login-alerts
# timer; the old own timer and units are removed.
L=$HERE/../ssh-login-alert
U=$HOME/.config/systemd/user
if [ "${GUARD_NO_SYSTEMCTL:-}" != 1 ]; then
  systemctl --user disable --now run-security-guard.timer >/dev/null 2>&1 || true
fi
rm -f "$U/run-security-guard.timer" "$U/run-security-guard.service"
cp "$L/login-alerts.service" "$L/login-alerts.timer" \
  "$L/login-alerts-failed.service" "$U/"
if [ "${GUARD_NO_SYSTEMCTL:-}" != 1 ]; then
  systemctl --user daemon-reload
  systemctl --user enable --now login-alerts.timer >/dev/null 2>&1 \
    || fail "could not enable the timer"
fi
echo "security-guard timer installed (every 15 min)"
