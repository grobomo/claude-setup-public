# Lesson: a reader of another tool's marker must match the forms that tool really writes, and a test fixture should use them (#4041)
Topics: workers testing

The review agent's learning step (modules/review-agent/brief-manager-pr, final_of) looked only for comments starting "[auto-review] changes". The manager's send-backs carry the route-prs marker "<!-- manager: changes -->" or start "[L4 claude] Review: changes", so they never matched; the worker then pushed a fix, the head moved, and verdicts.jsonl logged "superseded" instead of "changes" (RCA 0037, PR 3634: 20 ok drafts hidden that way). The old test passed because its fixture used the same wrong string as the code.

Rule: when code reads a marker another tool writes, copy the matcher from the writer's reader (here tools/route-prs asks()) and build the test fixture from the writer's real output, not from the reader's assumption.

A second trap found by the new test: `epoch(x) or default` treats a real time of 0 as missing. Use `default if t is None else t`.
