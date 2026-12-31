# Lesson: a hold plus a row is not an action: the code that holds a user request must also give it an owner (#4447)
Topics: workers board-and-github

Fix #4293 held a user key at the claim limit and wrote a "user-flag" row, and left the outcome to the RETIRED-KEY alarm read by the manager. dl-62d53d29 then sat 31 h until the manager released it by hand. A row, an alarm or a note names a problem; only a card (or a commit) gives it an owner.

Rule: when code takes a user request out of the normal flow (hold, retire, skip), the same code files the card that carries it on, once per key, and a scorecard line counts the requests with no owner (target 0). Check: `python3 -I modules/runner/p0_step.py uncarded --feed FEED --claims CLAIMS` prints the count.
