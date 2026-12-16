# Lesson: cgroup OOM counters reset with the slice, so store the last value and count deltas (#636)

`memory.events` `oom_kill` counts from 0 each time a user slice is recreated. Alerting on "counter > 0" repeats forever; alerting on "grew since last run" misses a restart where the new count is below the old one. Keep the last value per slice; a smaller value means a reset, so count the new value from 0; the first sight is only a baseline.

Check: `bash modules/monitoring/health-checks/tests/test_check_memory_pressure.sh`.
