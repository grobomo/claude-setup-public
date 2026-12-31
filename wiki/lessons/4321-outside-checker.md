# Lesson: a rule the actor can skip needs a checker outside the actor (#4321)
Topics: workers

Manager rules were checked by hooks inside the manager session, so a skipped hook meant a silent break. The office watchdog now reads the transcript and status from outside, read only, and files one desk item per break.

Check: break a rule in a test fixture (a worker-ok task line) and see one item plus one log line.
