# RCA: the manager investigated an alarm itself instead of delegating (#4331)
<!-- Index: RCA: manager investigated an alarm itself || #4331, part of #1728 -->
Topics: workers board-and-github
Correction: 2026-12-30 12:16 CST
Prevents: dl-30a9b459 (correction gate, #4370)

## Symptom
The user (2026-12-30 12:16 CST, direct chat) corrected the manager: every correction of the manager or a worker needs an RCA and a delegated prevention build. The manager had investigated an alarm by hand (reading logs, running checks) instead of filing a card and letting a worker do it. At least 4 user corrections happened that day; none produced an RCA by itself. Source text: card #4331, which I (worker, #4370) could not read (the board is private); numbers beyond these are not repeated here.

## Cause chain (5 whys)
1. The manager did the investigation itself because the alarm was in front of it and acting felt faster than a card.
2. Why: the rule "delegate, do not do by hand" is a memory note and a global rule, with no check at the moment of choice.
3. Why no check: corrections were handled as chat replies. Nothing records that a correction happened.
4. Why not recorded: the direct-chat hook only posted the chat as a comment.
5. Why nothing caught the missing RCA: no signal compares "user corrected" with "an RCA page exists".

## Why the system let it happen
Principles without an enforcer rely on the manager remembering, and the manager is the one being corrected (it cannot monitor itself).

## Builds
- A (this card, dl-30a9b459): correction gate. Direct-chat corrections open a case; session facts show it; the Stop hook holds the manager after 60 min until an RCA page closes it. Decision 0301.
- B and C of #4331: later cards, not built here.
