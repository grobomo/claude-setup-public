# Hub

<!-- Index: Hub module README || API contract, clock file format (#1754) -->

The coordination hub of the rebuild (plan: wiki/plans/rebuild-phase-1.md, part of #1728). A stub and the real hub both serve one contract.

## Contract

`contract/hub-api.json` is the single source of truth: types (JSON Schema subset), routes, error codes. It has a `version` field. Changes are additive only: new routes and new optional fields. A breaking change needs a new version and a new file. An additive change bumps `version` (manager decision, #1763: now 2). Unknown fields are rejected with 400 `{"error":"unknown_field","field":NAME}`.

Check it: `python3 -I tests/hub/test_contract_schema.py`.

## Clock file

In test mode the hub reads its time from the file named by the environment variable `HUB_CLOCK_FILE`. The file holds one integer: Unix time in seconds, decimal ASCII, optional trailing newline, nothing else. The hub re-reads it on every use (never caches), so a harness advances time by writing a larger number. Not set: the hub uses the real clock. A missing, empty or non-integer file is an error at start, not a silent fallback to real time. Only the clock object reads it (rule 5); no code calls `time.time()` inline.

## Stub and contract tests (#1757)

- Run the stub: `python3 modules/hub/stub/hub-stub.py --socket PATH [--test-mode]`. In-memory, no durability, reads the contract file, so its routes cannot drift. `--test-mode` (or env `HUB_CLOCK_FILE`, the harness fake clock) turns on `POST /_test/advance` and `POST /_test/reset`.
- Any valid token (the header value) is accepted and becomes the agent name. A lease can only be changed by its agent (403 otherwise).
- Contract tests: `python3 -I tests/hub/test_contract.py --target stub` (starts the stub itself). `--target SOCKET` runs the same tests on a running hub in test mode: the real hub (Phase 1b) must pass them unchanged. A last test fails if any contract route was never called.
- Scenario: `tests/harness/run-scenario lease-expires`.

## Pain fields (contract version 2, #1763)

`POST /pain` takes optional `source`, `severity` (1-3), `subject`, `evidence` (max 2000 chars, else 400), `fingerprint`; a case has more fields and states. At most one non-closed case per fingerprint: a second `POST /pain` with it gets 409 `conflict` (field `fingerprint`). See modules/pain/README.md.
