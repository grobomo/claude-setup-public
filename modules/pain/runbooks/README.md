# Pain runbooks
<!-- Index: Pain runbooks || One script per runbook name (#1785, #2454) -->

Phase 3 of the rebuild (plan: wiki/plans/rebuild-phase-3.md). After the responder claims a pain case, it runs the case's runbook, picked from `catalog.json`. Each file here is a thin shell wrapper that runs `../runbook.py NAME`, where the work is done. Every runbook is idempotent: running it twice gives the same result. A runbook never calls systemctl and needs no root. It only adds hub tasks (with an Idempotency-Key) or writes files under `PAIN_CTL_DIR`. Its exit code is ignored: the kind's sensor decides whether the pain is gone (see ../sensors/README.md).

## Files

- `diagnose-only`: does nothing (exit 0). Used for kinds where a runbook would only hide the symptom, so the case moves on to diagnosis.
- `freeze-merges`: writes the `merges.frozen` flag file.
- `requeue-review`: adds a hub task (prefix `review`) to review the work again.
- `restart-unit`: writes a request file `restart/UNIT.req` for a validated unit name. `apply_restarts.py`, run by the main user's timer, does the restart.
- `restore-handoff`: copies the newest journal entry of type `handoff` back to a file (exit 4 if none).
- `resync-from-hub`: writes a resync request under `resync/`.
- `retry-task`: adds a hub task (prefix `retry`) to retry the work.
- `route-now` (#3833): writes `route-now.req` (the case id) in `PAIN_ROUTE_DIR` (the unit sets `/run/pain-responder/route`, 0755, since the ctl dir is private to the DynamicUser) and returns at once; `tools/route-if-run-ended` (main user, every minute) runs one router pass and writes its done stamp in its own state dir. The sensor re-check decides (lesson 1785), so the one-at-a-time responder never waits.
- `slow-down`: lowers the `slots` flag.
- `README.md`: this page.

## Add a runbook

1. Write the function in `../runbook.py` and add it to the `RUNBOOKS` table. Keep it idempotent: no systemctl, no network except the hub.
2. Copy a wrapper here (for example `slow-down`), change the name in it, and make it executable (`chmod +x`).
3. Add the name to `../allowlist.txt`. The responder refuses any other name.
4. Point a kind's `runbook` at it in `../catalog.json`.
5. Add a test to `tests/pain/test_runbooks.py` that runs it twice.

## First steps

Run the runbook tests from the repo root:

```
cd tests/pain
```

then:

```
python3 -I test_runbooks.py
```

Expected: the last line is `OK`.
