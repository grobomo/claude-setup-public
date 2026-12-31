# Job: check-sudo-log-span
<!-- Index: Job check-sudo-log-span || daily check that the sudo.log copies cover 24 h (#4352) -->

- Does: runs modules/monitoring/check-sudo-log-span; when the sudo.log copies cover under 24 h it writes a level 2 master-log line.
- When: about daily (every 96 ticks of clock-user-jobs, timeout 300 s).
- Reads/writes: reads the sudo.log copies; writes only the master-log line.
- Log: the master log; a short span exits 2 inside the script, the job maps that to 0.
- Turn off: delete modules/clock/user-jobs.d/check-sudo-log-span.json.
