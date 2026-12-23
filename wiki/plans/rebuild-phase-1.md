# Plan: rebuild Phase 1 (API contract, stub, hub, harness) (#1747)
<!-- Index: Rebuild Phase 1 sub-plan || draft, part of #1728 -->
Topics: board-and-github testing

Status: accepted on #1728 (by 2026-12-21, the date of its first exit report). Built: hub and harness, exit report ../reports/rebuild-phase-1.md (#1847, #1942, #1956). Partly: the container path fails in worker sessions (#1926, decision 0175). Waiting on: nothing.

Sub-plan for Phases 1a and 1b of wiki/plans/rebuild-master-plan.md (plain text: that plan is not on main yet). Read its sections 6.1, 6.11, 7, 9, 11 and 16 first. Part of #1728.

## Scope and exit (from the master plan)

- Phase 1a (1 day, two cards): the API contract, a stub server, a harness skeleton (fake clock, fake gh, fake claude in podman). Exit: the contract tests pass against the stub, and one scenario runs on the skeleton. Only then do Phases 1b, 2, 3, 4 start.
- Phase 1b (5 days, side by side with 2-4): the real hub, and the full harness grown from the skeleton. Exit: the same contract tests pass against the real hub; the harness runs the first RCA scenarios; 1000 parallel claims give one winner each; kill -9 during writes, then `integrity_check` passes; a backup-restore drill works.

## Design

### Contract first (one file, two servers)

One machine-readable contract, `modules/hub/contract/hub-api.json` (JSON Schema per message type plus a list of routes). The stub, the real hub and the contract tests all read it, so they cannot drift (master Rule 2: typed messages, unknown input rejected loudly: HTTP 400 with the field name).

Transport: HTTP/1.1 over a Unix socket, JSON bodies, stdlib Python only (`http.server` + `socketserver.UnixStreamServer`, threaded). Decision: no TLS or mTLS in Phase 1; local use is a Unix socket with a token, and remote workers use an SSH-forwarded socket. Revisit only if a remote part cannot use SSH. Auth: header `X-Agent-Token`, one token per agent; the token maps to an agent id and role. Remote workers later forward the socket over SSH; no TLS in this phase.

Routes (the minimum Phases 2-4 need; each is a verb on an object from 6.1):

- `POST /tasks`, `GET /tasks/{id}`, `POST /tasks/{id}/claim` (returns a lease), `POST /leases/{id}/heartbeat`, `POST /leases/{id}/complete`, `POST /leases/{id}/release`
- `POST /deadlines`, `GET /deadlines?due_before=T`, `POST /deadlines/{id}/fire`
- `POST /pain`, `GET /cases`, `POST /cases/{id}/close`
- `POST /messages`, `GET /messages?to=ID`
- `POST /verdicts`, `GET /verdicts?sha=SHA` (flow C: a reviewer writes a verdict per head sha)
- `POST /journal`, `GET /journal?task=ID`
- `GET /events?after=N&wait=S` (long-poll, a Kubernetes-style watch), `GET /health`, `GET /time` (hub time, so every part uses one clock)

Rules every route obeys, and the contract tests check:

1. Every write appends exactly one event, in the same transaction.
2. Idempotency: a write may carry `Idempotency-Key`; a repeat returns the first answer, so retries after a timeout are safe.
3. Claim is atomic: two claims on one task give one lease and one 409.
4. A lease has `expires_at`; expired leases are released on every call (lazy expiry (a `POST /_expire` sweep route is also there for the clock's tick in Phase 2)), not only at ticks (6.1).
5. Time comes from the hub's clock object, never `time.time()` inline (needed for the fake clock).
6. Errors are `{"error": CODE, "field": NAME}` with a fixed code list.

### Stub (Phase 1a)

`modules/hub/stub/hub-stub.py`: in-memory dicts, same contract file, same routes, no durability. It also has `POST /_test/advance` (move the fake clock) and `POST /_test/reset`, which the real hub exposes only when started with `--test-mode`. Purpose: Phases 2, 3 and 4 code against it from day 2 without waiting for the real hub.

### Real hub (Phase 1b)

SQLite in WAL mode (sqlite.org/wal.html), `synchronous=FULL`, `busy_timeout`, one writer connection guarded by a lock, a read connection per request thread. Schema versions in a `schema_version` table; migrations are numbered SQL files, applied in one transaction. Tables follow the objects in 6.1 (agent, task, run, lease, deadline, event, message, journal, pain, case, verdict).

What it reuses from today: the claim-gate idea and its tests (`tools/claim_gate.py`, `tools/claim-gate`: one winner per item) and the router's slot logic (`tools/route-cards-to-workers`) as the model for claim rules; read both before step 4 and copy tested behavior, not code, so the old system stays untouched. Nothing here edits an old tool, so the live system is not at risk (master section 11: strangler).

Failure handling:

- Crash mid-write: SQLite transactions; test with kill -9 loops, then `PRAGMA integrity_check` must say `ok` and the event list must have no gap.
- Backup (the master's per-tick copy to the VPS is Phase 2 and 7 work; here only the function and drill exist): SQLite online backup API (`sqlite3.Connection.backup`) to a file, then `integrity_check` on the copy; the restore drill opens the copy, replays the contract tests and compares the last event id. Copying to the VPS and the tick that triggers it belong to Phases 2 and 7; here only the function and drill exist.
- Bad input: rejected loudly, never stored.
- Hub down: clients get a connection error; outbox and retry are Phase 4 (runner) work. The contract states the retry rule (idempotency key) so they can build it.
- Service unit: a draft unit file is written and linted (`systemd-analyze verify`), but installing it needs a gsu approval and a system user (master question 3). That is a separate manager step, not part of these PRs.

### Harness (skeleton in 1a, grown in 1b)

Lives in `tests/harness/`. A podman container (image pinned by digest; the repo already pulls images in CI, see tests/test_check_workflow_images.sh) runs the hub or stub plus three fakes on PATH:

- fake clock: the hub's clock object reads `HUB_CLOCK_FILE` (an integer in a file) when in test mode; `harness advance 15m` writes it. No `sleep` in any scenario.
- fake gh: a shell+python `gh` that serves recorded JSON from a scenario directory and appends every call to a log; any write call fails the scenario unless listed (the no-write mode shadow runs need, master section 11).
- fake claude: a script that reads a scenario script (list of steps: print text, call a hub route, exit with a code, sleep on the fake clock, die with 143) and acts as `claude -p` would. What the real one does under `-p` comes from the Phase 0 spike (below).

A scenario is a directory: `setup.json` (seed data), `steps` (clock advances, injected faults), `expect.json` (events, tasks, cases). The runner `tests/harness/run-scenario NAME` starts the container, runs the steps, diffs the result, and exits 0 or 1. If podman is missing (CI image), scenarios run with the fakes directly on the host in a temp dir, with a clear "no container" line; the container is the primary path.

### How each exit test runs

- Contract tests pass on stub, then on hub: `tests/hub/test_contract.py` takes `--target stub|hub` (socket path). Same file, both servers.
- One scenario on the skeleton (1a): "lease expires": create task, claim, advance the fake clock past `expires_at`, call any route, expect the task back to ready and one `lease.expired` event.
- First RCA scenarios (1b): choose two from the RCA map (master section 4) that touch only hub behavior (a task stuck behind a dead owner; a reminder that never fires), each failing against a model of the old behavior and passing on the hub. Phase 3 and 4 add the rest.
- 1000 parallel claims: `tests/hub/test_claim_race.py`, 1000 threads on one task via the socket; expect exactly 1 lease, 999 times 409, and one `task.claimed` event. Also 1000 tasks claimed by 8 workers: each task exactly one winner.
- kill -9 during writes: `tests/hub/test_crash_safety.sh` runs a writer loop, kills the hub with SIGKILL at random points (20 rounds, seeded), restarts, checks `integrity_check` = `ok`, event ids contiguous, every acked write present.
- Backup-restore drill: `tests/hub/test_backup_restore.sh`: write N events, backup while a writer runs, restore to a fresh path, contract tests read the copy, last event id is at least the one acked before the backup began.

## Phases

1. Phase 1a-1: API contract and stub. Title "#NNN Hub API contract and stub". Files: `modules/hub/contract/hub-api.json`, `modules/hub/stub/hub-stub.py`, `tests/hub/test_contract.py`, `modules/hub/README.md`. Owns the stub's `/_test/advance` and the clock-file format (a single integer, seconds, in `HUB_CLOCK_FILE`); step 2 only uses it. Done when: `test_contract.py --target stub` passes (all routes, rule 1-6 checks), unknown field gets 400, and a mutation (stub skips the event append) fails a test. About 4 hours.
2. Phase 1a-2: harness skeleton and one scenario. Title "#NNN Harness skeleton: fake clock, gh, claude". Files: `tests/harness/` (run-scenario, fake-gh, fake-claude, Containerfile, clock lib), `tests/harness/scenarios/lease-expires/`, a `tools/local-tests.d` hook so CI runs it. Done when: `run-scenario lease-expires` exits 0 in podman against the stub, exits 1 when the stub's expiry is mutated, and no scenario uses sleep. About 4 hours. Gate: phases 1b, 2, 3, 4 start after steps 1 and 2 merge. Steps 1 and 2 may run on two workers at once (they share only the contract file).
3. Phase 1b-1: hub store and schema. Title "#NNN Hub: SQLite store and event log". Files: `modules/hub/store.py`, `modules/hub/migrations/001-init.sql`, `tests/hub/test_store.py`. Done when: every write adds exactly one event in its transaction (rule 1), migrations apply twice without error, a mutation that skips the event is caught. Day 1.
4. Phase 1b-2: hub server and routes. Title "#NNN Hub: routes, auth, leases". Files: `modules/hub/hub.py`, routes module. Done when: `test_contract.py --target hub` passes with the same file as step 1 and no edits to it other than adding cases. Day 2.
5. Phase 1b-3: claims, long-poll, idempotency. Title "#NNN Hub: claim race, events watch, idempotency". Files: hub.py/store.py, `tests/hub/test_claim_race.py`. Done when: the 1000-claim test gives one winner each, run 10 times in a row, and mutating the claim to read-then-write fails it. Day 3.
6. Phase 1b-4: backup and crash safety. Title "#NNN Hub: online backup and kill -9 test". Files: `modules/hub/backup.py`, `tests/hub/test_crash_safety.sh`, `tests/hub/test_backup_restore.sh`. Done when: both scripts pass (20 kill rounds), `integrity_check` = ok, a mutation (`synchronous=OFF`, or a plain file copy instead of the online API) is caught. Day 3-4.
7. Phase 1b-5: harness grown, first RCA scenarios, draft unit. Title "#NNN Harness: RCA scenarios on the real hub". Files: `tests/harness/` (steps runner, fault injection: kill, clock jump), two scenarios under `tests/harness/scenarios/` plus a `old-model/` stand-in for each (a tiny script that behaves as the old system did, taken from the RCA record's description), `modules/hub/hub.service.draft`. Scenarios are named after RCA numbers from master section 4 that need only hub behavior; the worker picks them from `wiki/rca/` and lists the numbers in the PR. Done when: each scenario passes on the real hub and fails on its old-model stand-in, the step 2 lease scenario passes on both stub and hub, and `systemd-analyze verify` passes on the draft. Day 4-5.
8. Phase 1b-6: handoff note for Phases 2-4. Title "#NNN Hub: client how-to and exit report". Files: `wiki/howto/use-the-hub-api.md`, exit report on #1728 listing each exit test and its output. Done when: every exit test above has a pasted passing run and the how-to has a curl example per route family. Day 5.

Size: each step aims under about 400 changed lines (the grader's limit, wiki/worker-notes.md); a step that goes over splits its tests into a second PR. Steps 3-7 run in order on one worker (one hub owner card), 5 days with the last day as slack for fixes; if it slips, step 7's second scenario moves to Phase 3. Step 2 is the tightest 1a step: if podman setup takes more than 4 hours, ship the host-direct path first and the container in a follow-up PR.

## Risks and open questions

- Spike report (read in #1755; wiki/reports/rebuild-spike-1728.md, now on main): `claude -p --output-format json` gives `result`, `usage`, `is_error`, `subtype`, `num_turns` and `permission_denials`. Errors (max turns, budget, bad schema) exit 1 with a JSON result. A SIGTERM kill exits 143 with no JSON (plain `timeout` gives 124; 143 needs `--preserve-status`). All five hooks fire under `-p`. A refused tool call never stops the run: it exits 0 and shows under `permission_denials`. Run caps exist (`--max-turns`, `--max-budget-usd`, `timeout`). The fake claude follows this (success JSON, error JSON with exit N, die 143 with no output, hub errors end up in `permission_denials`).
- Section 16 checks this plan depends on: the hooks and run-cap checks (the fake claude must match them); the root-unit login check belongs to Phase 2, not here. None blocks Phase 1a.
- Contract churn: Phases 2-4 will want routes the contract lacks. Rule: they add a route by a PR to the contract file and stub first, never to the hub alone; the hub owner (step 3-5 card) merges contract changes within a day. Version field in the contract, additive changes only.
- Single writer connection may limit throughput; at this host's size (few writers) that is fine, and the 1000-claim test measures it. If it takes more than 30 s, tune before Phase 4.
- Live-system risk is low: no old tool is edited, nothing is installed. The one touch point is CI: step 2 adds a test to `tools/local-tests.d`, so a flaky or slow podman test could block every PR. Mitigation: the hook skips with a clear line when podman is missing or free RAM is low, and the scenario has a 5 min timeout. Heavy tests (1000 threads, kill loops) run under `nice -n 19` and a systemd-run memory cap when run by hand.
- Podman on a 2462 MB host next to 5 workers: scenarios use one small container, memory-capped. Measure in step 2; if too heavy, run the host-direct path in CI.
- Hub system user and unit install need a gsu approval (master question 3); tests here use a user-owned socket in a temp dir.
- Open: does the contract carry the runner's `handoff` as a message type or a journal entry type? Proposal: journal entry, type `handoff`. Manager to confirm on #1728.
- Answered (#2264): no, 8 workers x 1000 claims takes 60-75 s here. CI runs 1000 threads on one task plus 8 workers x 50 tasks; `CLAIM_RACE_BIG=1` runs 8 x 1000 by hand.

## Sources

- SQLite WAL: https://www.sqlite.org/wal.html
- SQLite online backup API: https://www.sqlite.org/backup.html
- SQLite integrity_check: https://www.sqlite.org/pragma.html#pragma_integrity_check
- Python sqlite3 backup: https://docs.python.org/3/library/sqlite3.html#sqlite3.Connection.backup
- Python http.server: https://docs.python.org/3/library/http.server.html
- Kubernetes leases: https://kubernetes.io/docs/concepts/architecture/leases/
- Kubernetes watch: https://kubernetes.io/docs/reference/using-api/api-concepts/#efficient-detection-of-changes
- Podman run: https://docs.podman.io/en/latest/markdown/podman-run.1.html
- systemd-analyze verify: https://www.freedesktop.org/software/systemd/man/latest/systemd-analyze.html
- Claude Code headless mode: https://code.claude.com/docs/en/headless
- Master plan: wiki/plans/rebuild-master-plan.md (PR 1547)
