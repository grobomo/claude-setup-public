<!-- Index: clock/jobs.d README || the shipped clock jobs and how to add one (#2456) -->
# Clock jobs

The job drop-dir the clock tick runs after each tick (#1920, #2094). `jobs.py` reads it from `CLOCK_JOBS_DIR`; see [../README.md](../README.md). Each job is an executable plus a `.json` manifest of the same name.

- `ship-backup`: ships a hub backup in the foreground (#2107). Env: HUB_DB, VPS_HOST, SHIP_SSH_KEY.
- `ship-backup.json`: manifest, `{"every": 1, "timeout": 60}`: run every tick, kill after 60 s.
- `third-watcher-ping`: sends one heartbeat to the third watcher. Silent, exit 0 if its URL file is missing.
- `third-watcher-ping.json`: manifest, same values.
- `send-push-subs`: copies push-subs.json to the VPS (#2524, was send-push-subs.timer); no change sends nothing. Off until /etc/clock/jobs.env sets PUSH_SUBS_FILE and DEADMAN_SUBS_SEND_CMD.
- `send-push-subs.json`: manifest, `{"every": 4, "timeout": 60}`: run every 4th tick, kill after 60 s.
- `sweep-needs-you`: runs the needs-you sweep (`sweep-needs-you.py`), replacing its hourly timer (#2525). It sets PATH and GH itself; other comms-app.env values (COMMS_REPO) go in /etc/clock/jobs.env (#2532).
- `sweep-needs-you.json`: manifest, `{"every": 4, "timeout": 120}`: every 4 ticks (hourly), kill after 120 s.
- `manager-reminders`: files due manager reminders (`tools/file-manager-reminders`), replacing its 10-minute timer (#2527). Runs offline with an empty config.
- `manager-reminders.json`: manifest, `{"every": 1, "timeout": 60}`: every tick, kill after 60 s.

## Add a job

1. Write `NAME`: a bash script that execs the real tool. Exit 0 on success. `chmod +x NAME`.
2. Write `NAME.json` with `every` (run each N ticks) and `timeout` (seconds). Keep the sum of timeouts below the unit's TimeoutStartSec (see [../clock.service.d/README.md](../clock.service.d/README.md)).
   Daily instead (#2523): `{"at": "10:00", "tz": "America/Chicago", "timeout": 120}`. It runs on the first tick at or after 10:00 in `tz` (default: the system zone), at most once a day, so a missed tick still runs it later that day. The last run date is in `STATE_DIR/NAME.day`. Setting `at` and `every` together is refused as a bad manifest.
3. Check it:

```
bash -n NAME
python3 -m json.tool NAME.json
python3 -I tests/clock/test_jobs.py
```

The last line is run from the repo root. It works if there is no failure.
