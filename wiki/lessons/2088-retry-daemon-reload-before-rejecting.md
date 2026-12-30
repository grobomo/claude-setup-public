# Lesson: one failed daemon-reload must not reject a good commit (#2088)
Topics: deploy-and-services
<!-- Index: Lesson: retry daemon-reload before rejecting a commit (#2088) -->

The reflection scorecard showed a watchdog alarm of 311 min ("unit install failed; rolled back"). In deploy-main the only way `sync_units` fails is its last command, `systemctl --user daemon-reload`. One failure of a busy user bus rejected the commit for good (lesson 289: a rejected sha is never retried). The watchdog drops a deploy alarm only after a clean run (#1472), and while main moves every few minutes each new head is deployed, fails the same way and is rejected: no clean run, so the alarm stays up for hours.

Fix: `reload_units` tries the reload 3 times (RELOAD_WAIT s apart, default 2) and only then fails. A real failure still rolls back and alarms.

Check: `bash tests/test_deploy_main.sh`, checks "2088 a" and "2088 b".

Source: the log file of the host was not readable by a worker, so the root cause of the 311 min is inferred from the code, not seen in the log. If the alarm returns, the new log line "WARN daemon-reload failed 3 times" in the deploy-main log shows that the bus really was down.
