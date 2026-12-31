# RCA: the Verify path still asks the user to test cards (#4464)
<!-- Index: RCA: Verify still targets the user || #4464, part of #1728 -->
Topics: board

## Symptom
At 13:28 CST on 2026-12-30 the user said cards must be verified by workers with a real browser run, not by the user (calibration log, card #4347). At 18:46 CST, over 5 h later, the user had to repeat it: `tools/board` still builds "How to test" steps for the user on every Verify move (its header, line 58, and `verify`, line 1348), and `tools/secretary` (line 220) still treats the board's "How to test #N" post as the user ask. A grep of code under tools/ and modules/ finds 13 files that build, post or parse these steps.

## Cause chain (5 whys)
1. The user still got cards to verify. Why: `board verify` posts the PR's How to test section as an ask with ok/problem buttons.
2. Why was it not changed: the 13:28 rule became a memory note and a card, not a code change; the router, merge and board paths kept their #396/#451 design ("the user tests every card").
3. Why did nobody see the gap: the rule names a behaviour, not files. No list said which code paths still target the user, so no card owned each one.
4. Why did nothing fail: no check ties the rule to the code. A new path asking the user to test passes every test today.
5. Why: the "enforce principles" rule (global rule 3) asks for a hook or test per principle; this one had only the note, which the rule itself calls a stopgap.

## Why nothing caught it
Tests check that How to test steps are posted correctly (they guard the old design), none check that they should not be posted.

## Fix
- `tools/check-no-user-test-path` (this card): lists every code file under tools/ and modules/ with "How to test" and fails on one not in `tools/no-user-test-path.allow`. Today's 13 files are on the list with the card that removes them; a new one fails pre-push. A removed one prints a note to drop its line.
- The board and secretary change (workers verify by peer review) is the later board-build card, part of #1728.
- wiki/howto/watch-verify.md names the peer rule.

## Limits
The lint matches text, per file: a file already on the list can grow a second path unseen. It shrinks to zero lines as the board build lands; then the allowlist can be empty and any match fails.
