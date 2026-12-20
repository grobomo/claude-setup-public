# Lesson: a cap with an "unless a new ask arrives" exception is no cap; bound the exception too (#1065)
<!-- Index: Lesson 1065: bound the exception to a cap too -->

MAX_FIXES=2 looked like a limit, but a newer changes review always
granted one more run, so PR 674 got about 12 runs (RCA 0029). The
first fix PR (#812) only added a timer test and changed no code; the
review caught it. A test for a loop bound must replay the loop (B6 in
tests/test_route_fix_cap.sh sends 8 newer reviews in a row).

Check: for each "cap" in the router, ask what resets or bypasses it, and
test the bypass N+1 times.
