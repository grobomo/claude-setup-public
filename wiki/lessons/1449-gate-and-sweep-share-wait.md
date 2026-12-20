# Lesson: before relaxing a wait in the sweep, check the merge gate waits the same way (#1449)
Topics: board-and-github workers

The first draft of wiki/plans/merge-throughput.md proposed freeing the refresh slot once only the gate checks finished. A fresh-subagent review found that tools/self-merge-pr `gate_ci()` also waits for every check on the head, so there was no gate subset: the slot would free and the next merge would refuse "CI not green". Rule: a wait in the router mirrors a gate in the merge script; change both or neither, and read the gate before planning.

Also: a claim recalled from a decision record ("merge queue is for organization repos") was not on the docs pages read on 2026-12-18; mark such claims unverified and plan a spike instead of building on them.
