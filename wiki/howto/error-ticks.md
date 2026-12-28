# Error ticks: find the cause with error-tick-report
<!-- Index: Error ticks: find the cause with error-tick-report (#1706) || how to read the top causes, known causes and who fixes them -->

Goal (plan pipeline-rebuild-1420, B4): error minutes <= 1 per worker per hour. `tools/flow-line` shows the number (`error_min_h`); `tools/error-tick-report` says why.

## How it works

The router writes one row per worker per tick to `router-worker-ticks.jsonl` (the file flow-line reads). A row with `state=error` carries `why`: the failed step names (`error_why`, #1595) or a reason for a tick that stopped early (#1630). The tool is read-only. It groups error rows by `why` and counts minutes the way flow-line does: a row speaks until the next row of that worker, at most 15 min; `lock-held` rows are dropped (#1679).

Run: `tools/error-tick-report` (options `--hours N`, default 24; `--top N`, default 5; `--file PATH`). Output per cause: total minutes, minutes per worker per hour, first and last time seen, and the workers hit most. Empty input prints `no error ticks`.

Read it: the top line is the next fix card. Divide by the target: a cause above 1.00 min/w/h alone breaks the goal.

## Known causes and fix owner

The `why` text is a step name list, so a cause is a router step. Fix owner is the router card for that step.

- `assign`: assigning a card failed. Owner: router assign step.
- `cards`: card list unreadable. Owner: router (gh limits).
- `no-step-error`: error, no step named. Owner: router, name it.
- `(no reason)`: row has no why. Owner: router, write one.

Add a row when a new cause shows up and gets a fix.

Note (decision 0247): "every 15 min" here describes one lane or one cap, not a rule that makes work wait for the next slow-lane run.
