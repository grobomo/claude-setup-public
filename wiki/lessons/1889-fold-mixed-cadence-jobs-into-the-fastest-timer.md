# Lesson: when folding a daily timer with 5-minute timers, fire at the fastest cadence and give the daily job a "first tick after HH:MM" rule (#1889)
Topics: deploy-and-services

A period stamp ("ran 86400 s ago") drifts: after a late start the daily job slides to whatever time the box first ran it. Comparing the stamp with today's HH:MM keeps the old `OnCalendar=` time and also catches up after a reboot, like `Persistent=true`. Check the old units for caps before merging them: `ci-health.service` had `MemoryMax=200M`, which would have killed the CI role agent that now runs under it. Word-splitting a job line runs `sh -c "a; b"` as broken words, so fake jobs in tests should be small scripts with arguments.
