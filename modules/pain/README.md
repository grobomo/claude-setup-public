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

## Responder core (#1779, step 3)

`responder.py`: a hub client, plain code. For a case in `open` it claims the case (a hub task `pain.case` and its lease), sets owner, runbook and deadline from the catalog and state `runbook` in one compare-and-set (`POST /cases/{id}/state`, contract v3), runs the runbook, then sets `verifying` (the sensor check is step 4). Repeats merge in the hub, so the responder skips a case already past `open`. A responder killed mid-runbook leaves its lease; when it expires the next responder resumes the case in `runbook` (runbooks are idempotent). Heartbeat: a leased task `pain.responder.heartbeat` per name; `stale_responders()` lists expired ones. Cases from `pain.responder` itself are never handled. Test: `python3 -I tests/pain/test_responder.py`.
