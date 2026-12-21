# 0149: Rebuild master plan accepted (#1728)
<!-- Index: 0149 Rebuild master plan accepted: strangler build of hub, clock, deadlines, pain, claude -p per task -->
Topics: general workers

Status: accepted (user, 2026-12-20 21:27 CST on #1728: "Ok sounds good to all")

## Context
On #1420 (2026-12-20 12:57 CST) the user wrote: "Ok listen. We are rebuilding this whole system from scratch. Nothing works the way it's supposed to." The plan, [rebuild-master-plan.md](../plans/rebuild-master-plan.md), maps 32 RCAs and four failures of that day to ten root causes (its sections 2-4). The walkthrough went on #1728. The user answered question 1 with new points (20:41 and 20:44 CST, plan R17-R21), accepted questions 2-5 as recommended, and at 21:44 CST asked me to resume the workers when they have tasks (R22). The user's card #1730 asks for phone alerts (R23; decision [0150](0150-web-push-for-deadline-events.md)).

## Options
- (a) Keep patching the current system, as [pipeline-rebuild-1420.md](../plans/pipeline-rebuild-1420.md) did.
- (b) Big bang: build the new system apart, then switch everything at once.
- (c) Strangler: build a new core (hub, clock, deadlines, pain, runner), move the old parts onto it one at a time, and remove each old part once it has moved.

## Choice
(c), with the recommended answers to questions 2-5 (plan section 17), plus the user's points on question 1: a repair run that the watchdog starts on its own (plan 6.7), a start hook for sessions the user opens by hand (6.13), a build split across the 5 workers (section 10), and the phone alerts of #1730 in Phase 0 (decision 0150).

## Why
- (a): the root causes are in the design (plan section 3): no single owner of state (RC1), coordination by side effects (RC2), alarms that nobody owns (RC5), no sense of time (RC6). Patching is RC9 itself: "Each problem added a tool, a timer, a hook or a lesson, and little was removed."
- (b): the plan quotes Joel Spolsky: "When you throw away code and start from scratch, you are throwing away all that knowledge." A big bang also stops replies and workers during the switch.
- (c) keeps replies and workers running the whole time, and each phase has its own exit tests (plan sections 10 and 11).
- This plan supersedes [pipeline-rebuild-1420.md](../plans/pipeline-rebuild-1420.md); its tools stay in use until a phase retires them.
