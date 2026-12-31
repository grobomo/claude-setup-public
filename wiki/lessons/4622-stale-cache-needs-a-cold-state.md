# Lesson: a serve-stale cache needs a named cold state the page counts as harmless (#4622)
Topics: comms-app testing

Moving a slow check (worker_alarm, #504) off the request path means the first answer after a restart has no data. Return an explicit state ("checking") and teach every reader of the state about it: the page counted any state that was not ok/off as an alarm, so a cold cache would have shown "Alarm 1". Grep every consumer of the state field before adding a value (alarmchip and urow in serve-comms-app.py). Pattern copied from _sched_refresh_bg (#1122): lock-guarded busy flag, one daemon thread, 15 s back-off after a failure. Test it with a slow stub that appends to a count file; removing the busy guard makes the count 4 (tests/test_comms_worker_alarm_single_flight.sh).
