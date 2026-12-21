#!/bin/sh
# check-login-root-jobs.sh: read-only check after the root install of
# the folded login timer (#1869). Shows the timer and the last run.
# Fails when the timer is not active. Env (tests): SYSTEMCTL.
SC=${SYSTEMCTL:-systemctl}
$SC list-timers login-root-jobs.timer --no-pager
rc=0
$SC is-active login-root-jobs.timer || rc=1
$SC status login-root-jobs.service --no-pager -n 5 || true
exit $rc
