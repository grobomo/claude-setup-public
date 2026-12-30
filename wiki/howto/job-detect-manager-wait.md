# Job: detect-manager-wait
<!-- Index: Job detect-manager-wait || clock job that raises a pain signal for each long manager wait (#4362) -->

- Does: runs modules/pain/detect-manager-wait with PAIN_RAISE=1; each manager wait over MANAGER_WAIT_LONG_MIN becomes one pain signal per subject (remembered, so no repeat).
- When: every tick of clock-user-jobs (timeout 30 s).
- Reads/writes: reads the manager's wait state; writes the pain signal and the state file detect-manager-wait-raised.
- Log: the pain hub; exit 2 (signals found) is mapped to 0, so it is not a job failure.
- Turn off: delete modules/clock/user-jobs.d/detect-manager-wait.json.
