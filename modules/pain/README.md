# Pain catalog

<!-- Index: Pain module README || catalog of pain kinds, case table, RCA mapping (#1763) -->

Step 1 of wiki/plans/rebuild-phase-3.md (part of #1728). Nothing here runs yet and nothing is wired into live settings (Phase 5 does that).

## Files

- `catalog.json`: one row per pain `kind`: `rcas` (the wiki/rca pages it covers), `owner` (a role), `runbook`, `fixes_cause` (y/n: can the runbook fix the cause), `sensor` (name of a read-only check that exits 0 when healthy; the scripts come with step 4), `settle_s`, `deadline_min`, `severity` (1-3), `groupable`. `storm` is the flood threshold (cases in minutes). A kind that is not listed opens a case with owner `manager` and runbook `diagnose-only`.
- `runbooks/`: one script per runbook name. Placeholders for now: they exit 3 (not implemented). Step 4 writes the real ones.
- `tests/pain/rca-signals.json`: per RCA page, the signal its sensor would emit, plus the expected kind, owner and runbook, spelled out (not read from the catalog).
- `tests/pain/test_catalog.py`: run `python3 -I tests/pain/test_catalog.py`.

## Rules the test enforces

- Every `wiki/rca/NNNN-*.md` page appears in exactly one row. A new RCA page needs a catalog row in the same change.
- Every runbook name has an executable script, and no script is unlisted.
- `fixes_cause: n` means `diagnose-only`.
- The expected owner and runbook per RCA are in `rca-signals.json`: changing the catalog alone turns a test red.
- Each signal is accepted by the stub (`POST /pain`).

## Corrections to the first mapping (plan, step 1)

Checked against the RCA pages (causes read in 0001, 0009, 0010, 0018, 0020):
- 0001 `cursor_stuck`: the cause is a code bug (mark saved under the wrong key). A restart does not move the mark. Changed from `restart-unit` to `diagnose-only`.
- `tool_crash` (0018, 0020): both crashes are deterministic (argument too long, empty value). A restart crashes again. Changed from `restart-unit` to `diagnose-only`.
- Added kinds `hub_down` and `storm` (named by the plan's flood rules); they have no RCA page.
- 0029 and 0032 use owner `merger` (the plan said "the task's role"; the owner by task role is a responder decision for step 3).

## Contract version 2

The signal and case fields are in modules/hub/contract/hub-api.json (version 2, additive only, manager decision). A signal (`POST /pain`) may carry `source`, `severity`, `subject`, `evidence` (max 2000 chars), `fingerprint`; `text` stays required. A case has the matching fields plus `owner`, `runbook`, `deadline`, `signal_count`, `subjects`, `first_ts`, `last_ts`, `attempts`, `escalated_at`, `parent`, and more states. A second signal with the fingerprint of a non-closed case gets 409 `conflict` (field `fingerprint`): the store enforces one open case per fingerprint, the responder (step 3) merges the signal into that case. Signals without a fingerprint behave as before.
