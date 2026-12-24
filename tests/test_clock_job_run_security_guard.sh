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
# Exact line, layout OLD NEW CARD (#2568, #2627).
U=${U:-$R/modules/claude/continuous-work/retired-units.d/run-security-guard}
[ "$(cat "$U" 2>/dev/null)" = "run-security-guard login-alerts.timer 2621" ] \
  && ok "retired-units.d line exact" || no "retired-units.d line wrong"
exit $fail
