# 0154: the dispatcher counts failed attempts from the journal (#1780)
<!-- Index: 0154 Attempt count from the journal (#1780) -->
Topics: workers

Status: accepted, 2026-12-21 (card #1780; plan wiki/plans/rebuild-phase-4.md step 4).

Context: the plan says the dispatcher owns the attempt count "as a field on the task, set through POST /tasks/{id}/state". Contract v2 has neither the field nor the route, and the manager decided contract changes are additive with a version bump, so each one is its own PR. After a kill -9 of the whole scope no runner is left, so only the dispatcher can count.

Options:
1. Add the field and the route to the contract and stub first (a second PR; blocks this card).
2. Count in the journal: the dispatcher writes a `dispatch` entry at each claim; a `dispatch` with no `handoff` entry before the next `dispatch` is a failed run. Failures = attempts used.
3. Count in a local file in the state dir.

Choice: 2. At 3 failures the dispatcher raises pain `run.died` (fingerprint `run.died:TASK`, so a repeat merges) and writes a `run_event` `gave_up`; later passes skip the task. No contract change.

Why: the journal is on the hub, so two dispatchers or a rebuilt host see the same count; a local file (3) does not. A `continue` handoff is progress, so three runs of one task stay on attempt 1. The plan's fallback names this ("the runner keeps the datum in a journal entry"). Cost: `blocked` is still not a task state; a given-up task stays `ready` and is skipped by the `gave_up` entry. When the state route lands, `dispatch.attempts()` is the one place to change. Also: the contract names a new pain case `case.opened`, not `pain.raised`, so the stand-in receiver follows `case.opened`.
