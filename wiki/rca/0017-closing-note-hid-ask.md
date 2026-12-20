# 0017: closing note hid the answer buttons
<!-- Index: RCA 0017: closing note hid the answer buttons || (#177) -->

Found: 2026-12-12 ~16:10 CST, by the user: "A, need a button to press here" on #177.

## Symptom
On #177 I asked a question with an ask marker, but the comms app showed no answer buttons. The user had to type the answer.

## Cause chain (5 whys)
1. Why no buttons? The app (`pending_ask` in modules/comms-app/serve-comms-app.py) treats a newer Claude comment without a marker as ending the question.
2. Why a newer comment? Right after `say "#177"` with the ask, I ran `secretary done 820 "Posted the gsu plan..."`, which posted that note as a second comment.
3. Why was it accepted? `done TEXT` and `say` posted any text, with no look at what was already queued on the issue.
4. Why not known? The rule "a newer comment ends the ask" lived only in the app; the secretary did not know it.

## Why tests missed it
The secretary tests checked each command alone, never an ask followed by a plain note on the same issue.

## Fix
`tools/secretary` (`open_ask`): `say` and `done ID TEXT` refuse a text without an ask marker when the newest queued comment on that issue has one and no user item came in since. Exit 2. `done ID` with no text still works.

## Prevention
Tests 13b/13c in tests/test_secretary.sh. Checked by breaking it: with the guard off, 13b fails.
Lesson in wiki/lessons.md.
