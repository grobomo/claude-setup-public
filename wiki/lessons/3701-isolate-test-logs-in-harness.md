# Lesson: a test harness must point every log writer at its own temp dir, or each scenario run pollutes the live log (#3701)
Topics: testing

The master log falls back to XDG_STATE_HOME or ~/.local/state when MASTER_LOG_DIR is unset, so any scenario that runs tools/master-log wrote real lines into the live log. The fix is to export the knob once in the runner (tests/harness/run-scenario), not in each scenario, and prove it with a probe scenario run under a fake HOME: the probe fails unless the dir is set and outside HOME.

Check: grep the runner for every env knob a tool documents as a "test knob"; each one that points at state should be set to a path under the runner's temp dir.
