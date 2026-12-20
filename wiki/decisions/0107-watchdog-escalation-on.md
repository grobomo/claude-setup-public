# 0107: office watchdog escalation on
<!-- Index: 0107 Office watchdog escalation on -->

Status: accepted (manager decision, card #1172).

## Context
Alarms stayed up for hours on 2026-12-17 (OLD PR 674 for 18 h, STUCK PR for 2.4 h) and nobody acted until the user asked (#1172). The office watchdog already has an escalation ladder (#478): a secretary item at streak 2, then a comment on the card, capped at one per key per 6 h and 3 comments per day. It was built OFF for a dry day (started 2026-12-14 21:58 CST) and the step "read the log, then turn it on" was never done.

## Options
1. Keep it off; rely on the app's alarm row.
2. Turn it on as built.
3. Build a new escalation in `tools/worker-alarm`.

## Choice
2. Dry-run log, 12-15 to 12-17: at most 20 items and 3 comments per day (would_escalate events), and the caps held. Option 3 would duplicate the ladder. Remaining gaps (deploy-main alarms reach nobody, alert items not urgent) go to plans/alarm-resolution.md.

## How
`Environment=WATCHDOG_ESCALATE=1` in office-watchdog.service. Undo: remove the line (or the user drop-in) and `systemctl --user daemon-reload`.
