# Lesson: "never happened" must not be stored as time 0 when tests use a small fake clock (#575)

The needs-you sweep kept "last flagged" per card and stored 0 for "never". The check was `now - flagged >= 1 day`. On the real clock (epoch ~1.8e9) 0 reads as "long ago" and it worked; in the tests, with `now = 1000`, a new card looked "flagged 1000 s ago" and no flag was written. The tests caught it only because they used small times. The opposite trap came next: a fixture that said `flagged: 0` hid a threshold bug (a 24-minute mutant passed), because dedupe silenced the flag for another reason. Store "never" as None and test it as None; in fixtures, set only the field the case is about.

Check: a mutation on each threshold (here `MAX_WAIT_H * 3600` -> `* 60`) must be CAUGHT; if one survives, look for a fixture that blocks the path for an unrelated reason.
