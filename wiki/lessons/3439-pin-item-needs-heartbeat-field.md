# Lesson: a pinned worker is only visible to the planner if the heartbeat names its card (#3439)
Topics: planner router

The heartbeat said "pinned" but not to which card, so the planner could not tell what to draft. Put the one fact the reader needs in the producer's state (here `pin` per worker), and mutate the reader's filter to prove the test sees it.
