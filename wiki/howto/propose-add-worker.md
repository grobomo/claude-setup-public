# When the router asks for another worker account (#662)
<!-- Index: Router asks for another worker account (#662) -->

Phase E of #636 (plan: [auto-scale-workers](../plans/auto-scale-workers.md)). Nothing here creates a user.

## What it does
- `tools/propose-add-worker size` prints how many worker accounts the RAM supports: `(MemTotal - 1100 MB) / 450 MB`, between 1 and 8. The 1100 is the manager session (700) plus the OS (400); the 450 is the per-worker estimate of `route_admission.py` (budget in [more-workers](../plans/more-workers.md)). 2.4 GB gives 3 (claude2 to claude4). The account installer reads this number.
- The router writes two fields on each `admission-shadow` row: `accounts` (workers it has) and `held`: `no-account` (RAM said yes, a card waited, every account busy), `gate` (an account was free but admission said no), or empty.
- Once an hour the router runs `propose-add-worker check`. It proposes only if the last 24 h (at least 23 h of rows) show `no-account` in 80% of rows, `gate` in at most 10%, the pool is smaller than `size`, the last proposal is older than 7 days and there is no STOP-ALL.
- A proposal is one secretary alert plus one card "Add worker claudeN (needs gsu)" in Waiting on user. State: `add-worker-proposed` in the state dir.

## Not done here (split)
The root step that creates the account does not exist yet (`wiki/plans/more-workers.md` step 2 is a hand-written gsu plan). A fixed, reviewed script plus `wiki/queue/N.steps` is the next card; the allowlist is protected, so it needs the manager.

## Check it works
`python3 -I tools/propose-add-worker size` prints 3 and the names. `check` prints one line (`no: ...` or `skipped: ...` or `proposed ...`). The router logs only a proposal. Tests: `bash tests/test_propose_add_worker.sh`.
