# 0166: Phase 5 pair 3 retire list: keep shared adapters, find a home for the wake jobs, prep the heartbeat readers (#1935)
<!-- Index: 0166 Phase 5 pair 3 retire list: open questions 1-3 answered || accepted -->
Topics: workers

Status: accepted, 2026-12-21. Part of #1728. Answers the open questions in wiki/plans/retire-list-phase5-pair3.md (PR 1710).

## Context
The pair 3 retire list (builds and planning) found that route-start, route-stop and route-act, and claude-wake, are shared with tools outside the router (findings 1 and 3). Step 17 as written would delete them and break those callers. The page left three questions open.

## Options
- Q1, route-start/stop/act: A. keep them as break-glass adapters for now; B. delete them with the router and fix every caller in the same PR.
- Q2, the wake script's other jobs (merge sweep, retarget, check-queued-cards, wake request, flow-line alarms, idle flag): A. check first whether claude-merge-sweep.timer (run-merge-sweep.sh) can host them, then delete claude-wake.timer; B. delete the timer and rebuild the jobs later.
- Q3, readers of router state files (finding 4: 14 tools, among them worker-alarm, check-office.py, check-status-now.sh, keep-working-on-stop.py, tools/board, tools/secretary and the comms app): A. a prep card moves them to builds before the builds cutover; B. move them inside the cutover PR.

## Choice
- Q1: A. Keep them. Their retirement gets its own card after the cutover, once no caller is left.
- Q2: A. One card checks the host timer and lists each job's new home before claude-wake.timer goes.
- Q3: A. One prep card before the builds cutover.

## Why
- Q1: many callers outside the router; a shared adapter is kept until its last caller moves (strangler pattern: keep the facade as an adapter for legacy clients). Adapters are not the end state, so they still get a retire card.
- Q2: deleting the timer first would stop six live jobs at once, a gap no one would see until a sweep or alarm is missed.
- Q3: a cutover PR that also edits 14 readers is too big to review (planned PR-2 and PR-3 already run past 400 lines) and too big to roll back.
- Community opinion: the Reddit search (r/ExperiencedDevs, "strangler fig retire legacy shared callers", via the quarantined summarizer) returned no posts, so there is no community data for this choice.

Sources:
- https://learn.microsoft.com/en-us/azure/architecture/patterns/strangler-fig
- https://docs.aws.amazon.com/prescriptive-guidance/latest/cloud-design-patterns/strangler-fig.html
- https://stevekinney.com/courses/enterprise-ui/strangler-fig-introduction
