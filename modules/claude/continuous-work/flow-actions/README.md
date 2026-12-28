# modules/claude/continuous-work/flow-actions: flow-line alarm actions (#2471)
<!-- Index: flow-actions README || the automatic actions tools/flow-line starts when an alarm fires, how to add and test one -->

When an alarm of tools/flow-line fires, it runs `$FLOW_ACTIONS_DIR/ACTION ALARM` if that file is executable (#1654), and again every 15 min while the alarm stays on. Every ACTION here is a one-line shell file that calls `run-flow-action.sh`. Part of #1728. The parent README is ../README.md.

Pacing (decision 0247): a job others wait on (planner, routing, review, replies) runs from the 1-min lane or on an event, never on the slow clock lane. Lines here that give a job's own period are facts, not a wait rule.

Each action starts its stage without waiting, does nothing if the stage already runs, exits 0 and logs one line to `~/.local/state/claude-setup/flow-actions.log`.

## Files
- `README.md`: this page.
- `run-flow-action.sh`: the real code, one case per action. Test hooks: FLOW_ACTION_SYSTEMCTL, FLOW_ACTION_SYSTEMD_RUN, FLOW_ACTION_BUSY, FLOW_ACTION_ENV.
- `card-writer-tick`: starts one router pass (tools/route-cards-to-workers) as the transient unit flow-card-writer; skipped unless ROUTE_ENABLED=1 in claude-wake.env.
- `card-writer-p0`: the same router pass, for the P0 alarm.
- `merger-run-now`: starts claude-merge-sweep.service now.
- `error-tick-report`: logs which router step made the error ticks in the last hour (tools/measure-worker-busy).
- `shrink-batch`: no-op for now; the batch ratio has no source yet.
- `manager-action-card`: no-op for now; manager actions have no source yet.

## Add an action
1. Copy one of the one-line files to the new name (the name flow-line gives the alarm) and keep it executable.
2. Add a case for it in `run-flow-action.sh` that ends in `say`, so it always logs and exits 0.

## Check it worked
- Run `bash tests/test_flow_line.sh` (from the repo root): it passes.
- After an alarm, the log above has a line `ACTION (ALARM): ...`.
