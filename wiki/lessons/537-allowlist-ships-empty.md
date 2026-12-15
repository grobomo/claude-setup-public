# Lesson: ship an auto-fix with an empty allow-list (#537)

A new repair action can be merged and live while doing nothing: the manifest line has the FIX, the allow-list file is empty, so it only alerts. The manager turns it on per job later by adding one name.

- Deny list beats allow-list: refuse risky names (GitHub posters, backups, sudo window) even when listed, so a typo in the list cannot start them.
- Read the failed check's own output to learn which job is late, never a name from outside. Test: a timer not named in the output is never started.
- Test the states to ignore (active, activating) and the cap, not only the happy start.

Check: `sh modules/monitoring/health-checks/tests/test_run_health_checks.sh`, tests 30a-30h.
