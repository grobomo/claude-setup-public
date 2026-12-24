# modules/briefing: the daily briefing (#2365)
<!-- Index: modules/briefing README || install script and user units for the daily briefing (#2259) -->

Runs `tools/post-daily-briefing` once a day. What the briefing says, and how to run it by hand: wiki/howto/post-daily-briefing.md. The timer is listed in wiki/plans/retire-list-phase6.md. Part of #1728.

## Files
- `install-briefing-timer.sh`: retires the old user timer (disables it, removes its two unit files, reloads). No root; safe to run again. The briefing now runs as a clock job.
- The clock job is `modules/clock/user-jobs.d/post-daily-briefing` (+ `.json`): daily from 10:00 in the America/Chicago zone (the manifest's `tz` key), once a day, 5 min limit (#2569).

## First steps
1. As the normal user, retire the old timer (no root): `bash modules/briefing/install-briefing-timer.sh`.
2. Run the checks: `bash tests/test_install_briefing_timer.sh tests/test_clock_job_post_daily_briefing.sh`.

After that the clock starts the job.

## How to check it works
- `bash tests/test_clock_job_post_daily_briefing.sh`, `bash tests/test_install_briefing_timer.sh` and `bash tests/test_post_daily_briefing.sh`.
- `bash tests/test_readmes_name_their_parts.sh` (this README names every file).

## Reads and writes
Reads nothing itself. Removes the two old units from the user systemd directory. The tool it starts reads local state and posts one comment to the Daily briefing card.
