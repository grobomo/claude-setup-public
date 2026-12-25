# Lesson: log a state change once, on the edge, not on every run of a timer check (#2933)
Topics: shell-and-scripts testing
<!-- Index: Lesson: log a state change once, on the edge (#2933) -->
deadman-check runs every minute. Its latch (open/closed per peer) already knows when a peer turns late or returns, so the master-log call sits at those two transitions. Logging per run would write a line a minute while a peer is down.

**Lesson:** put a log call next to the existing latch change, and test "still late: no second line". Wrap it in try/except so a broken logger never changes the exit code.
