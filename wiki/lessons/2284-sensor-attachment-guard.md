# Lesson: a sensor needs a grace period and a "later" that is strict (#2284)
Topics: testing workers

Two pain sensors (unread_attachment, guard_refused) both judge "nothing happened since". Two traps: a fresh item must not raise (the unread sensor skips messages younger than N hours), and "accepted after the refusal" must mean strictly later, else a same-second accept hides the refusal. The first mutation run of guard-refused survived until a same-timestamp test was added.

- Test the boundary of every time comparison, not only both sides far from it.
- Run `tools/run-mutation` before trusting a test; a survivor shows a missing case.
