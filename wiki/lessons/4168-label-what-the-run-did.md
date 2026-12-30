# Lesson: label a run by what it changed, not by what exists (#4168)
Topics: router
A status "done" derived from "a PR exists" is true before the run starts. Compare against the run's start time (new commit, merge) and test with an old and a new fixture; a test with undated fixtures cannot tell them apart.
