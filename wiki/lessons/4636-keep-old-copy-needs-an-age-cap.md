# Lesson: a serve-stale cache that keeps its copy on failure needs an age cap (#4636)
Topics: comms-app testing

Keeping the old copy when a refresh fails (#4622) is right for one slow run, but then a check that stays broken shows its last OK for good, which #504 forbids. Keep the copy only while it is younger than a cap (_ALARM_STALE_MAX, 300 s); store the error when there is no copy or it is older. Test the three cases with a stub that exits 3: young copy kept, old copy replaced, no copy -> error (tests/test_comms_worker_alarm_single_flight.sh). A PR body must say what the code does: PR 4122 claimed "keeps the old copy" while the code replaced it.
