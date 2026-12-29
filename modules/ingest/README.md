# modules/ingest: board and secretary queue into the hub (#2365)
<!-- Index: modules/ingest README || ingest, board import, follower, verify; plans rebuild-phase-4 step 10, rebuild-phase-5 -->

Turns outside state into hub objects. Part of #1728. Plans: wiki/plans/rebuild-phase-4.md (step 10, ingest) and wiki/plans/rebuild-phase-5.md (board import, follower, verify). Python 3 standard library only; run each file with `python3 -I`.

## Files
- `ingest.py`: one pass over a COPY of the secretary queue; each waiting item becomes a message and a reply task, each reply deadline a deadline, each claim-gate refusal a pain call. Never calls GitHub. Item text and refused text are wrapped once with `agent_firewall.wrap` (data envelope plus a screen flag) before the hub write (#3014).
- `promises.py`: pure parser for "Deadline: WHAT by HH:MM" lines in a reply; used by `ingest.py`.
- `import_board.py`: one-time import of a board export file into hub tasks; a second run changes nothing.
- `follow.py`: board catch-up, one-way follower and import-from-export; reads the board with `gh api` (read only). Once pair `builds` is new (`cutover.is_new`, read once per pass, the way modules/sync/shim.py reads it) the hub owns column and labels: a known card's changes to them are skipped, so the shim's own board moves are never re-imported; new cards, title, priority, pr and closed still follow. With `builds` old nothing changes (#3028). A card the follower creates gets hold `imported` (as `import_board` does) while `builds` is old or shadow, and none once it is new (#3336). A GitHub rate limit (gh exit 75 or "rate limit exceeded") is a skip in follow mode, not a failure: it prints "SKIP follow.py: rate limited, state file kept, next tick retries" and exits 0; catchup and import still fail with exit 1 (#3835). Scenario: `tests/harness/run-scenario follower-shim-loop`.
- `board_day1.py`: the day-1 import in one run (`tools/import-board-to-hub`): takes T0, reads the open cards and their columns, runs `import_board`, the `follow` catch-up and `verify`, and only after a clean verify writes T0 to the follower's state file; an existing state file stops it. The column comes from `follow.read_board` (`board cards-json`), the one reader the follower, verify and this tool share (#2687).
- `mlog.py`: writes one master-log line (part `ingest`) through `tools/master-log`; ignores any failure. `ingest.py` logs `ingest.done` (level 1, level 0 = dropped when quiet) and `ingest.failed` (level 2); `verify.py` logs `ingest.verify_mismatch` (level 2) per mismatch (#2979).
- `verify.py`: compares the open board cards with the hub tasks and prints each mismatch.

## How it is started
Nothing here runs by itself. `ingest.py` and `import_board.py` are run by hand or by a role. The follower runs as the fast-lane clock job `board-follow` (modules/clock/user-jobs-fast.d, #2650); no timer.

## How to check it works
- `python3 -I tests/ingest/test_ingest.py`
- `python3 -I tests/ingest/test_import_board.py`
- `python3 -I tests/ingest/test_verify_follow.py`
- `python3 -I tests/ingest/test_board_day1.py`
- `python3 -I tests/ingest/test_follow_rate_limit.py`
- `bash tests/test_ingest_master_log.sh`
- `bash tests/test_readmes_name_their_parts.sh` (this README names every file)

## Reads and writes
Reads: a copy of the secretary queue, a board export file, the board through `gh api` (read only). Writes: the hub only, over its socket, each write with an idempotency key so a repeat adds nothing. The follower keeps a state file with the last time it saw. Nothing is written to GitHub.

## First steps

Nothing runs by itself. Run the
ingest test first:

```
python3 -I tests/ingest/test_ingest.py
```

Expected: it ends with "OK". Then
read How to check it works.
