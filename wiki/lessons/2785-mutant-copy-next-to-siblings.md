# Lesson: a mutated copy of a script that imports sibling modules must sit in the same directory, or the mutation test fails for the wrong reason (#2785)
Topics: testing workers

modules/runner/run-task imports brief, heartbeat and others from its own directory. A mutant copied to /tmp failed with ModuleNotFoundError, which looks like "the test caught it" but proves nothing. Put the mutant next to the original (a dot-file, deleted after), and check the failure is an assertion or KeyError about the mutated line.
