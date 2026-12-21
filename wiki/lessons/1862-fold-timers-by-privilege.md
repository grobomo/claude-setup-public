# Lesson: timers can only fold within one privilege level, so "one timer per owner" needs one per level (#1862)
Topics: deploy-and-services security

The four login-alert timers share an owner but run at two levels: copy-sshd-accepted and the WireGuard snapshot are root system units, the two post jobs are user units. A system service cannot start a user unit and the post jobs need the user's gh token and a network, so one timer for all four would mean loosening a hardened root sandbox. They fold into two (one per level) instead. In a fold, per-job sandboxes become one union sandbox, a job with a different cadence needs a stamp guard (`run-login-jobs`), and a job whose module is not installed must be skipped, not failed.

Check: `bash modules/monitoring/ssh-login-alert/tests/test_run_login_jobs.sh`.
