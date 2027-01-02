# Lesson: a cache cap must follow the outage length, and a stale list needs a per-item re-check (#4981)
Topics: workers board-and-github

A fixed cache age cap (600 s) turned a 1 h GitHub limit into 1 h of idle workers. Tie the cap to the known outage (the block end) and make the stale data safe another way: re-check each card over a different counter (REST) right before acting on it. **Lesson:** when a fallback is unsafe only because it may be stale, verify the one item you act on instead of dropping all of it.
