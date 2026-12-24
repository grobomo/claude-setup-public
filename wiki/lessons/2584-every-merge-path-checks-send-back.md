# Lesson: a safety gate must run on every path to the merge, last, not on one branch (#2584)
Topics: board-and-github
<!-- Index: Lesson: every merge path checks the send-back (#2584) -->

gate_send_back (#2204) was called only inside the .ok check, so a worker PR without an .ok could merge after the manager sent it back. Fix: call it once, right before `gh pr merge`, with the cut = newer of head commit date and .ok mtime.

**Lesson:** when a gate guards the final action, put it next to that action, not inside one of the ways to get there. Test each path (with .ok, without) and mutate the call away to prove a test fails.
