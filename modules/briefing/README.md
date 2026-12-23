# modules/briefing: the daily briefing timer (#2365)
<!-- Index: modules/briefing README || install script and user units for the daily briefing (#2259) -->

Runs `tools/post-daily-briefing` once a day. What the briefing says, and how to run it by hand: wiki/howto/post-daily-briefing.md. The timer is listed in wiki/plans/retire-list-phase6.md. Part of #1728.

## Files
- `install-briefing-timer.sh`: copies the two units into the user systemd directory, reloads, enables and starts the timer. No root; safe to run again.
- `post-daily-briefing.service` (in units/): user unit, a one-shot that runs the tool (5 min limit, low priority).
- `post-daily-briefing.timer` (in units/): user unit, fires daily at 10:00 in the Chicago time zone; a missed run is made up at the next start.

## First steps
1. Install the timer, as the normal user (no root):

   ```
   bash modules/briefing/\
   install-briefing-timer.sh
   ```

2. Check it is scheduled:

   ```
   systemctl --user list-timers \
     post-daily-briefing.timer
   ```

   It shows the next run (10:00 Chicago time).
3. Run the checks:
   `bash tests/test_install_briefing_timer.sh`.

After that the timer starts the service.

## How to check it works
- `systemctl --user list-timers post-daily-briefing.timer` shows the next run.
- `bash tests/test_install_briefing_timer.sh` and `bash tests/test_post_daily_briefing.sh`.
- `bash tests/test_readmes_name_their_parts.sh` (this README names every file).

## Reads and writes
Reads nothing itself. Writes the two units into the user systemd directory. The tool it starts reads local state and posts one comment to the Daily briefing card.
