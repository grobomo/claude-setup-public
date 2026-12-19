# Lesson: a headless worker run has no later turn, so never end it waiting on a background task (#1410)
Topics: workers

Two runs on #1383 ended with "I will continue once the notification arrives" (one timed out after 61 min, one left no PR). Nothing wakes a headless run, so the notification never lands. The worker and fix-run prompts in tools/route-start now say: run long proofs in the foreground with a fitting timeout, cut them if too long, or push and state in the PR what is unproven.

Check: tests/test_route_start_prompt.sh renders both prompts and looks for the rule.
