# Lesson: a silent checker is not an OK checker; show "off" and "failed" apart from OK (#504)

The comms app shows the worker alarm as one row. `tools/worker-alarm show` prints nothing both when all is fine and when the router is disabled (ROUTE_ENABLED is not 1), and a crash also prints nothing to stdout. A row that turned "no output" into "OK" would have shown a green light while the alarm was switched off.

The setting lives in the router's env file (`claude-wake.env`), which only the wake service loads. Any other caller (this app, and the office watchdog's service file, which sets only PATH) runs the tool without it. So the app reads that same file and passes it on, and shows four states: OK, alarm lines, "router off", "check failed".

**Lesson:** before you display "OK" from another tool's empty output, list every way it can be empty (disabled, crashed, misconfigured) and give each its own state.

**Lesson:** a tool configured by an EnvironmentFile is only configured inside that unit. A second caller must load the same file, or it silently runs with defaults.

Check: `bash modules/comms-app/tests/test_serve_comms_app.sh` (WA1 off, WA5 failed).
