# Lesson: a claim race test only proves the lock; mutate the check itself (#1783)
Topics: testing

The hub claims under one writer lock, so a "read, then write" claim is still safe while the lock is held: dropping BEGIN IMMEDIATE alone, or reading state through another connection inside the lock, was NOT CAUGHT by 1000 threads. Removing the state check was caught (1 winner became 1000). When a design has two guards, mutate each and report which ones the test sees. Also: a mutant that raises NameError is caught for the wrong reason; read the failure text.
