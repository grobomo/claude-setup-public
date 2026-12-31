# Lesson: a hook that lists "your cards" needs a positive tag, because a worker card has none (#4649)
Topics: workers board-and-github

Since #1499 a worker card is any open card without the manager label, so it carries no snapshot tag. The Stop hook only skipped cards tagged {worker-ok}, so it told the manager to start worker cards by hand (#3673 #1950 #4271 #4289 #4337 #4339 on 2026-12-31, two already had worker PRs). The fix is a positive tag: tools/board writes {manager} for cards with the manager label, and the hook lists only those (not owned by a {claudeN} worker). Old snapshots have no {manager} tag, so they list nothing until the wake timer rewrites them: that errs toward silence, not toward a wrong order.

Check: when a rule changes from "tag the exception" to "tag the default", grep every reader of the old tag (here keep-working-on-stop.py) and run tests/test_keep_working_next_reason.sh.
