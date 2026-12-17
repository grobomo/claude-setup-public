#!/bin/sh
# check-login-alert-units.sh [UNITS] [MAX_SEC] (#1095): a login-alert
# service (VPN, SSH) that fails on EVERY run means no login is posted.
# On 2026-12-17 a full disk emptied the VPN state file and the unit
# failed every 2 min for 4 h, with no check looking at it. The timer
# restarts the service, so "failed since" cannot be read from systemd
# (the timestamps reset each run). This check keeps its own marker
# per unit: the first time it saw the unit failed. Failed longer than
# MAX_SEC (default 600) -> exit 1. Not failed -> marker removed.
# Test hooks: SYSTEMCTL (command), LOGIN_ALERT_STATE (marker dir),
# LOGIN_ALERT_NOW (epoch s).
set -eu
units=${1:-"post-vpn-logins.service post-ssh-logins.service"}
max=${2:-600}
sctl=${SYSTEMCTL:-systemctl}
dir=${LOGIN_ALERT_STATE:-$HOME/.local/state/claude-setup/login-alert-failed-since}
now=${LOGIN_ALERT_NOW:-$(date +%s)}
rc=0; msg=""
mkdir -p "$dir" 2>/dev/null || true
for u in $units; do
  st=$($sctl --user show -p ActiveState --value "$u" 2>/dev/null || echo unknown)
  m=$dir/$u
  if [ "$st" = activating ]; then  # mid-run: keep the marker
    msg="$msg $u:activating"
    continue
  fi
  if [ "$st" != failed ]; then
    rm -f "$m" 2>/dev/null || true
    msg="$msg $u:$st"
    continue
  fi
  if [ ! -s "$m" ]; then
    echo "$now" > "$m" 2>/dev/null || {  # cannot save (disk full?): say so
      msg="$msg $u:failed(cannot-save-marker)"; rc=1; continue; }
  fi
  since=$(cat "$m" 2>/dev/null || echo "$now")
  case $since in *[!0-9]*|'') since=$now ;; esac
  age=$((now - since))
  if [ "$age" -gt "$max" ]; then
    msg="$msg $u:FAILED-for-${age}s(max-${max}s)"; rc=1
  else
    msg="$msg $u:failed-${age}s"
  fi
done
echo "login alert units:$msg"
exit $rc
