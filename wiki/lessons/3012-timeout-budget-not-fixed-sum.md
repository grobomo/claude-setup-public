# Lesson: guard a retry with the time left, not a fixed sum of worst cases (#3012)
Topics: testing

#2714 set the draft limit so that two full rounds (2 x (100 + 90) = 380 s) fit the 390 s unit timeout. That cap was too tight for real drafts: a third timed out at 100 s. Raising one limit broke the sum.

Fix: give each call the limit it needs (170 s) and check the budget before the retry: run draft 2 only if `390 - elapsed >= draft + check`, else log one line naming the skip. The common case (no refusal) gets the long limit, and the rare retry still cannot overrun.

Test it by reading the limits from env (`DRAFT_TIMEOUT_S`, `CHECK_TIMEOUT_S`, `DRAFT_BUDGET_S`) and scaling them to seconds, instead of sed-patching a copy of the script (the older claims test did that, and the patch broke when the line changed).
