# Lesson: a sensor must raise the signal of the cause it watches, not a neighbour with the same kind (#1985)
Topics: testing
<!-- Index: Lesson: sensor raises its own RCA signal (#1985) -->

check-no-long-claude borrowed rca.0029 (PR age) because the kind past_due fit. The owner (merger) was wrong and the coverage count lied. Add the RCA and a hand-written expect block first, then point the sensor at it, and assert the call against the catalog in the sensor test.
