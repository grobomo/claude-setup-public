# Lesson: when a tool is retired, move the gates it held (#4005)
Topics: workers testing

Decision 0038 put the RCA rule in tools/ship only. Decision 0056
retired tools/ship and nobody moved the rule, so for days nothing
checked it. Same pattern as lesson 457: the new path must carry
what the old one did.

- Before retiring a tool, list its gates (grep for refusals and exit codes) and give each a new home or a written reason to drop it.
- A decision that names its enforcer ("Enforced by: tool") should be re-checked when that tool goes.

Check: `grep -c -i rca tools/delegate tools/grade-worker-pr` is above 0.
