# modules/ingest: board and secretary queue into the hub (#2365)
<!-- Index: modules/ingest README || ingest, board import, follower, verify; plans rebuild-phase-4 step 10, rebuild-phase-5 -->

Turns outside state into hub objects. Part of #1728. Plans: wiki/plans/rebuild-phase-4.md (step 10, ingest) and wiki/plans/rebuild-phase-5.md (board import, follower, verify). Python 3 standard library only; run each file with `python3 -I`.

## Files
- `ingest.py`: one pass over a COPY of the secretary queue; each waiting item becomes a message and a reply task, each reply deadline a deadline, each claim-gate refusal a pain call. Never calls GitHub.
- `promises.py`: pure parser for "Deadline: WHAT by HH:MM" lines in a reply; used by `ingest.py`.
- `import_board.py`: one-time import of a board export file into hub tasks; a second run changes nothing.
- `follow.py`: board catch-up, one-way follower and import-from-export; reads the board with `gh api` (read only).
- `verify.py`: compares the open board cards with the hub tasks and prints each mismatch.
- `follow.service.draft`: draft one-shot unit for one follower pass; not installed here.
- `follow.timer.draft`: draft timer that runs that unit every 5 minutes; not installed here.

## How it is started
Nothing here runs by itself. `ingest.py` and `import_board.py` are run by hand or by a role. The two draft units are installed by the Phase 5 unit installer (a manager step), so the follower is a timer only after that.

## How to check it works
- `python3 -I tests/ingest/test_ingest.py`
- `python3 -I tests/ingest/test_import_board.py`
- `python3 -I tests/ingest/test_verify_follow.py`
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
