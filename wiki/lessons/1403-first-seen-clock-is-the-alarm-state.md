# Lesson: an alarm "for N minutes in a row" needs no new timer; the first-seen map already is one (#1403)
Topics: workers testing

HOST-BUSY must fire after 10 minutes of the router state host-busy. worker-alarm already keeps a first-seen time per alarm key in worker-alarm.json and drops it when the key clears, so one key per worker (`wN:hostbusy`) gives "in a row" and "clears when the state clears" for free. Two traps: the line wants its age, so `active()` reads that map instead of due() appending a second "(N min)"; and a merge with ALL IDLE must wait until both are past their thresholds, or a due HOST-BUSY line would be hidden by an ALL IDLE line that is not due yet. Test the clock with ALARM_NOW and a fake `ps` (ALARM_PS_CMD), never the real process list.
