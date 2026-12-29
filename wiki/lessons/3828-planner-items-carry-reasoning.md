# Lesson: a planner item without its problem, found and approach is a bare order, so drop it (#3828)
Topics: workers testing

A planner item used to be title, files and acceptance, under a fixed header and a How-to-read line. The manager and the worker saw what to build but not why, so a review could not tell a sound item from a guess. Now an item carries problem, found and approach (required) and unknowns (optional); the post and the card body show them as Problem, Found, Approach and Unknowns lines. An item missing a required field is dropped with one log line, and the post has no fixed header (each item reads alone).

Gotcha: many old tests built fake items with only title, files and accept, and a reviser fake that printed the old header line. Adding a required field fails every such fixture silently ("empty", "error"), so grep the tests for `"accept"` first.

Check: `python3 -I tests/runner/test_planner_item_reasoning.py`; a mutation that skips the required-field check (`tools/run-mutation modules/runner/start-planner-run 'if it.get("adopt") or not miss:' 'if True:' -- python3 -I tests/runner/test_planner_item_reasoning.py`) is CAUGHT.
