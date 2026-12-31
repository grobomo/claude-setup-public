# Lesson: give a new reflection layer the old output shape and the old poster posts it unchanged (#2230)
Topics: workers deploy-and-services

The weekly, monthly and yearly reflections write facts.md, patterns.md and proposals.md (`## N. TITLE` ideas) like the daily one, so post-daily-reflection.py needed no change and the claim gate, the yes|no cards and the posted mark came for free. A date rule (day 1, 1 January) lives in the script that runs, not in the timer, so a catch-up run cannot fire it on the wrong day.

Check: tests/test_periodic_reflection.py runs monthly on day 15 and yearly on 1 February and expects no model call.
