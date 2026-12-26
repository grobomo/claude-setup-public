# Lesson: the ExecStopPost helper is the one place every detached run passes, so a heartbeat file written there covers all results, timeouts included (#3310)
Topics: clock

The pass itself cannot record a timeout: systemd kills it. ExecStopPost runs after every end (success, exit-code, timeout, signal) and gets the unit's `--setenv` values, so `log-detached-result` writes `NAME.last` for all of them (systemd.exec(5), "Environment variables in spawned processes"). Pass the state dir as an absolute path: the unit's working directory is not the launcher's, so a relative `state` would land somewhere else. Write to a temp file and `mv` it, so a reader never sees half a line.
