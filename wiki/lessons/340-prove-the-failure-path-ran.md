# Lesson: a "fails safe" test must prove the risky call ran (#340)

Card #340 added a `gh pr view` call to tools/route-prs and a test, P27: "bad gh output -> changes false, exit 0". It passed at once. But the fake PR left over from the test before it was CLOSED, and route-prs only calls `gh pr view` for open PRs. So the bad output was never read: the test showed the default value, not the error handling. The fix: P27 sets up an open PR and also checks that the fake gh was called (`view-args` exists).

Rule: a test of an error path must check two things: the result, and that the failing step really ran (a call log, a counter). A test that reuses fixtures from earlier tests can pass for the wrong reason.

Check: break the error handling (for example, delete the `except`) and see the test fail. If it still passes, the path never ran.
