<!-- Index: clock/jobs.d README || the shipped clock jobs and how to add one (#2456) -->
# Clock jobs

The job drop-dir the clock tick runs after each tick (#1920, #2094). `jobs.py` reads it from `CLOCK_JOBS_DIR`; see [../README.md](../README.md). Each job is an executable plus a `.json` manifest of the same name.

- `ship-backup`: ships a hub backup in the foreground (#2107). Env: HUB_DB, VPS_HOST, SHIP_SSH_KEY.
- `ship-backup.json`: manifest, `{"every": 1, "timeout": 60}`: run every tick, kill after 60 s.
- `send-push-subs`: copies push-subs.json to the VPS (#2524, was send-push-subs.timer); no change sends nothing. Off until /etc/clock/jobs.env sets PUSH_SUBS_FILE and DEADMAN_SUBS_SEND_CMD.
- `send-push-subs.json`: manifest, `{"every": 4, "timeout": 60}`: run every 4th tick, kill after 60 s.
- `console-runner-prune`: prunes old console-runner session dirs once a day (#3714): runs `start-console-session.sh prune --profile FILE` for each consent profile under CR_LIB (default /usr/local/lib/console-runner). Day stamp `console-runner-prune.day` in CLOCK_STATE_DIR; prints `console-runner-prune: not installed` and exits 0 without CR_LIB; a failed prune exits 1 naming the profile.
- `console-runner-prune.json`: manifest, `{"every": 1, "timeout": 300}`: checked every tick, prunes at most once a day.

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
