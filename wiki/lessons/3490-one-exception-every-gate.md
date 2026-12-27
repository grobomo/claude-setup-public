# Lesson: an exception to a hold (a pin) must reach every gate that holds, not just the first one (#3490)
Topics: workers testing

The pin exception for P0 lived in may() and p0_pass (start and stop), but p0_held (fix and wake runs) had its own P0 check without it, so a pinned worker's pin-of-N PR sat red until the P0 ended. When adding an exception to a hold, grep for every function that applies the hold (here `p0_card(`) and test each path: start, stop, fix, wake.
