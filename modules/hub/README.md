# Hub

<!-- Index: Hub module README || API contract, clock file format (#1754) -->

The coordination hub of the rebuild (plan: wiki/plans/rebuild-phase-1.md, part of #1728). A stub and the real hub both serve one contract.

## Contract

`contract/hub-api.json` is the single source of truth: types (JSON Schema subset), routes, error codes. It has a `version` field, bumped on each addition (v2: pain and case fields, one open case per fingerprint, #1763). Changes are additive only: new routes and new optional fields. A breaking change needs a new file. Unknown fields are rejected with 400 `{"error":"unknown_field","field":NAME}`. A repeat pain (same fingerprint, case not closed) merges: signal_count +1, last_ts, subjects, and `text` becomes the newest text (#2948), so a new failure reason is not hidden behind the first one.

`GET /status` (v4, #1820) is a read-only summary for the status page: task counts by state, pending deadlines due in the next 24 h (overdue ones included), open (not closed) cases with owner, worker slots (busy = live leases, free = 3 minus busy; fixed until slots are configured), `last_tick_at` (time of the newest event) and `sync_lag`. A field with no value yet is left out, as everywhere in the contract (no NULLs): `sync_lag` stays out until sync exists. Test: `python3 -I tests/hub/test_status_route.py` (stub and hub).

`hold` (v5, #1943) is an optional task field: a short reason why the task waits (e.g. "imported" for every task from the board import), absent = not held. Set it in `POST /tasks` or with `POST /tasks/{id}/hold {"hold": "REASON"}`; `POST /tasks/{id}/hold {}` clears it (event `task.hold`). A claim of a held task is refused with 409 (#2267); the dispatcher skips held tasks; the cutover release reads it. Test: `python3 -I tests/hub/test_contract.py` (stub) and `bash tests/hub/test_contract_hub.sh` (hub).

Epoch fence (v6, #2134; wiki/plans/rebuild-phase-8.md section 2): every response carries `X-Hub-Epoch`. A POST may send it: lower than the hub's epoch, or any write to a hub whose role is not primary, gets 409 `{"error": "stale_epoch", "field": "X-Hub-Epoch", "epoch": N}` and appends no event; higher fences the hub (event `fence.superseded`). Missing = the hub's own epoch (for now). Reads are never refused. `GET /fence` (public) shows `epoch`, `role`, `since`; `POST /fence/promote {"from_epoch", "to_epoch"}` (compare-and-set, 409 on a wrong from_epoch) and `POST /fence/demote {"to_role"}` need a token whose role is `operator` or `failover` (in --test-mode without a token file the token name is the role). A fenced hub skips lease expiry. `POST /fence/renew` waits for self-fence (section 9 choice 3).

Message read state (v7, #2725): a message gets an optional `read_at` (hub time; absent = unread). `POST /messages/{id}/read` marks it read (event `message.read`); marking again is fine and keeps the first time; an unknown id is 404. `GET /messages?to=NAME&unread=1` lists only unread ones; without `unread` the list is all messages, as before. Test: `python3 -I tests/hub/test_messages_read.py` (stub and hub).

Check it: `python3 -I tests/hub/test_contract_schema.py`.

## Clock file

In test mode the hub reads its time from the file named by the environment variable `HUB_CLOCK_FILE`. The file holds one integer: Unix time in seconds, decimal ASCII, optional trailing newline, nothing else. The hub re-reads it on every use (never caches), so a harness advances time by writing a larger number. Not set: the hub uses the real clock. A missing, empty or non-integer file is an error at start, not a silent fallback to real time. Only the clock object reads it (rule 5); no code calls `time.time()` inline.

## Stub and contract tests (#1757)

- Run the stub: `python3 modules/hub/stub/hub-stub.py --socket PATH [--test-mode]`. In-memory, no durability, reads the contract file, so its routes cannot drift. `--test-mode` (or env `HUB_CLOCK_FILE`, the harness fake clock) turns on `POST /_test/advance` and `POST /_test/reset`.
- Any valid token (the header value) is accepted and becomes the agent name. A lease can only be changed by its agent (403 otherwise).
- Contract tests: `python3 -I tests/hub/test_contract.py --target stub` (starts the stub itself). `--target SOCKET` runs the same tests on a running hub in test mode: the real hub (Phase 1b) must pass them unchanged. A last test fails if any contract route was never called.
- Scenario: `tests/harness/run-scenario lease-expires`.

- `close_duplicate_cases.py`: close repeated cases (#2677), run by `tools/close-duplicate-hub-cases`; groups open cases with no fingerprint by kind and text, keeps the newest and closes the rest as "duplicate of c-N". Dry run by default, `--apply` closes; a case with a fingerprint is never touched. Test: `bash tests/test_close_duplicate_hub_cases.sh`.

## Store (#1761)

`store.py` is the SQLite layer (WAL, `synchronous=FULL`, one locked writer connection, a read connection per thread). `migrations/NNN-name.sql` are applied in order, each in one transaction, tracked in `schema_version`; running them twice is a no-op. Never edit an applied file: add the next number. All changes go through `Store.write(event_type, agent, fn)`: it commits your changes and exactly one event together (rule 1), or rolls both back. No contract change: a handoff is a journal entry of type `handoff` (the existing `type` field). Tables `agent` and `run` come with the routes that need them (migration 002+). Test: `python3 -I tests/hub/test_store.py`.

## Backup and crash safety (#1767)

`backup.py backup SRC DST` copies the live database with SQLite's online backup API (a plain `cp` misses commits still in the -wal file). `backup.py restore BACKUP DST` restores to a path that must not exist. Both run `integrity_check` and publish the file by rename. Tests: `tests/hub/test_crash_safety.sh` (20 seeded kill -9 rounds), `tests/hub/test_backup_restore.sh`. Not wired into live settings (Phase 5).

## Real hub (#1766)

- Run it: `python3 modules/hub/hub.py --socket PATH --db FILE --tokens FILE`. Tokens file: JSON `{"TOKEN": {"agent": "ID", "role": "ROLE"}}`; an unknown token gets 401. The socket is created owner-only (mode 0600); `--socket-mode 0660` opens it to the group (the unit uses it, #1983).
- `--test-mode` adds `/_test/advance` and `/_test/reset`, reads `HUB_CLOCK_FILE` if set, and without `--tokens` takes the token as the agent name (like the stub).
- `routes.py` has one method per contract route; every write runs in one `Store.write` transaction together with its event and its saved Idempotency-Key answer. One writer lock covers the idempotency check, lazy expiry and the write, so a claim is atomic.
- Tests: `python3 -I tests/hub/test_contract.py --target hub` (the same file as the stub) and `python3 -I tests/hub/test_hub.py` (token file, no test routes outside test mode, data kept over a restart).

## Install (Phase 5, #1983)

`claude-hub.service` runs the hub as the static system user and group `claude-hub` from a pinned copy in `/opt/claude-setup/modules/hub`. `install-hub.sh MANAGER [WORKER...]` (root, via gsu: `wiki/queue/1983.steps`) makes the user, adds each account to the group (members may connect: `/run/claude-hub` is 0750, the socket 0660), writes one token per account to `/etc/claude-hub/tokens.d/ACCOUNT` (owner the account, 0400) and the hub's map `/etc/claude-hub/tokens.json` (owner claude-hub, 0400), and starts the unit. A user manager (`user@UID.service`) already running keeps its old groups, so the installer restarts it when the Groups: line of its MainPID lacks the claude-hub gid, reads it again, and exits 1 with "reboot" if still missing (#2553, ADR 0192). Test: `bash tests/test_install_hub.sh`, `bash tests/test_install_hub_user_manager.sh`. Live check: `tests/live/check-hub-socket.sh USER`.

## Parts (#2381, part of #1728)

Every tracked top-level part of this module (tests check the list):

- `hub.py`: the real hub server (run it as shown above).
- `routes.py`: the route methods, one per contract route.
- `store.py`: the SQLite layer.
- `migrations/`: the numbered SQL files (see its README).
- `contract/`: holds `hub-api.json` (see its README).
- `stub/`: holds `hub-stub.py`, the in-memory twin (see its README).
- `backup.py`: backs up and restores the database.
- `client_env.py`: gives clients the socket path and token.
- `mark_late_read.py`: marks deadline-late messages read once their deadline is not pending (#2729), run by `tools/mark-hub-late-read`; `--dry-run` writes nothing. Test: `python3 -I tests/hub/test_mark_late_read.py`.
- `claude-hub.service`: the systemd unit.
- `install-hub.sh`: the root install script.

Tests: `bash tests/test_clock_hub_readme.sh`, `bash tests/test_hub_readme_parts.sh`.

## First steps

Nothing runs by itself. Check the
contract first:

```
T=tests/hub
python3 -I $T/test_contract_schema.py
```

Expected: it ends with "OK". Then
run the stub tests under Stub and contract
tests.
