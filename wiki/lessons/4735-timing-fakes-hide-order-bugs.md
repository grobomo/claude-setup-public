# Lesson: a fake that returns at once hides ordering bugs; make test fakes as slow as the real step (#4735)
Topics: testing deploy-and-services

restart-claude-work.sh ran a slow `tools/doing` between scheduling a start and writing the marker the start needed. The test's `doing` stub returned instantly, so the race never showed. Give stubs of slow steps a realistic delay and assert the state a later step depends on, at the moment it runs (wiki/rca/0175-planned-restart-start-before-marker.md).
