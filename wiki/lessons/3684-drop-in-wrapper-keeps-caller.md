# Lesson: to change where a tool posts, wrap the post command with the same argv instead of editing the caller (#3684)
Topics: workers

The planner already took its post command from PLANNER_POST_CMD and called it like `secretary say --as S #N -F FILE`. A wrapper with the same argv (modules/runner/post-plan-to-log-issue) moved Plans to a plan-log issue with no change to start-planner-run, and its exit code and stderr pass through, so the caller's retry logic still sees the real result.

Check: `python3 -I tests/runner/test_post_plan_to_log_issue.py` passes; the job file sets `--setenv=PLANNER_POST_CMD=`.
