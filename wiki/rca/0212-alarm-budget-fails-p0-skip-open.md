# RCA: the alarm's own time budget counted as a failed P0 label lookup (#4870)
<!-- Index: RCA: alarm budget fails the P0 skip open || fixed in #4870, part of #1728 -->

Found: 2027-01-01, card dl-0b1da759. Part of #1728.

## Symptom
One watchdog run escalated OLD PR for 5 non-P0 PRs in the same run as "worker-alarm: out of time (ALARM_TOTAL_S)"; all cleared on the next run. Each burst filed manager items. STUCK PR fired the same way for a non-P0 card (#1916).

## 5 whys
1. Why an alert for a non-P0 PR? The P0 skip (#1838, dl-f45b72ce) applies only when card_in_p0 returns False.
2. Why did it return True? A label lookup that fails returns True (fail open: a failure must not hide an alert), and it caught every TimeoutExpired.
3. Why a timeout? Since #4537 trun raises TimeoutExpired for a call made after the run deadline. The call never ran; it says nothing about the card.
4. Why does the budget run out? Not answered here (dl-6aac29ca).
5. Why no test? The #1838 tests faked the label command with a fast stub and the budget tests used no P0, so no test had both.

## Options
A: cache labels for some minutes (more state, stale labels). B: one batched gh call (bigger change, still a failure path). C: card_in_p0 returns None when the deadline has passed; callers skip the PR this run (chosen: smallest, and the ALARM-BUDGET line already names the skip).

## Fix
- tools/worker-alarm: budget_spent(); card_in_p0 returns None after a timeout with the deadline passed; OLD PR and STUCK PR skip on None. A real gh error or a real 20 s timeout still returns True (alert).
- tests/test_worker_alarm_budget_p0.sh: budget spent gives no line; a real error still alerts; both paths. Mutant (always True) fails P1 and P4.

## System that prevents it
Enforced by: tests/test_worker_alarm_budget_p0.sh
Proof signal: OLD PR or STUCK PR alerts for non-P0 cards in runs that print "out of time": 0 per week
Check: bash tests/test_worker_alarm_budget_p0.sh
