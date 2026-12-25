# sync: hub task state to tools/board (#1809)
<!-- Index: modules/sync README || interim board sync shim, Phase 5 step 15 -->

`shim.py` follows `GET /events` and runs `tools/board move CARD COLUMN` once per task-state change (Queued, Now, Verify, Done). Nothing else. Phase 6 replaces it.

First run (needs a hub socket): `python3 -I modules/sync/shim.py --socket SOCK --once`.

- Acts only when pair `builds` is new (`tools/cutover is-new builds`).
- Card = `payload.card` of the hub task. Mapping: created/released Queued, claimed Now, completed Done (Verify if `payload.verify` is true).
- State file `sync-shim.json` (in the cutover state dir): last event id and `moves` (card -> column). Replays and repeat columns are skipped; the board follower reads `moves` to ignore these moves.
- Gotcha: `tools/board move` refuses Now (use `tools/doing`, #219). That call fails, is logged and not recorded.
- Test: `python3 -I tests/sync/test_shim.py`.

## Parts

- `shim.py`: interim follower, hub events to `tools/board move` (above).
- `sync.py`: pure reconcile of hub tasks onto board columns and labels.
- `shadow.py`: compares sync's writes with the old writers, ledger rows.
- `tests/`: tests for the master-log lines (#2939).
- `taskcard.py`: `card_of(payload)`, the board card number of a hub task (#2173).
- Test: `bash tests/test_readmes_name_their_parts.sh` fails if a part is missing here (#2378).

## sync.py: the core (#1829, Phase 6 step 2)

Pure logic, no I/O: `reconcile(tasks, read, write)` projects hub tasks onto the board. Column from task state (ready Queued, claimed Now, done Done or Verify); labels `blocked` and `manager` from payload flags. Only those two labels are managed; others are left alone.
- Diff first: it reads the card and writes only the differing column and labels. A matching board gets no write, so replaying the same state writes nothing.
- A failed write is retried 3 times in the pass, then the card is returned in `failed` and the next pass retries it.
- Master log (#2939): a successful column write logs `card.opened` (card had no column) or `card.moved` (`FROM -> TO`) to part `cards`, best effort (a log failure never stops sync). Only `reconcile` logs; `shadow.compare` never does. Test: `python3 -I modules/sync/tests/test_sync_master_log.py`.
- Not wired to GitHub or the hub yet (later steps); nothing live changes.
- Test: `python3 -I tests/sync/test_sync.py`. Mutation: `tools/run-mutation modules/sync/sync.py OLD NEW -- env SYNC_DIR=modules/sync python3 -I tests/sync/test_sync.py`.

## shadow.py: compare with the old writers (#1836, Phase 6 step 3b)

`compare(tasks, read, old_writes, at)` returns Phase 5 ledger rows (pair `board`, key `card:N`): match, differs, missing (old wrote, sync would not), extra (sync would write, old did not), unsafe (sync would touch a label it does not own). Pure; not wired to a live feed yet.
- Test: `python3 -I tests/sync/test_shadow.py`. Scenario X1: `tests/harness/run-scenario board-one-writer` (`ROGUE=1` adds a second writer and must fail). The `tools/board` half runs once step 3a has merged.

## First steps

Not wired in yet: `shim.py` is interim and runs only when pair `builds` is new. To try one pass (needs a hub socket):

```
S=/run/hub/hub.sock
python3 -I modules/sync/shim.py \
  --socket $S --once
```

It worked if it exits 0 and `sync-shim.json` in the cutover state dir lists the moves. Then run `python3 -I tests/sync/test_shim.py`.
