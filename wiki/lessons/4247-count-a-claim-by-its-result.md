# Lesson: a usage counter written before the result is known must let the result give the count back (#4247)
Topics: workers

A retry limit that counts at hand-out time (p0_step.py pick) treats every outcome as a failure. A deliberate, correct skip (open work already changes the files) then retires good work. Give each non-failure outcome its own result line and a path that undoes the count, and test the round trip (hand out, skip, count unchanged), not only the hand-out.
