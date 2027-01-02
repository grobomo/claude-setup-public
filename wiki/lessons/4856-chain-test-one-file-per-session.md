# Lesson: a test of two signed sessions needs one credential file per session (#4856)
Topics: testing security

The runner deletes its credential file at stop, so a chain test must take a new intake for each session, and its local-tests conf must list every module the chain runs, or it goes red only at a later PR head (RCA 0209).
