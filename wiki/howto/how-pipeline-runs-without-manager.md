# How the pipeline runs without the manager (#1715)
<!-- Index: How the pipeline runs without the manager: stages, owners, alarms (#1715, part of #1420) -->

One page for "how does a card go from board to merge with no manager, and what does each alarm mean". Design and status: [pipeline-rebuild-1420](../plans/pipeline-rebuild-1420.md) (sections "Design" and "Status").

## Five stages
```
 1 Write  card-writer -> Queued
 2 Start  router -> worker, Now
 3 Build  worker -> PR
 4 Review auto-review -> .ok
 5 Merge  merger -> main
```
1. Write: `modules/claude/continuous-work/flow-actions/card-writer-tick` (and `card-writer-p0` under a P0), wired in `tools/route-cards-to-workers` (plan status B1). Cap per hour: decision [0138](../decisions/0138-card-writer-cap-cards-per-hour.md).
2. Start: `tools/route-cards-to-workers`, run each tick by `modules/claude/continuous-work/wake-idle-claude.sh`. `routes.db` is the one store for "who is on what" (`tools/assignment`, ADR 0124).
3. Build: the worker on its card. In standby it fixes its own PRs (`tools/route-start`).
4. Review: `tools/review-worker-pr` (AUTO_APPROVE, plan status A3), run by `modules/review-agent/brief-manager-pr` (its timer). Only tier S paths wait for a manager OK.
5. Merge: `tools/route-merge-green-prs`, from its own timer via `modules/claude/continuous-work/run-merge-sweep.sh` (#1553). It builds batches with `tools/build-merge-batch`; PR heads in a live batch are frozen (`tools/merge_batch_tokens.py`).

## Worker states
Full map with the reasons: [how-worker-flow-works](how-worker-flow-works.md).
```
 working     card in Now, route live
 idle, cards startable cards wait
 idle, none  nothing startable
 no card     route live, card gone
 stopped     STOP-ALL or limits
```

## Three failure causes, and what stops each
- Alarm: `tools/worker-alarm` lines, now with hysteresis in `tools/flow-line` (plan B2). Owner and first step per line: [alarm-runbook](alarm-runbook.md), the flow alarms: [flow-line](flow-line.md). Error ticks are counted by `tools/error-tick-report` ([error-ticks](error-ticks.md), #1706, #1709).
- Idle (startable cards, no start): the router starts one next tick; else `ALL IDLE` fires ([how-worker-flow-works](how-worker-flow-works.md)). An empty queue (`NO CARDS`) is refilled by the card writer (stage 1), not by hand.
- No card (route live, card left Now): `tools/reap-worker-orphans` stops it after `NOCARD_MIN_AGE`.

## The manager's part now
- Off switch: `tools/manager-off` (plan B5); check it with `tools/check-manager-off-acceptance` ([check-manager-off-acceptance](check-manager-off-acceptance.md)).
- Woken only on a breach: `wake-idle-claude.sh` (plan B7), plus scheduled cards from `tools/file-manager-reminders` ([manager-reminders](manager-reminders.md)).
- Pipeline actions are denied by a hook (`modules/claude/continuous-work/deny-pipeline-actions.py`, plan B6), except break-glass: [break-glass-pipeline](break-glass-pipeline.md).
