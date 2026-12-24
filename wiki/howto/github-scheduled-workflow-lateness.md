# How late GitHub scheduled workflows run (#2744)
<!-- Index: How late GitHub scheduled workflows run (#2744) || research for a third watcher (#1728) -->

Question: could a GitHub `schedule` workflow be the third watcher, checking every 15 min? Short answer: no. It is a daily-scale backstop only.

## Docs (official)
Source: https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows (section "schedule"):
- "The `schedule` event can be delayed during periods of high loads of GitHub Actions workflow runs."
- "If the load is sufficiently high enough, some queued jobs may be dropped."
- "The shortest interval you can run scheduled workflows is once every 5 minutes."
- "In a public repository, scheduled workflows are automatically disabled when no repository activity has occurred in 60 days."
- "Scheduled workflows will only run on the default branch."

## Measured here (read-only `gh run list --event schedule`, 2026-12-24)
Method: for each run, lateness = createdAt minus the nearest cron slot at or before it (UTC). Runs of a slot that was skipped are counted against the next slot, so this is a lower bound on true lateness for those.

Minutes late (min / median / p95 / max):
- check-heartbeat (`17 */3 * * *`, 42 runs): 6 / 114 / 166 / 180
- test-modules (`0 9 * * *`, 5 runs): 360 / 433 / 446 / 571

Runs vs expected:
- check-heartbeat: 42 runs in 16 days (2026-12-08 to 12-24). A 3 h cron should give about 128. About two thirds of the slots never ran (dropped or skipped).
- test-modules: only 5 scheduled runs exist (the cron was added later, #1333), all 6-9 h after 09:00 UTC. Too few to trust; the size of the gap still shows the same effect.

## Verdict
A 15-min watcher on `schedule` is not viable. Typical lateness here is about 2 h (p95 near 3 h) and most slots are dropped, so the real period is about 7 h, not 3 h. The 5 min minimum in the docs says nothing about the real delay. Use it only as a slow, last-resort check (hours to a day), and keep the repo active so the 60-day disable never hits. A real 15-min watcher needs another trigger (a server timer, or an external pinger calling `workflow_dispatch`).

## Reproduce
`gh run list --workflow check-heartbeat.yml --event schedule --limit 50 --json createdAt`, then subtract the cron slot.

Result for the plan: GitHub `schedule` runs ~2 h late (p95 ~3 h) with ~2/3 of slots dropped here, so it cannot be a 15-min third watcher; at best a daily backstop.
