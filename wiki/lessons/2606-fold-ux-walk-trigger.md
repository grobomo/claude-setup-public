# Lesson: a folded unit's ConditionPathExists becomes a test in the job (#2606)
Topics: deploy-and-services

ux-walk-trigger.service had `ConditionPathExists=` on the role file, so it did nothing until the file existed. A clock job has no such field: the job script checks `[ -f ... ] || exit 0` itself. The hourly timer became every=4 (4 ticks of 15 min). The installer's unit list and its test lose the name too, or the install would sed a deleted file. The test stubs the trigger and checks no-op, env, arg and the lock.
