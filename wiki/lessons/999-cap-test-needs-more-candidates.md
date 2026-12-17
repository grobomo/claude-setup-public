# Lesson: a test of a cap needs more candidates than the cap, or the cap mutant survives (#999)

The planner adds at most 3 backlog entries per run (the role runner's cap). My first cap test ran with 9 workers (room 17) but only 2 plans left unbuilt, so 2 entries were added with or without the cap. All tests passed, and the mutation `room = min(..., 3)` -> `room = ...` was NOT CAUGHT by `tools/run-mutation`. The fix: a fresh state with 5 unbuilt plans, so the cap is the only thing that stops at 3.

Same trap for every limit (max cards, max lines, rate caps): if the input is smaller than the limit, the test proves nothing about the limit.

Check: `bash modules/claude/role-agents/tests/test_refill_backlog_from_plans.sh` (P16), and the mutant in the PR for #999.

**Lesson:** for every cap, give the test strictly more input than the cap allows, and run the "remove the cap" mutant to prove it.
