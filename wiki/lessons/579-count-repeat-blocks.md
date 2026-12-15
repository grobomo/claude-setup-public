# Lesson: a hook that blocks the same way each time needs a repeat counter (#579)

A Stop hook that printed the same "WAITING with ..." reason on every stop let the agent restate WAITING up to 18 times a session. Fix: keep a small per-session state file (kind + hash of the card list + timestamps) and add a REPEAT prefix on the 3rd identical block in 10 min. Hash only stable fields (card + PR, not "N min", which changes each stop) or the counter never reaches 3. Any error in the counter must mean "no prefix", never "no block".

Check: bash modules/claude/continuous-work/tests/test_work_hooks.sh (24a-24h); mutate `n >= REPEAT_AT` to `n >= 99` and 3 tests fail.
