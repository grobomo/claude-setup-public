# Lesson: a helper run twice must not read a name the caller rebinds (#2674)
Topics: board
<!-- Index: Lesson 2674: rebinding a closure input breaks a second call || board sync_now -->

In `sync_now`, `plan()` ran on the cached copy, then on a live read. The caller rebound `want` to plan's result, so the second run saw the P0 card already wanted and skipped its Verify rule. Copy the input once (`base`) and read that. **Lesson:** when a helper runs twice, print its inputs on the second run; a mutation test only proves the code, not that it runs.
