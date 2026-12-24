# Lesson: a pass note needs the quoted result lines, not a count (#2561)
Topics: workers testing
The claim gate refused every note "Live check passed ... 3 check(s) ok": a count states a result with nothing to open. Quote each result line and tie it to an evidence entry, then list the kept file under "Evidence:". Also, a refused say call must not skip the next step (the deploy card on a FAIL): run both, then return the first error.
Check: tests/test_run_live_checks.sh.
