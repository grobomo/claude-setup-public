# 0319: The manager logs every P0 action on its own manager-only card (#4455)
<!-- Index: 0319 P0 actions are logged on a manager-only log card, not on the P0 card || #4498 -->
Topics: workers

Status: accepted (manager decides, decision 0069; card #4498, part of #1728)

## Context
Manager actions during the P0 (delegate, flag answers, relabels, blocks, approvals) were only in logs. The user wants to see them on a card. Posting them on #1728 would bury it, and an unlabelled log card would be started by the router.

## Options
- (a) Comment on #1728 for each action.
- (b) A separate log card #4455 with the manager label: the router never starts it (decision 0087, startable = not manager); #1728 stays unlabelled.

## Choice
(b). tools/log-p0-action appends a row (time, saw, did, why, key or card) to a state file; the clock job post-p0-action-log posts new rows as one comment at most every 15 min through tools/secretary say. The card number is in config/p0-log-card only. Precedent #3698.

## Why
- One comment per 15 min keeps the card readable and the GitHub rate low.
- A failed post keeps the rows, so nothing is lost.

## Done in the follow-up (#4627)
Callers answer-flag, route-act (relabel, adopt) and board (block) log a row; tools/log-p0-action skips the router (P0_LOG_OFF=1) and workers claude2..9. The router never counts the log card as untriaged. The comms app P0 bar has a "P0 log" button. The daily job check-p0-log writes rule:p0-log to manager-rules.log while a P0 is on and no row is 24 h old. Still open: approve-pr and secretary callers (#4483).

## Not in this record's first PR
Callers other than tools/delegate (answer-flag, route-act, board, approve-pr), the router test for #4455, the comms app link and the daily-check rule p0-log follow in separate PRs (tools/secretary and tools/approve-pr are in #4483).

Community check: none, an internal logging choice (rule 7).
