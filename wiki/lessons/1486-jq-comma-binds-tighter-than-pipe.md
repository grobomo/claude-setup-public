# Lesson: in jq, `A | length, B` is `A | (length, B)`; wrap each output in parentheses, and run a new filter once on real data (#1486)
Topics: shell-and-scripts testing

The main-CI check in tools/update-pr-branch-if-stale first read `[...] | length, (.check_runs | length)`. The pipe binds looser than the comma, so the second part ran on the filtered array and gh failed with "expected an object but got: array". The fake gh in the test printed canned numbers, so all tests passed. One read-only `gh api` call on the real repo showed the bug; the fix is `([...] | length), (.check_runs | length)`.

Rule: a fake proves the logic around a query, not the query. Run each new jq or API filter once, read-only, on real data before you trust it (jq manual, "Pipe" and "Comma": https://jqlang.org/manual/).

Second point: a router test that fakes route-prs must never reach a real side-effect tool by default. The router turns the update step off when ROUTE_PRS_CMD is set and ROUTE_UPDATE_CMD is not, so the older router tests cannot run `gh pr update-branch` on a real PR 12.
