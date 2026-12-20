# Acceptance dry run: which flow targets miss today (#1719)
<!-- Index: Acceptance dry run 2026-12-20 || 4 h / 24 h check, part of #1420 -->

Dry run of the last gate of plan [pipeline-rebuild-1420](../plans/pipeline-rebuild-1420.md) ("Left before the 4 h acceptance run"): `tools/check-manager-off-acceptance --hours 4` and `--hours 24`, read only, no flag change. Run 2026-12-20 from a worker account (claude2).

## Kept output

Saved with `tools/keep-output` (#1607) in the worker's state dir:

- `$STATE_DIR/kept-output/20261220-092603-1kQFGg.txt` (4 h)
- `$STATE_DIR/kept-output/20261220-092603-sGf8ST.txt` (24 h)

Both say the same: all 12 metrics `no data`, `flag: LAPSED`, exit 1.

## Main cause: the run read the wrong account

The checker's default files are `$STATE_DIR/flow.jsonl` and `$STATE_DIR/manager-off.log`, and `STATE_DIR` defaults to the caller's own `~/.local/state/claude-setup`. The live writer is `claude-flow.service` (a user unit, `%h/claude-setup/tools/flow-line tick`), installed in the manager's account only. Evidence on this server:

- the worker state dir has no `flow.jsonl`, `manager-off.log` or `MANAGER-OFF` (`ls`: "No such file or directory");
- the manager's home is mode 700 (`ls -ld /home/*`), so a worker cannot read the live file at all.

So the dry run on the live file must run in the manager's account. Every "no data" and the LAPSED flag above are caused by this, not by the pipeline.

## What one live row would say

To still find failing targets early, I wrote one row with `FLOW_FILE=TMPDIR/flow.jsonl python3 -I tools/flow-line row` (throwaway file; gh works with the worker token) and ran the checker on it (`--hours 1`). Row, 2026-12-20 09:26:

```
batch_ratio null
busy {}
ci_min_per_merge null
claims_p95_s null (0 checks)
error_min_h null
free null, startable null
manager_actions null
merges_h 1
open_prs 6
p0_no_startable_min null
p95_min null
since_merge_min 48
```

A worker account has no router tick rows and no busy data, so the tick fields are expected to be null here. They are listed below with the field that the manager-account rerun must check.

## Each metric

| metric | state | cause |
|---|---|---|
| busy | no data | see 1 |
| since_merge | missed | see 2 |
| p95 | no data | see 3 |
| merges_h | missed | see 2 |
| ci_min | no data | see 4 |
| batches | no data | see 4 |
| startable | no data | see 5 |
| p0_none | no data | see 5 |
| errors | no data | see 5 |
| open_prs | met | 6 <= 15 |
| manager | no data | see 4 |
| claims_p95 | no data | see 6 |
| flag | LAPSED | see main cause |

1. busy: field `busy` = `{}`. Source `tools/measure-worker-busy --hours 3 --json` (flow-line `busy_metric`); empty output from the worker account. Rerun in the manager account to see real values.
2. since_merge 48 min (target <= 30) and merges_h 1 (target >= 10). Source `gh pr list --state merged` (flow-line `pr_metrics`); this is live GitHub data, so it is a real miss today. merges_h >= 10 per hour is far above the current rate.
3. p95: field `p95_min` null. It counts only merged PRs with an APPROVED review in the last 6 h (flow-line lines 173-180). Router merges (route-merge-green-prs) may land with no APPROVED review, so the list stays empty: no data even on a busy day. Needs a check in the manager account.
4. ci_min, batches, manager: fields `ci_min_per_merge`, `batch_ratio`, `manager_actions` are null by design: the flow-line docstring says they "have no source yet". They stay `no data` in any account until a tool writes them.
5. startable, p0_none, errors: fields `startable`/`free`, `p0_no_startable_min`, `error_min_h` come from `router-worker-ticks.jsonl` (flow-line `tick_metrics`), which the router writes in the manager account only. Null here; unknown live.
6. claims_p95: field `claims_p95_s` is null when `flow-claims.jsonl` has no rows in 3 h (0 checks here). `tools/check-claims` writes it; until claims are checked on the live path it stays `no data`.

Note: the checker exits 0 when metrics are `no data` and the flag is on. So 4 and 6 would pass the acceptance run without being measured.

## Proposed follow-up cards

- Acceptance check: run in the manager account, or read its state dir (main cause, flag)
- Merge rate: since_merge <= 30 and merges/h >= 10 (2)
- p95 approved->merged: count router merges with no review (3)
- Give ci_min_per_merge a source (4)
- Give batch_ratio a source (4)
- Give manager_actions a source (4)
- Acceptance check: treat "no data" as not met (4, 6)
- Rerun busy, startable, p0, errors live in the manager account (1, 5)
