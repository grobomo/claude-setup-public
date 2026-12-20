# Lesson: derive alarm state by replaying the metric rows, not from a state file (#1594)
Topics: workers testing

The flow line fires an alarm after 2 bad rows in a row and clears it after 3 good ones. The state is not stored: the code replays the rows file from the start, so the state can never disagree with the data, and a test is just a list of fixture rows. A new row is compared with the replay before it to find the fire and clear events, so an event is reported once. A metric with no source yet is null and skipped (neither bad nor good), so a missing source cannot fire or clear an alarm.

Check: `bash tests/test_flow_line.sh` (one bad row alone fires nothing, for each of the 11 alarms).
