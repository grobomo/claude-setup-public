# Lesson: a gate at the producer and the consumer must be one shared parser (#4759)
Topics: testing workers

The planner fast path accepted 0 of 108 real delegates because only the consumer knew the spec shape, and its test fed it a string it wrote itself. Put the rule in one module both sides import, refuse bad input where it is made, and test with rows in the real format. Check: tests/runner/test_planner_supply_replay.py test_real_rows_fixture fails when 0 rows parse.
