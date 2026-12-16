# Lesson: a create call that times out may still have created the thing; look before you retry (#865)

The health runner retried `board add` after each 60 s timeout (2026-12-16, under load). Every try had made the issue on GitHub before the timeout hit, so one failing check opened three P1 cards (#856, #858, #859) and only the last was tracked.

- A timeout only says "no answer in time", not "nothing happened". GitHub had done the work; the reply was late.
- Make retries safe: before every create (and after a failed one) look for the thing by a key you control (here the exact title "P1 health: NAME failing", open issues only), and reuse it.
- Look in the source of truth, not a cache built later: the issue exists before it is on the project board, so the runner asks `gh issue list`, not `board cards-json`.
- If the lookup itself fails, do not create: a late alert is better than a twin.

Check: a fake create that writes the record and then hangs past the timeout; the next run must reuse the number and make no second record (test 29 in modules/monitoring/health-checks/tests/test_run_health_checks.sh).
