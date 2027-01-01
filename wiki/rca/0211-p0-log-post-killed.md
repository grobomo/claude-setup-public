# RCA: a P0 log post killed at its time limit was not counted as failed (#4813)
<!-- Index: RCA: P0 log post killed at its limit not counted || fixed in #4813, part of #1728 -->

Found: planner draft dl-6b3dcbc8. Part of #1728. Read from the code at main, not from a timed live post (a worker cannot post to the board).

## Symptom
- tools/log-p0-action --post raised p0-actions.failed only in the branch after POST_CMD returned non-zero. The transient unit had RuntimeMaxSec=60; systemd stops it with SIGTERM then SIGKILL, so the count line never ran. An OOM kill or a reboot did the same.
- Result: rows stayed unposted, the count stayed 0, the pain signal never fired. The P0 log went silent with no alarm.

## 5 whys
1. Why no pain? The count was raised after the call.
2. Why after? The code handled the one failure it knew: a non-zero exit.
3. Why 60 s? It was a guess; secretary say runs several steps (run-secretary.sh caps each at 60 s and retries once), so a slow post can pass 60 s.
4. Why no test? The test used an instant fake that exits 1; none outlived a timeout.
5. Why did nothing catch it? A killed run leaves no trace, so only a count written before the call can see it.

## Options
Reddit: not asked (internal state). A: TERM trap (no help on SIGKILL, OOM, reboot). B: ExecStopPost (ties the shared detached-result logger to one job). C: write the count before the call, delete after a good post (chosen; survives every kind of stop).

## Fix
- Count raised before POST_CMD, cleared only after a good post. The third run in a row that starts with two unfinished ones raises one pain call (before the slow call, so a kill cannot skip it).
- RuntimeMaxSec 60 -> 120, from the step caps; not measured (see Timing).
- tests/clock/test_user_jobs_budget.py counts the launcher timeout (10 s), not the unit's RuntimeMaxSec, so the lane budget is unchanged (test run in the PR).

## Timing (fix 2 of the review)
- No timed post exists: a worker has no board access and no past run of this unit left a duration (no log line in the state dir). So 120 s is the worst case from the step caps, not a measurement: one 60 s step plus one retry of 60 s.
- Open step, listed under "Needs the manager" in the PR body: the main Claude runs `time tools/secretary say` once on the P0 log card and records each step's seconds here. Then RuntimeMaxSec becomes measured need plus headroom.

## Accepted trade-off: when the pain call fires
- The call is raised at the start of the third run, before that run's post result is known. A third run that would post well still raises one pain call, and a reboot during the second run counts as an unfinished run. Accepted.
- Why: a killed run (SIGKILL, OOM, reboot) cannot raise anything afterwards, so the only place that survives every stop is before the slow call. Raising only after the count reaches the limit would miss exactly the killed runs this RCA is about. The cost is at most one extra pain signal (severity 2, one per streak); a reboot is also a real unfinished post, so its count is true.

## Proof signal
p0-actions.failed exists after a killed run; one bad_post pain signal after three.

## System that prevents it
Enforced by: tests/test_log_p0_action.sh (3 posts killed by timeout -s KILL raise one pain call)
Proof signal: P0 log posts ended without a good post, unnoticed: 0
