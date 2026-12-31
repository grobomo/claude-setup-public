# Job: check-p0-log
<!-- Index: Job check-p0-log || daily check that the manager logged P0 actions (#4498) -->

- Does: runs `tools/log-p0-action --check`; while a P0 is on (STATE_DIR/P0) and no row was logged in 24 h, it writes one `rule:p0-log` line to manager-rules.log, which the office watchdog counts as a manager rule break (decision 0319).
- When: about daily (every 96 ticks of clock-user-jobs, timeout 60 s).
- Reads/writes: reads STATE_DIR/P0 and p0-actions.tsv; appends only to manager-rules.log.
- Log: manager-rules.log.
- Turn off: delete modules/clock/user-jobs.d/check-p0-log.json.
