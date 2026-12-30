# RCA: a behind wiki-daily PR waited up to 19 h for an owner (#4329)
<!-- Index: RCA: wiki-daily PR had no hourly owner || #4329, part of #1728 -->
Topics: clock

## Symptom
PR 3788 (wiki-daily-2026-12-29) was refused by hand-merge-pr 6 times from 03:29 CST (first "behind main", then "main moved (33 commits)"). The manager merged main in by hand.

## Cause chain (5 whys)
1. hand-merge-pr refused the PR: it was behind main.
2. Why did nobody rebase it: the router's peer rebase (#4241) covers only worker PRs (claude*/ branches); a wiki-daily-* PR is nobody's.
3. Why not its owner: the owner loop (age close, rebase) lived inside update-wiki-daily, which runs once a day at 22:30 Chicago, so a PR waited about 19 h for the next pass.
4. Why only conflicting: the loop rebased only mergeable == CONFLICTING; a PR merely behind main stays MERGEABLE, so it was never touched.
5. Why nothing caught it: the tests proved the loop works when it runs, not how often it runs or that behind-only PRs count.

## Fix
New clock job tend-wiki-daily-prs (every: 1, hourly lane tick of the user clock): closes a PR older than 24 h, rebases one that conflicts or is BEHIND main (once per run, force-push with lease), closes one the rebase cannot fix. update-wiki-daily no longer holds a copy. Test: tests/test_clock_job_tend-wiki-daily-prs.sh; mutation: removing the rebase call fails the 2 h case.

## Prevention
Any bot PR a job opens needs an owner job that runs at least as often as the merge gate checks it.
