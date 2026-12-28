# Lesson: a new state file next to an old one breaks tests that reset state by emptying the old one (#3735)
Topics: runner

Old tests reset the picker by emptying the claims file. The new counts file survived, so keys looked retired. Grep the tests for the old file before adding a sibling, and make them clear both.
