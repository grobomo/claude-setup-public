# Lesson: split a multi-tick process into a pure planner first, then wire it into the loop (#1467)
Topics: workers testing

The batch bisect has to survive across sweep ticks (each CI run takes 20 min), so putting it straight into route-merge-green-prs would mix the decision logic with gh calls, locks and state files in one big review. Writing it as a pure function `step(state, green) -> (action, prs, state)` made it testable in milliseconds with a fake CI oracle ("red if the group holds PR 3"), and the later wiring only has to persist `state` as JSON and act on `action`.

- Test the planner by driving it to the end in a loop, and assert the outcome (merged order, sent back, number of CI runs), not single steps only: a bad split point still gives the right merged list but more runs, so the run count is what catches it.
- Gotcha: a heredoc test runner line like `cat >>/dev/null` with no input waits on stdin forever and looks like a slow test.
