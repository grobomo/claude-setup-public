# Lesson: make every outside call of a timer job a replaceable command, so one test can fake the board, the LLM and the post (#2266)
Topics: testing workers

The planner starter reads the board, runs a model, reads git log and posts on GitHub. Each is one env command (PLANNER_CARDS_CMD, PLANNER_DRAFT_CMD, PLANNER_MAIN_LOG_CMD, PLANNER_POST_CMD), so tests/runner/test_planner_run.py runs the real script end to end with `cat` fakes in under a second, and a worker token that cannot read the board can still do a dry run.
