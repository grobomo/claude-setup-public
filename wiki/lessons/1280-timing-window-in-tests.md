# Lesson: a test that relies on a cache window must control the window, not race it (#1280)

LV1 read a0, did more work, then read a1, expecting a 20 s cache to hold. Under parallel CI the gap passed 20 s, so the cache refreshed and the count moved: a flake.

- Make the TTL an env setting (default unchanged) and set it long in the test. Do not just shorten the gap: it only narrows the race.
- Show it: run under CPU load, then mutate the TTL to 1 s and see the test fail.
- **Lesson:** any "within N seconds" assertion needs N set by the test, not by the wall clock.

Topics: testing
