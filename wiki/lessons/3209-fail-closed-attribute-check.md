# Lesson: a read-only seal check must treat any lsattr error as unsealed (#3209)
Topics: security

<!-- Index: Lesson 3209 fail-closed seal check || lsattr read-only -->

Check the a flag from lsattr(1) output only when it exits 0; a missing binary, a missing file or empty output all mean "unsealed". Stub the tool through PATH in tests, so the test needs no root and no real chattr.
