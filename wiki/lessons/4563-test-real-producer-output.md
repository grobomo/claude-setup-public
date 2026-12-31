# Lesson: test a parser on the producer's real output, not a one-line guess (#4563)
Topics: board-and-github
<!-- Index: Lesson: test on real producer output (#4563) -->

#3478 kept the first stderr line; the claim gate puts its header first and the reasons after, so every Not filed line lost its reason. **Lesson:** import the real producer in the test (claim_gate.require) and assert on what a reader needs to see.
