# How to read the flow line (#1594)
<!-- Index: How to read the flow line (#1594) || flow.jsonl, facts line, alarms -->

Plan: pipeline-rebuild-1420 (step B2). One script, `tools/flow-line`, is the only writer of `~/.local/state/claude-setup/flow.jsonl`: one row per call, kept 7 days.

- `tools/flow-line row`: collect and append one row, then check the alarms. Run by hand or from a test.
- `tools/flow-line tick` (#1598, step B7): what `claude-flow.timer` runs every 5 min. Workers part (busy, router ticks) every run; the PR part (`gh`: merges, p95, open PRs) only when the last row's is 15 min old, otherwise copied from it. Same row shape, one writer (the unit runs under `flock -n`).
- `tools/flow-line facts`: the one session-facts line from the last row, with the active alarms and the action each one started.
- `tools/flow-line alarms`: active alarms; exit 1 if any.

Targets and alarms (one alarm per row of the plan table): busy share >= 80%, minutes since merge <= 30, approved->merged p95 <= 60, merges/h >= 8 as a 4 h average (`merges_h_4h` = merges in the last 4 h / 4; one hour is too noisy, #1725; `merges_h` stays in the row and facts line), CI min per merge <= 15, batches landed/built >= 80%, startable cards >= free + 2, P0 with 0 startable = 0 min, error min/worker/h <= 1, open PRs <= 15, manager actions in path = 0.

Hysteresis: an alarm fires after 2 bad rows in a row and clears after 3 good ones; one bad row alone does nothing. Events go to `flow-alarms.jsonl`. When an alarm fires, `$FLOW_ACTIONS_DIR/ACTION` is run if it exists (names: card-writer-tick, card-writer-p0, merger-run-now, shrink-batch, error-tick-report, manager-action-card); they ship in `modules/claude/continuous-work/flow-actions/` (#1654; claude-flow.service sets FLOW_ACTIONS_DIR there): each starts its stage without waiting, is a no-op if it already runs, exits 0 and logs one line to `~/.local/state/claude-setup/flow-actions.log`. card-writer-* -> one router pass (transient unit flow-card-writer, only if ROUTE_ENABLED=1); merger-run-now -> start claude-merge-sweep.service; error-tick-report -> logs `measure-worker-busy --causes` error lines; shrink-batch and manager-action-card -> logged no-op (no source yet). A missing one says "not installed".

No source yet (row value null, never bad or good): manager actions in path (needs the B6 hooks log).

From the measure tools (#1721): batches landed/built comes from `tools/measure-batch-ratio` over the sweep log (`claude-work.log` next to `flow.jsonl`, env FLOW_BATCH_LOG), CI min per merge from `tools/measure-ci-per-merge` (env FLOW_BATCH_CMD, FLOW_CI_CMD override the tools in tests). A failing tool gives null. `tick` re-reads them with the PR part (every 15 min).

Approved->merged p95: a merged PR with no APPROVED review (most router merges) counts from its createdAt instead (#1721).

## Waking the manager (#1598)

`wake-idle-claude.sh` (the claude-wake timer) calls `tools/flow-line alarms` when nothing else waits (no user item, no PR review wait). If an alarm is active it types one line into the idle manager session: `flow target broken: busy (busy share, target >= 80%), ...; run tools/flow-line facts and fix the cause`. A clean run types nothing. The same set of metrics is not typed again for `FLOW_WAKE_REPEAT_MIN` (60) minutes; a different set wakes at once. Because alarms have hysteresis, one bad row never wakes it. `FLOW_CMD` overrides the tool (tests).

Note (decision 0247): "every 15 min" here describes one lane or one cap, not a rule that makes work wait for the next slow-lane run.
