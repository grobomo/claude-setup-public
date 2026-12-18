# Lesson: run one merge train chain, not several
Topics: workers deploy-and-services

On 2026-12-18 two hand trains (one PR each) ran beside the serial chain. Each merge moved main, so the other trains' CI went stale and they failed with "main moved (1 commits)". PR 1071 used 2 of its 3 tries this way.

- Main can take one merge at a time anyway: parallel trains only add update-branch and CI runs, never speed.
- New approved PRs go at the end of the chain: `train-wait.sh LAST_UNIT N...`.
- To fold a stray train in, stop it while it waits on `gh pr checks` (not mid-merge) and re-queue its PRs at the end.
