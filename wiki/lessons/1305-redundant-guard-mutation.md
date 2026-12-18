# Lesson: a mutation on a defense-in-depth line is not caught, so mutate the guard a test can reach (#1305)
Topics: security testing

The intake checks symlink and existence twice: a pre-check, then O_EXCL|O_NOFOLLOW at open (race safety). Removing only the open flags survives every test, because the pre-check already refuses. Mutate the pre-check instead (run-mutation: CAUGHT). Keep the second guard anyway: it closes the check-then-open race.
