# Lesson: prove an order check with a swap mutation, not by reading it (#3647)
Topics: testing workers

Source: #3366 added the ORDER check in tests/runner/test_planner_playbook.py. A run of `tools/run-mutation` that swaps Steps 2 (Check main) and 3 (plan step) of modules/runner/planner-playbook.md printed CAUGHT with 10 FAIL lines (step 2 must be about: Check main; step 2 lost: Grep and Glob; step 3 lost: MEMORY.md ...). The check is strict enough: no test change.

Gotcha: pass the two lines as one multi-line OLD and swap their bodies but keep the numbers 2. and 3., so only the order changes.

Check: `tools/run-mutation FILE "$OLD" "$NEW" -- python3 -I tests/runner/test_planner_playbook.py` prints CAUGHT.
