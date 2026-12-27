# Lesson: when a reader and a writer each pick a state dir, check they pick the same one before wiring a hand-off file (#3561)
Topics: router planner

collect-planner-feeds writes planner-feed.path under STATE_DIR, while route-start's step key code used PLANNER_STATE_DIR for its default feed. The fix reads the path file from STATE_DIR (the writer's dir), not the reader's own dir. A test that only sets P0_STEP_FEED would never notice the mismatch; the new cases unset it.
