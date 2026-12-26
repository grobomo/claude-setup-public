# Lesson: a default argument no caller uses is dead, untested code (#3175)
Topics: testing

Drop it, so a missing value is a TypeError, not a silent skip of checks. Pin it with a test that calls without it.
