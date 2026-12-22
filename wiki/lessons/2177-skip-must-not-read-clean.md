# Lesson: a shadow tick that skips for a missing input must leave a row the gate counts, or "skipped" reads as clean (#2177)
Topics: workers testing

The planner shadow tick (#2166) printed "unset, skipped" and exited 0: no ledger row, so nothing in the 24 h gate moved and a never-measured pair looked the same as a clean one. The fix is a row of class `invalid` (the gate wants 0 invalid over 24 h), one per day via the journal key. Telling planner cards apart needs two marks (label P4 and a body starting "Plan: "): one mark alone also catches hand-filed cards. Reuse existing dry runs (refill-backlog-from-plans on a COPY of its backlog in a temp state dir) instead of a paid claude call.

Check: tests/phase5/test_planner_inputs.py (hand-filed card left out; unset input posts one invalid row).
