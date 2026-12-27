# 0247: the 15-min clock tick is no longer a pacing or wait rule (#3533)
<!-- Index: 0247 Drop the 15-min tick as a pacing or wait rule || supersedes the tick part of 0190, 0196, 0198, 0202, 0205, 0243, 0245 -->
Topics: clock workers

Status: accepted, 2026-12-27 (card #3533, planner draft 5, part of #1728). Supersedes the tick part (only) of 0190, 0196, 0198, 0202, 0205, 0243 and 0245. The rest of each record stands.

## Context
Folding timers into the clock (#1728) made the 15-min user lane (`clock-user-jobs`, decision 0190) the default beat. Later records then used it as a rule: a job "runs every tick (15 min)", a failure "noticed up to 15 min later is fine", a post window of 15 min, a line cap sized to the 15-min tick. Where work waits for that beat, the board and the workers idle until the next tick (0243 and 0246 already saw it for the planner). A wait of up to 15 min is a delay we chose by accident, not a need.

## Options
1. Keep the tick as the default pacing rule. No change, the waits stay.
2. Drop it as a rule everywhere in one sweep. Too big for one PR, and some jobs (disk checks, heartbeat) are slow by nature.
3. Drop the rule, keep the lane. The 15-min lane stays as a place jobs may run when 15 min is right for that job. Each job states its own period (`every`, or the 1-min lane of 0198) and why. Work that waits on an event (a merge, a post, a card move) is started by that event or by the 1-min lane, never by "the next 15-min tick". Chosen.

## Choice
Option 3. From now on:
- "Every 15 min" is a fact about one lane, not a pacing or wait rule. A new job or doc must not say "within one tick" or "up to 15 min later" as its reason.
- A job that decides how fast work flows (planner, routing, review, replies) uses the 1-min lane or an event, and sets its own window.
- Supersedes the tick part of: 0190 (every job runs from one 900 s lane), 0196 (watch-gsu-runs waits for the 15-min tick), 0198 (the 15-min lane is the default and slower work lives there), 0202 (the 25m cap is sized to the 15-min tick), 0205 (the lane is described by its 15-min period), 0243 (the 15-min window per post), 0245 (the RCA check waits for every tick). 0246 already dropped the planner window; it stands.
- No code changes here. The sweep cards below change the files, one folder at a time, each with its own test.

Text that makes the 15-min tick a pacing or wait rule today (for the sweep cards; grep `15[- ]?min` in each folder):
- wiki/decisions: 0190, 0196, 0198, 0202, 0205, 0243, 0245 (records are not edited: the sweep adds superseding notes in new records).
- wiki/howto: cutover-replies-pair.md ("inside one 15 min tick"), move-a-role-pair.md ("within one tick holds"), flow-line.md (PR part only when the last row is 15 min old), error-ticks.md.
- wiki/plans: auto-p0-cards.md ("one tick (15 min)", the 15 min window), rebuild-phase-5.md ("within one tick"), merge-throughput.md ("tick wait").
- modules: clock/README.md, clock/user-jobs.d/README.md ("every: 1 means each 15 min"), clock/user-jobs-fast.d/README.md, monitoring/cleanups/README.md, monitoring/scheduled-jobs/README.md, claude/gsu-run/README.md (watcher reads logs every 15 min), claude/alarm-agent/README.md, claude/continuous-work/README.md (qa-notes, queue-ask), claude/continuous-work/flow-actions/README.md (re-run every 15 min), review-agent/README.md (brief-manager-pr).
- tools: no .md file there makes it a rule.
Not in the list on purpose: heartbeat, disk, security-guard and deadman docs. Their 15 min is the signal's own period, not a wait on the tick.

## Why
The tick is a good default for slow upkeep and a bad one for anything the workers wait on. Naming the rule in one record lets the sweep cards cite one number instead of re-arguing it, and no accepted record is edited.

## Undo
Revert the PR.
