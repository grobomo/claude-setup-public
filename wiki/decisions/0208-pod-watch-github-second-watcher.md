# 0208: Pod watch: GitHub as second watcher (#2830)
<!-- Index: 0208 Pod watch: GitHub second watcher || proposed, closes the both-down gap of 0207 -->
Topics: deploy-and-services security

Status: proposed 2026-12-24 (card BE of the #1728 plan). Builds on [0207](0207-pod-watch-no-hosted-service.md). Plan: [pod-watch](../plans/watch-group.md), phase 4.

## Context
0207 left one gap: with two nodes, both down at once alerts nobody. The user refused a hosted dead-man check (#1970). GitHub is already an alert channel and already trusted, so it is not a new third party.

## Options
1. Accept the gap until a third node exists.
2. A hosted check (refused, #1970).
3. Each node edits its own beat comment on GitHub; a scheduled GitHub check alerts when the comments go stale. The check runs in a public repo.
4. Same as 3, but the check runs in the private board repo.

## Choice
Option 4, alert only. Phase 4 of the plan, two cards: "each node edits its own beat comment on GitHub" and "a scheduled GitHub check alerts when the beat comments go stale".

## Why
- GitHub runs the check, so it still works when every node is down.
- Public repos get scheduled workflows disabled after 60 days without activity, and the logs would show node names. The private repo avoids both.
- Alert only: a fix from GitHub would need a key or VPS provider token stored there. That needs the user's yes and is on the Later list.
- Cost: the check runs on `ubuntu-slim` (1 core, $0.002 a minute, rounded up per run): 4 runs an hour is about $6 a month. `ubuntu-latest` (2 core, $0.006) would be about $17, over the Free plan's $12, and GitHub blocks usage once the included amount is used up. Source: GitHub Actions pricing.
- Cost: GitHub becomes a watcher as well as a channel, so entry 2 of [pod-choke-points](../plans/watch-group-choke-points.md) now has a second role.

## Sources
- #1970: hosted check refused. #1728: plan. 0207.
- GitHub docs, disabling of scheduled workflows in public repos after 60 days: https://docs.github.com/en/actions/managing-workflow-runs-and-deployments/managing-workflow-runs/disabling-and-enabling-a-workflow
