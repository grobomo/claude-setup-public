# RCA: a check stuck in_progress with a conclusion set stalled auto-review (#4310)
<!-- Index: RCA: stale check status stalls review || #4310, part of #1728 -->
Topics: workers board-and-github

## Symptom
The router waited about 4 h on PR 3777. Its job `tests` (job id 163011071200) still said status `in_progress`, but its conclusion was `success` and completed_at was 03:47:42Z. Its run (52673784208) was completed/success. Stopgap: the manager reran the job by hand (card #4310).

## 5 whys
1. Why did the router wait? `tools/route-prs` reported `pending: true` for the PR.
2. Why pending? `pending()` and `fix()` counted any CheckRun status other than COMPLETED as pending, and `ci_state.newest_runs` rank() did the same.
3. Why was the status not COMPLETED? GitHub left the job status at in_progress after it finished; the same delayed job status has been reported by others (githubstatus.com incidents, GitHub community discussion 124010). A conclusion is only written when a job ends, so it is the stronger signal.
4. Why did nothing notice after hours? No gate had a time limit on pending: a pending check was trusted for ever.
5. Why three copies of the rule? The status test was inline in each place; `tools/ci_state.py` (#3942) shared only the newest-run rule.

## Why no check caught it
Tests built fixtures from GitHub's documented happy path (status and conclusion agree). No test had a check that disagreed with itself, and none had an old pending check.

## Fix (#4310)
- `ci_state.done(c)`: one rule: a CheckRun with a real conclusion (GitHub's CheckConclusionState values) is done, whatever its status. rank() and route-prs `pending()`/`fix()` use it.
- route-prs `unstick()`: a check pending longer than `ROUTE_PRS_STUCK_MIN` (default 40 min, twice the longest PR workflow `timeout-minutes`, 20 in vps-idempotence.yml) gets one `gh run rerun` per head, then turns red: `ci: stuck pending: NAME` (the normal fix path).
- route-prs `pending_why`: "NAME AGEm" of the oldest waiting check, for the router's wait line later (route-cards-to-workers is left alone: open PR #4308 changes it).
- Test: tests/test_ci_stale_status.py.
