# 0309: security guard findings are contained by a narrow responder, not the guard
<!-- Index: 0309 Security guard finding response -->
Topics: security

Status: accepted, 2026-12-30 (card #4427, planner draft dl-7d74059f). Part of #1728. Supersedes point 8 ("flag only") of [security-guard.md](../plans/security-guard.md) for S1/S0 findings. Plan: [security-guard-response.md](../plans/security-guard-response.md).

## Context
The guard only flags. The user asked how findings get resolved automatically if the guard must not fix, whether a P0 is right, and what happens if the manager is down during an active threat. The user is alerted only on hardware or Claude auth failure (2026-12-28).

## Options
1. Keep flag only; the manager fixes. Fails when the manager is down.
2. The guard fixes (auto-revert). A detector with write rights can be turned, and a wrong baseline does harm.
3. Guard detects; a separate narrow-rights responder runs fixed, undoable containment actions; a peer VPS takes over if the responder is silent; repair is a normal card.
4. Alert the user on every threat. Breaks the 2026-12-28 rule.

## Choice
Option 3. It separates detect from act, works with no manager and no user, and limits harm to actions that delete nothing and have an undo. Research (vendor guidance: AWS SEC10-BP04, ReliaQuest, Tines) agrees on narrow, reversible, shadow-first containment; links in the plan.

## Consequences
- S1/S0 findings open a P0; decision 0110 then stops all workers (wanted).
- New responder user and its sudo lines go to Pending approval as a gsu steps file; shadow mode until then.
- Five follow-up build cards (plan, "Follow-up cards"); the drill is the done-when.
