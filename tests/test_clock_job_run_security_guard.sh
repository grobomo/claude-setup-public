#!/bin/bash
# Test (#2621): run-security-guard runs as a job of
# login-alerts.timer (#1948); its own units are gone and
# the timer row is marked retire.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
M=$R/modules/monitoring/security-guard
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
[ ! -e "$M/run-security-guard.service" ] && [ ! -e "$M/run-security-guard.timer" ] \
  && ok "old units deleted" || no "old unit files remain"
grep -q '"run-security-guard 900 ' "$R/modules/monitoring/ssh-login-alert/login-alerts.service" \
  && ok "login-alerts runs the job every 900 s" || no "job missing in login-alerts"
grep -qx 'run-security-guard.timer	retire	security' "$R/wiki/inventory/timers.tsv" \
  && ok "inventory row retire" || no "inventory row not retire"
! grep -q 'run-security-guard.timer	fold' "$R/wiki/inventory/timers.tsv" \
  && ok "no fold row" || no "fold row left"
[ -e "$R/modules/claude/continuous-work/retired-units.d/run-security-guard" ] \
  && ok "retired-units.d entry" || no "retired-units.d entry missing"
exit $fail
