# Lesson: test a flow fix end to end with a control case for each failure (#1672)
Topics: workers testing

The three #1420 failures (idle worker, false idle alarm, run with no card) each had a unit test in its own tool's file. One simulated run now drives the three real tools together on fake inputs (router ticks, history, /proc, board). Each case has a control that must fire: lock-held ticks stay quiet but the same ticks with another error raise LOW-SUPPLY; a card in Now keeps its run but one in Verify stops it. A control proves the fake input can trigger the alarm at all, so a quiet result means the guard worked and not that the data was wrong. Note: report-idle-minutes reads NOW from the environment, so a shell variable named NOW must be exported or passed.

Check: `bash tests/test_p0_1420_simulated_failures.sh`; mutate `and not lock_held(r)` in tools/worker-alarm or `int(m.group(1)) in now` in tools/reap-worker-orphans with `tools/run-mutation`.
