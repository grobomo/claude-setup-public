# Lesson: a clock job that needs the claude account goes in user-jobs.d, not jobs.d (#2528)
Topics: deploy-and-services

- Context: folding queue-ask.timer into the clock (#2528). The first PR put it in `modules/clock/jobs.d/`.
- Gotcha: jobs.d runs as root with no claude HOME and a read-only home; queue-ask needs board.env, gh and its state dir. Review moved it to `modules/clock/user-jobs.d/` (run by cleanups.timer, decision 0190).
- Check: before adding a clock job, ask "does it need HOME, gh or a writable home?" Yes -> user-jobs.d.
