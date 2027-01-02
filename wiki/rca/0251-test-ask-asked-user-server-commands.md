# RCA: a How-to-test ask sent the user to the server and went up too early
<!-- Index: RCA: How-to-test ask asked for server commands with follow-up cards open || #5099, part of #4353 -->

## Symptom
The How-to-test ask on card #1199 (2026-12-31 16:30 CST) asked the user to run two server tools (a wiki link check and a plan-phase check with --strict). Three follow-up cards (titled "(part of #1199") were still open. The ask stayed open 28 h, its ok/problem buttons moved to a later status note that asked nothing, and it blocked the daily report (#5007). The user (2027-01-01): "Why is there an ok problem ask if there are still sub tasks open? What is it asking me?"
Source: card #5099 text; the manager-card RCA post itself is on the private board and was not readable by the worker.

## Timeline
- 2026-12-30: rule (#4137, RCA #4353): workers verify, the user never does.
- 2026-12-31 16:30 CST: the ask went up on #1199 with server commands, follow-ups open.
- 2027-01-01 20:17 CST: the user asked why.

## Cause chain (5 whys)
1. The ask told the user to run server tools: no check looked at the text of an ok|problem ask. The existing check (#440) only refused fenced blocks and indented step lines, not an inline backtick command or a path.
2. It went up while follow-ups were open: nothing compared the card with its "(part of #N" cards.
3. Both rules lived only in prose (the #4137 rule), not in tools/secretary, the one path every ask passes through.

## Why tests missed it
No test posted a How-to-test ask with an inline command, or on a card with open sub-cards.

## Why nobody noticed sooner (missing alarm?)
The ask looked valid: it had buttons and a How-to-test heading. The user had to notice.

## Fix
#5099: `secretary say` and `secretary done` refuse an ok|problem ask whose text has a backtick command or a server path (tools/, ~/, /etc, journalctl, systemctl, .log), naming verifier card #4861, and refuse it while an open "(part of #N" card exists, listing those cards. The router's own posts are not checked. If gh fails, the sub-card check lets the ask through (fail open).

## Prevention
The refusals run at post time, so a worker gets the reason at once and rewrites the steps as app steps or hands the server check to the verifier worker.

## System that prevents it
Enforced by: tools/secretary (no_server_test_steps, no_test_ask_with_open_subcards)
Proof signal: refused asks of this kind: target 0 reach the board
Check: bash tests/test_secretary_test_ask_refusals.sh
