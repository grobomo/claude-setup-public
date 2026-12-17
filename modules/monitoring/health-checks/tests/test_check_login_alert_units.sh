#!/bin/sh
# Tests for checks/check-login-alert-units.sh (#1095): fake systemctl.
# Usage: sh modules/monitoring/health-checks/tests/test_check_login_alert_units.sh
D=$(cd "$(dirname "$0")/.." && pwd)
S=${CHECK:-$D/checks/check-login-alert-units.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
cat > "$T/systemctl" <<SH
#!/bin/sh
# --user show -p ActiveState --value UNIT
cat "$T/state-\$6" 2>/dev/null || echo inactive
SH
chmod +x "$T/systemctl"
export SYSTEMCTL=$T/systemctl LOGIN_ALERT_STATE=$T/m
fails=0
t() { # name want_rc want_text now
  out=$(LOGIN_ALERT_NOW=$4 sh "$S" "post-a.service post-b.service" 600 2>&1); rc=$?
  case "$out" in *"$3"*) ok=1 ;; *) ok=0 ;; esac
  if [ "$rc" = "$2" ] && [ "$ok" = 1 ]; then echo "PASS  $1"
  else echo "FAIL  $1 (rc=$rc out=$out)"; fails=$((fails+1)); fi
}
echo inactive > "$T/state-post-a.service"; echo inactive > "$T/state-post-b.service"
t "1 healthy: exit 0" 0 "post-a.service:inactive" 1000
echo failed > "$T/state-post-a.service"
t "2 failed just now: exit 0 (grace)" 0 "failed-0s" 1000
t "3 failed 5 min: still ok" 0 "failed-300s" 1300
t "4 failed 11 min: exit 1, names the unit" 1 "post-a.service:FAILED-for-660s" 1660
echo inactive > "$T/state-post-a.service"
t "5 recovers: exit 0, marker removed" 0 "post-a.service:inactive" 1700
[ ! -e "$T/m/post-a.service" ] && echo "PASS  6 marker gone" || { echo "FAIL  6 marker kept"; fails=$((fails+1)); }
echo failed > "$T/state-post-b.service"
t "7 fails again: clock restarts" 0 "post-b.service:failed-0s" 2000
echo failed > "$T/state-post-a.service"; echo failed > "$T/state-post-b.service"
t "8 two failing units: exit 1" 1 "post-b.service:FAILED" 2700
echo "passed/failed: $fails failed"
[ "$fails" = 0 ]
