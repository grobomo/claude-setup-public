# Lesson: a fake systemctl that ignores its args cannot catch a changed verb (#3058)
Topics: testing

Mutating `is-active` to `is-enabled` in the launcher was NOT caught: the fake only checks a marker file. Mutate the branch (invert the `if`) instead; that is what the test can see.
