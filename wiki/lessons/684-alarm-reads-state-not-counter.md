# Lesson: an alarm must read the "still a problem" flag, not a counter that only goes up (#684)

worker-alarm raised STUCK PR when fixes.n >= MAX_FIXES. n never goes down, so the alarm stayed up after the PR was fixed and green. The router already kept a state flag (fixes.noted, set at the cap) that the merge sweep used; the alarm now reads it, and the router clears it when the PR needs no fix.

Check: for each alarm, name the event that clears it. If only "the row is deleted" clears it, the alarm reads a counter, not a state.
