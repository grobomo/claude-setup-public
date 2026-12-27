# Lesson: a subprocess error text carries the whole argv, so cut it before it enters a feed (#3591)
Topics: testing workers

Python's TimeoutExpired and CalledProcessError print the full command list. For a `claude -p PROMPT` call that is the whole prompt, which flooded the planner feed's `last:` text. Keep the reason (`timed out after N seconds`) and drop the `Command '[...]'` list.

Check: tests/runner/test_collect_planner_feeds.py test_argv_cut_*; a mutation that keeps the argv fails both.
