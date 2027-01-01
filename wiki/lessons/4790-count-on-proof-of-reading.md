# Lesson: count a post only when a later log line proves a reader saw it (#4790)
Topics: workers testing

A gate that voids posts on known failure lines (#4687) misses every failure you did not list, such as a newer Plan hiding an older one. Invert it: a post counts toward the feed's 2x drop only when the split logged "plan item KEY filed #N" or "not filed: REASON" after it. No log or no line means nothing counts, so a key is never dropped by a blind spot. Test in the planner's real format ("1. dl-x: T"), and write the outcome lines in one router function so the log and the gate share one wording.
