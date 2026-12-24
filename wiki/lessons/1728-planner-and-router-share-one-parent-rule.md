# Lesson: when two tools decide "can a worker start this card", they must share one rule, or one says yes while the other says no and nothing moves (#1728)
Topics: workers testing
<!-- Index: Lesson: planner and router share one parent rule (#1728) -->

The router skipped a parent card (an open "(part of #N)" sub-card exists, why D), but the planner's startable() had no such check (#2709). So the planner said "not starved: startable #N" and wrote no cards, and workers starved.

- Fix: the rule lives once in tools/worker_card.py (open_parents, PART_OF); the router and the planner import it, like held_back (#870).
- Gotcha: a failed command that keeps only the first 200 chars of stderr hides a Python traceback's last line, which is the cause. Keep the tail (last 15 lines) instead.
- Check: a test that copies the router to a temp dir must copy worker_card.py too (lesson 1326; tests/lib/route-parts/part5.sh already does).
