# Lesson: a step left for the manager needs an owner, not a paragraph (#911)

A worker PR (#453) put a workflow patch in its body because worker tokens cannot push `.github/workflows`. The PR merged, nobody owned the patch, and the test that depended on it printed a calm `skip:` line. A day later the fleet asked a tap per job (#909).

Fix: the merge sweep turns a `## Needs the manager` section into a manager card after the merge (one per PR, idempotent by title). Pattern: when a process leaves work for a person, make the process create the task; a note in prose is not a task.

Also: a `skip:` in a test hides a missing piece. Once the piece is on main, make the skip a failure.

Check: `bash tests/test_route_merge_green_prs.sh` (the #911 lines).
