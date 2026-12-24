# Which caps work for `claude -p` runs (#2717, #2732)
<!-- Index: Which caps work for claude -p runs (#2717) || max-turns, max-budget-usd, timeout -->

Tool: `tools/spike-claude-p-caps` (stub test: tests/test_spike_claude_p_caps.sh). Claude Code 2.1.332.

## Results

First run, on a worker account that was not logged in: only the timeout could be checked. A run with no login proves nothing about a cap, because it fails before any turn or cost.

The spike printed `unverified-not-logged-in rc=1` for both flags and `timeout: enforced rc=124`. It also saw `--max-turns` missing from the help text and wrongly advised against it: `claude --help` is not the full flag list (lesson 1728-help-is-not-the-flag-list).

Logged-in spike (#2717), later result: both flags stop a run.

- `--max-turns 1`: `Error: Reached max turns (1)`.
- `--max-budget-usd 0.0001`: `Error: Exceeded USD budget (0.0001)`.
- The CLI docs list the flag: `--max-turns`: "Limit the number of agentic turns (print mode only)".
- `timeout N claude -p ...`: enforced (exit 124). Works with no login and no flag support.

## Recommendation

Use all three: `timeout` as the hard cap, `--max-budget-usd` and `--max-turns` as softer caps that end the run with a clear error. The role files carry `max_budget_usd` and `time_limit_s` numbers; no turn counts are measured, so none is set yet (#2732).
