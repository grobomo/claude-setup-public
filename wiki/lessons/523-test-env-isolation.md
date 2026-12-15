# Lesson: a new side effect needs its test hook first (#523)
When runner code starts calling a real tool (here `tools/secretary add-local`), every existing test that reaches that path calls it too. Add an env override (HEALTH_QUEUE_CMD) and set it in the shared test helper in the same change, before the first run. Also: a test that follows another test inherits its manifest; reset it.

Check: `sh modules/monitoring/health-checks/tests/test_run_health_checks.sh` queues nothing in the real secretary.
