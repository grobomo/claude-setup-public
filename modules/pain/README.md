# Pain: catalog and case table
<!-- Index: Pain catalog and case table || Phase 3 step 1 (#1763) -->

Phase 3 of the rebuild (plan: wiki/plans/rebuild-phase-3.md). Step 1 (#1763) adds the data only. Nothing here runs yet and nothing is in live settings: Phase 5 wires it.

## Files

- `catalog.json`: the one place that says what a pain `kind` means: `owner` (a role), `runbook`, `sensor` (null until step 4), `settle_s`, `deadline_min`, `severity` (1-3), `groupable`. The `rcas` table maps every wiki/rca page to a kind, with `fixes_cause` (y/n): "n" means the runbook would only hide the symptom, so that kind uses `diagnose-only`. A kind not in the catalog gets `unknown_kind` (owner manager, diagnose-only). `storm` holds the storm threshold (5 cases in 10 min).
- `runbooks/`: one script per runbook name. Now placeholders that change nothing and exit 3 ("not built"); step 4 builds them.
- Signal and case fields: hub contract v2 (modules/hub/contract/hub-api.json, types Pain and Case). The hub keeps at most one non-closed case per fingerprint: a repeat signal merges (`signal_count`, `subjects`, `last_ts`) and emits `case.merged`. A signal with no fingerprint always opens a new case (v1 callers keep working).

## Changes from the plan's first mapping

Checked against each RCA page's cause chain. Runbooks that would not fix the cause now go to `diagnose-only`: 0001 `cursor_stuck` (the mark is wrong in code; a restart keeps it), 0010 `store_locked` (a long write lock in code), 0018 and 0020 `tool_crash` (code bugs: argv size, empty field), 0025 `unread_attachment` (a retry still gets only the link), 0031 `resource_oom` (fewer slots do not stop a shim loop). `past_due` (0029, 0032) has owner merger: both are worker PRs.

## Adding an RCA

A new wiki/rca page needs a row in `catalog.json` `rcas`, in tests/pain/rca-signals.json, and in the owner list of tests/pain/test_catalog.py, or the test fails.

Test: `python3 -I tests/pain/test_catalog.py`.

## Raising a signal (#1775)

`tools/pain-raise --source S --kind K --subject X [--severity 1-3] [--evidence T] [--key KEY]` sends one signal to the hub (env: `HUB_SOCKET`, `PAIN_SPOOL`). The fingerprint is `fingerprint.py`: sha256 of `source|kind|subject`, hashes then digits stripped from the subject. It sends with an Idempotency-Key and retries for 2 min; if the hub stays down it writes the signal to the spool (`spool.py`) and exits 0 ("spooled"). `tools/pain-raise --drain` sends the spool; the responder (step 3) calls the same `spool.drain`. Entries older than 24 h are dropped with a log line; a signal the hub refuses with a 4xx is kept as `.rejected`. No contract or stub change: v2 already merges by fingerprint and honours the key.

Tests: `python3 -I tests/pain/test_fingerprint.py`, `python3 -I tests/pain/test_raise.py`.
