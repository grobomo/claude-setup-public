# 0296: A rule gate outside the manager
<!-- Index: 0296 Outside-the-manager rule gate || accepted, part of #1728, card #4321 -->
Topics: workers

## Context
Every check of a manager rule (hooks, tools/doing) runs inside the manager session, so the manager can skip it. Only tools/audit-manager-day looks from outside, once a day, and sends nothing. The user (2026-12-30): "We need an enforcement gate outside of the manager that monitors what it's doing and reminds it of these rules when they're broken". Related: 0123, 0250, 0293, dl-df866cce (assigned cards), dl-4b0b27a7.

## Options
1. Another hook in the manager: skippable, the problem we have.
2. A new timer: one more thing to run and watch.
3. A read-only `rule:` family in the office watchdog (runs every 5 min already, reads the manager transcript dir).

## Choice
Option 3. Four checks, one key each: rule:worker-card, rule:assigned-work (the assigned_holder matcher of record-claude-status.py, imported), rule:root, rule:manager-manages. A first sighting sends one desk item (`secretary add-local alert`), once per key per 6 h; every break is a JSON line in STATE_DIR/manager-rules.log. Never a GitHub comment, never the user. Label reads are cached 10 min; gh down skips the label checks and logs once. The keys stay out of the escalation ladder. audit-manager-day reads the log; session facts show 'Manager rule breaks 24h'.

## Why
A rule the actor can skip needs a checker outside the actor. The watchdog is already outside and read-only.

## Open question
Not in scope: blocking the manager, alerts to the user, CODEOWNERS (a path-based block for tools/ would make rule:manager-manages preventive; needs the user's yes).
