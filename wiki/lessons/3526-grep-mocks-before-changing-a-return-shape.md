# Lesson: before changing what a function returns, grep the tests that replace it with a lambda (#3526)
Topics: testing

Card #3526 changed `router_state()` in modules/runner/start-planner-run to return (standby, all workers) instead of a standby count. Its own test file passed, but two sibling test files replaced the function with `lambda: (set(), 3, "t")` and `need_items` with a 2-argument lambda; they would have failed only in CI. A grep for the function name across tests/ found them before the push.

Check: `grep -rn "NAME" tests/` lists every stub; update each to the new shape and run those files too.
