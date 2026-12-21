# Hub

<!-- Index: Hub module README || API contract, clock file format (#1754) -->

The coordination hub of the rebuild (plan: wiki/plans/rebuild-phase-1.md, part of #1728). A stub and the real hub both serve one contract.

## Contract

`contract/hub-api.json` is the single source of truth: types (JSON Schema subset), routes, error codes. It has a `version` field. Changes are additive only: new routes and new optional fields. A breaking change needs a new version and a new file. Unknown fields are rejected with 400 `{"error":"unknown_field","field":NAME}`.

Check it: `python3 -I tests/hub/test_contract_schema.py`.

## Clock file

In test mode the hub reads its time from the file named by the environment variable `HUB_CLOCK_FILE`. The file holds one integer: Unix time in seconds, decimal ASCII, optional trailing newline, nothing else. The hub re-reads it on every use (never caches), so a harness advances time by writing a larger number. Not set: the hub uses the real clock. A missing, empty or non-integer file is an error at start, not a silent fallback to real time. Only the clock object reads it (rule 5); no code calls `time.time()` inline.
