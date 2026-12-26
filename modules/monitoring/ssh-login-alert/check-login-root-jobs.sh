#!/bin/sh
# check-login-root-jobs.sh: read-only check after the root install of
# the folded login timer (#1869). Shows the timer and the last run.
# Fails when the timer is not active, or (#2927) when the OnFailure
# unit has no User= (the user.conf drop-in from #2920 is not live).
# Env (tests): SYSTEMCTL.
SC=${SYSTEMCTL:-systemctl}
$SC list-timers login-root-jobs.timer --no-pager
rc=0
$SC is-active login-root-jobs.timer || rc=1
u=$($SC show -p User --value login-root-jobs-failed.service)
echo "login-root-jobs-failed.service User=$u"
[ -n "$u" ] || rc=1
$SC status login-root-jobs.service --no-pager -n 5 || true
exit $rc
