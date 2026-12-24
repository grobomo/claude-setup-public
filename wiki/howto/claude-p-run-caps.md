# Which caps work for `claude -p` runs (#2717)
<!-- Index: Which caps work for claude -p runs (#2717) || max-turns, max-budget-usd, timeout -->

Tool: `tools/spike-claude-p-caps` (stub test: tests/test_spike_claude_p_caps.sh). Claude Code 2.1.332.

## Results

Output on a worker account (not logged in, so only help and the timeout could be checked):

```
--max-turns: in-help=no result=unverified-not-logged-in rc=1
--max-budget-usd: in-help=yes result=unverified-not-logged-in rc=1
timeout: in-help=n/a result=enforced rc=124
```

- `--max-turns`: absent from `claude --help`. Do not rely on it.
- `--max-budget-usd`: listed in `--help`. Enforcement NOT proven: the worker login is empty.
- `timeout N claude -p ...`: enforced (exit 124). Works with no login and no flag support.

## Recommendation

The runner should use `timeout` as the hard cap now. Add `--max-budget-usd` as a second cap only after someone runs the spike on the real logged-in account and the line says `enforced`. Open step: that run (needs the user's login, a few cents).
