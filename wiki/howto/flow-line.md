# How to read the flow line (#1594)
<!-- Index: How to read the flow line (#1594) || flow.jsonl, facts line, alarms -->

Plan: pipeline-rebuild-1420 (step B2). One script, `tools/flow-line`, is the only writer of `~/.local/state/claude-setup/flow.jsonl`: one row per call, kept 7 days.

- `tools/flow-line row`: collect and append one row, then check the alarms. Run it once a minute from a timer (the timer is step B7, not part of this change).
- `tools/flow-line facts`: the one session-facts line from the last row, with the active alarms and the action each one started.
- `tools/flow-line alarms`: active alarms; exit 1 if any.

Targets and alarms (one alarm per row of the plan table): busy share >= 80%, minutes since merge <= 30, approved->merged p95 <= 60, merges/h >= 10, CI min per merge <= 15, batches landed/built >= 80%, startable cards >= free + 2, P0 with 0 startable = 0 min, error min/worker/h <= 1, open PRs <= 15, manager actions in path = 0.

Hysteresis: an alarm fires after 2 bad rows in a row and clears after 3 good ones; one bad row alone does nothing. Events go to `flow-alarms.jsonl`. When an alarm fires, `$FLOW_ACTIONS_DIR/ACTION` is run if it exists (names: card-writer-tick, card-writer-p0, merger-run-now, shrink-batch, error-tick-report, manager-action-card); until the stage owners install them the event says "not installed".

No source yet (row value null, never bad or good): CI min per merge, batches landed/built, manager actions in path. Each needs a log from its stage (A2 merger, B6 hooks).
