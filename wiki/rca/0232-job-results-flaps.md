# RCA: job-results flips between ok and FAIL with no new run (#4949)
<!-- Index: RCA: job-results flaps || fixed in #4949, part of #1728 -->

Found: 2027-01-01, delegate dl-e0afd0e1. Part of #1728.

## Symptom
One real failure (daily-reflection, 05:10). daily-reflection never ran again, yet job-results went FAIL, ok, FAIL, ok, FAIL over 18 h. Each ok posted a "tap ok" test ask to the user (breaks #4137, #4353).

## Cause chain
1. The check judged only the newest history row of each job, read fresh from the journal on each run.
2. The lister's history is a window (and a journal read can be cut or error out). When the failed row left the window, or the read was partial, the job had no failing newest row.
3. No failing row was read as "ok": a missing row and a pass looked the same.
4. Nothing remembered that the failure was never followed by a passing run, so the verdict followed the window, not the job.
5. The ok verdict was then taken as a recovery and posted.

## Why the system allowed it
The check had no memory. A recovery needs evidence (a newer passing run), but absence of failure was accepted.

## Fix
The check keeps a state file of failed jobs. A failure stays until the same job (or jobs-list entry) has a passing run newer than the failure. Entries expire after 7 days. Test replays the fail, then runs of other jobs only, and asserts FAIL.

## System that prevents it
Enforced by: modules/monitoring/health-checks/tests/test_check_job_results.sh
Proof signal: job-results FAIL to ok flips with no new passing run per week: 0
Check: manual no command measures this signal yet, a person reads it
